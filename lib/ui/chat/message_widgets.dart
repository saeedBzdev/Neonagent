/// Message rendering: user bubble, assistant block, reasoning, error box, typing dots.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/llm/api_errors.dart' show kContextTooLongError;
import '../../core/llm/neon_auto.dart' show AutoBlock, kAutoNoneError, parseAutoNone;
import '../../core/llm/neon_free.dart';
import '../../core/models.dart';
import '../../core/plan.dart';
import '../../core/voice.dart';
import '../../l10n/app_localizations.dart';
import '../artifact_view.dart';
import '../attachments.dart';
import '../error_text.dart';
import '../markdown_extras.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import '../voice_widgets.dart';
import 'chat_text.dart';
import 'plan_card.dart';
import 'tool_card.dart';
import 'usage_view.dart';

// --------------------------------------------------------------------------- messages

class UserBubble extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  final bool first;
  final VoidCallback? onEdit;

  /// Export this message (offered in the long-press text menu).
  final VoidCallback? onExport;
  const UserBubble({super.key, required this.msg, required this.workspace, this.first = false, this.onEdit, this.onExport});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final dir = Directionality.of(context);
    final maxW = MediaQuery.sizeOf(context).width.clamp(0, kContentWidth) * .8;
    return Padding(
      padding: EdgeInsets.only(top: first ? 12 : 28, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Attachments sit above the bubble, like photos in a messenger.
          if (msg.attachments.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: EdgeInsets.only(bottom: msg.content.isEmpty ? 0 : 8),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxW),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in msg.attachments) AttachmentThumb(attachment: a, workspace: workspace, size: a.isImage ? 120 : 52),
                    ],
                  ),
                ),
              ),
            ),
          if (msg.content.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Container(
                constraints: BoxConstraints(maxWidth: maxW),
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md - 1),
                decoration: BoxDecoration(
                  color: pal.userBubble,
                  // Softer "tail" corner on the sender's side (follows RTL / LTR).
                  borderRadius: const BorderRadiusDirectional.only(
                    topStart: Radius.circular(Radii.lg + 2),
                    topEnd: Radius.circular(Radii.lg + 2),
                    bottomStart: Radius.circular(Radii.lg + 2),
                    bottomEnd: Radius.circular(Space.sm - 2),
                  ),
                ),
                child: SelectableText(
                  msg.content,
                  contextMenuBuilder: onExport == null
                      ? _defaultEditableMenu
                      : (ctx, st) => AdaptiveTextSelectionToolbar.buttonItems(
                          anchors: st.contextMenuAnchors,
                          buttonItems: [
                            ...st.contextMenuButtonItems,
                            ContextMenuButtonItem(
                              label: L.of(ctx).exportMessage,
                              onPressed: () {
                                st.hideToolbar();
                                onExport!();
                              },
                            ),
                          ],
                        ),
                  textDirection: dirOf(msg.content, dir),
                  style: TextStyle(color: pal.text, fontSize: 15.5, height: 1.65),
                ),
              ),
            ),
          if (onEdit != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _SmallAction(tooltip: L.of(context).editMessage, icon: Icons.edit_outlined, onTap: onEdit!),
            ),
        ],
      ),
    );
  }
}

