/// Image preview with a calm loading placeholder, a fade-in, the image's own
/// aspect ratio (clamped) and a clear error state.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';

class MediaImage extends StatefulWidget {
  final File file;
  final double maxHeight;

  /// Decode width in logical px (memory: never the full-size bitmap).
  final double decodeWidth;
  const MediaImage({super.key, required this.file, this.maxHeight = 320, this.decodeWidth = 480});

  @override
  State<MediaImage> createState() => _MediaImageState();
}

class _MediaImageState extends State<MediaImage> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double? _aspect;
  bool _failed = false;
  ImageProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(MediaImage old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path) {
      _aspect = null;
      _failed = false;
      _resolve();
    }
  }

  void _resolve() {
    final w = (widget.decodeWidth * MediaQuery.devicePixelRatioOf(context)).round();
    final provider = ResizeImage(FileImage(widget.file), width: w, policy: ResizeImagePolicy.fit);
    if (provider == _provider) return;
    _provider = provider;
    _unlisten();
    final stream = provider.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        final a = info.image.width / info.image.height;
        setState(() => _aspect = a.isFinite && a > 0 ? a : 1);
      },
      onError: (_, _) {
        if (mounted) setState(() => _failed = true);
      },
    );
    stream.addListener(_listener!);
    _stream = stream;
  }

  void _unlisten() {
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (_failed) return MediaPlaceholder(icon: Icons.broken_image_outlined, label: L.of(context).mediaLoadFailed, height: 140);
    final aspect = (_aspect ?? 4 / 3).clamp(.5, 2.4);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : 320.0;
        final h = (w / aspect).clamp(96.0, widget.maxHeight);
        return AnimatedSwitcher(
          duration: Motion.of(context).base,
          child: _aspect == null
              ? MediaPlaceholder(key: const ValueKey('loading'), icon: Icons.image_outlined, height: h, loading: true)
              : SizedBox(
                  key: const ValueKey('image'),
                  height: h,
                  width: double.infinity,
                  child: ColoredBox(
                    color: pal.surfaceHigh,
                    child: Image(image: _provider!, fit: w / h > aspect + .01 ? BoxFit.contain : BoxFit.cover, gaplessPlayback: true),
                  ),
                ),
        );
      },
    );
  }
}

/// Neutral box used while media loads and when it cannot be shown.
class MediaPlaceholder extends StatelessWidget {
  final IconData icon;
  final String? label;
  final double height;
  final bool loading;
  final bool showIcon;
  const MediaPlaceholder({super.key, required this.icon, this.label, this.height = 180, this.loading = false, this.showIcon = true});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      height: height,
      width: double.infinity,
      color: pal.surfaceHigh,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Static while loading (no endless spinner): decoding is quick and
          // the image fades in over it.
          if (showIcon) Icon(icon, size: 28, color: pal.muted.withValues(alpha: loading ? .55 : 1)),
          if (label != null) ...[
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Text(label!, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: TypeScale.caption)),
            ),
          ],
        ],
      ),
    );
  }
}
