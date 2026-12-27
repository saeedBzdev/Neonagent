/// "Neon Auto": an on-device router over free chat providers.
///
/// An ordered chain of keyless built-ins (Kilo Gateway, flm, Pollinations)
/// and the user's own providers. Each request goes to the first entry that
/// can serve it (tools / images / privacy filter), is not resting after an
/// error and has local quota left; on a limit or an outage the same turn is
/// retried, silently, on the next entry.
///
/// Built-ins checked 2026-12-27 from a server with curl:
/// * Kilo Gateway `POST https://ai-gateway.kilo.ai/api/v1/chat/completions`,
///   model `kilo-auto/free`, NO Authorization header (any key gets 401).
///   Streams, accepts OpenAI `tools` (answered with `tool_calls`), text only
///   (an image part gets 400/404 "supports text input only"). Limit not
///   published (about 100 per hour per network). Some routes may log prompts.
/// * flm `POST https://flm.stonech.at/v1/chat/completions`, model `auto`:
///   60 / minute, 20,000 / day, 10M tokens / day per network, 65,536 input /
///   8,192 output tokens. Streams, accepts `tools`, text only (array content
///   is refused). Underlying model unknown: may log.
/// * Pollinations Classic (the old "Neon Free"): one reply every 45 s per
///   network, 16,000 characters, chat only, lean request (neon_free.dart).
///
/// Everything here is pure (no I/O) so it can be unit tested; the HTTP
/// side lives in [ProviderPool].
library;

import 'dart:convert';
import 'dart:io' show HttpDate;

import 'neon_free.dart';

/// Preset id of the Neon Auto entry in the provider list.
const kNeonAutoPresetId = 'neonauto';

/// Name stored on the Neon Auto provider entry (the UI shows the localized name).
const kNeonAutoName = 'Neon Auto';

/// Ids of the built-in entries.
const kAutoKilo = 'kilo';
const kAutoFlm = 'flm';
const kAutoPollinations = 'pollinations';

/// Most entries one turn tries before giving up.
const kAutoMaxAttempts = 5;

/// `ChatMessage.error` prefix when no entry could serve a turn:
/// `auto-none\n<reason>\n<epoch ms when one is ready, or empty>`.
const kAutoNoneError = 'auto-none';

/// Why no entry could serve a turn.
enum AutoBlock {
  /// The turn needs tools and no tool-capable entry is on.
  tools,

  /// The request has images and no entry that sees images is on.
  vision,

  /// "Only providers that don't keep data" left nothing.
  private,

  /// Every entry is off.
  none,

  /// Entries exist but all are resting or out of quota right now.
  busy,
}

enum AutoKind { builtin, user }

/// One link of the chain.
class AutoEntry {
  final String id;
  final String name;
  final AutoKind kind;
  final String baseUrl;
  final String model;

  /// Accepts OpenAI `tools`.
  final bool tools;

  /// Accepts image parts.
  final bool vision;

  /// The service may keep or log prompts (or we cannot tell).
  final bool mayLog;

  /// Gets the lean, tool-less Pollinations request (neon_free.dart).
  final bool lean;

  /// Input tokens the entry takes (0 = the app's normal budget).
  final int contextTokens;

  /// Local request limits per minute / hour / day (0 = none known).
  final int rpm, rph, rpd;

  /// Seconds that must pass between two requests (0 = none).
  final int minIntervalSeconds;

  const AutoEntry({
    required this.id,
    required this.name,
    required this.kind,
    required this.baseUrl,
    required this.model,
    this.tools = true,
    this.vision = false,
    this.mayLog = true,
    this.lean = false,
    this.contextTokens = 0,
    this.rpm = 0,
    this.rph = 0,
    this.rpd = 0,
    this.minIntervalSeconds = 0,
  });

  bool get keyless => kind == AutoKind.builtin;
}

