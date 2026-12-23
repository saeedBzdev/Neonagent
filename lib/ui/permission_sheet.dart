import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show toolIcon, toolTitle;
import 'motion.dart';
import 'theme.dart';

/// Tools that can change state on the phone or a server.
bool isHighRisk(String tool) =>
    tool == 'shell' ||
    tool == 'ssh_run' ||
    tool == 'file_write' ||
    tool == 'clipboard_write' ||
    (tool.startsWith('phone_') && tool != 'phone_read_screen');

/// Asks the user to allow one tool call. Only the tool's name and risk are
/// shown; the raw arguments stay behind the scenes. A bottom sheet instead of a dialog:
/// the keyboard is dismissed first so the sheet takes its place, dismissing
/// the sheet (swipe down, back, scrim) counts as "deny", and for sensitive
/// tools the Allow button arms only after a short delay so a stray tap
/// cannot approve it.
enum PermissionAnswer { deny, once, always }

Future<PermissionAnswer> askPermission(BuildContext context, ToolCallRec call) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final high = isHighRisk(call.name);
  if (high) {
    Haptics.warn();
  } else {
    Haptics.tap();
  }
  final r = await showModalBottomSheet<PermissionAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PermissionSheet(call: call, highRisk: high),
  );
  return r ?? PermissionAnswer.deny;
}

class PermissionSheet extends StatefulWidget {
  final ToolCallRec call;
  final bool highRisk;
  const PermissionSheet({super.key, required this.call, required this.highRisk});
  @override
  State<PermissionSheet> createState() => _PermissionSheetState();
}

class _PermissionSheetState extends State<PermissionSheet> {
  static const armDelay = Duration(milliseconds: 700);
  bool armed = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.highRisk) {
      _t = Timer(armDelay, () {
        if (mounted) setState(() => armed = true);
      });
    } else {
      armed = true;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final c = widget.call;
    final tone = widget.highRisk ? pal.warning : pal.accent;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _ToolMark(icon: toolIcon(c.name), color: tone),
          ),
          const SizedBox(height: 16),
          Text(
            l.confirmTitle(toolTitle(l, c.name)),
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.text, fontSize: 20, fontWeight: FontWeight.w500, height: 1.45),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.highRisk ? Icons.warning_amber_rounded : Icons.visibility_outlined,
                size: 16,
                color: widget.highRisk ? pal.warning : pal.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.highRisk ? l.riskHigh : l.riskNormal,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: widget.highRisk ? pal.warning : pal.muted, fontSize: 13.5, height: 1.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    Haptics.tap();
                    Navigator.pop(context, PermissionAnswer.deny);
                  },
                  child: Text(l.deny),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ArmingButton(
                  label: l.allowOnce,
                  armed: armed,
                  delay: m.reduced ? Duration.zero : armDelay,
                  onPressed: () {
                    Haptics.send();
                    Navigator.pop(context, PermissionAnswer.once);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: pal.accent),
            onPressed: armed
                ? () {
                    Haptics.send();
                    Navigator.pop(context, PermissionAnswer.always);
                  }
                : null,
            child: Text(l.allowAlways),
          ),
        ],
      ),
    );
  }
}

/// Filled pill. While a sensitive tool's Allow is arming it sits in its
/// quiet disabled look and a thin line fills along its bottom edge; once
/// armed it turns into the solid accent button.
class _ArmingButton extends StatelessWidget {
  final String label;
  final bool armed;
  final Duration delay;
  final VoidCallback onPressed;
  const _ArmingButton({required this.label, required this.armed, required this.delay, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = Motion.of(context);
    return Semantics(
      button: true,
      enabled: armed,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: AnimatedContainer(
          duration: m.fast,
          height: 52,
          color: armed ? pal.accent : pal.surfaceHigh,
          child: Stack(
            children: [
              if (!armed)
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  bottom: 0,
                  height: 3,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: delay,
                    builder: (context, v, _) => FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: v,
                      child: ColoredBox(color: pal.accent),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: armed ? onPressed : null,
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: armed ? pal.onAccent : pal.muted,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Vazirmatn',
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tool's icon on a soft tinted disc; it settles in once (scale + fade),
/// static when reduced motion is on.
class _ToolMark extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _ToolMark({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final m = Motion.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: m.reduced ? 1 : 0, end: 1),
      duration: m.reduced ? Duration.zero : const Duration(milliseconds: 420),
      curve: Curves.easeOutQuart,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.scale(scale: .9 + .1 * v, child: child),
      ),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: .12)),
        child: Icon(icon, color: color, size: 26),
      ),
    );
  }
}
