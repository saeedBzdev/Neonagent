/// Scheduled tasks: a saved prompt the agent runs on its own at a set time
/// (once, every N minutes, daily or weekly), with a persona, in a chat of its
/// own. Android's WorkManager (our own Kotlin, `ScheduledTasks.kt`) wakes
/// the app; no exact alarms.
///
/// Runs are unattended: a tool that needs the user's OK is never approved
/// on its own; it is refused, and the user is told to open the chat to
/// continue. Task prompts live in the encrypted Hive box `tasks_enc`.
///
/// Times are local wall-clock times: "daily at 08:00" stays 08:00 across a
/// daylight-saving change (the next run is computed from calendar fields,
/// and [TaskScheduler.sync] re-aligns a periodic work that drifted).
library;

import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';

import 'models.dart';
import 'native.dart';
import 'persona.dart';

enum ScheduleKind { once, interval, daily, weekly }

enum TaskRunStatus { ok, failed, needsApproval, interrupted }

/// WorkManager's floor for periodic work.
const kMinIntervalMinutes = 15;
const kTaskIntervals = [15, 30, 60, 120, 180, 360, 720];
const kMaxTaskNameChars = 60;
const kMaxTaskPromptChars = 8000;
const kMaxTasks = 50;
const kMinutesPerDay = 24 * 60;
const kMinutesPerWeek = 7 * kMinutesPerDay;

/// A periodic work whose next run is further than this from the wanted
/// local time (e.g. after a DST change) is scheduled again.
const kRealignSlack = Duration(minutes: 15);

class ScheduledTask {
  final String id;
  String name;
  String prompt;
  String personaId;
  ScheduleKind kind;

  /// [ScheduleKind.once]: the local date and time.
  DateTime? at;

  /// [ScheduleKind.interval]: minutes between runs (≥ 15).
  int intervalMinutes;

  /// [ScheduleKind.daily] / [ScheduleKind.weekly]: local time of day.
  int hour;
  int minute;

  /// [ScheduleKind.weekly]: DateTime.monday (1) … DateTime.sunday (7).
  int weekday;

  /// Wait for a network connection before running.
  bool requireNetwork;
  bool enabled;

  /// The chat every run appends to (made on the first run).
  String? chatId;
  DateTime? lastRunAt;
  TaskRunStatus? lastStatus;
  final DateTime createdAt;

  ScheduledTask({
    String? id,
    required this.name,
    required this.prompt,
    this.personaId = kDefaultPersonaId,
    this.kind = ScheduleKind.daily,
    this.at,
    this.intervalMinutes = 60,
    this.hour = 8,
    this.minute = 0,
    this.weekday = DateTime.monday,
    this.requireNetwork = true,
    this.enabled = true,
    this.chatId,
    this.lastRunAt,
    this.lastStatus,
    DateTime? createdAt,
  }) : id = id ?? newId(),
       createdAt = createdAt ?? DateTime.now();

  /// Trims and clamps the user-typed fields (called on save and import).
  void sanitize() {
    name = name.trim();
    if (name.length > kMaxTaskNameChars) name = name.substring(0, kMaxTaskNameChars);
    if (prompt.length > kMaxTaskPromptChars) prompt = prompt.substring(0, kMaxTaskPromptChars);
    if (intervalMinutes < kMinIntervalMinutes) intervalMinutes = kMinIntervalMinutes;
    if (intervalMinutes > kMinutesPerWeek) intervalMinutes = kMinutesPerWeek;
    hour = hour.clamp(0, 23);
    minute = minute.clamp(0, 59);
    weekday = weekday.clamp(DateTime.monday, DateTime.sunday);
    if (personaId.isEmpty) personaId = kDefaultPersonaId;
  }

