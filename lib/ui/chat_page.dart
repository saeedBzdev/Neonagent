import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/llm.dart' show CancelToken, kMaxImagesPerMessage;
import '../core/mcp.dart' show splitMcpName;
import '../core/models.dart';
import '../l10n/app_localizations.dart';
import '../tools/image_tools.dart' show imagePathsIn;
import 'attachments.dart';
import 'composer.dart';
import 'error_text.dart';
import 'artifact_view.dart';
import 'markdown_extras.dart';
import 'motion.dart';
import 'permission_sheet.dart';
import 'settings_page.dart';
import 'theme.dart';

/// A tool's name for people: its translated label, or "server · tool" for MCP tools.
String toolTitle(L l, String name) {
  final mcp = splitMcpName(name);
  if (mcp != null) return '${mcp.$1} · ${mcp.$2.replaceAll('_', ' ')}';
  return l.toolLabel(name);
}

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
    if (s.pendingDataResetNotice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).dataResetNotice), duration: const Duration(seconds: 6)),
        );
        s.ackDataResetNotice();
      });
    }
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

  /// Low-risk tools the user allowed "in this chat", per chat id. Tools that
  /// [needsFreshConsent] are never cached: each call is asked again.
  final Map<String, Set<String>> _allowedInChat = {};

  Future<bool> _ask(ToolCallRec call, {required String chatId, CancelToken? cancel}) async {
    final fresh = needsFreshConsent(call.name);
    final allowed = _allowedInChat.putIfAbsent(chatId, () => <String>{});
    if (!fresh && allowed.contains(call.name)) return true;
    if (!mounted || (cancel?.isCancelled ?? false)) return false;
    final a = await askPermission(context, call, cancel: cancel);
    if (cancel?.isCancelled ?? false) return false;
    if (!fresh && a == PermissionAnswer.always) {
      s.settings.policies[call.name] = ToolPolicy.allow;
      await s.saveSettings();
    }
    if (!fresh && (a == PermissionAnswer.chat || a == PermissionAnswer.always)) allowed.add(call.name);
    return a != PermissionAnswer.deny;
  }

  /// Files picked for the next message (already copied into the workspace).
  final List<Attachment> _pending = [];

  /// The attach sheet: photos (Android photo picker), camera, or any file.
  Future<void> _attach() async {
    final source = await showAttachSheet(context);
    if (source == null || !mounted) return;
    await _pick(source);
  }

  Future<void> _pick(String source) async {
    final l = L.of(context);
    try {
      final room = kMaxImagesPerMessage - _pending.where((x) => x.isImage).length;
      final r = await s.pickAttachments(source: source, maxItems: room.clamp(1, kMaxImagesPerMessage));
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

  /// Set while the composer holds an edit of the last user message.
  bool _editing = false;

  void _startEdit(ChatMessage m) {
    Haptics.tap();
    setState(() => _editing = true);
    _input.text = m.content;
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
  }

  void _cancelEdit() {
    setState(() => _editing = false);
    _input.clear();
  }

  void _send() {
    final t = _input.text;
    if (_editing) {
      if (t.trim().isEmpty || s.isRunning) return;
      _input.clear();
      setState(() => _editing = false);
      s.editAndResend(t, defaultPrompt: L.of(context).defaultSystemPrompt);
      return;
    }
    if ((t.trim().isEmpty && _pending.isEmpty) || s.isRunning) return;
    final files = List.of(_pending);
    _input.clear();
    setState(_pending.clear);
    s.send(t, defaultPrompt: L.of(context).defaultSystemPrompt, attachments: files);
  }

  void _openSettings() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(state: s)));

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final chat = s.current;
        final empty = chat == null || chat.messages.isEmpty;
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              !empty && chat.title.isNotEmpty ? chat.title : l.appTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 17, color: pal.text),
            ),
            actions: [
              if (!empty)
                IconButton(
                  tooltip: l.newChat,
                  icon: const Icon(Icons.add_comment_outlined),
                  onPressed: () {
                    Haptics.tap();
                    s.openChat(null);
                  },
                ),
              const SizedBox(width: 4),
            ],
          ),
          drawer: _ChatDrawer(state: s, onOpenSettings: _openSettings),
          body: Column(
            children: [
              Expanded(
                child: empty
                    ? _Welcome(
                        state: s,
                        onPick: (t) {
                          _input.text = t;
                          _send();
                        },
                      )
                    : LayoutBuilder(
                        builder: (context, box) {
                          final side = ((box.maxWidth - kContentWidth) / 2).clamp(20.0, double.infinity);
                          return ListView.builder(
                            controller: _scroll,
                            padding: EdgeInsets.fromLTRB(side, 4, side, 24),
                            itemCount: chat.messages.length,
                            itemBuilder: (context, i) {
                              final m = chat.messages[i];
                              final isLast = i == chat.messages.length - 1;
                              final lastUser = m.role == 'user' && !chat.messages.skip(i + 1).any((x) => x.role == 'user');
                              final prevUser = i > 0 && chat.messages[i - 1].role == 'user';
                              return EnterFade(
                                key: ValueKey(m.id),
                                child: m.role == 'user'
                                    ? _UserBubble(
                                        msg: m,
                                        workspace: s.workspaceDir,
                                        first: i == 0,
                                        onEdit: lastUser && !s.isRunning && m.content.isNotEmpty ? () => _startEdit(m) : null,
                                      )
                                    : _AssistantBlock(
                                        msg: m,
                                        workspace: s.workspaceDir,
                                        afterUser: prevUser,
                                        streaming: isLast && s.isRunning,
                                        canRegenerate: isLast && !s.isRunning,
                                        onRegenerate: () => s.regenerate(defaultPrompt: l.defaultSystemPrompt),
                                      ),
                              );
                            },
                          );
                        },
                      ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kContentWidth + 24),
                  child: Composer(
                    editing: _editing,
                    onCancelEdit: _cancelEdit,
                    controller: _input,
                    running: s.isRunning,
                    onSend: _send,
                    onStop: s.stop,
                    onAttach: _attach,
                    attachments: _pending,
                    onRemoveAttachment: _removeAttachment,
                    workspace: s.workspaceDir,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reading width for the conversation on tablets and landscape phones.
const double kContentWidth = 720;

// --------------------------------------------------------------------------- drawer

class _ChatDrawer extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenSettings;
  const _ChatDrawer({required this.state, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final list = state.chatList;
    return Drawer(
      width: (MediaQuery.sizeOf(context).width * .84).clamp(0, 340),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 18, 16, 14),
              child: Text(
                l.appTitle,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: pal.text),
              ),
            ),
            _DrawerAction(
              icon: Icons.add_comment_outlined,
              label: l.newChat,
              filled: true,
              onTap: () {
                Haptics.tap();
                state.openChat(null);
                Navigator.pop(context);
              },
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(28, 22, 16, 6),
              child: Text(
                l.recentChats,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: pal.muted),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 16, 8),
                      child: Text(l.noChats, style: TextStyle(color: pal.muted, fontSize: 14)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 8),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _ChatRow(state: state, chat: list[i]),
                    ),
            ),
            Divider(height: 1, indent: 24, endIndent: 24, color: pal.line),
            const SizedBox(height: 8),
            _DrawerAction(
              icon: Icons.settings_outlined,
              label: l.settings,
              onTap: () {
                Navigator.pop(context);
                onOpenSettings();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _DrawerAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  const _DrawerAction({required this.icon, required this.label, required this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: filled ? (pal.dark ? pal.surfaceHigh : pal.surface) : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Icon(icon, size: 22, color: pal.text),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: pal.text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One chat in the drawer: its title on a pill row, tinted when open.
/// Swipe toward the start edge deletes it (with undo); long-press or the
/// trash button on the open chat asks first, as the non-gesture path.
class _ChatRow extends StatelessWidget {
  final AppState state;
  final Chat chat;
  const _ChatRow({required this.state, required this.chat});

  Future<void> _confirmDelete(BuildContext context) async {
    final l = L.of(context);
    final ok = await confirm(context, l.deleteChatQ, l.delete);
    if (ok) await state.deleteChat(chat.id);
  }

  Future<void> _actions(BuildContext context) async {
    final l = L.of(context);
    Haptics.tap();
    final a = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(l.renameChat),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: ctx.pal.error),
              title: Text(l.delete, style: TextStyle(color: ctx.pal.error)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (a == 'rename') await renameChatDialog(context, state, chat);
    if (a == 'delete' && context.mounted) await _confirmDelete(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final c = chat;
    final sel = c.id == state.currentId;
    final running = state.running.containsKey(c.id);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Dismissible(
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
          decoration: ShapeDecoration(color: pal.error, shape: const StadiumBorder()),
          child: Icon(Icons.delete_outline, color: pal.bg),
        ),
        onDismissed: (_) {
          final messenger = ScaffoldMessenger.of(context);
          state.deleteChat(c.id);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(l.chatDeleted),
                action: SnackBarAction(label: l.undo, onPressed: () => state.restoreChat(c)),
              ),
            );
        },
        child: Material(
          color: sel ? pal.accentSoft : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptics.tap();
              state.openChat(c.id);
              Navigator.pop(context);
            },
            onLongPress: () => _actions(context),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  if (running) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: Motion.of(context).reduced
                          ? Icon(Icons.autorenew, size: 14, color: pal.accent)
                          : CircularProgressIndicator(strokeWidth: 1.6, color: pal.accent),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      c.title.isEmpty ? l.untitled : c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: sel ? FontWeight.w500 : FontWeight.w400, color: pal.text),
                    ),
                  ),
                  if (sel)
                    IconButton(
                      tooltip: l.chatOptions,
                      icon: Icon(Icons.more_horiz_rounded, size: 20, color: pal.muted),
                      onPressed: () => _actions(context),
                    )
                  else
                    const SizedBox(width: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> renameChatDialog(BuildContext context, AppState state, Chat chat) async {
  final l = L.of(context);
  final c = TextEditingController(text: chat.title);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.renameChat),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 80,
        decoration: InputDecoration(labelText: l.chatName),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
      ],
    ),
  );
  if (r != null) await state.renameChat(chat.id, r);
}

/// Bottom sheet behind the composer's + button. Returns gallery | camera | files.
Future<String?> showAttachSheet(BuildContext context) {
  Haptics.tap();
  return showModalBottomSheet<String>(context: context, showDragHandle: true, builder: (ctx) => const AttachSheet());
}

class AttachSheet extends StatelessWidget {
  const AttachSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    Widget option(String value, IconData icon, String title, String hint) => ListTile(
      contentPadding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 4),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: pal.accentSoft, borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: pal.accent, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 15.5),
      ),
      subtitle: Text(hint, style: TextStyle(color: pal.muted, fontSize: 13)),
      onTap: () => Navigator.pop(context, value),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 8),
              child: Text(
                l.attach,
                style: TextStyle(color: pal.text, fontSize: 17, fontWeight: FontWeight.w500),
              ),
            ),
            option('gallery', Icons.photo_library_outlined, l.attachGallery, l.attachGalleryHint),
            option('camera', Icons.photo_camera_outlined, l.attachCamera, l.attachCameraHint),
            option('files', Icons.folder_open_outlined, l.attachFiles, l.attachFilesHint),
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