/// The keyless built-ins, in their default order.
const kAutoBuiltins = <AutoEntry>[
  AutoEntry(
    id: kAutoKilo,
    name: 'Kilo',
    kind: AutoKind.builtin,
    baseUrl: 'https://ai-gateway.kilo.ai/api/v1',
    model: 'kilo-auto/free',
    rpm: 20,
    rph: 100,
  ),
  AutoEntry(
    id: kAutoFlm,
    name: 'flm',
    kind: AutoKind.builtin,
    baseUrl: 'https://flm.stonech.at/v1',
    model: 'auto',
    contextTokens: 60000,
    rpm: 60,
    rpd: 20000,
  ),
  AutoEntry(
    id: kAutoPollinations,
    name: 'Pollinations',
    kind: AutoKind.builtin,
    baseUrl: kNeonFreeChatBase,
    model: kNeonFreeChatModel,
    tools: false,
    lean: true,
    minIntervalSeconds: kNeonFreeIntervalSeconds,
  ),
];

/// An entry for one of the user's own providers. OpenAI-compatible hosts
/// are taken as tool- and image-capable (a refusal fails over); Gemini's
/// free tier may use prompts for training, so it counts as "may log".
AutoEntry userAutoEntry({required String id, required String name, required String baseUrl, required String model, bool gemini = false}) =>
    AutoEntry(id: id, name: name, kind: AutoKind.user, baseUrl: baseUrl, model: model, vision: true, mayLog: gemini);

/// What the user chose on the Neon Auto screen.
class NeonAutoSettings {
  /// Entry ids in the user's order (empty = default order).
  List<String> order;

  /// Entries the user turned off.
  Set<String> off;

  /// Put the user's own providers first; null = the default (on when they have any).
  bool? preferOwn;

  /// Only entries that do not keep data.
  bool privateOnly;

  NeonAutoSettings({List<String>? order, Set<String>? off, this.preferOwn, this.privateOnly = false})
    : order = order ?? [],
      off = off ?? {};

  Map<String, dynamic> toJson() => {
    if (order.isNotEmpty) 'order': order,
    if (off.isNotEmpty) 'off': off.toList(),
    'preferOwn': ?preferOwn,
    if (privateOnly) 'privateOnly': true,
  };

  factory NeonAutoSettings.fromJson(Object? j) {
    if (j is! Map) return NeonAutoSettings();
    List<String> strings(Object? v) => [for (final x in (v is List ? v : const [])) if (x is String) x];
    return NeonAutoSettings(
      order: strings(j['order']),
      off: strings(j['off']).toSet(),
      preferOwn: j['preferOwn'] is bool ? j['preferOwn'] as bool : null,
      privateOnly: j['privateOnly'] == true,
    );
  }
}

/// The chain in the order it is tried: by default the user's providers
/// first when [NeonAutoSettings.preferOwn] (default on when there are any),
/// then the built-ins. A saved [NeonAutoSettings.order] wins; entries it
/// does not name keep their default place (own providers in front when
/// preferring them, everything else at the end).
List<AutoEntry> orderedChain(List<AutoEntry> users, NeonAutoSettings s, {List<AutoEntry> builtins = kAutoBuiltins}) {
  final preferOwn = s.preferOwn ?? users.isNotEmpty;
  final byDefault = preferOwn ? [...users, ...builtins] : [...builtins, ...users];
  if (s.order.isEmpty) return byDefault;
  final rank = {for (var i = 0; i < s.order.length; i++) s.order[i]: i};
  final known = byDefault.where((e) => rank.containsKey(e.id)).toList()..sort((a, b) => rank[a.id]!.compareTo(rank[b.id]!));
  final front = [for (final e in byDefault) if (!rank.containsKey(e.id) && preferOwn && e.kind == AutoKind.user) e];
  final back = [for (final e in byDefault) if (!rank.containsKey(e.id) && !front.contains(e)) e];
  return [...front, ...known, ...back];
}

// ------------------------------------------------------------------ usage

