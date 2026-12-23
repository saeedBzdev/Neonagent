import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/llm.dart' show kMaxImagesPerMessage;
import '../core/models.dart';
import '../l10n/app_localizations.dart';
import '../tools/image_tools.dart' show imagePathsIn;
import 'attachments.dart';
import 'composer.dart';
import 'markdown_style.dart';
import 'motion.dart';
import 'permission_sheet.dart';
import 'settings_page.dart';
import 'theme.dart';

TextDirection dirOf(String s, TextDirection fallback) {
  final t = s.trim();
  if (t.isEmpty) return fallback;
  return intl.Bidi.detectRtlDirectionality(t.length > 400 ? t.substring(0, 400) : t) ? TextDirection.rtl : TextDirection.ltr;
}

class ChatPage extends StatefulWidget {
  final AppState state;
  const ChatPage({super.key, required this.state});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  AppState get s => widget.state;
  int _lastLen = -1;

  @override
  void initState() {
    super.initState();
    s.gate.ask = _ask;
    s.addListener(_autoscroll);
  }

  @override
  void dispose() {
    s.removeListener(_autoscroll);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _autoscroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final near = pos.maxScrollExtent - pos.pixels < 220;
    final len = s.current?.messages.length ?? 0;
    if (near || len != _lastLen) {
      _lastLen = len;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  /// Tools the user already allowed in each chat: "Allow" covers that tool
  /// for the rest of the chat, so the agent does not ask again every step.
  final Map<String, Set<String>> _allowedInChat = {};

  Future<bool> _ask(ToolCallRec call) async {
    final chatId = s.currentId ?? '';
    final allowed = _allowedInChat.putIfAbsent(chatId, () => <String>{});
    if (allowed.contains(call.name)) return true;
    if (!mounted) return false;
    final a = await askPermission(context, call);
    if (a == PermissionAnswer.always) {
      s.settings.policies[call.name] = ToolPolicy.allow;
      s.saveSettings();
    }
    if (a != PermissionAnswer.deny) allowed.add(call.name);
    return a != PermissionAnswer.deny;
  }

  /// Files picked for the next message (already copied into the workspace).
  final List<Attachment> _pending = [];

  Future<void> _attach() async {
    final l = L.of(context);
    try {
      final r = await s.pickAttachments();
      if (!mounted) return;
      var limited = false;
      for (final a in r.files) {
        final images = _pending.where((x) => x.isImage).length;
        if (_pending.length >= kMaxAttachments || (a.isImage && images >= kMaxImagesPerMessage)) {
          limited = true;
          s.discardAttachment(a);
          continue;
        }
        _pending.add(a);
      }
      setState(() {});
      if (r.rejected.isNotEmpty) {
        showToast(context, Icons.error_outline, l.attachRejected(r.rejected.join(', ')));
      } else if (limited) {
        showToast(context, Icons.info_outline, l.attachLimit);
      }
    } catch (_) {
      if (mounted) showToast(context, Icons.error_outline, l.attachFailed);
    }
  }

  void _removeAttachment(Attachment a) {
    setState(() => _pending.remove(a));
    s.discardAttachment(a);
  }

  void _send() {
    final t = _input.text;
    if ((t.trim().isEmpty && _pending.isEmpty) || s.isRunning) return;
    final files = List.of(_pending);
    _input.clear();
    setState(_pending.clear);
    s.send(t, defaultPrompt: L.of(context).defaultSystemPrompt, attachments: files);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final chat = s.current;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              chat?.title.isNotEmpty == true ? chat!.title : l.appTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            actions: [
              IconButton(tooltip: l.newChat, icon: const Icon(Icons.add_comment_outlined), onPressed: () => s.openChat(null)),
              IconButton(
                tooltip: l.settings,
                icon: const Icon(Icons.tune),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(state: s))),
              ),
            ],
          ),
          drawer: _ChatDrawer(state: s),
          body: Column(
            children: [
              Expanded(
                child: chat == null || chat.messages.isEmpty
                    ? _Welcome(
                        state: s,
                        onPick: (t) {
                          _input.text = t;
                          _send();
                        },
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                        itemCount: chat.messages.length,
                        itemBuilder: (context, i) {
                          final m = chat.messages[i];
                          final isLast = i == chat.messages.length - 1;
                          return EnterFade(
                            key: ValueKey(m.id),
                            child: m.role == 'user'
                                ? _UserBubble(msg: m, workspace: s.workspaceDir)
                                : _AssistantBlock(
                                    msg: m,
                                    workspace: s.workspaceDir,
                                    streaming: isLast && s.isRunning,
                                    canRegenerate: isLast && !s.isRunning,
                                    onRegenerate: () => s.regenerate(defaultPrompt: l.defaultSystemPrompt),
                                  ),
                          );
                        },
                      ),
              ),
              Composer(
                controller: _input,
                running: s.isRunning,
                onSend: _send,
                onStop: s.stop,
                onAttach: _attach,
                attachments: _pending,
                onRemoveAttachment: _removeAttachment,
                workspace: s.workspaceDir,
              ),
            ],
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------------------- drawer

class _ChatDrawer extends StatelessWidget {
  final AppState state;
  const _ChatDrawer({required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final list = state.chatList;
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.bolt, color: pal.accent),
                  const SizedBox(width: 8),
                  Text(
                    l.appTitle,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: pal.text),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: FilledButton.icon(
                onPressed: () {
                  state.openChat(null);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.add),
                label: Text(l.newChat),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(l.noChats, style: TextStyle(color: pal.muted)),
                    )
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final c = list[i];
                        final sel = c.id == state.currentId;
                        // Swipe toward the start edge to delete (with undo); the trash button stays
                        // as the non-gesture alternative.
                        return Dismissible(
                          key: ValueKey('chat-${c.id}'),
                          direction: DismissDirection.endToStart,
                          dismissThresholds: const {DismissDirection.endToStart: .35},
                          movementDuration: Motion.of(context).base,
                          onUpdate: (d) {
                            if (d.reached && !d.previousReached) Haptics.threshold();
                          },
                          background: Container(
                            alignment: AlignmentDirectional.centerEnd,
                            padding: const EdgeInsetsDirectional.only(end: 22),
                            color: Neon.red.withValues(alpha: .85),
                            child: const Icon(Icons.delete_outline, color: Colors.white),
                          ),
                          onDismissed: (_) {
                            final messenger = ScaffoldMessenger.of(context);
                            state.deleteChat(c.id);
                            messenger
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  content: Text(l.chatDeleted),
                                  action: SnackBarAction(label: l.undo, onPressed: () => state.restoreChat(c)),
                                ),
                              );
                          },
                          child: ListTile(
                            selected: sel,
                            selectedTileColor: pal.accent.withValues(alpha: .10),
                            leading: Icon(state.running.containsKey(c.id) ? Icons.autorenew : Icons.chat_bubble_outline, size: 20),
                            title: Text(c.title.isEmpty ? l.untitled : c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(l.messagesCount(c.messages.length), style: TextStyle(color: pal.muted, fontSize: 12)),
                            trailing: IconButton(
                              tooltip: l.delete,
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                final ok = await confirm(context, l.deleteChatQ, l.delete);
                                if (ok) await state.deleteChat(c.id);
                              },
                            ),
                            onTap: () {
                              Haptics.tap();
                              state.openChat(c.id);
                              Navigator.pop(context);
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, String q, String yes) async {
  final l = L.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(q),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

// --------------------------------------------------------------------------- welcome

class _Welcome extends StatelessWidget {
  final AppState state;
  final void Function(String) onPick;
  const _Welcome({required this.state, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final noProvider = state.providers.where((p) => p.enabled).isEmpty;
    final ideas = [l.idea1, l.idea2, l.idea3, l.idea4];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [Neon.cyan, Neon.purple]),
              boxShadow: [BoxShadow(color: Neon.cyan.withValues(alpha: .35), blurRadius: 28)],
            ),
            child: const Icon(Icons.bolt, size: 40, color: Color(0xFF041018)),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l.welcomeTitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: pal.text),
        ),
        const SizedBox(height: 6),
        Text(
          l.welcomeBody,
          textAlign: TextAlign.center,
          style: TextStyle(color: pal.muted, height: 1.6),
        ),
        const SizedBox(height: 22),
        if (noProvider)
          Card(
            child: ListTile(
              leading: Icon(Icons.key, color: Neon.orange),
              title: Text(l.noProviderTitle),
              subtitle: Text(l.noProviderBody),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProvidersPage(state: state))),
            ),
          )
        else
          for (final t in ideas)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onPick(t),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 18, color: pal.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t, style: TextStyle(color: pal.text)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

// --------------------------------------------------------------------------- bubbles

class _UserBubble extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  const _UserBubble({required this.msg, required this.workspace});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final dir = Directionality.of(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .82),
        margin: const EdgeInsets.only(top: 10, bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: pal.userBubble,
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(18),
            topEnd: Radius.circular(18),
            bottomStart: Radius.circular(18),
            bottomEnd: Radius.circular(4),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (msg.attachments.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: msg.content.isEmpty ? 0 : 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in msg.attachments) AttachmentThumb(attachment: a, workspace: workspace, size: a.isImage ? 112 : 48),
                  ],
                ),
              ),
            if (msg.content.isNotEmpty)
              SelectableText(
                msg.content,
                textDirection: dirOf(msg.content, dir),
                style: TextStyle(color: pal.text, height: 1.6),
              ),
          ],
        ),
      ),
    );
  }
}

