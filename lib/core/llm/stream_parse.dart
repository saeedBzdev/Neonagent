/// Streaming: SSE framing and the OpenAI delta accumulator.
library;

import 'dart:async';
import 'dart:convert';

import '../models.dart';
import '../usage.dart';

/// Accumulates OpenAI streaming deltas (content, reasoning_content and
/// incremental tool_calls) into one assistant turn. Provider-specific
/// `extra_content` (Gemini thought signatures) is kept per tool call and for
/// the message, so it can be sent back unchanged.
class DeltaAccumulator {
  final StringBuffer content = StringBuffer();
  final StringBuffer reasoning = StringBuffer();
  final Map<int, _PartialCall> _calls = {};
  Map<String, dynamic>? messageExtra;
  String? finishReason;

  /// Images the model returned inline (data URIs or https URLs), in order,
  /// from `message.images[]` (OpenRouter style), `image_url` / `output_image`
  /// content parts and Gemini-style `inline_data` parts.
  final List<String> images = [];

  /// Token usage the provider reported (OpenAI `usage`, Anthropic
  /// message_start / message_delta, Gemini `usageMetadata`).
  final UsageAccumulator usage = UsageAccumulator();

  /// Applies one parsed `data:` JSON chunk. Returns true if visible text changed.
  bool apply(Map<String, dynamic> chunk) {
    usage.apply(chunk); // the usage chunk often has no choices at all
    final choices = chunk['choices'];
    if (choices is! List || choices.isEmpty) return false;
    final choice = choices.first as Map;
    final fr = choice['finish_reason'];
    if (fr is String) finishReason = fr;
    // Some hosts send a full `message` instead of `delta` (non-stream style).
    final delta = (choice['delta'] ?? choice['message']) as Map?;
    if (delta == null) return false;
    var changed = false;
    final ex = delta['extra_content'];
    if (ex is Map && ex.isNotEmpty) messageExtra = mergeExtra(messageExtra, ex);
    final c = delta['content'];
    if (c is String && c.isNotEmpty) {
      content.write(c);
      changed = true;
    } else if (c is List) {
      for (final part in c) {
        if (part is! Map) continue;
        final t = part['text'];
        if (t is String && t.isNotEmpty && (part['type'] == null || '${part['type']}'.endsWith('text'))) {
          content.write(t);
          changed = true;
        } else if (_addImage(part)) {
          changed = true;
        }
      }
    }
    final imgs = delta['images'];
    if (imgs is List) {
      for (final im in imgs) {
        if (im is Map && _addImage(im)) changed = true;
        if (im is String && _addRef(im)) changed = true;
      }
    }
    final r = delta['reasoning_content'] ?? delta['reasoning'];
    if (r is String && r.isNotEmpty) {
      reasoning.write(r);
      changed = true;
    }
    final tcs = delta['tool_calls'];
    if (tcs is List) {
      for (var i = 0; i < tcs.length; i++) {
        final tc = tcs[i];
        if (tc is! Map) continue;
        final p = _slotFor(tc, i);
        final id = tc['id'];
        if (id is String && id.isNotEmpty) p.id = id;
        final tex = tc['extra_content'];
        if (tex is Map && tex.isNotEmpty) p.extra = mergeExtra(p.extra, tex);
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

  /// Reads one image part: `{type: image_url, image_url: {url}|"url"}`,
  /// `{type: output_image, image_url|url|b64_json}`, `{inline_data|inlineData:
  /// {mime_type|mimeType, data}}`. True when a new image was added.
  bool _addImage(Map part) {
    final iu = part['image_url'] ?? part['imageUrl'];
    if (iu is Map && iu['url'] is String) return _addRef(iu['url'] as String);
    if (iu is String) return _addRef(iu);
    final url = part['url'];
    if (url is String && (part['type'] == 'output_image' || part['type'] == 'image')) return _addRef(url);
    final b64 = part['b64_json'];
    if (b64 is String && b64.isNotEmpty) return _addRef('data:image/png;base64,$b64');
    final inline = part['inline_data'] ?? part['inlineData'];
    if (inline is Map && inline['data'] is String) {
      final mime = (inline['mime_type'] ?? inline['mimeType'] ?? 'image/png').toString();
      if (mime.startsWith('image/')) return _addRef('data:$mime;base64,${inline['data']}');
    }
    return false;
  }

  bool _addRef(String ref) {
    final r = ref.trim();
    if (r.isEmpty || images.contains(r)) return false;
    if (!(r.startsWith('data:image/') || r.startsWith('https://') || r.startsWith('http://'))) return false;
    images.add(r);
    return true;
  }

  /// The partial call a tool_call delta belongs to. OpenAI sends `id` only in
  /// the first delta and `index` in all of them; Gemini sends `id` in every
  /// delta and its `index` is not always stable, so a known id wins.
  _PartialCall _slotFor(Map tc, int position) {
    final id = tc['id'];
    if (id is String && id.isNotEmpty) {
      for (final p in _calls.values) {
        if (p.id == id) return p;
      }
    }
    var idx = (tc['index'] as num?)?.toInt() ?? position;
    final taken = _calls[idx];
    if (taken != null && id is String && id.isNotEmpty && taken.id != null && taken.id != id) {
      idx = _calls.keys.fold<int>(-1, (a, b) => a > b ? a : b) + 1; // a different call reusing the index
    }
    return _calls.putIfAbsent(idx, () => _PartialCall());
  }

  /// Calls in the order they first appeared in the stream (Gemini's `index`
  /// is not reliable, and its signature belongs to the first call).
  List<ToolCallRec> get toolCalls {
    final keys = _calls.keys.toList();
    return [
      for (final k in keys)
        if (_calls[k]!.name.isNotEmpty)
          ToolCallRec(
            id: _calls[k]!.id ?? 'call_${k}_${newId()}',
            name: _calls[k]!.name,
            args: _calls[k]!.args.toString(),
            extra: _calls[k]!.extra,
          ),
    ];
  }
}

class _PartialCall {
  String? id;
  String name = '';
  Map<String, dynamic>? extra;
  final StringBuffer args = StringBuffer();
}

/// Deep-merges an `extra_content` delta into what was collected so far
/// (a later value for the same key replaces the earlier one).
Map<String, dynamic> mergeExtra(Map<String, dynamic>? into, Map from) {
  final out = into == null ? <String, dynamic>{} : Map<String, dynamic>.from(into);
  for (final e in from.entries) {
    final k = e.key.toString();
    final v = e.value;
    final old = out[k];
    if (v is Map && old is Map) {
      out[k] = mergeExtra(Map<String, dynamic>.from(old), v);
    } else if (v is Map) {
      out[k] = mergeExtra(null, v);
    } else {
      out[k] = v;
    }
  }
  return out;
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