String _utcDay(DateTime t) {
  final u = t.toUtc();
  return '${u.year}-${u.month.toString().padLeft(2, '0')}-${u.day.toString().padLeft(2, '0')}';
}

/// The start of the next UTC day after [now].
DateTime nextUtcDay(DateTime now) {
  final u = now.toUtc();
  return DateTime.utc(u.year, u.month, u.day).add(const Duration(days: 1));
}

/// Local counters and the resting state of one entry (persisted).
class AutoUsage {
  int minuteStart, minuteCount, hourStart, hourCount, dayCount, lastAt;
  String day;

  /// Epoch ms until which the entry rests (0 = not resting).
  int restUntil;

  /// Why it rests: limit | daily | error | gone | key.
  String? restReason;

  /// The user's key was refused (401/403): off until the user fixes it.
  bool keyOff;

  AutoUsage({
    this.minuteStart = 0,
    this.minuteCount = 0,
    this.hourStart = 0,
    this.hourCount = 0,
    this.day = '',
    this.dayCount = 0,
    this.lastAt = 0,
    this.restUntil = 0,
    this.restReason,
    this.keyOff = false,
  });

  void _roll(DateTime now) {
    final ms = now.millisecondsSinceEpoch;
    if (ms - minuteStart >= 60000) {
      minuteStart = ms;
      minuteCount = 0;
    }
    if (ms - hourStart >= 3600000) {
      hourStart = ms;
      hourCount = 0;
    }
    final d = _utcDay(now);
    if (d != day) {
      day = d;
      dayCount = 0;
    }
  }

  /// Counts one request sent at [now].
  void record(DateTime now) {
    _roll(now);
    minuteCount++;
    hourCount++;
    dayCount++;
    lastAt = now.millisecondsSinceEpoch;
  }

  /// Requests counted today (UTC) as of [now].
  int usedToday(DateTime now) => _utcDay(now) == day ? dayCount : 0;

  /// Rests until [until] for [reason] (a later rest is never shortened).
  void rest(DateTime until, String reason) {
    final ms = until.millisecondsSinceEpoch;
    if (ms > restUntil) {
      restUntil = ms;
      restReason = reason;
    }
  }

  void clear() {
    restUntil = 0;
    restReason = null;
    keyOff = false;
  }

  Map<String, dynamic> toJson() => {
    'ms': minuteStart,
    'mc': minuteCount,
    'hs': hourStart,
    'hc': hourCount,
    'd': day,
    'dc': dayCount,
    'la': lastAt,
    if (restUntil > 0) 'ru': restUntil,
    'rr': ?restReason,
    if (keyOff) 'ko': true,
  };

  factory AutoUsage.fromJson(Object? j) {
    if (j is! Map) return AutoUsage();
    int n(String k) => j[k] is num ? (j[k] as num).toInt() : 0;
    return AutoUsage(
      minuteStart: n('ms'),
      minuteCount: n('mc'),
      hourStart: n('hs'),
      hourCount: n('hc'),
      day: j['d'] is String ? j['d'] as String : '',
      dayCount: n('dc'),
      lastAt: n('la'),
      restUntil: n('ru'),
      restReason: j['rr'] is String ? j['rr'] as String : null,
      keyOff: j['ko'] == true,
    );
  }
}

/// When [e] may take a request again given [u] at [now]: null = now.
/// Covers resting, local per-minute / hour / day limits and the minimum
/// interval. A refused key never becomes ready by itself (far future).
DateTime? readyAt(AutoEntry e, AutoUsage u, DateTime now) {
  final ms = now.millisecondsSinceEpoch;
  if (u.keyOff) return DateTime.fromMillisecondsSinceEpoch(8640000000000000);
  var at = 0;
  if (u.restUntil > ms) at = u.restUntil;
  if (e.minIntervalSeconds > 0 && u.lastAt > 0) {
    final next = u.lastAt + e.minIntervalSeconds * 1000;
    if (next > ms && next > at) at = next;
  }
  if (e.rpm > 0 && ms - u.minuteStart < 60000 && u.minuteCount >= e.rpm) {
    final next = u.minuteStart + 60000;
    if (next > at) at = next;
  }
  if (e.rph > 0 && ms - u.hourStart < 3600000 && u.hourCount >= e.rph) {
    final next = u.hourStart + 3600000;
    if (next > at) at = next;
  }
  if (e.rpd > 0 && u.day == _utcDay(now) && u.dayCount >= e.rpd) {
    final next = nextUtcDay(now).millisecondsSinceEpoch;
    if (next > at) at = next;
  }
  return at > ms ? DateTime.fromMillisecondsSinceEpoch(at) : null;
}

