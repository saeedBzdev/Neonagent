/// In-app video: a poster-style placeholder that creates the player only
/// when tapped (no decoder held for every card in a long chat), then play /
/// pause, progress, correct aspect ratio and a clear error state. The player
/// is disposed when the card or viewer leaves the screen.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'media_image.dart';

/// Creates the platform player; tests swap it for a fake.
typedef VideoControllerFactory = VideoPlayerController Function(File file);
VideoControllerFactory videoControllerFactory = VideoPlayerController.file;

class InlineVideo extends StatefulWidget {
  final File file;
  final double maxHeight;

  /// Start playing right away (the full-screen viewer).
  final bool autoplay;
  const InlineVideo({super.key, required this.file, this.maxHeight = 320, this.autoplay = false});

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> {
  VideoPlayerController? _c;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.autoplay) _start();
  }

  Future<void> _start() async {
    if (_c != null || _loading) return;
    setState(() => _loading = true);
    final c = videoControllerFactory(widget.file);
    try {
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.addListener(_onTick);
      setState(() {
        _c = c;
        _loading = false;
      });
      await c.play();
    } catch (e) {
      await c.dispose();
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  void _onTick() {
    if (!mounted) return;
    final v = _c!.value;
    if (v.hasError && _error == null) setState(() => _error = v.errorDescription);
  }

  void _toggle() {
    final c = _c;
    if (c == null) {
      _start();
      return;
    }
    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (c.value.position >= c.value.duration) c.seekTo(Duration.zero);
      c.play();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _c?.removeListener(_onTick);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    if (_error != null) return MediaPlaceholder(icon: Icons.videocam_off_outlined, label: l.mediaLoadFailed, height: 160);
    final c = _c;
    if (c == null) {
      return Semantics(
        button: true,
        label: '${l.play}: ${p.basename(widget.file.path)}',
        child: InkWell(
          onTap: _toggle,
          child: Stack(
            alignment: Alignment.center,
            children: [
              MediaPlaceholder(icon: Icons.movie_outlined, height: 200, label: _loading ? l.videoLoading : null, showIcon: _loading),
              if (!_loading) const _PlayBadge(),
            ],
          ),
        ),
      );
    }
    final aspect = c.value.aspectRatio.clamp(.4, 2.6);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : 320.0;
        final h = (w / aspect).clamp(120.0, widget.maxHeight);
        return Container(
          color: Colors.black,
          height: h,
          width: double.infinity,
          child: GestureDetector(
            onTap: _toggle,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(aspectRatio: aspect, child: VideoPlayer(c)),
                AnimatedOpacity(
                  opacity: c.value.isPlaying ? 0 : 1,
                  duration: Motion.of(context).fast,
                  child: Semantics(
                    button: true,
                    label: c.value.isPlaying ? l.pause : l.play,
                    child: const _PlayBadge(),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(
                    c,
                    allowScrubbing: true,
                    padding: const EdgeInsets.only(top: Space.sm),
                    colors: VideoProgressColors(playedColor: pal.accent, bufferedColor: Colors.white24, backgroundColor: Colors.white10),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge();
  @override
  Widget build(BuildContext context) => Container(
    width: 56,
    height: 56,
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), shape: BoxShape.circle),
    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
  );
}

/// Full-screen player for a workspace video.
class VideoViewerPage extends StatelessWidget {
  final String path;
  const VideoViewerPage({super.key, required this.path});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(p.basename(path), textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    body: Center(
      child: InlineVideo(file: File(path), autoplay: true, maxHeight: MediaQuery.sizeOf(context).height * .8),
    ),
  );
}
