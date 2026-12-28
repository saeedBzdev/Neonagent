import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/file_diff.dart';
import '../core/llm.dart' show CancelToken;
import '../core/models.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show toolIcon, toolTitle;
import 'diff_view.dart';
import 'motion.dart';
import 'theme.dart';
import 'tokens.dart';

/// What a tool call will do, exactly as it will run: the command for
/// `shell`, host and command for `ssh_run`, otherwise the arguments as
/// pretty-printed JSON. Never truncated, except that with [withDiff] (a
/// file write whose change is shown as a diff) the text is given by size.
String describeCall(ToolCallRec c, {bool withDiff = false}) {
  final a = c.argMap;
  String str(String k) => a[k] is String ? a[k] as String : (a[k] == null ? '' : jsonEncode(a[k]));
  if (c.name == 'shell' && a['command'] != null) return '\$ ${str('command')}';
  if (c.name == 'ssh_run' && a['command'] != null) return '${str('host')}\n\$ ${str('command')}';
  if (a.isEmpty) return c.args.trim().isEmpty ? '{}' : c.args;
  // A file write's text is shown as a diff below; here only its size.
  if (withDiff && a['content'] is String) {
    return const JsonEncoder.withIndent('  ').convert({...a, 'content': '<${(a['content'] as String).length} chars>'});
  }
  return const JsonEncoder.withIndent('  ').convert(a);
}

/// Asks the user to allow one tool call, showing the exact arguments (LTR,
/// selectable). A bottom sheet instead of a dialog:
/// the keyboard is dismissed first so the sheet takes its place, dismissing
/// the sheet (swipe down, back, scrim) counts as "deny", and for sensitive
/// tools the Allow button arms only after a short delay so a stray tap
/// cannot approve it. "In this chat" and "Always" are offered only for tools
/// that do not [needsFreshConsent]. When [cancel] fires (the user pressed
/// Stop) an open sheet closes as a denial.
enum PermissionAnswer { deny, once, chat, always }

/// [diff], for a file write, is the change it will make (shown as a diff).
Future<PermissionAnswer> askPermission(BuildContext context, ToolCallRec call, {CancelToken? cancel, FileDiff? diff}) async {
  if (cancel?.isCancelled ?? false) return PermissionAnswer.deny;
  FocusManager.instance.primaryFocus?.unfocus();
  // A browser click that may submit, pay or send is treated like a risky tool (delayed Allow).
  final high = isHighRisk(call.name) || call.name == 'browser_submit';
  final fresh = needsFreshConsent(call.name);
  Route<dynamic>? route;
  var open = true;
  cancel?.onCancel(() {
    final r = route;
    if (!open || r == null || !r.isActive) return;
    final nav = r.navigator;
    if (nav == null) return;
    if (r.isCurrent) {
      nav.pop(PermissionAnswer.deny);
    } else {
      nav.removeRoute(r);
    }
  });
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
    builder: (ctx) {
      route = ModalRoute.of(ctx);
      return PermissionSheet(call: call, highRisk: high, allowRemember: !fresh, diff: diff);
    },
  );
  open = false;
  if (cancel?.isCancelled ?? false) return PermissionAnswer.deny;
  final a = r ?? PermissionAnswer.deny;
  // Defensive: never hand back a remembered answer for a fresh-consent tool.
  if (fresh && (a == PermissionAnswer.chat || a == PermissionAnswer.always)) return PermissionAnswer.once;
  return a;
}

class PermissionSheet extends StatefulWidget {
  final ToolCallRec call;
  final bool highRisk;

  /// Offer "Allow in this chat" and "Always allow" (low-risk tools only).
  final bool allowRemember;

