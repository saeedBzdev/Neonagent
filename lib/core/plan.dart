/// The agent's multi-step plan for one run (the `plan_update` tool): a short
/// checklist the model sets and updates, shown as a card on the turn and
/// saved with the turn's first assistant message.
///
/// Everything here is untrusted model output: it is validated strictly,
/// stripped of control / bidi-override characters and only ever shown as
/// plain text (never Markdown, never a link).
library;

import 'dart:convert';

/// Name of the plan tool. Built into the agent loop: no permission sheet.
const kPlanUpdateTool = 'plan_update';

const kPlanMaxSteps = 20;
const kPlanMaxTitle = 120;
const kPlanMaxNote = 200;
const kPlanMaxId = 40;

/// `stopped` is never set by the model: the app sets it when a run stops or
/// fails while a step was in progress.
enum PlanStatus {
  pending('pending'),
  inProgress('in_progress'),
  done('done'),
  failed('failed'),
  skipped('skipped'),
  stopped('stopped');

  final String wire;
  const PlanStatus(this.wire);

  static PlanStatus? parse(Object? v) {
    if (v is! String) return null;
    final s = v.trim().toLowerCase();
    for (final p in values) {
      if (p.wire == s) return p;
    }
    return null;
  }

  /// Statuses the model may set.
  static const settable = [pending, inProgress, done, failed, skipped];

  /// Finished for the progress count (x of y).
  bool get finished => this == done || this == skipped;
}

/// Allowed status changes. `done` and `skipped` are final; a failed or
/// stopped step may be retried.
bool planTransitionAllowed(PlanStatus from, PlanStatus to) {
  if (from == to) return true;
  if (to == PlanStatus.stopped) return false;
  return switch (from) {
    PlanStatus.pending || PlanStatus.inProgress || PlanStatus.failed || PlanStatus.stopped => true,
    PlanStatus.done || PlanStatus.skipped => false,
  };
}

class PlanStep {
  final String id;
  String title;
  PlanStatus status;
  String? note;
  PlanStep({required this.id, required this.title, this.status = PlanStatus.pending, this.note});

  PlanStep copy() => PlanStep(id: id, title: title, status: status, note: note);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'status': status.wire, if (note != null && note!.isNotEmpty) 'note': note};
}

class AgentPlan {
  final List<PlanStep> steps;
  AgentPlan(this.steps);

  int get finished => steps.where((s) => s.status.finished).length;
  int get total => steps.length;
  bool get hasInProgress => steps.any((s) => s.status == PlanStatus.inProgress);

  AgentPlan copy() => AgentPlan([for (final s in steps) s.copy()]);

  /// Run stopped or failed: whatever was in progress is now `stopped`.
  /// Returns true when something changed.
  bool markStopped() {
    var changed = false;
    for (final s in steps) {
      if (s.status == PlanStatus.inProgress) {
        s.status = PlanStatus.stopped;
        changed = true;
      }
    }
    return changed;
  }

  Map<String, dynamic> toJson() => {'steps': [for (final s in steps) s.toJson()]};

  /// Lenient reader for saved data (encrypted chats box, backups): anything
  /// malformed is dropped rather than failing the whole chat. Saved text is
  /// cleaned again, so old or tampered data cannot carry bidi overrides.
  static AgentPlan? fromJson(Object? j) {
    if (j is! Map) return null;
    final raw = j['steps'];
    if (raw is! List) return null;
    final out = <PlanStep>[];
    final seen = <String>{};
    for (final e in raw) {
      if (out.length >= kPlanMaxSteps) break;
      if (e is! Map) continue;
      final id = _clip(sanitizePlanText('${e['id'] ?? ''}'), kPlanMaxId);
      final title = _clip(sanitizePlanText('${e['title'] ?? ''}'), kPlanMaxTitle);
      if (id.isEmpty || title.isEmpty || !seen.add(id)) continue;
      final note = e['note'] is String ? _clip(sanitizePlanText(e['note'] as String), kPlanMaxNote) : '';
      out.add(PlanStep(id: id, title: title, status: PlanStatus.parse(e['status']) ?? PlanStatus.pending, note: note.isEmpty ? null : note));
    }
    return out.isEmpty ? null : AgentPlan(out);
  }
}

String _clip(String s, int max) => s.runes.length <= max ? s : String.fromCharCodes(s.runes.take(max)).trim();

/// C0/C1 controls and line/paragraph separators become spaces.
final _controls = RegExp(r'[\u0000-\u001F\u007F-\u009F\u2028\u2029]');

/// Bidi overrides / embeddings / isolates and marks, zero-width space and
/// BOM are removed. ZWNJ (U+200C, Persian) and ZWJ (U+200D, emoji) stay.
final _invisible = RegExp(r'[\u200B\u200E\u200F\u202A-\u202E\u2066-\u2069\u061C\uFEFF]');