class _AssistantBlock extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  final bool streaming;
  final bool canRegenerate;
  final VoidCallback onRegenerate;
  const _AssistantBlock({
    required this.msg,
    required this.workspace,
    required this.streaming,
    required this.canRegenerate,
    required this.onRegenerate,
  });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final dir = Directionality.of(context);
    final empty = msg.content.isEmpty && msg.toolCalls.isEmpty && msg.error == null;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (msg.reasoning.isNotEmpty) _Reasoning(text: msg.reasoning),
          if (streaming && msg.error == null && !msg.toolCalls.any((t) => t.status == ToolStatus.running))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: EdgeInsets.only(top: empty ? 0 : 6),
                child: _TypingPill(label: msg.provider == null ? l.writing : '${msg.provider} · ${l.writing}'),
              ),
            ),
          if (msg.content.isNotEmpty)
            Directionality(
              textDirection: dirOf(msg.content, dir),
              child: SelectionArea(
                child: MarkdownBody(data: msg.content, styleSheet: markdownStyle(pal)),
              ),
            ),
          for (final t in msg.toolCalls)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ToolCard(call: t, workspace: workspace),
            ),
          if (msg.error != null) _ErrorBox(error: msg.error!),
          if (!streaming && (msg.content.isNotEmpty || msg.error != null))
            Row(
              children: [
                if (msg.content.isNotEmpty)
                  IconButton(
                    tooltip: l.copy,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.copy_rounded, size: 18, color: pal.muted),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: msg.content));
                      Haptics.tap();
                      showToast(context, Icons.check_circle_outline, l.copied);
                    },
                  ),
                if (canRegenerate)
                  IconButton(
                    tooltip: l.regenerate,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.refresh_rounded, size: 20, color: pal.muted),
                    onPressed: onRegenerate,
                  ),
                const Spacer(),
                if (msg.provider != null) Text(msg.provider!, style: TextStyle(color: pal.muted, fontSize: 11)),
              ],
            ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String error;
  const _ErrorBox({required this.error});
  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final text = switch (error) {
      _ when error.startsWith('no-vision') => '${l.noVision}\n\n${error.substring('no-vision'.length).trim()}'.trim(),
      'stopped' => l.stopped,
      'max-steps' => l.maxStepsReached,
      'no-providers' => l.noProviderTitle,
      _ => '${l.errorPrefix}\n$error',
    };
    final soft = error == 'stopped';
    final c = soft ? context.pal.muted : Neon.red;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: .35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(soft ? Icons.stop_circle_outlined : Icons.error_outline, color: c, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: c, fontSize: 13, height: 1.5)),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => open = !open),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.psychology_outlined, size: 16, color: pal.muted),
                const SizedBox(width: 6),
                Text(L.of(context).thinking, style: TextStyle(color: pal.muted, fontSize: 13)),
                Icon(open ? Icons.expand_less : Icons.expand_more, size: 16, color: pal.muted),
              ],
            ),
          ),
        ),
        if (open)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: pal.line, width: 2)),
            ),
            child: Text(
              widget.text,
              textDirection: dirOf(widget.text, Directionality.of(context)),
              style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6),
            ),
          ),
      ],
    );
  }
}