// ------------------------------------------------------------------ selection

/// What one request needs.
class AutoNeeds {
  /// Tools are offered (tool-capable entries get them; others answer chat-only).
  final bool toolsOffered;

  /// The turn cannot be done without tools (mid tool loop or an agent task).
  final bool toolsRequired;

  /// The request carries images.
  final bool vision;
  const AutoNeeds({this.toolsOffered = false, this.toolsRequired = false, this.vision = false});
}

/// The text of a wire message's content.
String _wireText(Object? c) {
  if (c is String) return c;
  if (c is List) return [for (final p in c) if (p is Map && p['text'] is String) p['text'] as String].join('\n');
  return '';
}

/// What a wire request needs: tools are required while the agent is in a
/// tool loop (a tool result or tool call after the last user message) or
/// when the user's message reads like an agent task; images need vision.
AutoNeeds autoNeedsFor(List<Map<String, dynamic>> wire, {required bool toolsOffered}) {
  final lastUser = wire.lastIndexWhere((m) => m['role'] == 'user');
  var inLoop = false;
  for (var i = lastUser + 1; i < wire.length; i++) {
    final m = wire[i];
    if (m['role'] == 'tool' || (m['tool_calls'] is List && (m['tool_calls'] as List).isNotEmpty)) inLoop = true;
  }
  final text = lastUser < 0 ? '' : _wireText(wire[lastUser]['content']);
  final images = wire.any((m) => m['content'] is List && (m['content'] as List).any((x) => x is Map && x['type'] == 'image_url'));
  return AutoNeeds(
    toolsOffered: toolsOffered,
    toolsRequired: toolsOffered && (inLoop || looksLikeAgentTask(text)),
    vision: images,
  );
}

/// The result of picking entries for one request.
class AutoPick {
  /// Entries to try, best first.
  final List<AutoEntry> entries;

  /// Why nothing can serve (only when [entries] is empty).
  final AutoBlock? blocked;

  /// When the first resting entry is ready again (for [AutoBlock.busy]).
  final DateTime? retryAt;
  const AutoPick(this.entries, {this.blocked, this.retryAt});
}

/// Picks the entries that may serve a request now, in order: [chain]
/// without entries the user turned off ([off]) or whose key was refused,
/// without "may log" entries when [privateOnly], only tool-capable ones
/// when tools are required, only image-capable ones for images, and only
/// ready ones (not resting, local quota left). The chat's [sticky] entry
/// goes first while it qualifies. [exclude] are entries already tried.
AutoPick pickEntries({
  required List<AutoEntry> chain,
  required Map<String, AutoUsage> usage,
  required AutoNeeds needs,
  required DateTime now,
  Set<String> off = const {},
  bool privateOnly = false,
  String? sticky,
  Set<String> exclude = const {},
}) {
  AutoUsage u(AutoEntry e) => usage[e.id] ?? AutoUsage();
  final on = chain.where((e) => !off.contains(e.id) && !u(e).keyOff).toList();
  if (on.isEmpty) return const AutoPick([], blocked: AutoBlock.none);
  final kept = privateOnly ? on.where((e) => !e.mayLog).toList() : on;
  if (kept.isEmpty) return const AutoPick([], blocked: AutoBlock.private);
  final seeing = needs.vision ? kept.where((e) => e.vision).toList() : kept;
  if (seeing.isEmpty) return const AutoPick([], blocked: AutoBlock.vision);
  final able = needs.toolsRequired ? seeing.where((e) => e.tools).toList() : seeing;
  if (able.isEmpty) return const AutoPick([], blocked: AutoBlock.tools);
  final fresh = able.where((e) => !exclude.contains(e.id)).toList();
  final ready = fresh.where((e) => readyAt(e, u(e), now) == null).toList();
  if (ready.isEmpty) {
    DateTime? soonest;
    for (final e in fresh) {
      final r = readyAt(e, u(e), now);
      if (r != null && (soonest == null || r.isBefore(soonest))) soonest = r;
    }
    return AutoPick(const [], blocked: AutoBlock.busy, retryAt: soonest);
  }
  final i = sticky == null ? -1 : ready.indexWhere((e) => e.id == sticky);
  if (i > 0) ready.insert(0, ready.removeAt(i));
  return AutoPick(ready);
}

