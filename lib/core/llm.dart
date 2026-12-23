import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'models.dart';

/// A cancellation flag shared by the agent loop, the HTTP stream and tools.
class CancelToken {
  bool _cancelled = false;
  final _listeners = <void Function()>[];
  bool get isCancelled => _cancelled;
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  void onCancel(void Function() l) => _listeners.add(l);
}

class CancelledException implements Exception {
  @override
  String toString() => 'cancelled';
}

/// Accumulates OpenAI streaming deltas (content, reasoning_content and
/// incremental tool_calls) into one assistant turn.
class DeltaAccumulator {
  final StringBuffer content = StringBuffer();
  final StringBuffer reasoning = StringBuffer();
  final Map<int, _PartialCall> _calls = {};
  String? finishReason;

  /// Applies one parsed `data:` JSON chunk. Returns true if visible text changed.
  bool apply(Map<String, dynamic> chunk) {
    final choices = chunk['choices'];
    if (choices is! List || choices.isEmpty) return false;
    final choice = choices.first as Map;
    final fr = choice['finish_reason'];
    if (fr is String) finishReason = fr;
    // Some hosts send a full `message` instead of `delta` (non-stream style).
    final delta = (choice['delta'] ?? choice['message']) as Map?;
    if (delta == null) return false;
    var changed = false;
    final c = delta['content'];
    if (c is String && c.isNotEmpty) {
      content.write(c);
      changed = true;
    }
    final r = delta['reasoning_content'] ?? delta['reasoning'];
    if (r is String && r.isNotEmpty) {
      reasoning.write(r);
      changed = true;
    }
    final tcs = delta['tool_calls'];
    if (tcs is List) {
      for (var i = 0; i < tcs.length; i++) {
        final tc = tcs[i] as Map;
        final idx = (tc['index'] as num?)?.toInt() ?? i;
        final p = _calls.putIfAbsent(idx, () => _PartialCall());
        final id = tc['id'];
        if (id is String && id.isNotEmpty) p.id = id;
        final fn = tc['function'] as Map?;
        if (fn != null) {
          final n = fn['name'];
          if (n is String && n.isNotEmpty && p.name.isEmpty) p.name = n; // first name wins (some hosts repeat it)
          final a = fn['arguments'];
          if (a is String) {
            p.args.write(a);
          } else if (a is Map) {
            p.args.write(jsonEncode(a));
          }
        }
        changed = true;
      }
    }
    return changed;
  }

  List<ToolCallRec> get toolCalls {
    final keys = _calls.keys.toList()..sort();
    return [
      for (final k in keys)
        if (_calls[k]!.name.isNotEmpty)
          ToolCallRec(id: _calls[k]!.id ?? 'call_${k}_${newId()}', name: _calls[k]!.name, args: _calls[k]!.args.toString()),
    ];
  }
}

class _PartialCall {
  String? id;
  String name = '';
  final StringBuffer args = StringBuffer();
}

