import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../l10n/app_localizations.dart';
import 'attachments.dart';
import 'motion.dart';
import 'theme.dart';
import 'tokens.dart';

/// Chat composer: a floating pill on the canvas (soft filled surface, no
/// border or glow) with an attach button, a growing text field and a send
/// button that becomes a stop button while the agent runs.
/// Send is disabled for empty input and while running (no double submits).
/// Picked files show as removable thumbnails/chips above the input, and a
/// message may be files only.
class Composer extends StatefulWidget {
  final TextEditingController controller;
  final bool running;
  final VoidCallback onSend, onStop;
  final VoidCallback? onAttach;
  final List<Attachment> attachments;
  final ValueChanged<Attachment>? onRemoveAttachment;
  final String workspace;

  /// Optional voice-input button, shown before send while nothing runs.
  final Widget? voiceButton;

  /// The input holds an edit of the last message; shows a small banner with cancel.
  final bool editing;
  final VoidCallback? onCancelEdit;
  const Composer({
    super.key,
    this.editing = false,
    this.onCancelEdit,
    required this.controller,
    required this.running,
    required this.onSend,
    required this.onStop,
    this.onAttach,
    this.attachments = const [],
    this.onRemoveAttachment,
    this.workspace = '',
    this.voiceButton,
  });
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _focus = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _focus.dispose();
    super.dispose();
  }

  void _onText() {
    final h = widget.controller.text.trim().isNotEmpty;
    if (h != _hasText) setState(() => _hasText = h);
  }

  bool get _canSend => _hasText || (!widget.editing && widget.attachments.isNotEmpty);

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
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: AnimatedSize(
          duration: m.reduced ? const Duration(milliseconds: 1) : m.base,
          curve: m.settle,
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: BorderRadius.circular(Radii.xl),
              // Dark: a hairline instead of the shadow, so the pill reads the same in both themes.
              border: pal.dark ? Border.all(color: pal.line) : null,
              boxShadow: [
                // Light only: a soft, offset shadow lifts the pill off the white page.
                if (!pal.dark) BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 16, offset: const Offset(0, 4)),
              ],
            ),
            padding: EdgeInsetsDirectional.fromSTEB(widget.onAttach == null ? 18 : 4, 4, 4, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.editing)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 0),
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 16, color: pal.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(l.editingMessage, style: TextStyle(color: pal.muted, fontSize: 13)),
                        ),
                        IconButton(
                          tooltip: l.cancel,
                          onPressed: widget.onCancelEdit,
                          style: IconButton.styleFrom(minimumSize: const Size(40, 40)),
                          icon: Icon(Icons.close_rounded, size: 18, color: pal.muted),
                        ),
                      ],
                    ),
                  ),
                if (widget.attachments.isNotEmpty && !widget.editing)
                  SizedBox(
                    height: 78,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsetsDirectional.only(start: 10, top: 8, end: 10),
                      itemCount: widget.attachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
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
                      // A visible, labelled attach button at the start edge (right in RTL).
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: IconButton(
                          tooltip: l.attach,
                          onPressed: widget.running || widget.editing ? null : widget.onAttach,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(40, 40),
                            backgroundColor: pal.dark ? pal.surfaceHigh : pal.bg,
                          ),
                          icon: Icon(Icons.add_rounded, color: pal.text, size: 24),
                        ),
                      ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        minLines: 1,
                        maxLines: 6,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(color: pal.text, fontSize: 16, height: 1.5),
                        decoration: InputDecoration(
                          hintText: l.inputHint,
                          hintStyle: TextStyle(color: pal.muted, fontSize: 16),
                          filled: false,
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    if (widget.voiceButton != null && !widget.running)
                      Padding(padding: const EdgeInsets.only(bottom: 2), child: widget.voiceButton!),
                    const SizedBox(width: 6),
                    _SendStopButton(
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
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: pal.text),
                  ),
                  if (!m.reduced)
                    SizedBox(
                      width: 46,
                      height: 46,
                      child: CircularProgressIndicator(strokeWidth: 1.6, color: pal.muted.withValues(alpha: .6)),
                    ),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(2.5)),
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
          child: InkResponse(
            onTap: enabled ? onSend : null,
            radius: 26,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: m.fast,
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: enabled ? pal.accent : pal.surfaceHigh),
                  // Upward arrow: direction-neutral, so it reads the same in RTL and LTR.
                  child: Icon(Icons.arrow_upward_rounded, size: 22, color: enabled ? pal.onAccent : pal.muted),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return AnimatedSwitcher(
      duration: m.base,
      switchInCurve: m.settle,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(a), child: c),
      ),
      child: child,
    );
  }
}