  /// What a file write will change, shown under the arguments.
  final FileDiff? diff;
  const PermissionSheet({super.key, required this.call, required this.highRisk, this.allowRemember = false, this.diff});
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
    final risk = c.name.startsWith('mcp__')
        ? l.riskMcp
        : (c.name == 'browser_submit' ? l.riskBrowserSubmit : (widget.highRisk ? l.riskHigh : l.riskNormal));
    final url = c.argMap['url'];
    final host = url is String ? Uri.tryParse(url.trim())?.host ?? '' : '';
    Widget row(String label, String value, {bool ltr = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: pal.muted, fontSize: 14, height: 1.45)),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              textDirection: ltr ? TextDirection.ltr : null,
              style: TextStyle(color: pal.text, fontSize: 14.5, fontWeight: FontWeight.w500, height: 1.45),
            ),
          ),
        ],
      ),
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _ToolMark(icon: toolIcon(c.name), color: tone),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                l.confirmTitle(toolTitle(l, c.name)),
                style: Theme.of(context).textTheme.titleLarge!.copyWith(color: pal.text, height: 1.35),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        // Sensitive steps (payments, sending, risky tools) say so in a calm
        // callout; everything else gets one muted line.
        if (widget.highRisk)
          Container(
            key: const ValueKey('perm-risk-callout'),
            padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.md, Space.lg, Space.md),
            decoration: BoxDecoration(
              color: pal.warning.withValues(alpha: pal.dark ? .14 : .1),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 18, color: pal.warning),
                const SizedBox(width: Space.sm + 2),
                Expanded(child: Text(risk, style: TextStyle(color: pal.text, fontSize: 14, height: 1.55))),
              ],
            ),
          )
        else
          Text(risk, style: TextStyle(color: pal.muted, fontSize: 14, height: 1.55)),
        const SizedBox(height: Space.lg),
        // Summary: what it is and where, as grouped rows.
        DecoratedBox(
          decoration: BoxDecoration(
            color: pal.dark ? pal.surfaceHigh : pal.surface,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Column(
            children: [
              row(l.permAction, toolTitle(l, c.name)),
              if (host.isNotEmpty) ...[
                Divider(height: 1, indent: Space.lg, endIndent: Space.lg, color: pal.dark ? pal.line : pal.bg),
                row(l.permSite, host, ltr: true),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Text(l.permDetails, style: TextStyle(color: pal.muted, fontSize: TypeScale.caption)),
        const SizedBox(height: Space.sm),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * (widget.diff == null ? .35 : .15)),
          child: Container(
            key: const ValueKey('perm-args'),
            decoration: BoxDecoration(color: pal.dark ? pal.surfaceHigh : pal.surface, borderRadius: BorderRadius.circular(Radii.sm)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                describeCall(c, withDiff: widget.diff != null),
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                style: TextStyle(color: pal.text, fontFamily: 'monospace', fontSize: 13, height: 1.45),
              ),
            ),
          ),
        ),
        if (widget.diff != null) ...[
          const SizedBox(height: 12),
          Text(l.diffTitle, style: TextStyle(color: pal.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          DiffView(diff: widget.diff!, maxHeight: MediaQuery.sizeOf(context).height * .3),
        ],
        const SizedBox(height: Space.xl),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const ValueKey('perm-deny'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: pal.dark ? pal.surfaceHigh : pal.surface,
                  foregroundColor: pal.text,
                ),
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
                  Haptics.confirm();
                  Navigator.pop(context, PermissionAnswer.once);
                },
              ),
            ),
          ],
        ),
        if (widget.allowRemember) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: pal.accent),
                  onPressed: armed
                      ? () {
                          Haptics.send();
                          Navigator.pop(context, PermissionAnswer.chat);
                        }
                      : null,
                  child: Text(l.allowInChat, textAlign: TextAlign.center),
                ),
              ),
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: pal.accent),
                  onPressed: armed
                      ? () {
                          Haptics.send();
                          Navigator.pop(context, PermissionAnswer.always);
                        }
                      : null,
                  child: Text(l.allowAlways, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            l.permAskEveryTime,
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.5),
          ),
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      // With a diff the sheet can be taller than a small screen: let it scroll.
      child: widget.diff == null ? content : SingleChildScrollView(child: content),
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
                        style: TextStyle(color: armed ? pal.onAccent : pal.muted, fontWeight: FontWeight.w500, fontFamily: 'Vazirmatn', fontSize: 15),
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
      curve: m.spring,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.scale(scale: .9 + .1 * v, child: child),
      ),
      child: IconTile(icon, size: 44, color: color, background: color.withValues(alpha: .12)),
    );
  }
}