// ------------------------------------------------------------------ errors

/// What to do after an entry failed.
enum AutoVerdict {
  /// Rest the entry until [AutoFailure.until], try the next one.
  rest,

  /// The user's key was refused: turn the entry off and tell the user once.
  keyOff,

  /// The request itself was refused (400/413/422): try the next entry once
  /// with a smaller request, then show the error.
  request,
}

class AutoFailure {
  final AutoVerdict verdict;
  final DateTime? until;

  /// limit | daily | error | gone | key | request.
  final String reason;
  const AutoFailure(this.verdict, this.reason, {this.until});
}

/// Seconds in a "1m1s" / "7h15m1s" / "30s" / "0.5s" / "120" reset value.
int? parseDurationSeconds(String v) {
  final t = v.trim().toLowerCase();
  if (t.isEmpty) return null;
  final plain = double.tryParse(t);
  if (plain != null) return plain.ceil();
  final m = RegExp(r'^(?:(\d+)h)?(?:(\d+)m(?!s))?(?:(\d+(?:\.\d+)?)s)?(?:(\d+)ms)?$').firstMatch(t);
  if (m == null || m.group(0)!.isEmpty) return null;
  final h = int.tryParse(m.group(1) ?? '') ?? 0;
  final mi = int.tryParse(m.group(2) ?? '') ?? 0;
  final s = double.tryParse(m.group(3) ?? '') ?? 0;
  final ms = int.tryParse(m.group(4) ?? '') ?? 0;
  return (h * 3600 + mi * 60 + s + ms / 1000).ceil();
}