/// Empty chat: a quiet centred greeting and a few suggestion chips (or, before
/// any provider exists, one clear way to add one).
class _Welcome extends StatelessWidget {
  final AppState state;
  final void Function(String) onPick;
  const _Welcome({required this.state, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final noProvider = state.providers.where((p) => p.enabled).isEmpty;
    final ideas = [
      (Icons.newspaper_outlined, l.idea1),
      (Icons.edit_note_rounded, l.idea2),
      (Icons.dns_outlined, l.idea3),
      (Icons.schedule_rounded, l.idea4),
    ];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: pal.accentSoft),
                      child: Icon(Icons.auto_awesome, size: 24, color: pal.accent),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      l.welcomeTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: pal.text, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(
                        l.welcomeBody,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: pal.muted, fontSize: 14, height: 1.7),
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (noProvider)
                      Material(
                        color: pal.surface,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: pal.accentSoft),
                            child: Icon(Icons.key_rounded, color: pal.accent, size: 20),
                          ),
                          title: Text(l.noProviderTitle),
                          subtitle: Text(l.noProviderBody),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProvidersPage(state: state))),
                        ),
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [for (final (icon, t) in ideas) _SuggestionChip(icon: icon, label: t, onTap: () => onPick(t))],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SuggestionChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: pal.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 16, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: pal.accent),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(label, style: TextStyle(color: pal.text, fontSize: 14, height: 1.5)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- messages

class _UserBubble extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  final bool first;
  final VoidCallback? onEdit;
  const _UserBubble({required this.msg, required this.workspace, this.first = false, this.onEdit});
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(color: pal.userBubble, borderRadius: BorderRadius.circular(22)),
                child: SelectableText(
                  msg.content,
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
class _AssistantBlock extends StatelessWidget {
  final ChatMessage msg;
  final String workspace;
  final bool streaming;
  final bool canRegenerate;
  final bool afterUser;
  final VoidCallback onRegenerate;
  const _AssistantBlock({
    required this.msg,
    required this.workspace,
    required this.streaming,
    required this.canRegenerate,
    required this.onRegenerate,
    this.afterUser = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final dir = Directionality.of(context);
    final empty = msg.content.isEmpty && msg.toolCalls.isEmpty && msg.error == null;
    final working = streaming && msg.error == null && !msg.toolCalls.any((t) => t.status == ToolStatus.running);
    return Padding(
      padding: EdgeInsets.only(top: afterUser ? 18 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (msg.reasoning.isNotEmpty) _Reasoning(text: msg.reasoning),
          for (final t in msg.toolCalls)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ToolCard(call: t, workspace: workspace),
            ),
          if (msg.content.isNotEmpty)
            Directionality(
              textDirection: dirOf(msg.content, dir),
              child: SelectionArea(
                child: AssistantMarkdown(data: msg.content, workspace: workspace),
              ),
            ),
          for (final a in msg.artifacts)
            Padding(
              padding: const EdgeInsets.only(top: 12),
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
          if (msg.error != null) _ErrorBox(error: msg.error!),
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
                  if (canRegenerate) _SmallAction(tooltip: l.regenerate, icon: Icons.refresh_rounded, onTap: onRegenerate),
                  const Spacer(),
                  if (msg.provider != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 4),
                      child: Text(msg.provider!, style: TextStyle(color: pal.muted, fontSize: 12)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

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
  const _ErrorBox({required this.error});
  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final text = switch (error) {
      _ when error.startsWith('no-vision') => '${l.noVision}\n\n${error.substring('no-vision'.length).trim()}'.trim(),
      'stopped' => l.stopped,
      'max-steps' => l.maxStepsReached,
      'no-providers' => l.noProviderTitle,
      _ => '${l.errorPrefix}\n$error',
    };
    final soft = error == 'stopped';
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
            child: ErrorDetailText(
              text,
              key: ValueKey(text),
              collapsedLines: 14,
              style: TextStyle(color: pal.text, fontSize: 14, height: 1.6),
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

// --------------------------------------------------------------------------- tool card

IconData toolIcon(String name) {
  if (name.startsWith('phone_')) return Icons.phone_android;
  if (name.startsWith('mcp__')) return Icons.extension_outlined;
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

/// One short line describing what a tool call is about: the first plain
/// value of its arguments (a query, a path, a command), squashed to one line.
String? toolArgPreview(String raw) {
  try {
    final j = jsonDecode(raw.trim().isEmpty ? '{}' : raw);
    if (j is! Map) return null;
    for (final v in j.values) {
      if (v is String || v is num) {
        final t = '$v'.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isEmpty) continue;
        return t.length > 80 ? '${t.substring(0, 80)}…' : t;
      }
    }
  } catch (_) {}
  return null;
}

/// Collapsed-by-default tool card: a soft surface with the tool, a one-line
/// hint of what it was asked, and a small status. Tapping reveals the input
/// and result; the header keeps its place while the body grows (instant with
/// reduced motion).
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
    final failed = c.status == ToolStatus.error;
    final preview = toolArgPreview(c.args);
    final Widget statusMark = switch (c.status) {
      ToolStatus.running when !m.reduced => SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 1.8, color: pal.accent),
      ),
      ToolStatus.running => Icon(Icons.autorenew, size: 16, color: pal.accent),
      ToolStatus.pending => Icon(Icons.schedule_rounded, size: 16, color: pal.muted),
      ToolStatus.done => Icon(Icons.check_rounded, size: 16, color: pal.success),
      ToolStatus.denied => Icon(Icons.block_rounded, size: 15, color: pal.muted),
      ToolStatus.error => Icon(Icons.error_outline_rounded, size: 16, color: pal.error),
    };
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _codeSection(context, l.arguments, prettyJson(c.args), json: true),
        if (c.result != null) _codeSection(context, l.result, c.result!),
        const SizedBox(height: 6),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(18)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 8, 9),
                    child: Row(
                      children: [
                        Icon(toolIcon(c.name), size: 20, color: failed ? pal.error : pal.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                toolTitle(l, c.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 14.5, height: 1.4),
                              ),
                              if (preview != null && !open)
                                Text(
                                  preview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: dirOf(preview, TextDirection.ltr),
                                  style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.45),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedSwitcher(
                          duration: m.fast,
                          child: Row(
                            key: ValueKey(c.status),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              statusMark,
                              const SizedBox(width: 5),
                              Text(l.toolStatus(c.status.name), style: TextStyle(color: failed ? pal.error : pal.muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 2),
                        AnimatedRotation(
                          turns: open ? .5 : 0,
                          duration: m.base,
                          curve: m.settle,
                          child: Icon(Icons.expand_more_rounded, size: 20, color: pal.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (c.status == ToolStatus.done && widget.workspace != null && imagePathsIn(c.result).isNotEmpty)
              GeneratedImages(paths: imagePathsIn(c.result), workspace: widget.workspace!),
            // AnimatedSize asserts with a zero duration, so reduced motion swaps the body directly.
            if (m.reduced)
              open ? body : const SizedBox(width: double.infinity)
            else
              AnimatedSize(
                duration: m.slow,
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.topCenter,
                child: open ? body : const SizedBox(width: double.infinity),
              ),
          ],
        ),
      ),
    );
  }

  Widget _codeSection(BuildContext context, String title, String body, {bool json = false}) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(color: pal.muted, fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(12)),
            child: SingleChildScrollView(
              child: SelectableText(
                body,
                // JSON is always left-to-right; free-text results follow their own script.
                textDirection: json ? TextDirection.ltr : dirOf(body, TextDirection.ltr),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Vazirmatn'],
                  fontSize: 12.5,
                  color: pal.text,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
