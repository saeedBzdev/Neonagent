/// Token usage reported by providers, per-model prices and cost.
///
/// Every shape is normalised the same way: [TokenUsage.input] is all prompt
/// tokens (cached ones included), [TokenUsage.output] is all generated tokens
/// (reasoning / thinking included), and [TokenUsage.cached] /
/// [TokenUsage.reasoning] are the parts of those the provider broke out.
library;

import 'dart:math' as math;

import 'models.dart';

class TokenUsage {
  final int input;
  final int output;
  final int cached;
  final int reasoning;
  final int total;

  /// Model id as configured for the provider that answered (null when a sum
  /// mixes models).
  final String? model;

  const TokenUsage({this.input = 0, this.output = 0, this.cached = 0, this.reasoning = 0, int? total, this.model})
    : total = total ?? input + output;

  static const zero = TokenUsage();

  bool get isEmpty => input == 0 && output == 0 && total == 0;

  TokenUsage operator +(TokenUsage o) => TokenUsage(
    input: input + o.input,
    output: output + o.output,
    cached: cached + o.cached,
    reasoning: reasoning + o.reasoning,
    total: total + o.total,
    model: isEmpty ? o.model : (o.isEmpty || o.model == model ? model : null),
  );

  TokenUsage withModel(String? m) => TokenUsage(input: input, output: output, cached: cached, reasoning: reasoning, total: total, model: m);

  Map<String, dynamic> toJson() => {
    'in': input,
    'out': output,
    if (cached > 0) 'cached': cached,
    if (reasoning > 0) 'reasoning': reasoning,
    'total': total,
    if (model != null && model!.isNotEmpty) 'model': model,
  };

  /// Tolerant: missing or wrong-typed fields read as 0; returns null when
  /// nothing usable is there (old data, corrupt values).
  static TokenUsage? fromJson(Object? j) {
    if (j is! Map) return null;
    int n(String k) {
      final v = j[k];
      return v is num && v.isFinite && v >= 0 ? v.toInt() : 0;
    }

    final u = TokenUsage(
      input: n('in'),
      output: n('out'),
      cached: n('cached'),
      reasoning: n('reasoning'),
      total: j['total'] is num ? n('total') : null,
      model: j['model'] is String ? j['model'] as String : null,
    );
    return u.isEmpty ? null : u;
  }

  @override
  bool operator ==(Object other) =>
      other is TokenUsage &&
      other.input == input &&
      other.output == output &&
      other.cached == cached &&
      other.reasoning == reasoning &&
      other.total == total &&
      other.model == model;

  @override
  int get hashCode => Object.hash(input, output, cached, reasoning, total, model);

  @override
  String toString() => 'TokenUsage(in: $input, out: $output, cached: $cached, reasoning: $reasoning, total: $total, model: $model)';
}

int? _int(Map m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is num && v.isFinite && v >= 0) return v.toInt();
  }
  return null;
}

Map? _map(Object? v) => v is Map ? v : null;

/// Collects usage from the chunks of one response. Providers report running
/// totals (OpenAI's final chunk, Anthropic's message_start + cumulative
/// message_delta, Gemini's usageMetadata on every chunk), so each field
/// keeps the latest value seen.
class UsageAccumulator {
  int? _input, _output, _cached, _reasoning, _total;

  bool get hasUsage => _input != null || _output != null || _total != null;

  /// Reads whatever usage one JSON chunk (or a whole non-stream body) carries.
  void apply(Map chunk) {
    final gm = _map(chunk['usageMetadata']) ?? _map(chunk['usage_metadata']);
    if (gm != null) _gemini(gm);
    final msg = _map(chunk['message']);
    final candidates = <Map?>[
      _map(chunk['usage']),
      if (msg != null) _map(msg['usage']), // Anthropic message_start
      _map(_map(chunk['x_groq'])?['usage']),
      _map(_map(chunk['response'])?['usage']),
    ];
    for (final u in candidates) {
      if (u != null) _generic(u);
    }
  }

  void _gemini(Map m) {
    final prompt = _int(m, const ['promptTokenCount', 'prompt_token_count']);
    final toolPrompt = _int(m, const ['toolUsePromptTokenCount', 'tool_use_prompt_token_count']) ?? 0;
    final cand = _int(m, const ['candidatesTokenCount', 'candidates_token_count']);
    final thoughts = _int(m, const ['thoughtsTokenCount', 'thoughts_token_count']);
    final cached = _int(m, const ['cachedContentTokenCount', 'cached_content_token_count']);
    final total = _int(m, const ['totalTokenCount', 'total_token_count']);
    if (prompt != null) _input = prompt + toolPrompt;
    if (cand != null || thoughts != null) _output = (cand ?? 0) + (thoughts ?? 0);
    if (thoughts != null) _reasoning = thoughts;
    if (cached != null) _cached = cached;
    if (total != null) _total = total;
  }

