/// Provider pool with failover, health and per-attempt errors.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models.dart';
import '../net_guard.dart';
import 'api_errors.dart';
import 'cancel_token.dart';
import 'provider_adapt.dart';
import 'stream_parse.dart';

/// Why a provider attempt failed, and whether the pool should try the next one.
class ProviderError implements Exception {
  final int? status;
  final String message;
  final bool failover;
  final Duration? retryAfter;
  ProviderError(this.message, {this.status, required this.failover, this.retryAfter});
  @override
  String toString() => status != null ? 'HTTP $status: $message' : message;
}

/// 429, 5xx and network errors move on to the next provider. 401/403 too:
/// a bad or revoked key is exactly what a key pool should route around.
bool shouldFailover(int status) => status == 429 || status >= 500 || status == 401 || status == 403;

enum ProviderHealth { unknown, ok, rateLimited, error }

class ProviderStatus {
  ProviderHealth health;
  String? lastError;
  DateTime? lastUsed;
  DateTime? cooldownUntil;
  ProviderStatus({this.health = ProviderHealth.unknown});
}

class TurnResult {
  final String content;
  final String reasoning;
  final List<ToolCallRec> toolCalls;
  final String providerName;
  final String? finishReason;

  /// Message-level `extra_content` (see [ChatMessage.extra]).
  final Map<String, dynamic>? extra;
  /// Images the model returned inline (data URIs / https URLs); saved by the agent.
  final List<String> images;
  TurnResult(this.content, this.reasoning, this.toolCalls, this.providerName, this.finishReason, {this.extra, this.images = const []});
}

typedef KeyLookup = Future<String?> Function(String providerId);

/// Ordered pool of providers with automatic failover.
class ProviderPool {
  final List<ProviderConfig> Function() providers;
  final KeyLookup keyFor;
  final http.Client Function() clientFactory;
  final DateTime Function() now;
  final Map<String, ProviderStatus> status = {};
  final Duration rateLimitCooldown;
  final Duration errorCooldown;
  void Function()? onStatusChange;

  ProviderPool({
    required this.providers,
    required this.keyFor,
    http.Client Function()? clientFactory,
    DateTime Function()? now,
    this.rateLimitCooldown = const Duration(seconds: 60),
    this.errorCooldown = const Duration(seconds: 20),
  }) : clientFactory = clientFactory ?? http.Client.new,
       now = now ?? DateTime.now;

  ProviderStatus statusOf(String id) => status.putIfAbsent(id, ProviderStatus.new);

  /// Enabled providers in priority order; ones cooling down go to the back
  /// (they are still tried if everything else failed).
  List<ProviderConfig> attemptOrder() {
    final t = now();
    final en = providers().where((p) => p.enabled).toList();
    final ready = en.where((p) => !(statusOf(p.id).cooldownUntil?.isAfter(t) ?? false)).toList();
    final cooling = en.where((p) => !ready.contains(p)).toList();
    return [...ready, ...cooling];
  }

  void _mark(ProviderConfig p, ProviderHealth h, {String? err, Duration? cooldown}) {
    final s = statusOf(p.id);
    s.health = h;
    s.lastError = err;
    s.lastUsed = now();
    s.cooldownUntil = cooldown == null ? null : now().add(cooldown);
    onStatusChange?.call();
  }

