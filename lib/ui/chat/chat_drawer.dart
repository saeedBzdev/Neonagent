/// The chats drawer: new chat, search, pinned chats, chat rows (pin / rename /
/// delete with undo), settings.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/chat_search.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'chat_text.dart';
import 'dialogs.dart';

// --------------------------------------------------------------------------- drawer

class ChatDrawer extends StatefulWidget {
  final AppState state;
  final VoidCallback onOpenSettings;
  const ChatDrawer({super.key, required this.state, required this.onOpenSettings});

  @override
  State<ChatDrawer> createState() => _ChatDrawerState();
}

class _ChatDrawerState extends State<ChatDrawer> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  AppState get state => widget.state;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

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
              padding: const EdgeInsetsDirectional.fromSTEB(Space.xl - 2, Space.lg + 2, Space.lg, Space.md + 2),
              child: Row(
                children: [
                  const NeonMark(size: 30, glow: .35),
                  const SizedBox(width: Space.md - 2),
                  Text(
                    l.appTitle,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: pal.text),
                  ),
                ],
              ),
            ),
            _DrawerAction(
              icon: Icons.add_comment_outlined,
              label: l.newChat,
              filled: true,
              onTap: () async {
                Haptics.tap();
                if (!await leaveTempChatOk(context, state)) return;
                state.openChat(null);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            _DrawerAction(
              key: const ValueKey('drawer-temp-chat'),
              icon: kTempChatIcon,
              label: l.tempChat,
              onTap: () async {
                Haptics.tap();
                if (!await leaveTempChatOk(context, state)) return;
                state.startTemporaryChat();
                if (context.mounted) Navigator.pop(context);
              },
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, Space.sm, 12, 0),
                child: TextField(
                  key: const ValueKey('chat-search'),
                  controller: _search,
                  onChanged: _onSearch,
                  textInputAction: TextInputAction.search,
                  style: TextStyle(fontSize: 15, color: pal.text),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l.searchChats,
                    prefixIcon: Icon(Icons.search_rounded, size: 20, color: pal.muted),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _search,
                      builder: (_, v, _) => v.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: l.clearSearch,
                              icon: Icon(Icons.close_rounded, size: 18, color: pal.muted),
                              onPressed: _clearSearch,
                            ),
                    ),
                    filled: true,
                    fillColor: pal.surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.pill), borderSide: BorderSide.none),
                  ),
                ),
              ),
            const SizedBox(height: Space.sm),
            Expanded(
              child: list.isEmpty
                  ? Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(Space.xxl - 4, Space.lg, Space.lg, Space.sm),
                      child: Text(l.noChats, style: TextStyle(color: pal.muted, fontSize: 14)),
                    )
                  : _query.isNotEmpty
                  ? _SearchResults(state: state, query: _query)
                  : Builder(
                      builder: (context) {
                        // Pinned on top, then grouped by day: Today, then Earlier.
                        final now = DateTime.now();
                        bool today(Chat c) => c.updatedAt.year == now.year && c.updatedAt.month == now.month && c.updatedAt.day == now.day;
                        final items = <Object>[];
                        final pinned = list.where((c) => c.pinned).toList();
                        final rest = list.where((c) => !c.pinned);
                        final t = rest.where(today).toList(), e = rest.where((c) => !today(c)).toList();
                        if (pinned.isNotEmpty) items.addAll([l.pinnedChats, ...pinned]);
                        if (t.isNotEmpty) items.addAll([l.chatsToday, ...t]);
                        if (e.isNotEmpty) items.addAll([t.isEmpty && pinned.isEmpty ? l.recentChats : l.chatsEarlier, ...e]);
                        return ListView.builder(
                          padding: const EdgeInsets.only(bottom: Space.sm),
                          itemCount: items.length,
                          itemBuilder: (context, i) => switch (items[i]) {
                            final String h => _Header(h),
                            final Chat c => _ChatRow(state: state, chat: c),
                            _ => const SizedBox.shrink(),
                          },
                        );
                      },
                    ),
            ),
            Divider(height: 1, indent: 24, endIndent: 24, color: pal.line),
            const SizedBox(height: 8),
            _DrawerAction(
              icon: Icons.settings_outlined,
              label: l.settings,
              onTap: () {
                Navigator.pop(context);
                widget.onOpenSettings();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(Space.xxl - 4, Space.lg, Space.lg, Space.xs + 2),
    child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: context.pal.muted)),
  );
}