  void _generic(Map u) {
    // OpenAI chat completions (and most compatible hosts).
    final prompt = _int(u, const ['prompt_tokens']);
    final completion = _int(u, const ['completion_tokens']);
    // Anthropic messages and OpenAI Responses style.
    final inTok = _int(u, const ['input_tokens']);
    final outTok = _int(u, const ['output_tokens']);
    final cacheRead = _int(u, const ['cache_read_input_tokens']);
    final cacheWrite = _int(u, const ['cache_creation_input_tokens']);
    final total = _int(u, const ['total_tokens']);

    final pd = _map(u['prompt_tokens_details']) ?? _map(u['input_tokens_details']);
    final cd = _map(u['completion_tokens_details']) ?? _map(u['output_tokens_details']);
    final cachedDetail = pd == null ? null : _int(pd, const ['cached_tokens']);
    final deepseekHit = _int(u, const ['prompt_cache_hit_tokens']);
    final reasoning = cd == null ? null : _int(cd, const ['reasoning_tokens']);

    if (prompt != null) {
      _input = prompt;
    } else if (inTok != null || cacheRead != null || cacheWrite != null) {
      // Anthropic's input_tokens leaves out cache reads and writes; add them back.
      final base = inTok ?? _anthBase ?? 0;
      if (inTok != null) _anthBase = inTok;
      if (cacheRead != null) _anthRead = cacheRead;
      if (cacheWrite != null) _anthWrite = cacheWrite;
      _input = base + (_anthRead ?? 0) + (_anthWrite ?? 0);
    }
    if (completion != null) {
      _output = completion;
    } else if (outTok != null) {
      _output = outTok;
    }
    final cached = cachedDetail ?? deepseekHit ?? cacheRead;
    if (cached != null) _cached = cached;
    if (reasoning != null) _reasoning = reasoning;
    if (total != null) _total = total;
  }

  int? _anthBase, _anthRead, _anthWrite;

  /// The usage collected so far, or null when the provider sent none.
  TokenUsage? result({String? model}) {
    if (!hasUsage) return null;
    final input = _input ?? 0;
    final output = _output ?? 0;
    final total = math.max(_total ?? 0, input + output);
    final u = TokenUsage(input: input, output: output, cached: _cached ?? 0, reasoning: _reasoning ?? 0, total: total, model: model);
    return u.isEmpty ? null : u;
  }
}

/// Sum of the usage of [messages] (null entries skipped); null when none has usage.
TokenUsage? sumUsage(Iterable<ChatMessage> messages) {
  TokenUsage? acc;
  for (final m in messages) {
    final u = m.usage;
    if (u == null) continue;
    acc = acc == null ? u : acc + u;
  }
  return acc;
}

/// The assistant messages of the turn that ends at [index] (all agent-loop
/// steps since the previous user message), or empty when [index] is not the
/// last assistant message of its turn.
List<ChatMessage> turnMessagesEndingAt(List<ChatMessage> messages, int index) {
  if (index < 0 || index >= messages.length || messages[index].role != 'assistant') return const [];
  if (index + 1 < messages.length && messages[index + 1].role == 'assistant') return const [];
  var start = index;
  while (start > 0 && messages[start - 1].role == 'assistant') {
    start--;
  }
  return messages.sublist(start, index + 1);
}

// ------------------------------------------------------------------ prices

/// Price of one model in USD per 1M tokens.
class ModelPrice {
  final String model;
  final double input;
  final double output;
  const ModelPrice({required this.model, required this.input, required this.output});

  Map<String, dynamic> toJson() => {'model': model, 'in': input, 'out': output};

  static ModelPrice? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = j['model'];
    final i = j['in'];
    final o = j['out'];
    if (m is! String || cleanConfigText(m).isEmpty || i is! num || o is! num) return null;
    if (!i.isFinite || !o.isFinite || i < 0 || o < 0) return null;
    return ModelPrice(model: cleanConfigText(m), input: i.toDouble(), output: o.toDouble());
  }
}