/// "Writing…" pill shown under a streaming reply: three dots wave in
/// sequence (static when reduced motion is on).
class _TypingPill extends StatefulWidget {
  final String label;
  const _TypingPill({required this.label});
  @override
  State<_TypingPill> createState() => _TypingPillState();
}

class _TypingPillState extends State<_TypingPill> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.accent.withValues(alpha: .25)),
      ),
      child: Row(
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
                      return Transform.translate(
                        offset: Offset(0, -3 * up),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: pal.accent.withValues(alpha: .45 + .55 * up),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pal.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------- tool card

IconData toolIcon(String name) {
  if (name.startsWith('phone_')) return Icons.phone_android;
  return switch (name) {
    'web_search' => Icons.travel_explore,
    'generate_image' => Icons.image_outlined,
    'fetch_url' => Icons.language,
    'shell' => Icons.terminal,
    'ssh_run' => Icons.dns_outlined,
    'clipboard_read' || 'clipboard_write' => Icons.content_paste,
    'datetime' => Icons.schedule,
    _ => Icons.description_outlined,
  };
}

String prettyJson(String raw) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw.trim().isEmpty ? '{}' : raw));
  } catch (_) {
    return raw;
  }
}

/// Collapsible tool-call card. The header row keeps its place while the body
/// grows/shrinks with a light spring (instant with reduced motion); a thin
/// progress line runs along the bottom while the tool is working.
class ToolCard extends StatefulWidget {
  final ToolCallRec call;
  final bool initiallyOpen;