/// One clean line of plain text.
String sanitizePlanText(String s) => s.replaceAll(_invisible, '').replaceAll(_controls, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

class PlanError implements Exception {
  final String message;
  PlanError(this.message);
  @override
  String toString() => message;
}

/// Applies `plan_update` arguments to [current] and returns the new plan
/// ([current] is never changed). Throws [PlanError] with a short reason
/// the model can act on.
///
/// - `steps`: the whole plan (1–20 steps), replacing the old one.
/// - `updates`: changes to existing steps by id (status, note, title).
AgentPlan applyPlanUpdate(AgentPlan? current, Map<String, dynamic> args) {
  final steps = _list(args['steps'], 'steps');
  final updates = _list(args['updates'], 'updates');
  if (steps == null && updates == null) throw PlanError('give "steps" (the whole plan) or "updates" (changes by id)');
  final old = {for (final s in current?.steps ?? const <PlanStep>[]) s.id: s};
  AgentPlan next;
  if (steps != null) {
    if (steps.isEmpty || steps.length > kPlanMaxSteps) throw PlanError('steps must have 1 to $kPlanMaxSteps items');
    final out = <PlanStep>[];
    final seen = <String>{};
    for (var i = 0; i < steps.length; i++) {
      final e = steps[i];
      if (e is! Map) throw PlanError('steps[$i] must be an object');
      final id = _id(e['id'], 'steps[$i].id');
      if (!seen.add(id)) throw PlanError('duplicate step id "$id"');
      final title = _title(e['title'], 'steps[$i].title', required: true)!;
      // A model that re-sends the whole plan mid-run must not reset finished
      // work: a status that would move a step backwards (done → pending,
      // in_progress → pending …) keeps the previous status instead.
      var status = e.containsKey('status') ? _status(e['status'], 'steps[$i].status') : PlanStatus.pending;
      final prev = old[id];
      if (prev != null && !planTransitionAllowed(prev.status, status)) status = prev.status;
      out.add(PlanStep(id: id, title: title, status: status, note: _note(e['note'], 'steps[$i].note')));
    }
    next = AgentPlan(out);
  } else {
    if (current == null || current.steps.isEmpty) throw PlanError('no plan yet: send "steps" first');
    next = current.copy();
  }
  if (updates != null) {
    if (updates.isEmpty || updates.length > kPlanMaxSteps) throw PlanError('updates must have 1 to $kPlanMaxSteps items');
    final byId = {for (final s in next.steps) s.id: s};
    for (var i = 0; i < updates.length; i++) {
      final e = updates[i];
      if (e is! Map) throw PlanError('updates[$i] must be an object');
      final id = _id(e['id'], 'updates[$i].id');
      final s = byId[id];
      if (s == null) throw PlanError('unknown step id "$id"');
      if (e.containsKey('status')) {
        final to = _status(e['status'], 'updates[$i].status');
        if (!planTransitionAllowed(s.status, to)) throw PlanError('step "$id" cannot go from ${s.status.wire} to ${to.wire}');
        s.status = to;
      }
      if (e.containsKey('title')) s.title = _title(e['title'], 'updates[$i].title', required: true)!;
      if (e.containsKey('note')) s.note = _note(e['note'], 'updates[$i].note');
    }
  }
  return next;
}

/// One-line summary returned to the model.
String planSummary(AgentPlan p) {
  final active = p.steps.where((s) => s.status == PlanStatus.inProgress).map((s) => s.id).join(', ');
  return 'plan saved: ${p.finished}/${p.total} finished${active.isEmpty ? '' : '; in progress: $active'}';
}

List<Object?>? _list(Object? v, String name) {
  if (v == null) return null;
  var x = v;
  if (x is String) {
    // Some models send nested arrays as a JSON string.
    try {
      x = jsonDecode(x) as Object;
    } catch (_) {
      throw PlanError('$name must be an array');
    }
  }
  if (x is! List) throw PlanError('$name must be an array');
  return x;
}

String _id(Object? v, String where) {
  if (v is! String && v is! num) throw PlanError('$where is required (string)');
  final s = sanitizePlanText('$v');
  if (s.isEmpty) throw PlanError('$where is empty');
  if (s.runes.length > kPlanMaxId) throw PlanError('$where is longer than $kPlanMaxId characters');
  return s;
}

String? _title(Object? v, String where, {required bool required}) {
  if (v == null && !required) return null;
  if (v is! String) throw PlanError('$where is required (string)');
  final s = sanitizePlanText(v);
  if (s.isEmpty) throw PlanError('$where is empty');
  if (s.runes.length > kPlanMaxTitle) throw PlanError('$where is longer than $kPlanMaxTitle characters; keep titles short');
  return s;
}

String? _note(Object? v, String where) {
  if (v == null) return null;
  if (v is! String) throw PlanError('$where must be a string');
  final s = sanitizePlanText(v);
  if (s.runes.length > kPlanMaxNote) throw PlanError('$where is longer than $kPlanMaxNote characters');
  return s.isEmpty ? null : s;
}

PlanStatus _status(Object? v, String where) {
  final p = PlanStatus.parse(v);
  if (p == null || !PlanStatus.settable.contains(p)) {
    throw PlanError('$where must be one of ${PlanStatus.settable.map((s) => s.wire).join(', ')}');
  }
  return p;
}

/// Appended to the system prompt.
const kPlanRule =
    'Planning: for a task that needs 3 or more steps, first call plan_update with the whole plan '
    '(short step titles, in the user\'s language), then update each step\'s status (in_progress, done, failed, skipped) '
    'with plan_update as you go. Skip the plan for simple questions.';
