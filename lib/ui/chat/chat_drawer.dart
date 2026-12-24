/// The chats drawer: new chat, chat rows (rename / delete with undo), settings.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import 'dialogs.dart';

// --------------------------------------------------------------------------- drawer

class ChatDrawer extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenSettings;
  const ChatDrawer({super.key, required this.state, required this.onOpenSettings});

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