/// An assistant turn: plain text on the canvas (no bubble), calm tool cards,
/// and a small row of actions once it has finished.
class AssistantBlock extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  final bool streaming;
  final bool canRegenerate;
  final bool afterUser;
  final VoidCallback onRegenerate;

  /// Export this message (action row and long-press text menu).
  final VoidCallback? onExport;

  /// Read-aloud for the finished reply (null hides the action).
  final SpeechOutput? tts;

  /// Token / cost line for the turn this message ends (null hides it).
  final String? usageText;

  /// This message's plan belongs to the run that is going now.
  final bool planLive;

  /// Offered on a "prompt is too long" error: start a new chat / pick another model.
  final VoidCallback? onNewChat;
  final VoidCallback? onSwitchModel;
  const AssistantBlock({
    super.key,
    this.planLive = false,
    this.onNewChat,
    this.onSwitchModel,
    this.tts,
    this.usageText,
    required this.msg,
    required this.workspace,
    required this.streaming,
    required this.canRegenerate,
    required this.onRegenerate,
    this.afterUser = false,
    this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final dir = Directionality.of(context);
    // The plan card stands for the plan tool's calls: no card per update.
    final calls = [
      for (final t in msg.toolCalls)
        if (t.name != kPlanUpdateTool || t.status == ToolStatus.error) t,
    ];
    final empty = msg.content.isEmpty && calls.isEmpty && msg.plan == null && msg.error == null;
    final working = streaming && msg.error == null && !msg.toolCalls.any((t) => t.status == ToolStatus.running);
    return Padding(
      padding: EdgeInsets.only(top: afterUser ? 18 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (msg.plan != null && msg.plan!.steps.isNotEmpty) PlanCard(key: ValueKey('plan-${msg.id}'), plan: msg.plan!, live: planLive),
          if (msg.reasoning.isNotEmpty) _Reasoning(text: msg.reasoning),
          for (final t in calls)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: ToolCard(call: t, workspace: workspace),
            ),
          if (msg.content.isNotEmpty)
            Directionality(
              textDirection: dirOf(msg.content, dir),
              child: SelectionArea(
                contextMenuBuilder: onExport == null
                    ? _defaultSelectableMenu
                    : (ctx, st) => AdaptiveTextSelectionToolbar.buttonItems(
                        anchors: st.contextMenuAnchors,
                        buttonItems: [
                          ...st.contextMenuButtonItems,
                          ContextMenuButtonItem(
                            label: L.of(ctx).exportMessage,
                            onPressed: () {
                              st.hideToolbar();
                              onExport!();
                            },
                          ),
                        ],
                      ),
                child: AssistantMarkdown(data: msg.content, workspace: workspace),
              ),
            ),
          if (!streaming && msg.kbRefs.isNotEmpty) KbRefChips(files: msg.kbRefs),
          for (final a in msg.artifacts)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: ArtifactCard(key: ValueKey('art-$a'), path: a, workspace: workspace),
            ),
          if (working)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: EdgeInsets.only(top: empty ? 4 : 10),
                child: _TypingDots(label: msg.provider == null ? l.writing : '${msg.provider} · ${l.writing}'),
              ),
            ),
          if (msg.error != null && msg.error!.startsWith(kFreeLimitError))
            FreeLimitBox(
              key: ValueKey('free-limit-${msg.id}'),
              error: msg.error!,
              onRetry: canRegenerate ? onRegenerate : null,
              onOwnApi: onSwitchModel,
            )
          else if (msg.error != null)
            _ErrorBox(error: msg.error!, onNewChat: onNewChat, onSwitchModel: onSwitchModel),
          if (!streaming && (msg.content.isNotEmpty || msg.error != null || msg.artifacts.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  if (msg.content.isNotEmpty)
                    _SmallAction(
                      tooltip: l.copy,
                      icon: Icons.content_copy_rounded,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: msg.content));
                        Haptics.tap();
                        showToast(context, Icons.check_circle_outline, l.copied);
                      },
                    ),
                  if (tts != null && msg.content.trim().isNotEmpty) ReadAloudButton(tts: tts!, messageId: msg.id, text: msg.content),
                  if (canRegenerate) _SmallAction(tooltip: l.regenerate, icon: Icons.refresh_rounded, onTap: onRegenerate),
                  if (onExport != null) _SmallAction(tooltip: l.exportMessage, icon: Icons.ios_share_rounded, onTap: onExport!),
                  const Spacer(),
                  if (msg.provider != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Semantics(
                        label: l.neonAutoAnsweredBy(msg.provider!),
                        excludeSemantics: msg.viaAuto,
                        child: Container(
                          key: msg.viaAuto ? ValueKey('auto-chip-${msg.id}') : null,
                          margin: const EdgeInsetsDirectional.only(end: Space.xs),
                          padding: const EdgeInsets.symmetric(horizontal: Space.sm + 2, vertical: 3),
                          decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(Radii.pill)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(msg.viaAuto ? Icons.alt_route_rounded : Icons.auto_awesome_rounded, size: 12, color: pal.accent),
                              const SizedBox(width: Space.xs + 1),
                              Flexible(
                                child: Text(
                                  msg.viaAuto ? '${l.neonAutoName} · ${msg.provider!}' : msg.provider!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: pal.muted, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (!streaming && msg.viaAuto && msg.autoSwitched && msg.provider != null)
            AutoNote(key: ValueKey('auto-switched-${msg.id}'), icon: Icons.swap_horiz_rounded, text: l.neonAutoSwitched(msg.provider!)),
          if (!streaming)
            for (final k in msg.keysOff) AutoNote(icon: Icons.key_off_rounded, text: l.neonAutoKeyOffNote(k), warn: true),
          if (!streaming && usageText != null) UsageLine(text: usageText!),
        ],
      ),
    );
  }
}

