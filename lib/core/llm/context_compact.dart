/// Keeps a request inside the model's context window.
///
/// Works on the wire-format messages (after `toWire`), never on the stored
/// chat: what the user sees is unchanged, only what is sent shrinks.
///
/// 1. Every past `file_write` call's `content` argument becomes a stub
///    (path, byte count, sha256 prefix): the file is on disk already.
/// 2. Every tool result is capped to [kMaxToolResultChars] (head + tail).
/// 3. When the estimated size is still above the budget, older turns are
///    trimmed (their tool results become short stubs) and then dropped,
///    oldest first. The system prompt, the latest user message and the most
///    recent steps stay as they are, and an assistant tool call is never
///    separated from its tool results.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Default token budget for the messages of one request (tool schemas are
/// subtracted by the caller). Some free tiers refuse prompts near 32k tokens.
const kContextBudgetTokens = 24000;

/// Budget used for the one retry after a provider said the prompt was too long.
const kContextRetryBudgetTokens = 12000;

/// Longest tool result sent (characters, head + tail kept).
const kMaxToolResultChars = 8000;

/// Tool results of older steps are cut to this when the request is over budget.
const kOldToolResultChars = 1200;

/// `file_write` contents shorter than this are sent as they are.
const kStubMinContentChars = 256;

/// Tools whose `content` argument is replaced by a stub in history.
const kStubContentTools = {'file_write'};

/// Rough token cost counted for one image part.
const kImageTokenEstimate = 1000;

/// Marker appended to the system prompt when older messages were left out.
const kCompactionNote =
    '[Context note: some earlier messages of this chat were shortened or left out of this request to fit the model\'s '
    'context window. If you need something from them, re-read the files or ask the user.]';

/// A rough, deliberately pessimistic token count: about 4 ASCII characters
/// or 2 other characters (Persian, CJK…) per token.
int estimateTextTokens(String s) {
  var ascii = 0;
  var other = 0;
  for (final c in s.codeUnits) {
    if (c < 128) {
      ascii++;
    } else {
      other++;
    }
  }
  return (ascii / 4 + other / 2).ceil();
}

/// Estimated tokens of a wire message, a list of them, or a tool schema list.
int estimateTokens(Object? v) {
  if (v == null) return 0;
  if (v is String) return estimateTextTokens(v);
  if (v is num || v is bool) return 1;
  if (v is List) {
    var t = 0;
    for (final e in v) {
      t += estimateTokens(e);
    }
    return t;
  }
  if (v is Map) {
    if (v['type'] == 'image_url') return kImageTokenEstimate;
    var t = v.containsKey('role') ? 4 : 0;
    for (final e in v.entries) {
      if (e.key == 'extra_content') continue; // provider signatures: small and opaque
      t += estimateTokens(e.value);
    }
    return t;
  }
  return estimateTextTokens(v.toString());
}

/// [s] cut to about [max] characters, keeping its start and end.
String capMiddle(String s, int max) {
  if (s.length <= max) return s;
  final head = (max * .7).floor();
  final tail = max - head;
  final cut = s.length - head - tail;
  return '${s.substring(0, head)}\n…[$cut chars omitted]…\n${s.substring(s.length - tail)}';
}

final _wrapper = RegExp(r'^(<tool_output[^>]*>\n)([\s\S]*)(\n</tool_output>)$');

/// A tool message's content cut to [max] characters inside its
/// `<tool_output>` wrapper (the wrapper itself stays intact).
String capToolContent(String content, int max) {
  final m = _wrapper.firstMatch(content);
  if (m == null) return capMiddle(content, max);
  final body = m.group(2)!;
  if (body.length <= max) return content;
  return '${m.group(1)}${capMiddle(body, max)}${m.group(3)}';
}

/// `file_write`-style arguments with a long `content` replaced by a stub.
/// Arguments that are not a JSON object are returned unchanged.
String stubContentArgs(String args) {
  Object? j;
  try {
    j = jsonDecode(args);
  } catch (_) {
    return args;
  }
  if (j is! Map) return args;
  final content = j['content'];
  if (content is! String || content.length < kStubMinContentChars) return args;
  final bytes = utf8.encode(content);
  final sha = sha256.convert(bytes).toString().substring(0, 12);
  final path = j['path'] is String ? j['path'] as String : '?';
  final out = Map<String, dynamic>.from(j)
    ..['content'] = '[omitted from history: ${bytes.length} bytes, sha256 $sha…; already written to "$path"; use file_read to see it]';
  return jsonEncode(out);
}

Map<String, dynamic> _copyMessage(Map<String, dynamic> m) {
  final c = Map<String, dynamic>.from(m);
  final calls = m['tool_calls'];
  if (calls is List) {
    c['tool_calls'] = [
      for (final t in calls)
        if (t is Map)
          {
            ...Map<String, dynamic>.from(t),
            if (t['function'] is Map) 'function': Map<String, dynamic>.from(t['function'] as Map),
          }
        else
          t,
    ];
  }
  return c;
}