/// When a rate-limited entry may be asked again, from its answer:
/// `Retry-After` (seconds or an HTTP date), `retry-after-ms`,
/// `x-ratelimit-reset-requests` / `x-ratelimit-reset` (a duration, or epoch
/// seconds / ms), a JSON `reset_seconds` of an exhausted window, a Google
/// `retryDelay`, or "retry after N s" in the text. Null if none; at most 26 h.
DateTime? retryAtFrom(Map<String, String> headers, String body, DateTime now) {
  String? h(String k) {
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == k) return e.value;
    }
    return null;
  }

  DateTime cap(int seconds) => now.add(Duration(seconds: seconds.clamp(1, 26 * 3600)));
  final ra = h('retry-after');
  if (ra != null) {
    final n = num.tryParse(ra.trim());
    if (n != null) return cap(n.ceil());
    try {
      final d = HttpDate.parse(ra.trim());
      final s = d.difference(now).inSeconds;
      return cap(s <= 0 ? 1 : s);
    } catch (_) {}
  }
  final ram = int.tryParse((h('retry-after-ms') ?? '').trim());
  if (ram != null) return cap((ram / 1000).ceil());
  for (final k in const ['x-ratelimit-reset-requests', 'x-ratelimit-reset']) {
    final v = h(k);
    if (v == null) continue;
    final n = int.tryParse(v.trim());
    if (n != null && n > 1000000000000) return cap(((n - now.millisecondsSinceEpoch) / 1000).ceil());
    if (n != null && n > 1000000000) return cap(n - now.millisecondsSinceEpoch ~/ 1000);
    final s = parseDurationSeconds(v);
    if (s != null) return cap(s);
  }
  // flm: {"rate_limit": {"requests": {"minute": {"remaining": 0, "reset_seconds": 61}, "day": {…}}}}
  try {
    final j = jsonDecode(body);
    final rl = j is Map ? j['rate_limit'] : null;
    if (rl is Map) {
      var best = 0;
      for (final group in [rl['requests'], rl['tokens']]) {
        if (group is! Map) continue;
        for (final w in group.values) {
          if (w is Map && w['remaining'] is num && (w['remaining'] as num) <= 0 && w['reset_seconds'] is num) {
            final s = (w['reset_seconds'] as num).ceil();
            if (s > best) best = s;
          }
        }
      }
      if (best > 0) return cap(best);
    }
    final details = j is Map && j['error'] is Map ? (j['error'] as Map)['details'] : null;
    if (details is List) {
      for (final d in details) {
        final rd = d is Map ? d['retryDelay'] : null;
        final s = rd is String ? parseDurationSeconds(rd) : null;
        if (s != null) return cap(s);
      }
    }
  } catch (_) {}
  final m = RegExp(r'retry (?:after|in) (\d+(?:\.\d+)?)\s*(s|sec|seconds?|m|min|minutes?)\b', caseSensitive: false).firstMatch(body);
  if (m != null) {
    final n = double.parse(m.group(1)!);
    return cap((m.group(2)!.toLowerCase().startsWith('m') ? n * 60 : n).ceil());
  }
  return null;
}

final _dailyWords = RegExp(
  r'per[ _-]?day|daily|/day\b|requests? per day|\brpd\b|day limit|free-models-per-day|tokens per day|quota.{0,40}\bday\b|\bday\b.{0,40}quota',
  caseSensitive: false,
);

/// How to treat an entry's failure. [status] null = network error, timeout
/// or a stream that broke. [userKey] = the user's own provider (a 401/403
/// means their key is bad).
AutoFailure classifyAutoError({
  required int? status,
  required String body,
  Map<String, String> headers = const {},
  required bool userKey,
  required DateTime now,
}) {
  if (status == null) return AutoFailure(AutoVerdict.rest, 'error', until: now.add(const Duration(seconds: 30)));
  if (status == 429 || status == 402) {
    final at = retryAtFrom(headers, body, now);
    final daily = _dailyWords.hasMatch(body);
    if (daily && (at == null || at.difference(now) < const Duration(hours: 1))) {
      return AutoFailure(AutoVerdict.rest, 'daily', until: nextUtcDay(now));
    }
    return AutoFailure(AutoVerdict.rest, 'limit', until: at ?? now.add(const Duration(seconds: 60)));
  }
  if (status == 401 || status == 403) {
    if (userKey) return const AutoFailure(AutoVerdict.keyOff, 'key');
    return AutoFailure(AutoVerdict.rest, 'key', until: now.add(const Duration(hours: 1)));
  }
  if (status == 404) return AutoFailure(AutoVerdict.rest, 'gone', until: now.add(const Duration(hours: 1)));
  if (status == 400 || status == 413 || status == 422) return const AutoFailure(AutoVerdict.request, 'request');
  return AutoFailure(AutoVerdict.rest, 'error', until: now.add(const Duration(seconds: 30)));
}

/// The `ChatMessage.error` for a turn no entry could serve.
String autoNoneErrorText(AutoBlock b, DateTime? retryAt) => '$kAutoNoneError\n${b.name}\n${retryAt?.millisecondsSinceEpoch ?? ''}';

