import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../l10n/app_localizations.dart';
import 'attachments.dart';
import 'motion.dart';
import 'theme.dart';

/// Chat composer: a pill input that lights up with a soft cyan→purple glow
/// while focused (breathing slowly unless reduced motion is on), and a
/// send button that morphs into a stop button while the agent runs.
/// Send is disabled for empty input and while running (no double submits).
/// An attach button opens the picker; picked files show as removable
/// thumbnails/chips above the input, and a message may be files only.
class Composer extends StatefulWidget {
  final TextEditingController controller;
  final bool running;
  final VoidCallback onSend, onStop;
  final VoidCallback? onAttach;
  final List<Attachment> attachments;
  final ValueChanged<Attachment>? onRemoveAttachment;
  final String workspace;
  const Composer({
    super.key,
    required this.controller,
    required this.running,
    required this.onSend,
    required this.onStop,
    this.onAttach,
    this.attachments = const [],
    this.onRemoveAttachment,
    this.workspace = '',
  });
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onText);
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.dispose();
    _breath.dispose();
    super.dispose();
  }

  void _onText() {
    final h = widget.controller.text.trim().isNotEmpty;
    if (h != _hasText) setState(() => _hasText = h);
  }

  void _onFocus() {
    if (_focus.hasFocus && !Motion.of(context).reduced) {
      _breath.repeat(reverse: true);
    } else {
      _breath.stop();
      _breath.value = 0;
    }
    setState(() {});
  }

  bool get _canSend => _hasText || widget.attachments.isNotEmpty;

  void _send() {
    if (!_canSend || widget.running) return;
    Haptics.send();
    widget.onSend();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final focused = _focus.hasFocus;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: AnimatedBuilder(
          animation: _breath,
          builder: (context, child) {
            final b = Curves.easeInOut.transform(_breath.value);
            return AnimatedContainer(
              duration: m.base,
              curve: m.settle,
              padding: const EdgeInsets.all(1.4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: focused ? const LinearGradient(colors: [Neon.cyan, Neon.purple]) : LinearGradient(colors: [pal.line, pal.line]),
                boxShadow: [
                  if (focused)
                    BoxShadow(
                      color: Neon.cyan.withValues(alpha: .16 + .14 * b),
                      blurRadius: 16 + 10 * b,
                      spreadRadius: .5,
                    ),
                ],
              ),
              child: child,
            );
          },
          child: Container(
            decoration: BoxDecoration(color: pal.card, borderRadius: BorderRadius.circular(27)),
            padding: EdgeInsetsDirectional.fromSTEB(widget.onAttach == null ? 16 : 4, 4, 5, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.attachments.isNotEmpty)
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsetsDirectional.only(start: 8, top: 6, end: 8),
                      itemCount: widget.attachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final a = widget.attachments[i];
                        return AttachmentThumb(
                          key: ValueKey(a.path),
                          attachment: a,
                          workspace: widget.workspace,
                          size: 60,
                          onRemove: widget.onRemoveAttachment == null ? null : () => widget.onRemoveAttachment!(a),
                        );
                      },
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.onAttach != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: IconButton(
                          tooltip: l.attach,
                          onPressed: widget.running ? null : widget.onAttach,
                          icon: Icon(Icons.add_photo_alternate_outlined, color: pal.muted),
                        ),
                      ),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 6,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(color: pal.text, fontSize: 15, height: 1.5),
                        decoration: InputDecoration(
                          hintText: l.inputHint,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: _SendStopButton(
                        running: widget.running,
                        enabled: _canSend,
                        sendLabel: l.send,
                        stopLabel: l.stop,
                        onSend: _send,
                        onStop: () {
                          Haptics.stop();
                          widget.onStop();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SendStopButton extends StatelessWidget {
  final bool running, enabled;
  final String sendLabel, stopLabel;
  final VoidCallback onSend, onStop;
  const _SendStopButton({
    required this.running,
    required this.enabled,
    required this.sendLabel,
    required this.stopLabel,
    required this.onSend,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = Motion.of(context);
    final Widget child;
    if (running) {
      child = Tooltip(
        key: const ValueKey('stop'),
        message: stopLabel,
        child: Semantics(
          button: true,
          label: stopLabel,
          child: InkResponse(
            onTap: onStop,
            radius: 26,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!m.reduced)
                    SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 2, color: pal.accent))
                  else
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: pal.accent, width: 2),
                      ),
                    ),
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(color: pal.text, borderRadius: BorderRadius.circular(3)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      child = Tooltip(
        key: const ValueKey('send'),
        message: sendLabel,
        child: Semantics(
          button: true,
          enabled: enabled,
          label: sendLabel,
          child: AnimatedContainer(
            duration: m.fast,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: enabled ? const LinearGradient(colors: [Neon.cyan, Neon.purple]) : null,
              color: enabled ? null : pal.line,
            ),
            child: InkResponse(
              onTap: enabled ? onSend : null,
              radius: 26,
              // Upward arrow: direction-neutral, so it reads the same in RTL and LTR.
              child: Icon(Icons.arrow_upward_rounded, size: 22, color: enabled ? pal.onAccent : pal.muted),
            ),
          ),
        ),
      );
    }
    return AnimatedSwitcher(
      duration: m.base,
      switchInCurve: m.spring,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(a), child: c),
      ),
      child: child,
    );
  }
}