  /// App workspace, to show images a tool produced (generate_image).
  final String? workspace;
  const ToolCard({super.key, required this.call, this.initiallyOpen = false, this.workspace});
  @override
  State<ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<ToolCard> {
  late bool open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final m = Motion.of(context);
    final c = widget.call;
    final (color, icon) = switch (c.status) {
      ToolStatus.pending => (pal.muted, Icons.hourglass_empty),
      ToolStatus.running => (Neon.yellow, Icons.autorenew),
      ToolStatus.done => (Neon.green, Icons.check_circle_outline),
      ToolStatus.denied => (Neon.orange, Icons.block),
      ToolStatus.error => (Neon.red, Icons.error_outline),
    };
    return AnimatedContainer(
      duration: m.base,
      curve: m.settle,
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? pal.accent.withValues(alpha: .45) : pal.line),
        boxShadow: [if (open && !m.reduced) BoxShadow(color: pal.accent.withValues(alpha: .10), blurRadius: 16)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: open,
              child: InkWell(
                onTap: () {
                  Haptics.tap();
                  setState(() => open = !open);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(color: pal.accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(9)),
                        child: Icon(toolIcon(c.name), size: 16, color: pal.accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l.toolLabel(c.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.text, fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: m.fast,
                        child: Row(
                          key: ValueKey(c.status),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 15, color: color),
                            const SizedBox(width: 4),
                            Text(l.toolStatus(c.status.name), style: TextStyle(color: color, fontSize: 12)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: open ? .5 : 0,
                        duration: m.base,
                        curve: m.settle,
                        child: Icon(Icons.expand_more, size: 20, color: pal.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (c.name == 'generate_image' && c.status == ToolStatus.done && widget.workspace != null && imagePathsIn(c.result).isNotEmpty)
              GeneratedImages(paths: imagePathsIn(c.result), workspace: widget.workspace!),
            // AnimatedSize asserts with a zero duration, so reduced motion swaps the body directly.
            if (m.reduced)
              open
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, color: pal.line),
                        _codeSection(context, l.arguments, prettyJson(c.args), json: true),
                        if (c.result != null) _codeSection(context, l.result, c.result!),
                      ],
                    )
                  : const SizedBox(width: double.infinity)
            else
              AnimatedSize(
                duration: m.slow,
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.topCenter,
                child: open
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(height: 1, color: pal.line),
                          _codeSection(context, l.arguments, prettyJson(c.args), json: true),
                          if (c.result != null) _codeSection(context, l.result, c.result!),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            if (c.status == ToolStatus.running)
              SizedBox(
                height: 2,
                child: m.reduced
                    ? ColoredBox(color: Neon.yellow.withValues(alpha: .6))
                    : LinearProgressIndicator(minHeight: 2, color: Neon.yellow, backgroundColor: Colors.transparent),
              ),
          ],
        ),
      ),
    );
  }

  Widget _codeSection(BuildContext context, String title, String body, {bool json = false}) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TextStyle(color: pal.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(10)),
            child: SingleChildScrollView(
              child: SelectableText(
                body,
                // JSON is always left-to-right; free-text results follow their own script.
                textDirection: json ? TextDirection.ltr : dirOf(body, TextDirection.ltr),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Vazirmatn'],
                  fontSize: 12,
                  color: pal.text,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