/// Splits an SSE byte stream into `data:` payloads (without the prefix).
Stream<String> sseData(Stream<List<int>> bytes) async* {
  final lines = bytes.transform(utf8.decoder).transform(const LineSplitter());
  final buf = StringBuffer();
  await for (final line in lines) {
    if (line.isEmpty) {
      if (buf.isNotEmpty) {
        yield buf.toString();
        buf.clear();
      }
      continue;
    }
    if (line.startsWith(':')) continue; // comment / keep-alive
    if (line.startsWith('data:')) {
      var d = line.substring(5);
      if (d.startsWith(' ')) d = d.substring(1);
      if (buf.isNotEmpty) buf.write('\n');
      buf.write(d);
    }
  }
  if (buf.isNotEmpty) yield buf.toString();
}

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
  TurnResult(this.content, this.reasoning, this.toolCalls, this.providerName, this.finishReason);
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
    final key = await keyFor(p.id);
    final client = clientFactory();
    cancel.onCancel(client.close);
    try {
      final req = http.Request('POST', p.chatUri)
        ..headers['Content-Type'] = 'application/json'
        ..headers['Accept'] = 'text/event-stream';
      if (key != null && key.isNotEmpty) req.headers['Authorization'] = 'Bearer $key';
      req.body = jsonEncode({
        'model': p.model,
        'messages': messages,
        'stream': true,
        if (tools != null && tools.isNotEmpty) 'tools': tools,
        if (tools != null && tools.isNotEmpty) 'tool_choice': 'auto',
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
        final ra = int.tryParse(res.headers['retry-after'] ?? '');
        throw ProviderError(
          _errorText(body),
          status: res.statusCode,
          failover: shouldFailover(res.statusCode),
          retryAfter: ra != null ? Duration(seconds: ra.clamp(1, 3600)) : null,
        );
      }
      final ct = res.headers['content-type'] ?? '';
      if (ct.contains('application/json')) {
        // Host ignored stream=true: one JSON body.
        final body = await res.stream.bytesToString();
        acc.apply(Map<String, dynamic>.from(jsonDecode(body) as Map));
        onDelta(acc);
      } else {
        try {
          await for (final data in sseData(res.stream).timeout(timeout)) {
            if (cancel.isCancelled) throw CancelledException();
            if (data.trim() == '[DONE]') break;
            Map<String, dynamic> chunk;
            try {
              chunk = Map<String, dynamic>.from(jsonDecode(data) as Map);
            } catch (_) {
              continue;
            }
            if (chunk['error'] != null) {
              throw ProviderError(_errorText(jsonEncode(chunk)), failover: true);
            }
            if (acc.apply(chunk)) onDelta(acc);
          }
        } on TimeoutException {
          throw ProviderError('timeout', failover: true);
        } on http.ClientException catch (e) {
          if (cancel.isCancelled) throw CancelledException();
          throw ProviderError('network: ${e.message}', failover: true);
        }
      }
      if (cancel.isCancelled) throw CancelledException();
      return TurnResult(acc.content.toString(), acc.reasoning.toString(), acc.toolCalls, p.name, acc.finishReason);
    } finally {
      client.close();
    }
  }
}

/// The human-readable message inside an OpenAI-style error body.
String apiErrorText(String body) => _errorText(body);

String _errorText(String body) {
  try {
    final j = jsonDecode(body);
    if (j is Map) {
      final e = j['error'];
      if (e is Map && e['message'] is String) return e['message'] as String;
      if (e is String) return e;
      if (j['message'] is String) return j['message'] as String;
    }
  } catch (_) {}
  final t = body.trim();
  return t.length > 300 ? '${t.substring(0, 300)}…' : (t.isEmpty ? 'error' : t);
}

/// Attachment limits for what is sent to the model.
const kMaxImagesPerMessage = 4;
const kMaxImageBytes = 1536 * 1024; // ~1.5 MB per image after downscaling
const kMaxDocChars = 30000;

/// Only the most recent user messages carrying images send them again;
/// older ones are replaced by a short note (keeps requests small).
const kImageHistoryMessages = 3;

/// MIME type from an image's first bytes (PNG, JPEG, WebP, GIF), or null.
String? sniffImageMime(List<int> b) {
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  if (b.length >= 4 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x38) return 'image/gif';
  return null;
}

String _resolve(String? workspace, String rel) => workspace == null || p.isAbsolute(rel) ? rel : p.join(workspace, rel);

List<int>? _readBytes(String path) {
  try {
    final f = File(path);
    return f.existsSync() ? f.readAsBytesSync() : null;
  } catch (_) {
    return null;
  }
}

String? _readText(String path) {
  final b = _readBytes(path);
  return b == null ? null : utf8.decode(b, allowMalformed: true);
}

String _clipDoc(String s) => s.length <= kMaxDocChars
    ? s
    : '${s.substring(0, kMaxDocChars)}\n…[truncated, ${s.length - kMaxDocChars} more chars; use file_read for the rest]';

