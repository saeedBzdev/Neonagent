/// Attach sheet and the shared yes/no confirm dialog.
library;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';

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