/// Optional prices the user can add from Settings. Checked 2026-12-25 on
/// api-docs.deepseek.com/quick_start/pricing (peak rates; off-peak is half)
/// and the free model ids of the built-in hosts. Never applied by default.
const kPricePresets = <ModelPrice>[
  ModelPrice(model: 'deepseek-flash', input: 0.30, output: 1.20),
  ModelPrice(model: 'deepseek-v4-pro', input: 1.32, output: 3.96),
  ModelPrice(model: 'deepseek/deepseek-v4.1-flash-1017:free', input: 0, output: 0),
  ModelPrice(model: 'deepseek/deepseek-v4.1-flash:free', input: 0, output: 0),
  ModelPrice(model: 'deepseek/deepseek-v4.1-flash-1214-free', input: 0, output: 0),
];

String _key(String model) => cleanConfigText(model).toLowerCase();

/// The user's price for [model] (exact id, case-insensitive), or null.
ModelPrice? priceFor(List<ModelPrice> prices, String? model) {
  if (model == null || model.trim().isEmpty) return null;
  final k = _key(model);
  for (final p in prices) {
    if (_key(p.model) == k) return p;
  }
  return null;
}

/// Cost in USD of one usage record, or null when its model has no price.
/// Cached tokens are counted at the input price.
double? costOf(TokenUsage u, List<ModelPrice> prices) {
  final p = priceFor(prices, u.model);
  if (p == null) return null;
  return (u.input * p.input + u.output * p.output) / 1e6;
}

/// Cost of several messages. [cost] is null unless every message with usage
/// has a price (no partial or guessed totals); [unpricedModels] names the
/// models that have none.
({TokenUsage? usage, double? cost, Set<String> unpricedModels}) costOfMessages(Iterable<ChatMessage> messages, List<ModelPrice> prices) {
  TokenUsage? usage;
  var cost = 0.0;
  final unpriced = <String>{};
  for (final m in messages) {
    final u = m.usage;
    if (u == null) continue;
    usage = usage == null ? u : usage + u;
    final c = costOf(u, prices);
    if (c == null) {
      unpriced.add(u.model == null || u.model!.isEmpty ? '?' : u.model!);
    } else {
      cost += c;
    }
  }
  return (usage: usage, cost: usage == null || unpriced.isNotEmpty ? null : cost, unpricedModels: unpriced);
}

// ------------------------------------------------------------------ formatting

const _faDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

/// Western digits → Persian digits, "." → "٫" and "," → "٬" when [fa].
String localDigits(String s, {required bool fa}) {
  if (!fa) return s;
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    if (r >= 0x30 && r <= 0x39) {
      b.write(_faDigits[r - 0x30]);
    } else if (ch == '.') {
      b.write('٫');
    } else if (ch == ',') {
      b.write('٬');
    } else {
      b.write(ch);
    }
  }
  return b.toString();
}

String _trimZeros(String s) {
  if (!s.contains('.')) return s;
  var t = s.replaceFirst(RegExp(r'0+$'), '');
  if (t.endsWith('.')) t = t.substring(0, t.length - 1);
  return t;
}

/// 950 → "950", 1234 → "1.2" + [k], 2500000 → "2.5" + [m] (digits localised).
String compactTokens(int n, {required bool fa, required String k, required String m}) {
  String num(String s) => localDigits(s, fa: fa);
  if (n < 1000) return num('$n');
  if (n < 1000000) {
    final v = n / 1000;
    return '${num(_trimZeros(v.toStringAsFixed(v < 10 ? 1 : (v < 100 ? 1 : 0))))}$k';
  }
  final v = n / 1000000;
  return '${num(_trimZeros(v.toStringAsFixed(v < 100 ? 1 : 0)))}$m';
}

/// Full count with grouping: 12345 → "12,345" (Persian digits in fa).
String groupedTokens(int n, {required bool fa}) {
  final s = '$n';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return localDigits(b.toString(), fa: fa);
}

/// USD amount without the currency sign: 0 → "0", 0.00042 → "0.00042",
/// 0.0041 → "0.0041", 1.234 → "1.23"; below 0.00001 → "<0.00001".
String formatUsd(double v, {required bool fa}) {
  String s;
  if (v <= 0) {
    s = '0';
  } else if (v < 0.00001) {
    s = '<0.00001';
  } else if (v < 0.01) {
    // Two significant digits.
    final digits = (-math.log(v) / math.ln10).floor() + 2;
    s = _trimZeros(v.toStringAsFixed(digits.clamp(2, 6)));
  } else if (v < 1) {
    s = _trimZeros(v.toStringAsFixed(3));
  } else {
    s = v.toStringAsFixed(2);
  }
  return localDigits(s, fa: fa);
}