  ScheduledTask copy() => ScheduledTask.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'prompt': prompt,
    if (personaId != kDefaultPersonaId) 'personaId': personaId,
    'kind': kind.name,
    if (at != null) 'at': at!.millisecondsSinceEpoch,
    'interval': intervalMinutes,
    'hour': hour,
    'minute': minute,
    'weekday': weekday,
    'network': requireNetwork,
    'enabled': enabled,
    if (chatId != null) 'chatId': chatId,
    if (lastRunAt != null) 'lastRunAt': lastRunAt!.millisecondsSinceEpoch,
    if (lastStatus != null) 'lastStatus': lastStatus!.name,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory ScheduledTask.fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String || id.isEmpty || id.length > 64) throw const FormatException('task id');
    int i(String k, int def) => j[k] is num ? (j[k] as num).toInt() : def;
    DateTime? t(String k) => j[k] is int ? DateTime.fromMillisecondsSinceEpoch(j[k] as int) : null;
    return ScheduledTask(
      id: id,
      name: j['name'] as String? ?? '',
      prompt: j['prompt'] as String? ?? '',
      personaId: j['personaId'] is String ? j['personaId'] as String : kDefaultPersonaId,
      kind: ScheduleKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => ScheduleKind.daily),
      at: t('at'),
      intervalMinutes: i('interval', 60),
      hour: i('hour', 8),
      minute: i('minute', 0),
      weekday: i('weekday', DateTime.monday),
      requireNetwork: j['network'] != false,
      enabled: j['enabled'] == true,
      chatId: j['chatId'] is String ? j['chatId'] as String : null,
      lastRunAt: t('lastRunAt'),
      lastStatus: TaskRunStatus.values.where((s) => s.name == j['lastStatus']).firstOrNull,
      createdAt: t('createdAt'),
    )..sanitize();
  }
}

// ------------------------------------------------------------------ schedule math

/// The next local time [t] should run after [now]; null for a one-time
/// task whose time has passed. Calendar fields are used (never "+24 h"), so
/// a daily 08:00 stays 08:00 when the clocks change. A time that does not
/// exist on a spring-forward day is moved forward by Dart (02:30 → 03:30).
DateTime? nextRun(ScheduledTask t, DateTime now) {
  switch (t.kind) {
    case ScheduleKind.once:
      final at = t.at;
      return at != null && at.isAfter(now) ? at : null;
    case ScheduleKind.interval:
      return now.add(Duration(minutes: t.intervalMinutes < kMinIntervalMinutes ? kMinIntervalMinutes : t.intervalMinutes));
    case ScheduleKind.daily:
      var c = DateTime(now.year, now.month, now.day, t.hour, t.minute);
      if (!c.isAfter(now)) c = DateTime(now.year, now.month, now.day + 1, t.hour, t.minute);
      return c;
    case ScheduleKind.weekly:
      final ahead = (t.weekday - now.weekday) % 7;
      var c = DateTime(now.year, now.month, now.day + ahead, t.hour, t.minute);
      if (!c.isAfter(now)) c = DateTime(now.year, now.month, now.day + ahead + 7, t.hour, t.minute);
      return c;
  }
}

/// What the native side enqueues for a task.
class WorkSpec {
  final String id;
  final bool periodic;
  final int delayMs;
  final int periodMinutes;
  final bool network;
  const WorkSpec({required this.id, required this.periodic, required this.delayMs, this.periodMinutes = 0, required this.network});

  Map<String, Object> toArgs({bool replace = true}) => {
    'id': id,
    'periodic': periodic,
    'delayMs': delayMs,
    'periodMinutes': periodMinutes,
    'network': network,
    'replace': replace,
  };
}

/// The WorkManager request for [t] now: a one-time work for "once", a
/// periodic one (15 min+, 24 h or 7 days) whose first run is the next
/// occurrence. Null when a one-time task's time has passed.
WorkSpec? workSpecFor(ScheduledTask t, DateTime now) {
  final next = nextRun(t, now);
  if (next == null) return null;
  final delay = next.difference(now).inMilliseconds;
  return switch (t.kind) {
    ScheduleKind.once => WorkSpec(id: t.id, periodic: false, delayMs: delay, network: t.requireNetwork),
    ScheduleKind.interval => WorkSpec(id: t.id, periodic: true, delayMs: delay, periodMinutes: t.intervalMinutes, network: t.requireNetwork),
    ScheduleKind.daily => WorkSpec(id: t.id, periodic: true, delayMs: delay, periodMinutes: kMinutesPerDay, network: t.requireNetwork),
    ScheduleKind.weekly => WorkSpec(id: t.id, periodic: true, delayMs: delay, periodMinutes: kMinutesPerWeek, network: t.requireNetwork),
  };
}

