/// Error bodies of OpenAI-style and Google APIs.
library;

import 'dart:convert';

/// The human-readable message inside an OpenAI-style error body.
String apiErrorText(String body) => _errorText(body);

/// An error found in a decoded response: its text and numeric code, if any.
typedef ApiError = ({String text, int? code});

/// Reads an error out of a decoded JSON value. Handles OpenAI's
/// `{"error": {"message", "type", "code"}}`, a bare `{"error": "…"}` /
/// `{"message": "…"}`, and Google's list form
/// `[{"error": {"code", "message", "status", "details"}}]`; the Google
/// `status` (e.g. FAILED_PRECONDITION) is put in front of the message.
/// Null when the value is not an error. With [bareMessage] false (stream
/// chunks), only an `error` field counts.
ApiError? errorFromJson(Object? j, {bool bareMessage = true}) {
  if (j is List) {
    for (final e in j) {
      final r = errorFromJson(e, bareMessage: bareMessage);
      if (r != null) return r;
    }
    return null;
  }
  if (j is! Map) return null;
  final e = j['error'];
  if (e is Map) {
    final msg = (e['message'] is String ? e['message'] as String : '').trim();
    final status = e['status'] is String && (e['status'] as String).isNotEmpty ? e['status'] as String : null;
    final code = e['code'] is num ? (e['code'] as num).toInt() : int.tryParse('${e['code'] ?? ''}');
    final reason = _detailReason(e['details']);
    final parts = <String>[if (status != null && !msg.contains(status)) status, if (msg.isNotEmpty) msg];
    var text = parts.join(': ');
    if (reason != null && !text.contains(reason)) text = text.isEmpty ? reason : '$text ($reason)';
    if (text.isEmpty) {
      final t = e['type'] ?? e['code'];
      text = t == null ? jsonEncode(e) : '$t';
    }
    return (text: text, code: code);
  }
  if (e is String && e.trim().isNotEmpty) return (text: e.trim(), code: null);
  if (e != null && e is! bool) return (text: jsonEncode(e), code: null);
  if (bareMessage && j['message'] is String && j['choices'] == null && (j['message'] as String).trim().isNotEmpty) {
    return (text: (j['message'] as String).trim(), code: null);
  }
  return null;
}

/// `reason` of a google.rpc.ErrorInfo detail (e.g. API_KEY_INVALID).
String? _detailReason(Object? details) {
  if (details is! List) return null;
  for (final d in details) {
    if (d is Map && d['reason'] is String && (d['reason'] as String).isNotEmpty) return d['reason'] as String;
  }
  return null;
}

/// Seconds from a google.rpc.RetryInfo detail (`"retryDelay": "37s"`), if any.
int? apiErrorRetrySeconds(String body) {
  try {
    Object? j = jsonDecode(body);
    if (j is List && j.isNotEmpty) j = j.first;
    final details = j is Map && j['error'] is Map ? (j['error'] as Map)['details'] : null;
    if (details is! List) return null;
    for (final d in details) {
      final rd = d is Map ? d['retryDelay'] : null;
      if (rd is String) {
        final m = RegExp(r'^(\d+(?:\.\d+)?)s$').firstMatch(rd.trim());
        if (m != null) return double.parse(m.group(1)!).ceil();
      }
    }
  } catch (_) {}
  return null;
}

String _errorText(String body) {
  try {
    final e = errorFromJson(jsonDecode(body));
    if (e != null) return e.text;
  } catch (_) {}
  final t = body.trim();
  return t.length > 1500 ? '${t.substring(0, 1500)}…' : (t.isEmpty ? 'error' : t);
}

/// `ChatMessage.error` prefix for a request the model refused as too long
/// for its context window (shown with "New chat" / "Switch model").
const kContextTooLongError = 'context-too-long';

final _contextLength = RegExp(
  r'prompt is (too long|longer than)|longer than the free tier|context[ _-]?(length|window)|maximum context|'
  r'context_length_exceeded|too many (input )?tokens|input (is )?too long|'
  r"exceeds? the (maximum|max|model'?s?) (context|token|input)|reduce the length of the (messages|prompt)|"
  r'request too large|request entity too large|payload too large|token limit',
  caseSensitive: false,
);

/// A provider error that means "the request is longer than this model (or
/// its free tier) accepts": a 400 / 413 / 422 (or no status) whose text
/// says so. Rate limits and key errors never count.
bool isContextLengthError(int? status, String message) {
  if (status != null && !const {400, 413, 422}.contains(status)) return false;
  return _contextLength.hasMatch(message);
}
