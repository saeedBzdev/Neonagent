import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/models.dart';
import '../core/native.dart';
import '../l10n/app_localizations.dart';
import 'motion.dart';
import 'theme.dart';

String resolveInWorkspace(String workspace, String rel) => p.isAbsolute(rel) ? rel : p.join(workspace, rel);

IconData attachmentIcon(Attachment a) => switch (a.kind) {
  'image' => Icons.image_outlined,
  'pdf' => Icons.picture_as_pdf_outlined,
  _ => Icons.description_outlined,
};

/// A picked or sent attachment: a square thumbnail for images, a small file
/// chip for documents. [onRemove] adds a remove button (composer only).
class AttachmentThumb extends StatelessWidget {
  final Attachment attachment;
  final String workspace;
  final double size;
  final VoidCallback? onRemove;
  const AttachmentThumb({super.key, required this.attachment, required this.workspace, this.size = 64, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final a = attachment;
    final full = resolveInWorkspace(workspace, a.path);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final Widget body;
    if (a.isImage) {
      body = GestureDetector(
        onTap: () => openImageViewer(context, full, a.name),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            File(full),
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * dpr).round(),
            errorBuilder: (_, _, _) => Container(
              width: size,
              height: size,
              color: pal.bg,
              child: Icon(Icons.broken_image_outlined, color: pal.muted),
            ),
          ),
        ),
      );
    } else {
      body = Container(
        height: size,
        constraints: BoxConstraints(maxWidth: size * 2.6),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: pal.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(attachmentIcon(a), size: 20, color: pal.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                a.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: TextStyle(color: pal.text, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }
    final child = Semantics(label: a.name, image: a.isImage, child: body);
    if (onRemove == null) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsetsDirectional.only(top: 6, end: 6), child: child),
        PositionedDirectional(
          top: 0,
          end: 0,
          child: Semantics(
            button: true,
            label: L.of(context).removeAttachment,
            child: InkResponse(
              onTap: onRemove,
              radius: 16,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pal.card,
                  border: Border.all(color: pal.line),
                ),
                child: Icon(Icons.close, size: 14, color: pal.text),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Full-screen, zoomable view of an image file, with "save to phone".
Future<void> openImageViewer(BuildContext context, String path, String name) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => ImageViewerPage(path: path, name: name),
  ),
);

String _mimeOf(String path) => switch (p.extension(path).toLowerCase()) {
  '.jpg' || '.jpeg' => 'image/jpeg',
  '.webp' => 'image/webp',
  '.gif' => 'image/gif',
  _ => 'image/png',
};

class ImageViewerPage extends StatelessWidget {
  final String path;
  final String name;
  final NativeBridge native;
  const ImageViewerPage({super.key, required this.path, required this.name, this.native = const NativeBridge()});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
        actions: [
          IconButton(
            tooltip: l.saveToPhone,
            icon: const Icon(Icons.download_rounded),
            onPressed: () async {
              try {
                final uri = await native.saveFileFrom(path, p.basename(path), _mimeOf(path));
                if (uri != null && context.mounted) showToast(context, Icons.check_circle_outline, l.saved);
              } catch (e) {
                if (context.mounted) showToast(context, Icons.error_outline, e.toString());
              }
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 6,
          child: Image.file(
            File(path),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Text(l.imageMissing, style: const TextStyle(color: Colors.white70)),
          ),
        ),
      ),
    );
  }
}

/// Images listed in a generate_image result, shown inside its tool card.
class GeneratedImages extends StatelessWidget {
  final List<String> paths; // workspace-relative
  final String workspace;
  const GeneratedImages({super.key, required this.paths, required this.workspace});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final rel in paths)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: () {
                  Haptics.tap();
                  openImageViewer(context, resolveInWorkspace(workspace, rel), p.basename(rel));
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: Image.file(
                      File(resolveInWorkspace(workspace, rel)),
                      fit: BoxFit.contain,
                      cacheWidth: (360 * dpr).round(),
                      semanticLabel: p.basename(rel),
                      errorBuilder: (_, _, _) => Container(
                        height: 60,
                        alignment: Alignment.center,
                        color: pal.bg,
                        child: Text(L.of(context).imageMissing, style: TextStyle(color: pal.muted, fontSize: 12)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