/// Reads an [autoNoneErrorText]; null when [error] is not one.
({AutoBlock block, DateTime? retryAt})? parseAutoNone(String error) {
  if (!error.startsWith(kAutoNoneError)) return null;
  final parts = error.split('\n');
  final b = AutoBlock.values.where((v) => parts.length > 1 && v.name == parts[1].trim()).firstOrNull ?? AutoBlock.none;
  final ms = parts.length > 2 ? int.tryParse(parts[2].trim()) : null;
  return (block: b, retryAt: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms));
}

/// [wire] with its system message replaced by [system] (keyless services
/// never get the user's memory, custom instructions, knowledge base or skills).
List<Map<String, dynamic>> withSystemPrompt(List<Map<String, dynamic>> wire, String system) {
  if (wire.isEmpty || wire.first['role'] != 'system') return [{'role': 'system', 'content': system}, ...wire];
  return [{'role': 'system', 'content': system}, ...wire.skip(1)];
}

// ------------------------------------------------------------------ router state

/// Neon Auto's live state: per-entry usage (persisted through [save]) and
/// the sticky entry of each chat (memory only).
class NeonAutoRouter {
  final NeonAutoSettings Function() settings;

  /// The user's own providers as entries, in their provider order.
  final List<AutoEntry> Function() userEntries;
  final DateTime Function() now;

  /// Persists [usage] (debounced by the caller).
  final void Function()? save;

  /// A user key was refused and its entry turned off (tell the user once).
  final void Function(AutoEntry e)? onKeyOff;

  final Map<String, AutoUsage> usage = {};
  final Map<String, String> _sticky = {};

  NeonAutoRouter({required this.settings, required this.userEntries, DateTime Function()? now, this.save, this.onKeyOff})
    : now = now ?? DateTime.now;

  AutoUsage usageOf(String id) => usage.putIfAbsent(id, AutoUsage.new);

  /// The chain in try order.
  List<AutoEntry> chain() => orderedChain(userEntries(), settings());

  String? stickyFor(String? chatId) => chatId == null ? null : _sticky[chatId];

  AutoPick pick(AutoNeeds needs, {String? chatId, Set<String> exclude = const {}}) {
    final s = settings();
    return pickEntries(
      chain: chain(),
      usage: usage,
      needs: needs,
      now: now(),
      off: s.off,
      privateOnly: s.privateOnly,
      sticky: stickyFor(chatId),
      exclude: exclude,
    );
  }

  /// A request is about to go to [e].
  void sent(AutoEntry e) {
    usageOf(e.id).record(now());
    save?.call();
  }

  /// [e] answered: it becomes the chat's sticky entry.
  void succeeded(AutoEntry e, String? chatId) {
    if (chatId != null) {
      _sticky[chatId] = e.id;
      if (_sticky.length > 200) _sticky.remove(_sticky.keys.first);
    }
  }

  /// [e] failed with [f]: rest it, or turn a refused key off.
  void failed(AutoEntry e, AutoFailure f, String? chatId) {
    final u = usageOf(e.id);
    if (f.verdict == AutoVerdict.keyOff) {
      final first = !u.keyOff;
      u.keyOff = true;
      if (first) onKeyOff?.call(e);
    } else if (f.until != null) {
      u.rest(f.until!, f.reason);
    }
    if (chatId != null && _sticky[chatId] == e.id && f.verdict != AutoVerdict.request) _sticky.remove(chatId);
    save?.call();
  }

  /// Clears the resting state and a refused key of [id] (the user fixed it).
  void reset(String id) {
    usage[id]?.clear();
    save?.call();
  }

  String encodeUsage() => jsonEncode({for (final e in usage.entries) e.key: e.value.toJson()});

  void loadUsage(String? json) {
    usage.clear();
    if (json == null || json.isEmpty) return;
    try {
      final j = jsonDecode(json);
      if (j is Map) {
        for (final e in j.entries) {
          if (e.key is String) usage[e.key as String] = AutoUsage.fromJson(e.value);
        }
      }
    } catch (_) {
      // Corrupt counters only cost a fresh start.
    }
  }
}