/// Splits [wire] into groups that must stay together: an assistant message
/// with tool calls plus the tool messages right after it; any other message
/// alone. Returns [start, end) index pairs.
List<(int, int)> wireGroups(List<Map<String, dynamic>> wire) {
  final out = <(int, int)>[];
  var i = 0;
  while (i < wire.length) {
    final m = wire[i];
    var j = i + 1;
    if (m['role'] == 'assistant' && m['tool_calls'] is List) {
      while (j < wire.length && wire[j]['role'] == 'tool') {
        j++;
      }
    }
    out.add((i, j));
    i = j;
  }
  return out;
}

void _trimContent(Map<String, dynamic> m, int max) {
  final c = m['content'];
  if (c is String) {
    m['content'] = m['role'] == 'tool' ? capToolContent(c, max) : capMiddle(c, max);
  } else if (c is List) {
    m['content'] = [
      for (final part in c)
        if (part is Map && part['type'] == 'text' && part['text'] is String)
          {...Map<String, dynamic>.from(part), 'text': capMiddle(part['text'] as String, max)}
        else
          part,
    ];
  }
}

/// Fits [wire] into about [budgetTokens] (see the library comment). The
/// input is not changed; a new list is returned.
List<Map<String, dynamic>> compactWire(
  List<Map<String, dynamic>> wire, {
  int budgetTokens = kContextBudgetTokens,
  int maxToolChars = kMaxToolResultChars,
  int oldToolChars = kOldToolResultChars,
  int keepRecentGroups = 2,
}) {
  var msgs = [for (final m in wire) _copyMessage(m)];
  // 1 + 2: stubs for written file contents, a cap on every tool result.
  for (final m in msgs) {
    final calls = m['tool_calls'];
    if (calls is List) {
      for (final t in calls) {
        final f = t is Map ? t['function'] : null;
        if (f is Map && kStubContentTools.contains(f['name']) && f['arguments'] is String) {
          f['arguments'] = stubContentArgs(f['arguments'] as String);
        }
      }
    }
    if (m['role'] == 'tool' && m['content'] is String) m['content'] = capToolContent(m['content'] as String, maxToolChars);
  }
  if (estimateTokens(msgs) <= budgetTokens) return msgs;

  // 3: older groups get trimmed, then dropped.
  final hasSystem = msgs.isNotEmpty && msgs.first['role'] == 'system';
  var groups = wireGroups(msgs);
  Set<int> protectedGroups() {
    final p = <int>{};
    if (hasSystem) p.add(0);
    for (var g = groups.length - 1; g >= 0; g--) {
      if (msgs[groups[g].$1]['role'] == 'user') {
        p.add(g);
        break;
      }
    }
    for (var g = groups.length - 1; g >= 0 && g >= groups.length - keepRecentGroups; g--) {
      p.add(g);
    }
    return p;
  }

  var changed = false;
  var prot = protectedGroups();
  for (var g = 0; g < groups.length && estimateTokens(msgs) > budgetTokens; g++) {
    if (prot.contains(g)) continue;
    for (var i = groups[g].$1; i < groups[g].$2; i++) {
      final m = msgs[i];
      final before = estimateTokens(m);
      _trimContent(m, switch (m['role']) {
        'tool' => oldToolChars,
        'user' => 4000,
        _ => 2000,
      });
      if (estimateTokens(m) != before) changed = true;
    }
  }

  // Drop whole groups, oldest first, until the request fits.
  while (estimateTokens(msgs) > budgetTokens) {
    prot = protectedGroups();
    var victim = -1;
    for (var g = 0; g < groups.length; g++) {
      if (!prot.contains(g)) {
        victim = g;
        break;
      }
    }
    if (victim < 0) break;
    msgs.removeRange(groups[victim].$1, groups[victim].$2);
    changed = true;
    groups = wireGroups(msgs);
  }
  // The conversation must start with a user message after the system prompt.
  final first = hasSystem ? 1 : 0;
  while (msgs.length > first + 1 && msgs[first]['role'] != 'user' && msgs.skip(first).any((m) => m['role'] == 'user')) {
    final g = wireGroups(msgs).firstWhere((x) => x.$1 == first);
    msgs.removeRange(g.$1, g.$2);
    changed = true;
  }

  // Still too big: shorten the recent tool results too (the latest user
  // message stays whole).
  if (estimateTokens(msgs) > budgetTokens) {
    for (final m in msgs) {
      if (m['role'] == 'tool') {
        final before = m['content'];
        _trimContent(m, 2000);
        if (m['content'] != before) changed = true;
      }
    }
  }
  if (changed && hasSystem && msgs.first['content'] is String) {
    msgs = [
      {...msgs.first, 'content': '${msgs.first['content']}\n\n$kCompactionNote'},
      ...msgs.skip(1),
    ];
  }
  return msgs;
}