  /// Runs one chat-completion turn, streaming. [onDelta] gets the running
  /// accumulator after each visible change. Fails over only while nothing
  /// has been streamed yet; a stream that breaks midway is reported as an error.
  Future<TurnResult> complete({
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    required CancelToken cancel,
    void Function(DeltaAccumulator acc, String provider)? onDelta,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final order = attemptOrder();
    if (order.isEmpty) throw ProviderError('no-providers', failover: false);
    final errors = <String>[];
    for (final p in order) {
      if (cancel.isCancelled) throw CancelledException();
      final acc = DeltaAccumulator();
      var streamed = false;
      try {
        final r = await _attempt(p, messages, tools, cancel, timeout, (a) {
          streamed = true;
          onDelta?.call(a, p.name);
        }, acc);
        _mark(p, ProviderHealth.ok);
        return r;
      } on CancelledException {
        rethrow;
      } on ProviderError catch (e) {
        final rl = e.status == 429;
        _mark(
          p,
          rl ? ProviderHealth.rateLimited : ProviderHealth.error,
          err: e.toString(),
          cooldown: e.failover ? (e.retryAfter ?? (rl ? rateLimitCooldown : errorCooldown)) : null,
        );
        errors.add('${p.name}: $e');
        if (!e.failover || streamed) throw ProviderError(errors.join('\n'), status: e.status, failover: false);
      }
    }
    throw ProviderError(errors.join('\n'), failover: false);
  }

  Future<TurnResult> _attempt(
    ProviderConfig p,
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    CancelToken cancel,
    Duration timeout,
    void Function(DeltaAccumulator) onDelta,
    DeltaAccumulator acc,
  ) async {
    final insecure = insecureEndpointReason(p.chatUri);
    if (insecure != null) throw ProviderError(insecure, failover: true);
    final rawKey = await keyFor(p.id);
    final key = rawKey == null ? null : cleanConfigText(rawKey);
    final client = clientFactory();
    final offCancel = cancel.onCancel(client.close);
    try {
      final req = http.Request('POST', p.chatUri)
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'text/event-stream';
      if (key != null && key.isNotEmpty) req.headers['Authorization'] = 'Bearer $key';
      final wireTools = tools == null || tools.isEmpty ? null : toolsForProvider(tools, gemini: p.isGemini);
      req.body = jsonEncode({
        'model': p.cleanModel,
        'messages': messagesForProvider(messages, p),
        'stream': true,
        if (wireTools != null && wireTools.isNotEmpty) 'tools': wireTools,
        if (wireTools != null && wireTools.isNotEmpty) 'tool_choice': 'auto',
      });
      final http.StreamedResponse res;
      try {
        res = await client.send(req).timeout(timeout);
      } on TimeoutException {
        throw ProviderError('timeout', failover: true);
      } on SocketException catch (e) {
        throw ProviderError('network: ${e.message}', failover: true);
      } on http.ClientException catch (e) {
        if (cancel.isCancelled) throw CancelledException();
        throw ProviderError('network: ${e.message}', failover: true);
      }
      if (res.statusCode != 200) {
        final body = await res.stream.bytesToString().catchError((_) => '');
        final ra = int.tryParse(res.headers['retry-after'] ?? '') ?? apiErrorRetrySeconds(body);
        throw ProviderError(
          apiErrorText(body),
          status: res.statusCode,
          failover: shouldFailover(res.statusCode),
          retryAfter: ra != null ? Duration(seconds: ra.clamp(1, 3600)) : null,
        );
      }
      final ct = res.headers['content-type'] ?? '';
      if (ct.contains('application/json')) {
        // Host ignored stream=true: one JSON body.
        final body = await res.stream.bytesToString();
        final Object? j;
        try {
          j = jsonDecode(body);
        } catch (_) {
          throw ProviderError(apiErrorText(body), failover: true);
        }
        final err = errorFromJson(j, bareMessage: false);
        if (err != null) throw ProviderError(err.text, status: err.code, failover: true);
        if (j is! Map) throw ProviderError(apiErrorText(body), failover: true);
        acc.apply(Map<String, dynamic>.from(j));
        onDelta(acc);
      } else {
        try {
          await for (final data in sseData(res.stream).timeout(timeout)) {
            if (cancel.isCancelled) throw CancelledException();
            if (data.trim() == '[DONE]') break;
            Object? j;
            try {
              j = jsonDecode(data);
            } catch (_) {
              continue;
            }
            // An error mid-stream: `{"error": …}` or Gemini's `[{"error": …}]`.
            final err = errorFromJson(j, bareMessage: false);
            if (err != null) throw ProviderError(err.text, status: err.code, failover: true);
            if (j is! Map) continue;
            if (acc.apply(Map<String, dynamic>.from(j))) onDelta(acc);
          }
        } on TimeoutException {
          throw ProviderError('timeout', failover: true);
        } on http.ClientException catch (e) {
          if (cancel.isCancelled) throw CancelledException();
          throw ProviderError('network: ${e.message}', failover: true);
        }
      }
      if (cancel.isCancelled) throw CancelledException();
      return TurnResult(acc.content.toString(), acc.reasoning.toString(), acc.toolCalls, p.name, acc.finishReason, extra: acc.messageExtra, images: List.of(acc.images));
    } finally {
      offCancel();
      client.close();
    }
  }
}