/// Search results: each chat whose title or messages match, with the match
/// highlighted in the title and in a one-line excerpt of the message.
class _SearchResults extends StatelessWidget {
  final AppState state;
  final String query;
  const _SearchResults({required this.state, required this.query});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final hits = searchChats(state.chats.values, query);
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(Space.xxl - 4, Space.lg, Space.lg, Space.sm),
        child: Text(l.noSearchResults, style: TextStyle(color: pal.muted, fontSize: 14)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: Space.sm),
      itemCount: hits.length,
      itemBuilder: (context, i) {
        final h = hits[i];
        final title = h.chat.title.isEmpty ? l.untitled : h.chat.title;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.lg),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('hit-${h.chat.id}'),
              onTap: () async {
                Haptics.tap();
                if (!await leaveTempChatOk(context, state)) return;
                state.openChat(h.chat.id);
                if (context.mounted) Navigator.pop(context);
              },
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (h.chat.pinned) ...[
                          Icon(Icons.push_pin_rounded, size: 14, color: pal.muted),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: HighlightText(
                            title,
                            ranges: h.chat.title.isEmpty ? const [] : h.titleRanges,
                            maxLines: 1,
                            style: TextStyle(fontSize: 15, color: pal.text),
                          ),
                        ),
                      ],
                    ),
                    if (h.snippet != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: HighlightText(
                          h.snippet!,
                          ranges: h.snippetRanges,
                          maxLines: 2,
                          style: TextStyle(fontSize: 13, height: 1.5, color: pal.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Text with [ranges] (start, end) drawn in the accent colour, bold.
class HighlightText extends StatelessWidget {
  final String text;
  final List<(int, int)> ranges;
  final TextStyle style;
  final int maxLines;
  const HighlightText(this.text, {super.key, required this.ranges, required this.style, this.maxLines = 1});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final hi = style.copyWith(color: pal.accent, fontWeight: FontWeight.w700, backgroundColor: pal.accentSoft);
    final spans = <TextSpan>[];
    var at = 0;
    for (final (s, e) in ranges) {
      if (s < at || e > text.length) continue;
      if (s > at) spans.add(TextSpan(text: text.substring(at, s)));
      spans.add(TextSpan(text: text.substring(s, e), style: hi));
      at = e;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(
      TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textDirection: dirOf(text, Directionality.of(context)),
    );
  }
}

class _DrawerAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  const _DrawerAction({super.key, required this.icon, required this.label, required this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: filled ? pal.accentSoft : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Icon(icon, size: 22, color: filled ? pal.accent : pal.text),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: filled ? pal.accent : pal.text),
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
              leading: Icon(chat.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
              title: Text(chat.pinned ? l.unpinChat : l.pinChat),
              onTap: () => Navigator.pop(ctx, 'pin'),
            ),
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
    if (a == 'pin') await state.setPinned(chat.id, !chat.pinned);
    if (a == 'rename' && context.mounted) await renameChatDialog(context, state, chat);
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
            onTap: () async {
              Haptics.tap();
              if (!await leaveTempChatOk(context, state)) return;
              state.openChat(c.id);
              if (context.mounted) Navigator.pop(context);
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
                  if (c.pinned && !running) ...[
                    Icon(Icons.push_pin_rounded, size: 14, color: pal.muted, semanticLabel: l.pinnedLabel),
                    const SizedBox(width: 8),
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
