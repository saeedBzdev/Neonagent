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
import 'neon_free.dart';
import 'provider_adapt.dart';
import 'stream_parse.dart';
import '../usage.dart';

/// Why a provider attempt failed, and whether the pool should try the next one.
class ProviderError implements Exception {
  final int? status;
  final String message;
  final bool failover;
  final Duration? retryAfter;

  /// A Neon Free limit ([kFreeLimitError] or [kFreeTooLongError]), else null.
  final String? kind;
  ProviderError(this.message, {this.status, required this.failover, this.retryAfter, this.kind});
  @override
  String toString() => status != null ? 'HTTP $status: $message' : message;
}

/// 429, 5xx and network errors move on to the next provider. 401/403 too:
/// a bad or revoked key is exactly what a key pool should route around.
bool shouldFailover(int status) => status == 429 || status >= 500 || status == 401 || status == 403;

/// A 400/422 whose error reads like "this request has a field I don't
/// accept" (`stream_options`, unknown / extra parameters). Other 4xx errors
/// are left alone so a real bad request is not sent twice.
bool rejectsStreamOptions(int status, String body) {
  if (status != 400 && status != 422) return false;
  return RegExp(
    r'stream_options|include_usage|stream options|unrecognized|unrecognised|unknown (field|param|argument|key|name)|'
    r'extra (field|input|param|argument)|additional propert|not permitted|unexpected (field|param|keyword|argument)|unsupported (field|param)',
    caseSensitive: false,
  ).hasMatch(body);
}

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

  /// Tokens this call used, with the configured model id; null when the provider reported none.
  final TokenUsage? usage;

  /// Answered by Neon Free in its chat-only mode (no tools were offered).
  final bool lean;
  TurnResult(
    this.content,
    this.reasoning,
    this.toolCalls,
    this.providerName,
    this.finishReason, {
    this.extra,
    this.images = const [],
    this.usage,
    this.lean = false,
  });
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

  /// Called once when a provider rejected `stream_options` and answered
  /// without it, so the app can remember that for this provider.
  final void Function(ProviderConfig p)? onStreamUsageRejected;

  /// Provider ids that rejected `stream_options` in this session.
  final Set<String> _noStreamUsage = {};

  ProviderPool({
    required this.providers,
    required this.keyFor,
    http.Client Function()? clientFactory,
    DateTime Function()? now,
    this.rateLimitCooldown = const Duration(seconds: 60),
    this.errorCooldown = const Duration(seconds: 20),
    this.onStreamUsageRejected,
  }) : clientFactory = clientFactory ?? http.Client.new,
       now = now ?? DateTime.now;

  ProviderStatus statusOf(String id) => status.putIfAbsent(id, ProviderStatus.new);

  /// Whether `stream_options: {include_usage: true}` is sent to [p]: yes,
  /// unless it rejected it before (this session or saved on the provider).
  bool sendsStreamUsage(ProviderConfig p) => !p.noStreamUsage && !_noStreamUsage.contains(p.id);

  /// Enabled providers in priority order; ones cooling down go to the back
  /// (they are still tried if everything else failed).
  ///
  /// [prefer] (a persona's provider) goes first within its group when it is
  /// enabled; [model] replaces that one provider's model for this call.
  List<ProviderConfig> attemptOrder({String? prefer, String model = ''}) {
    final t = now();
    final en = providers().where((p) => p.enabled).toList();
    final i = prefer == null ? -1 : en.indexWhere((p) => p.id == prefer);
    if (i > 0) en.insert(0, en.removeAt(i));
    final m = cleanConfigText(model);
    if (i >= 0 && m.isNotEmpty) {
      final p = en[0];
      en[0] = ProviderConfig(
        id: p.id,
        name: p.name,
        baseUrl: p.baseUrl,
        model: m,
        enabled: p.enabled,
        presetId: p.presetId,
        noStreamUsage: p.noStreamUsage,
      );
    }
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
    String? preferProvider,
    String model = '',
    double? temperature,
  }) async {
    final order = attemptOrder(prefer: preferProvider, model: model);
    if (order.isEmpty) throw ProviderError('no-providers', failover: false);
    final errors = <String>[];
    ProviderError? first;
    for (final p in order) {
      if (cancel.isCancelled) throw CancelledException();
      final acc = DeltaAccumulator();
      var streamed = false;
      try {
        final r = await _attempt(p, messages, tools, cancel, timeout, temperature, (a) {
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
        first ??= e;
        if (!e.failover || streamed) {
          throw ProviderError(errors.join('\n'), status: e.status, failover: false, retryAfter: e.retryAfter, kind: e.kind);
        }
      }
    }
    // Every provider failed: report it with the first (preferred) one's kind,
    // so a Neon Free limit still shows its countdown.
    throw ProviderError(errors.join('\n'), status: first?.status, failover: false, retryAfter: first?.retryAfter, kind: first?.kind);
  }

  Future<TurnResult> _attempt(
    ProviderConfig p,
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    CancelToken cancel,
    Duration timeout,
    double? temperature,
    void Function(DeltaAccumulator) onDelta,
    DeltaAccumulator acc,
  ) async {
    final insecure = insecureEndpointReason(p.chatUri);
    if (insecure != null) throw ProviderError(insecure, failover: true);
    // Neon Free is an untrusted third party: never a key, never the system
    // prompt (memory, files, skills), never tools; only the chat text.
    final lean = p.isNeonFree;
    final rawKey = lean ? null : await keyFor(p.id);
    final key = rawKey == null ? null : cleanConfigText(rawKey);
    final client = clientFactory();
    final offCancel = cancel.onCancel(client.close);
    try {
      final wireTools = lean || tools == null || tools.isEmpty ? null : toolsForProvider(tools, gemini: p.isGemini);
      final wireMessages = lean ? neonFreeWire(messages) : messagesForProvider(messages, p);
      http.Request build(bool withUsage) {
        final req = http.Request('POST', p.chatUri)
          ..headers['Content-Type'] = 'application/json'
          ..headers['Accept'] = 'text/event-stream';
        if (key != null && key.isNotEmpty) req.headers['Authorization'] = 'Bearer $key';
        req.body = jsonEncode({
          'model': p.cleanModel,
          'messages': wireMessages,
          'stream': true,
          'temperature': ?temperature,
          if (withUsage) 'stream_options': {'include_usage': true},
          if (wireTools != null && wireTools.isNotEmpty) 'tools': wireTools,
          if (wireTools != null && wireTools.isNotEmpty) 'tool_choice': 'auto',
        });
        return req;
      }

      Future<http.StreamedResponse> send(bool withUsage) async {
        try {
          return await client.send(build(withUsage)).timeout(timeout);
        } on TimeoutException {
          throw ProviderError('timeout', failover: true);
        } on SocketException catch (e) {
          throw ProviderError('network: ${e.message}', failover: true);
        } on http.ClientException catch (e) {
          if (cancel.isCancelled) throw CancelledException();
          throw ProviderError('network: ${e.message}', failover: true);
        }
      }

      final withUsage = !lean && sendsStreamUsage(p);
      var res = await send(withUsage);
      String? errBody;
      if (res.statusCode != 200) errBody = await res.stream.bytesToString().catchError((_) => '');
      if (withUsage && rejectsStreamOptions(res.statusCode, errBody ?? '')) {
        // The host rejected the `stream_options` field: try once without it,
        // and remember that for this provider when it then works.
        if (cancel.isCancelled) throw CancelledException();
        res = await send(false);
        errBody = null;
        if (res.statusCode == 200) {
          if (_noStreamUsage.add(p.id)) onStreamUsageRejected?.call(p);
        } else {
          errBody = await res.stream.bytesToString().catchError((_) => '');
        }
      }
      if (res.statusCode != 200) {
        final body = errBody ?? '';
        final freeKind = lean ? neonFreeErrorKind(res.statusCode, body) : null;
        if (freeKind != null) {
          final wait = neonFreeRetrySeconds(res.headers['retry-after'], body);
          throw ProviderError(
            apiErrorText(body),
            status: res.statusCode,
            // Another provider may answer meanwhile; a too-long request is the user's to shorten.
            failover: freeKind == kFreeLimitError,
            retryAfter: Duration(seconds: wait),
            kind: freeKind,
          );
        }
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
      return TurnResult(
        acc.content.toString(),
        acc.reasoning.toString(),
        acc.toolCalls,
        p.name,
        acc.finishReason,
        extra: acc.messageExtra,
        images: List.of(acc.images),
        usage: acc.usage.result(model: p.cleanModel),
        lean: lean,
      );
    } finally {
      offCancel();
      client.close();
    }
  }
}