// ------------------------------------------------------------------ storage

/// Tasks in the encrypted box `tasks_enc`, one JSON entry per id.
class ScheduledTaskStore {
  final Box<String> _box;
  final Map<String, ScheduledTask> _items = {};

  ScheduledTaskStore(this._box) {
    for (final v in _box.values) {
      try {
        final t = ScheduledTask.fromJson(jsonDecode(v) as Map<String, dynamic>);
        _items[t.id] = t;
      } catch (_) {}
    }
  }

  /// Oldest first.
  List<ScheduledTask> get items => _items.values.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  ScheduledTask? byId(String id) => _items[id];

  Future<void> put(ScheduledTask t) async {
    t.sanitize();
    _items[t.id] = t;
    await _box.put(t.id, jsonEncode(t.toJson()));
  }

  Future<void> remove(String id) async {
    _items.remove(id);
    await _box.delete(id);
  }

  Future<void> clear() async {
    _items.clear();
    await _box.clear();
  }
}

// ------------------------------------------------------------------ native

/// One work as WorkManager reports it.
class ScheduledWork {
  final String id;
  final String state; // ENQUEUED | RUNNING | SUCCEEDED | FAILED | BLOCKED | CANCELLED
  final DateTime? next;
  const ScheduledWork(this.id, this.state, this.next);

  bool get finished => state == 'SUCCEEDED' || state == 'FAILED' || state == 'CANCELLED';
}

/// Enqueues and cancels the tasks' works through [NativeBridge].
class TaskScheduler {
  final NativeBridge native;
  final DateTime Function() now;
  TaskScheduler({required this.native, DateTime Function()? now}) : now = now ?? DateTime.now;

  /// Schedules [t] (enabled) or cancels it (disabled). False when an
  /// enabled one-time task's time has passed or Android refused.
  Future<bool> apply(ScheduledTask t, {bool replace = true}) async {
    if (!t.enabled) {
      await cancel(t.id);
      return true;
    }
    final spec = workSpecFor(t, now());
    if (spec == null) return false;
    try {
      return await native.scheduleTask(spec.toArgs(replace: replace));
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel(String id) async {
    try {
      await native.cancelTask(id);
    } catch (_) {}
  }

  Future<List<ScheduledWork>> list() async {
    try {
      return [
        for (final m in await native.listScheduled())
          if (m['id'] is String)
            ScheduledWork(
              m['id'] as String,
              m['state']?.toString() ?? '',
              m['next'] is num && (m['next'] as num) > 0 && (m['next'] as num) < 8.64e15
                  ? DateTime.fromMillisecondsSinceEpoch((m['next'] as num).toInt())
                  : null,
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Brings WorkManager in line with [tasks] (app start, backup import):
  /// enabled tasks without a live work are scheduled, works of disabled or
  /// deleted tasks are cancelled, and a daily / weekly work that drifted
  /// from its local time (DST) is scheduled again while it waits.
  Future<void> sync(Iterable<ScheduledTask> tasks) async {
    final works = {for (final w in await list()) w.id: w};
    final ids = <String>{};
    final t0 = now();
    for (final t in tasks) {
      ids.add(t.id);
      final w = works[t.id];
      final live = w != null && !w.finished;
      if (!t.enabled) {
        if (live) await cancel(t.id);
        continue;
      }
      if (!live) {
        // A one-time task whose time passed while nothing was queued stays as it is.
        await apply(t);
        continue;
      }
      if (w.state != 'ENQUEUED' || (t.kind != ScheduleKind.daily && t.kind != ScheduleKind.weekly)) continue;
      final want = nextRun(t, t0);
      final got = w.next;
      if (want == null || got == null || !got.isAfter(t0)) continue;
      if (got.difference(want).abs() > kRealignSlack) await apply(t);
    }
    for (final w in works.values) {
      if (!ids.contains(w.id) && !w.finished) await cancel(w.id);
    }
  }
}