/// One user message in wire format. Text documents are inlined (clipped) with
/// their file name; images become OpenAI multimodal `image_url` parts with a
/// base64 data URL; a PDF sends its extracted text or a note pointing to the file.
Map<String, dynamic> userToWire(ChatMessage m, {String? workspace, bool includeImages = true}) {
  if (m.attachments.isEmpty) return {'role': 'user', 'content': m.content};
  final text = StringBuffer(m.content);
  final images = <Map<String, dynamic>>[];
  void add(String s) {
    if (text.isNotEmpty) text.write('\n\n');
    text.write(s);
  }

  for (final a in m.attachments) {
    final full = _resolve(workspace, a.path);
    switch (a.kind) {
      case 'image':
        if (!includeImages) {
          add('[Image attached earlier: ${a.name} (workspace path: ${a.path}); not re-sent]');
          continue;
        }
        if (images.length >= kMaxImagesPerMessage) {
          add('[Image not sent (limit $kMaxImagesPerMessage per message): ${a.name}]');
          continue;
        }
        final b = _readBytes(full);
        if (b == null) {
          add('[Image missing: ${a.name}]');
        } else if (b.length > kMaxImageBytes) {
          add('[Image too large to send: ${a.name}]');
        } else {
          final mime = sniffImageMime(b) ?? (a.mime.startsWith('image/') ? a.mime : 'image/jpeg');
          images.add({
            'type': 'image_url',
            'image_url': {'url': 'data:$mime;base64,${base64Encode(b)}'},
          });
          add('[Image attached: ${a.name}]');
        }
      case 'pdf' || 'doc':
        final what = a.kind == 'pdf' ? 'PDF' : 'document';
        final t = a.textPath == null ? null : _readText(_resolve(workspace, a.textPath!));
        if (t != null && t.trim().isNotEmpty) {
          add('--- Attached $what: ${a.name} (workspace path: ${a.path}; extracted text) ---\n${_clipDoc(t)}\n--- end of ${a.name} ---');
        } else {
          add('[Attached $what: ${a.name} (workspace path: ${a.path}). Its text could not be extracted on this device.]');
        }
      case 'file':
        add('[Attached file: ${a.name} (${a.mime.isEmpty ? 'binary' : a.mime}, ${a.size} bytes; workspace path: ${a.path}). '
            'Binary content is not shown; use the shell or file tools on that path if needed.]');
      default:
        final t = _readText(full);
        if (t == null) {
          add('[Attached file missing: ${a.name}]');
        } else {
          add('--- Attached file: ${a.name} (workspace path: ${a.path}) ---\n${_clipDoc(t)}\n--- end of ${a.name} ---');
        }
    }
  }
  if (images.isEmpty) return {'role': 'user', 'content': text.toString()};
  return {
    'role': 'user',
    'content': [
      {'type': 'text', 'text': text.toString()},
      ...images,
    ],
  };
}

/// True if any message carries image parts.
bool wireHasImages(List<Map<String, dynamic>> wire) =>
    wire.any((m) => m['content'] is List && (m['content'] as List).any((x) => x is Map && x['type'] == 'image_url'));

/// A 400/404/415/422 that reads like "this model does not accept images"
/// (rate limits and key errors never count).
bool isVisionRejection(int? status, String message) {
  if (!const {400, 404, 415, 422}.contains(status)) return false;
  return RegExp(r'image|vision|multimodal|multi-modal|content', caseSensitive: false).hasMatch(message);
}

/// Converts stored chat messages into the OpenAI wire format. An assistant
/// message with tool calls expands into the assistant turn plus one `tool`
/// message per call (calls without a result are answered as cancelled).
/// [workspace] resolves attachment paths (relative to the app workspace).
List<Map<String, dynamic>> toWire(String systemPrompt, List<ChatMessage> history, {String? workspace}) {
  final out = <Map<String, dynamic>>[];
  if (systemPrompt.trim().isNotEmpty) out.add({'role': 'system', 'content': systemPrompt});
  final withImages = <int>[
    for (var i = 0; i < history.length; i++)
      if (history[i].role == 'user' && history[i].attachments.any((a) => a.isImage)) i,
  ];
  final keepImages = withImages.reversed.take(kImageHistoryMessages).toSet();
  for (var i = 0; i < history.length; i++) {
    final m = history[i];
    if (m.role == 'user') {
      out.add(userToWire(m, workspace: workspace, includeImages: keepImages.contains(i)));
    } else if (m.role == 'assistant') {
      if (m.toolCalls.isEmpty) {
        if (m.content.isEmpty && m.error != null) continue; // failed turn
        out.add({'role': 'assistant', 'content': m.content});
      } else {
        out.add({
          'role': 'assistant',
          'content': m.content.isEmpty ? null : m.content,
          'tool_calls': [
            for (final t in m.toolCalls)
              {
                'id': t.id,
                'type': 'function',
                'function': {'name': t.name, 'arguments': t.args.isEmpty ? '{}' : t.args},
              },
          ],
        });
        for (final t in m.toolCalls) {
          out.add({'role': 'tool', 'tool_call_id': t.id, 'content': t.result ?? 'cancelled'});
        }
      }
    }
  }
  return out;
}
