/// The run's checklist (`plan_update`): a compact, collapsible card at the
/// top of the assistant turn. Step text is untrusted model output, so it is
/// shown as plain text only (no Markdown, no links).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/plan.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'chat_text.dart';

class PlanCard extends StatefulWidget {
  final AgentPlan plan;

  /// The run is going: an in-progress step shows a spinner. In history the
  /// card is read-only and nothing animates.
  final bool live;
  const PlanCard({super.key, required this.plan, this.live = false});

  @override
  State<PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<PlanCard> {
  bool open = true;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final p = widget.plan;
    final done = p.finished;
    final total = p.total;
    final header = Semantics(
      button: true,
      expanded: open,
      label: l.planProgressA11y(done, total),
      hint: open ? l.planHideSteps : l.planShowSteps,
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('plan-toggle'),
        onTap: () {
          Haptics.tap();
          setState(() => open = !open);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.sm, Space.sm, Space.sm),
            child: Row(
              children: [
                Icon(Icons.checklist_rounded, size: 18, color: pal.accent),
                const SizedBox(width: Space.sm),
                Text(
                  l.planTitle,
                  style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 14.5, height: 1.4),
                ),
                const SizedBox(width: Space.sm),
                Text(
                  l.planProgress(done, total),
                  key: const ValueKey('plan-progress'),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: pal.muted, fontSize: TypeScale.caption, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 4,
                      color: pal.accent,
                      backgroundColor: pal.dark ? pal.surfaceHigh : pal.line,
                    ),
                  ),
                ),
                const SizedBox(width: Space.xs),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: m.base,
                  child: Icon(Icons.expand_more_rounded, size: 20, color: pal.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: DecoratedBox(
        key: const ValueKey('plan-card'),
        decoration: BoxDecoration(color: pal.surface, borderRadius: Radii.card, border: pal.black ? Border.all(color: pal.line) : null),
        child: ClipRRect(
          borderRadius: Radii.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              AnimatedSize(
                duration: m.base,
                curve: m.settle,
                alignment: AlignmentDirectional.topStart,
                child: open
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(height: 1, color: pal.dark ? pal.line : pal.bg),
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.sm, Space.md, Space.sm + 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [for (final s in p.steps) _StepRow(step: s, live: widget.live)],
                            ),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final PlanStep step;
  final bool live;
  const _StepRow({required this.step, required this.live});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final dir = Directionality.of(context);
    final s = step;
    final Widget mark = switch (s.status) {
      PlanStatus.inProgress when live && !m.reduced => SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 1.8, color: pal.accent),
      ),
      PlanStatus.inProgress => Icon(Icons.timelapse_rounded, size: 16, color: pal.accent),
      PlanStatus.pending => Icon(Icons.radio_button_unchecked_rounded, size: 16, color: pal.muted),
      PlanStatus.done => Icon(Icons.check_circle_rounded, size: 16, color: pal.success),
      PlanStatus.failed => Icon(Icons.cancel_rounded, size: 16, color: pal.error),
      PlanStatus.skipped => Icon(Icons.remove_circle_outline_rounded, size: 16, color: pal.muted),
      PlanStatus.stopped => Icon(Icons.stop_circle_outlined, size: 16, color: pal.warning),
    };
    final status = l.planStepStatus(s.status.wire);
    final faded = s.status == PlanStatus.skipped;
    return Semantics(
      label: s.note == null ? '${s.title}, $status' : '${s.title}, $status. ${s.note}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: SizedBox(width: 18, child: Center(child: mark)),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.title,
                    textDirection: dirOf(s.title, dir),
                    style: TextStyle(
                      color: faded ? pal.muted : pal.text,
                      fontSize: 14.5,
                      height: 1.5,
                      decoration: faded ? TextDecoration.lineThrough : null,
                      fontWeight: s.status == PlanStatus.inProgress ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  if (s.note != null)
                    Text(
                      s.note!,
                      textDirection: dirOf(s.note!, dir),
                      style: TextStyle(color: pal.muted, fontSize: TypeScale.caption, height: 1.45),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