/// A subtle one-line note under a Neon Auto reply ("switched to …", a refused key).
class AutoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool warn;
  const AutoNote({super.key, required this.icon, required this.text, this.warn = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final color = warn ? pal.warning : pal.muted;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: Space.xs, end: Space.xs),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: Space.xs + 2),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 12, height: 1.5))),
        ],
      ),
    );
  }
}

/// The text for a Neon Auto "no provider can serve this" error.
String autoNoneText(L l, String error, {DateTime? now}) {
  final a = parseAutoNone(error);
  if (a == null) return error;
  switch (a.block) {
    case AutoBlock.tools:
      return l.autoNoneTools;
    case AutoBlock.vision:
      return l.autoNoneVision;
    case AutoBlock.private:
      return l.autoNonePrivate;
    case AutoBlock.none:
      return l.autoNoneOff;
    case AutoBlock.busy:
      final at = a.retryAt;
      if (at == null) return l.autoNoneBusyLong;
      final mins = (at.difference(now ?? DateTime.now()).inSeconds / 60).ceil();
      if (mins > 180) return l.autoNoneBusyLong;
      return l.autoNoneBusy(mins < 1 ? 1 : mins);
  }
}

/// Small chips naming the knowledge-base files given to the model for a reply.
class KbRefChips extends StatelessWidget {
  final List<String> files;
  const KbRefChips({super.key, required this.files});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Semantics(
        label: L.of(context).kbReferenced,
        child: Wrap(
          key: const ValueKey('kb-ref-chips'),
          spacing: Space.xs + 2,
          runSpacing: Space.xs + 2,
          children: [
            for (final f in files)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm + 2, vertical: 3),
                decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.menu_book_outlined, size: 12, color: pal.accent),
                    const SizedBox(width: Space.xs + 1),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        f,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: pal.muted, fontSize: 12),
                      ),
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

Widget _defaultEditableMenu(BuildContext context, EditableTextState st) => AdaptiveTextSelectionToolbar.editableText(editableTextState: st);
Widget _defaultSelectableMenu(BuildContext context, SelectableRegionState st) =>
    AdaptiveTextSelectionToolbar.selectableRegion(selectableRegionState: st);

class _SmallAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  const _SmallAction({required this.tooltip, required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    // Keeps a 48 dp target while the glyph stays small.
    style: IconButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: context.pal.muted),
    icon: Icon(icon, size: 18),
    onPressed: onTap,
  );
}

