import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show prettyJson, toolIcon;
import 'motion.dart';
import 'theme.dart';

/// Tools that can change state on the phone or a server.
bool isHighRisk(String tool) =>
    tool == 'shell' ||
    tool == 'ssh_run' ||
    tool == 'file_write' ||
    tool == 'clipboard_write' ||
    (tool.startsWith('phone_') && tool != 'phone_read_screen');

/// Asks the user to allow one tool call. A bottom sheet instead of a dialog:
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
    backgroundColor: context.pal.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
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
    final risk = widget.highRisk ? Neon.orange : Neon.green;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _GlowIcon(icon: toolIcon(c.name), color: widget.highRisk ? Neon.orange : pal.accent),
          ),
          const SizedBox(height: 14),
          Text(
            l.confirmTitle(l.toolLabel(c.name)),
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.text, fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: risk.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: risk.withValues(alpha: .4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.highRisk ? Icons.warning_amber_rounded : Icons.visibility_outlined, size: 14, color: risk),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(widget.highRisk ? l.riskHigh : l.riskNormal, style: TextStyle(color: risk, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(l.confirmBody, style: TextStyle(color: pal.muted, fontSize: 13)),
          const SizedBox(height: 8),
          Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .3),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: pal.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: pal.line),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                prettyJson(c.args),
                textDirection: TextDirection.ltr, // JSON
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Vazirmatn'],
                  fontSize: 12.5,
                  color: pal.text,
                  height: 1.45,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    side: BorderSide(color: pal.line),
                    foregroundColor: pal.text,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () {
                    Haptics.tap();
                    Navigator.pop(context, PermissionAnswer.deny);
                  },
                  child: Text(l.deny, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ArmingButton(
                  label: l.allowOnce,
                  armed: armed,
                  delay: m.reduced ? Duration.zero : armDelay,
                  color: widget.highRisk ? Neon.orange : pal.accent,
                  onPressed: () {
                    Haptics.send();
                    Navigator.pop(context, PermissionAnswer.once);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: widget.highRisk ? Neon.orange : pal.accent,
            ),
            onPressed: armed
                ? () {
                    Haptics.send();
                    Navigator.pop(context, PermissionAnswer.always);
                  }
                : null,
            child: Text(l.allowAlways, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// Filled button that shows its arming progress as a fill sweeping across it.
class _ArmingButton extends StatelessWidget {
  final String label;
  final bool armed;
  final Duration delay;
  final Color color;
  final VoidCallback onPressed;
  const _ArmingButton({required this.label, required this.armed, required this.delay, required this.color, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: armed,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(child: Container(color: color.withValues(alpha: .25))),
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: armed ? 1 : 0, end: 1),
                duration: armed ? Duration.zero : delay,
                builder: (context, v, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: armed ? 1 : v,
                  child: Container(color: color),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: armed ? onPressed : null,
                child: SizedBox(
                  height: 50,
                  child: Center(
                    child: Text(
                      label,
                      style: const TextStyle(color: Color(0xFF041018), fontWeight: FontWeight.w800, fontFamily: 'Vazirmatn', fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tool icon with one soft glow pulse on appear (static when reduced motion).
class _GlowIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _GlowIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    final m = Motion.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: m.reduced ? 1 : 0, end: 1),
      duration: m.reduced ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final pulse = m.reduced ? 0.0 : (1 - (2 * v - 1).abs()); // 0 → 1 → 0
        return Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: .14),
            border: Border.all(color: color.withValues(alpha: .5)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .18 + .25 * pulse),
                blurRadius: 18 + 18 * pulse,
                spreadRadius: 2 * pulse,
              ),
            ],
          ),
          child: Icon(icon, color: color, size: 30),
        );
      },
    );
  }
}
