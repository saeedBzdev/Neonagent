/// Attach sheet, the shared yes/no confirm dialog and the shared-text target sheet.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import 'chat_text.dart';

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

/// Before leaving the open chat: a temporary chat with messages is
/// discarded on leave, so the user confirms first. True = go ahead.
Future<bool> leaveTempChatOk(BuildContext context, AppState s) async {
  final c = s.current;
  if (c == null || !c.temporary || c.messages.isEmpty) return true;
  final l = L.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(kTempChatIcon),
      title: Text(l.tempLeaveTitle),
      content: Text(l.tempLeaveBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
        FilledButton(key: const ValueKey('temp-discard'), onPressed: () => Navigator.pop(ctx, true), child: Text(l.discard)),
      ],
    ),
  );
  return r ?? false;
}

/// The icon that marks a temporary chat everywhere.
const kTempChatIcon = Icons.visibility_off_outlined;

/// Where text shared from another app goes: a new chat (first, the default)
/// or the open one. Shows the start of the text. Returns `new`, `current` or null.
Future<String?> showSharedTargetSheet(BuildContext context, String text) {
  final l = L.of(context);
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final pal = ctx.pal;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(l.sharedTextTitle, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: pal.text)),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14)),
              child: Text(
                text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                textDirection: dirOf(text, Directionality.of(ctx)),
                style: TextStyle(fontSize: 13.5, height: 1.5, color: pal.muted),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_comment_outlined),
              title: Text(l.shareToNewChat),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline_rounded),
              title: Text(l.shareToCurrentChat),
              onTap: () => Navigator.pop(ctx, 'current'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