class _ErrorBox extends StatelessWidget {
  final String error;
  final VoidCallback? onNewChat;
  final VoidCallback? onSwitchModel;
  const _ErrorBox({required this.error, this.onNewChat, this.onSwitchModel});
  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final text = switch (error) {
      _ when error.startsWith(kFreeTooLongError) => '${l.freeTooLong}\n\n${error.substring(kFreeTooLongError.length).trim()}'.trim(),
      _ when error.startsWith(kContextTooLongError) =>
        '${l.contextTooLong}\n\n${error.substring(kContextTooLongError.length).trim()}'.trim(),
      _ when error.startsWith('no-vision') => '${l.noVision}\n\n${error.substring('no-vision'.length).trim()}'.trim(),
      'stopped' => l.stopped,
      'max-steps' => l.maxStepsReached,
      'no-providers' => l.noProviderTitle,
      _ when error.startsWith(kAutoNoneError) => autoNoneText(l, error),
      _ => '${l.errorPrefix}\n$error',
    };
    final soft = error == 'stopped';
    final freeTooLong = error.startsWith(kFreeTooLongError);
    final autoNone = error.startsWith(kAutoNoneError);
    final tooLong = error.startsWith(kContextTooLongError) || freeTooLong;
    if (soft) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Icon(Icons.stop_circle_outlined, color: pal.muted, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text, style: TextStyle(color: pal.muted, fontSize: 13)),
            ),
          ],
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: pal.error.withValues(alpha: pal.dark ? .12 : .07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.error_outline_rounded, color: pal.error, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ErrorDetailText(
                  text,
                  key: ValueKey(text),
                  collapsedLines: 14,
                  style: TextStyle(color: pal.text, fontSize: 14, height: 1.6),
                ),
                if (autoNone && onSwitchModel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: OutlinedButton.icon(
                      key: const ValueKey('auto-none-add-key'),
                      onPressed: onSwitchModel,
                      icon: const Icon(Icons.key_rounded, size: 18),
                      label: Text(l.neonAutoAddKey),
                    ),
                  ),
                if (tooLong && (onNewChat != null || onSwitchModel != null))
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (onNewChat != null)
                        FilledButton.icon(
                          key: const ValueKey('ctx-new-chat'),
                          onPressed: onNewChat,
                          icon: const Icon(Icons.add_comment_outlined, size: 18),
                          label: Text(l.newChat),
                        ),
                      if (onSwitchModel != null)
                        OutlinedButton.icon(
                          key: const ValueKey('ctx-switch-model'),
                          onPressed: onSwitchModel,
                          icon: Icon(freeTooLong ? Icons.key_rounded : Icons.swap_horiz_rounded, size: 18),
                          label: Text(freeTooLong ? l.useOwnApi : l.switchModel),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Reasoning extends StatefulWidget {
  final String text;
  const _Reasoning({required this.text});
  @override
  State<_Reasoning> createState() => _ReasoningState();
}

class _ReasoningState extends State<_Reasoning> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => open = !open),
            borderRadius: BorderRadius.circular(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 10, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.psychology_outlined, size: 18, color: pal.muted),
                    const SizedBox(width: 8),
                    Text(L.of(context).thinking, style: TextStyle(color: pal.muted, fontSize: 13.5)),
                    const SizedBox(width: 2),
                    Icon(open ? Icons.expand_less : Icons.expand_more, size: 18, color: pal.muted),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(16)),
              child: Text(
                widget.text,
                textDirection: dirOf(widget.text, Directionality.of(context)),
                style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Writing…" under a streaming reply: three small dots that wave in
/// sequence (static when reduced motion is on), no container.
class _TypingDots extends StatefulWidget {
  final String label;
  const _TypingDots({required this.label});
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: c,
          builder: (_, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Builder(
                  builder: (_) {
                    final t = ((c.value - i * .18) % 1.0);
                    final up = t < .5 ? Curves.easeOut.transform(t * 2) : Curves.easeIn.transform((1 - t) * 2);
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: pal.accent.withValues(alpha: .35 + .65 * up),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: pal.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

/// Neon Free said "one reply every 45 seconds": a live countdown, then
/// "Try again" (or an automatic retry when the user asked for one), and a
/// way to add their own API.
class FreeLimitBox extends StatefulWidget {
  final String error;
  final VoidCallback? onRetry;
  final VoidCallback? onOwnApi;

  /// The clock (tests inject one).
  final DateTime Function() now;
  const FreeLimitBox({super.key, required this.error, this.onRetry, this.onOwnApi, this.now = DateTime.now});

  @override
  State<FreeLimitBox> createState() => _FreeLimitBoxState();
}

class _FreeLimitBoxState extends State<FreeLimitBox> {
  Timer? _tick;
  bool _auto = false;
  bool _fired = false;

  DateTime get _at => freeLimitRetryAt(widget.error) ?? widget.now();
  int get _left => secondsLeft(_at, widget.now());

  @override
  void initState() {
    super.initState();
    if (_left > 0) _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    if (!mounted) return;
    setState(() {});
    if (_left > 0) return;
    _tick?.cancel();
    _tick = null;
    if (_auto && !_fired && widget.onRetry != null) {
      _fired = true;
      widget.onRetry!();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final left = _left;
    final retry = widget.onRetry;
    return Padding(
      key: const ValueKey('free-limit-box'),
      padding: const EdgeInsets.only(top: 8),
      // Its own Material: the switch tile paints its ink on it.
      child: Material(
        color: pal.accentSoft,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.hourglass_top_rounded, color: pal.accent, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        left > 0 ? l.freeLimitWait(left) : l.freeLimitReady,
                        style: TextStyle(color: pal.text, fontSize: 14, height: 1.6),
                      ),
                    ),
                  ),
                ],
              ),
              if (retry != null && left > 0)
                SwitchListTile(
                  key: const ValueKey('free-limit-auto'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(l.freeLimitAutoRetry, style: const TextStyle(fontSize: 13.5)),
                  value: _auto,
                  onChanged: (v) => setState(() => _auto = v),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (retry != null)
                    FilledButton.icon(
                      key: const ValueKey('free-limit-retry'),
                      onPressed: left > 0 ? null : retry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(left > 0 ? l.freeLimitRetryIn(left) : l.retry),
                    ),
                  if (widget.onOwnApi != null)
                    OutlinedButton.icon(
                      key: const ValueKey('free-limit-own-api'),
                      onPressed: widget.onOwnApi,
                      icon: const Icon(Icons.key_rounded, size: 18),
                      label: Text(l.useOwnApi),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
