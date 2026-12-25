import '../core/llm.dart';
import '../core/plan.dart';
import 'tool.dart';

/// Sets or updates the checklist for the current run. Runs without a
/// permission sheet: it only changes what the plan card shows.
class PlanUpdateTool extends AgentTool {
  final AgentPlan? Function() current;
  final void Function(AgentPlan plan) onPlan;
  PlanUpdateTool({required this.current, required this.onPlan});

  @override
  String get name => kPlanUpdateTool;
  @override
  String get description =>
      'Show the user a checklist of your plan for this task and keep it current. Use it for tasks with 3 or more steps: '
      'first send "steps" (the whole plan, at most $kPlanMaxSteps steps, short titles in the user\'s language), then send '
      '"updates" to change step statuses as you work. Statuses: pending, in_progress, done, failed, skipped. '
      'done and skipped are final.';

  static Map<String, dynamic> _statusSchema() => {
    'type': 'string',
    'enum': [for (final s in PlanStatus.settable) s.wire],
  };

  @override
  Map<String, dynamic> get parameters => obj({
    'steps': {
      'type': 'array',
      'description': 'The whole plan; replaces any earlier one.',
      'maxItems': kPlanMaxSteps,
      'items': obj({
        'id': str('short stable id, e.g. "1"'),
        'title': str('step title, at most $kPlanMaxTitle characters'),
        'status': _statusSchema(),
        'note': str('optional short note'),
      }, ['id', 'title']),
    },
    'updates': {
      'type': 'array',
      'description': 'Changes to existing steps by id.',
      'maxItems': kPlanMaxSteps,
      'items': obj({'id': str('step id'), 'status': _statusSchema(), 'note': str('optional short note')}, ['id']),
    },
  });

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    try {
      final p = applyPlanUpdate(current(), args);
      onPlan(p);
      return planSummary(p);
    } on PlanError catch (e) {
      throw ToolFailure(e.message);
    }
  }
}
