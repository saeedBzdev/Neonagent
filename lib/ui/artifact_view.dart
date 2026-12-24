import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:webview_flutter/webview_flutter.dart';

import '../core/artifacts.dart';
import '../core/native.dart';
import '../core/net_guard.dart' show isLocalHostLiteral;
import '../core/site_server.dart';
import '../l10n/app_localizations.dart';
import '../tools/file_tools.dart' show isInsideReal, safeJoin;
import '../tools/tool.dart' show ToolFailure;
import 'attachments.dart' show openImageViewer;
import 'media/media_image.dart';
import 'media/video_view.dart';
import 'tokens.dart';
import 'markdown_style.dart';
import 'motion.dart';
import 'theme.dart';

/// Builds the live web preview. Tests and screenshots replace it, since a
/// platform WebView cannot render there.
typedef WebPreviewBuilder = Widget Function(BuildContext context, String file, {required bool interactive, String? workspace});

WebPreviewBuilder webPreviewBuilder = _platformWebPreview;

Widget _platformWebPreview(BuildContext context, String file, {required bool interactive, String? workspace}) {
  if (kIsWeb || !Platform.isAndroid) return SitePlaceholder(file: file);
  return SiteWebView(file: file, interactive: interactive, workspace: workspace);
}

String artifactLabel(L l, ArtifactKind k) => switch (k) {
  ArtifactKind.html => l.artifactWebsite,
  ArtifactKind.image => l.artifactImage,
  ArtifactKind.video => l.artifactVideo,
  ArtifactKind.markdown || ArtifactKind.text || ArtifactKind.pdf => l.artifactDocument,
  ArtifactKind.code => l.artifactCode,
  ArtifactKind.other => l.artifactFile,
};

IconData artifactIcon(ArtifactKind k) => switch (k) {
  ArtifactKind.html => Icons.language_rounded,
  ArtifactKind.image => Icons.image_outlined,
  ArtifactKind.video => Icons.movie_outlined,
  ArtifactKind.markdown => Icons.article_outlined,
  ArtifactKind.code => Icons.code_rounded,
  ArtifactKind.text => Icons.notes_rounded,
  ArtifactKind.pdf => Icons.picture_as_pdf_outlined,
  ArtifactKind.other => Icons.insert_drive_file_outlined,
};

String _size(int b) => b < 1024
    ? '$b B'
    : b < 1024 * 1024
    ? '${(b / 1024).toStringAsFixed(b < 10240 ? 1 : 0)} KB'
    : '${(b / 1024 / 1024).toStringAsFixed(1)} MB';

/// Where a navigation inside a site preview may go.
enum PreviewNav { stay, external, block }

/// Decides a preview navigation to [target] for a page served at [served]:
/// the same loopback origin and token folder stays; public http(s) links
/// open outside; any other port on this phone, other schemes (intent:,
/// file:, content:, javascript:, …) and other local folders are blocked.
PreviewNav previewNavigation(String target, Uri served) {
  if (target == 'about:blank' || target.startsWith('about:srcdoc')) return PreviewNav.stay;
  final u = Uri.tryParse(target);
  if (u == null) return PreviewNav.block;
  if (u.scheme == 'data' || u.scheme == 'blob') return PreviewNav.stay;
  if (u.scheme != 'http' && u.scheme != 'https') return PreviewNav.block;
  final tokenPrefix = served.pathSegments.isEmpty ? '' : '/${served.pathSegments.first}/';
  if (u.host == served.host && u.port == served.port && u.scheme == served.scheme) {
    return u.path.startsWith(tokenPrefix) ? PreviewNav.stay : PreviewNav.block;
  }
  if (isLocalHostLiteral(u.host)) return PreviewNav.block;
  return PreviewNav.external;
}

/// The absolute path of a workspace file named by a link or card: relative
/// paths are joined safely; absolute ones must already be inside the
/// workspace. Null when it would escape (`..`, other app folders, symlinks).
String? resolveWorkspaceFile(String workspace, String rel) {
  if (workspace.isEmpty) return null;
  try {
    if (p.isAbsolute(rel)) {
      final ws = p.normalize(p.absolute(workspace));
      final full = p.normalize(rel);
      if (!p.isWithin(ws, full) || !isInsideReal(ws, full)) return null;
      return full;
    }
    return safeJoin(workspace, rel);
  } on ToolFailure {
    return null;
  }
}

/// Opens a workspace file full screen in the app (site, image, text, code).
Future<void> openArtifact(BuildContext context, String workspace, String rel, {NativeBridge native = const NativeBridge()}) {
  final full = resolveWorkspaceFile(workspace, rel);
  if (full == null || !File(full).existsSync()) {
    showToast(context, Icons.error_outline, L.of(context).artifactMissing);
    return Future.value();
  }
  if (artifactKindOf(full) == ArtifactKind.image) return openImageViewer(context, full, p.basename(full));
  if (artifactKindOf(full) == ArtifactKind.video) {
    return Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoViewerPage(path: full)));
  }
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArtifactViewerPage(path: full, workspace: workspace, native: native)));
}

Future<void> _openWith(BuildContext context, NativeBridge native, String full, {bool share = false}) async {
  final l = L.of(context);
  try {
    final ok = await native.openFile(full, mime: mimeOfPath(full), share: share, title: p.basename(full));
    if (!ok && context.mounted) showToast(context, Icons.info_outline, l.noAppToOpen);
  } catch (e) {
    if (context.mounted) showToast(context, Icons.error_outline, l.noAppToOpen);
  }
}

Future<void> _save(BuildContext context, NativeBridge native, String full) async {
  final l = L.of(context);
  try {
    final uri = await native.saveFileFrom(full, p.basename(full), mimeOfPath(full));
    if (uri != null && context.mounted) showToast(context, Icons.check_circle_outline, l.saved);
  } catch (e) {
    if (context.mounted) showToast(context, Icons.error_outline, e.toString());
  }
}

/// A file the agent made, shown in the chat: a small preview (live site,
/// image, first lines of text) and View / Open with… / Share / Save.
class ArtifactCard extends StatelessWidget {
  final String path; // workspace-relative
  final String workspace;
  final NativeBridge native;
  const ArtifactCard({super.key, required this.path, required this.workspace, this.native = const NativeBridge()});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final full = p.isAbsolute(path) ? path : p.join(workspace, path);
    final f = File(full);
    final exists = f.existsSync();
    final kind = artifactKindOf(full);
    // LTR isolate keeps "261 B" in order inside Persian text.
    final size = exists ? '\u2066${_size(f.lengthSync())}\u2069' : l.artifactMissing;
    void view() {
      Haptics.tap();
      openArtifact(context, workspace, full, native: native);
    }

    Widget? preview;
    if (exists) {
      preview = switch (kind) {
        ArtifactKind.html => SizedBox(
          height: 200,
          child: IgnorePointer(child: webPreviewBuilder(context, full, interactive: false, workspace: workspace)),
        ),
        ArtifactKind.image => MediaImage(file: f),
        ArtifactKind.video => InlineVideo(file: f),
        ArtifactKind.markdown || ArtifactKind.code || ArtifactKind.text => _TextPeek(file: f, prose: kind != ArtifactKind.code),
        _ => null,
      };
    }
    return Semantics(
      container: true,
      label: '${artifactLabel(l, kind)}: ${p.basename(full)}',
      child: Material(
        color: pal.surface,
        borderRadius: Radii.card,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (preview != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xs + 2, Space.xs + 2, Space.xs + 2, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.lg - 6),
                  // A video handles its own taps (play / pause).
                  child: kind == ArtifactKind.video ? preview : InkWell(onTap: view, child: preview),
                ),
              ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.md, Space.xs, Space.xs),
              child: Row(
                children: [
                  IconTile(artifactIcon(kind), size: 34),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          p.basename(full),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 14.5, height: 1.35),
                        ),
                        Text(
                          '${artifactLabel(l, kind)} · $size',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.muted, fontSize: TypeScale.caption, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (exists)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(Space.xs, 0, Space.xs, Space.xs),
                child: Row(
                  children: [
                    if (kind != ArtifactKind.pdf && kind != ArtifactKind.other)
                      TextButton.icon(
                        onPressed: view,
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: Text(l.artifactView),
                        style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: pal.text),
                      ),
                    TextButton.icon(
                      onPressed: () => _openWith(context, native, full),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(l.openWith),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: pal.text),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: l.share,
                      onPressed: () => _openWith(context, native, full, share: true),
                      icon: Icon(Icons.share_outlined, size: 20, color: pal.muted),
                    ),
                    IconButton(
                      tooltip: l.saveToPhone,
                      onPressed: () => _save(context, native, full),
                      icon: Icon(Icons.download_rounded, size: 20, color: pal.muted),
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

/// First lines of a text file, in a calm mono block that fades out.
class _TextPeek extends StatelessWidget {
  final File file;

  /// Notes and text read in the app font and their own direction; code stays mono, left-to-right.
  final bool prose;
  const _TextPeek({required this.file, this.prose = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    String text;
    try {
      final raf = file.openSync();
      final bytes = raf.readSync(1600);
      raf.closeSync();
      text = _decode(bytes);
    } catch (_) {
      text = '';
    }
    final lines = text.split('\n').take(9).join('\n');
    return Container(
      height: 150,
      width: double.infinity,
      color: pal.bg,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: [0, .7, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: Text(
          lines,
          textDirection: prose && intl.Bidi.detectRtlDirectionality(lines) ? TextDirection.rtl : TextDirection.ltr,
          overflow: TextOverflow.clip,
          style: prose
              ? TextStyle(fontFamily: 'Vazirmatn', fontSize: 13.5, height: 1.7, color: pal.text)
              : TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Vazirmatn'], fontSize: 12, height: 1.5, color: pal.text),
        ),
      ),
    );
  }

  static String _decode(List<int> b) {
    try {
      return const Utf8Decoder(allowMalformed: true).convert(b);
    } catch (_) {
      return '';
    }
  }
}

/// Before the WebView exists (tests, non-Android): the page title on a quiet surface.
class SitePlaceholder extends StatelessWidget {
  final String file;
  const SitePlaceholder({super.key, required this.file});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    var title = p.basename(file);
    try {
      final head = File(file).readAsStringSync();
      final m = RegExp(r'<title[^>]*>([^<]{1,120})</title>', caseSensitive: false).firstMatch(head);
      if (m != null) title = m.group(1)!.trim();
    } catch (_) {}
    return Container(
      color: pal.dark ? const Color(0xFF16181C) : const Color(0xFFF4F6F8),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.language_rounded, size: 28, color: pal.muted),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: pal.text, fontSize: 15, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// The site, served from its own folder over loopback so relative CSS/JS load.
class SiteWebView extends StatefulWidget {
  final String file;
  final bool interactive;
  final void Function(WebViewController c)? onController;

  /// The app workspace: decides whether the page's folder may be served.
  final String? workspace;
  const SiteWebView({super.key, required this.file, this.interactive = true, this.onController, this.workspace});
  @override
  State<SiteWebView> createState() => _SiteWebViewState();
}

class _SiteWebViewState extends State<SiteWebView> {
  WebViewController? _c;
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final url = await SiteServer.instance.urlFor(widget.file, workspace: widget.workspace);
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.white)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (v) {
              if (mounted) setState(() => _progress = v);
            },
            onNavigationRequest: (r) {
              switch (previewNavigation(r.url, url)) {
                case PreviewNav.stay:
                  return NavigationDecision.navigate;
                case PreviewNav.external:
                  // Links out never load in the preview; a top-level one opens in
                  // the browser (full view only). Sub-frames never open anything.
                  if (widget.interactive && r.isMainFrame) const NativeBridge().openUrl(r.url);
                  return NavigationDecision.prevent;
                case PreviewNav.block:
                  return NavigationDecision.prevent;
              }
            },
          ),
        );
      await c.loadRequest(url);
      widget.onController?.call(c);
      if (mounted) setState(() => _c = c);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!, style: TextStyle(color: context.pal.muted, fontSize: 13)),
        ),
      );
    }
    if (c == null) return SitePlaceholder(file: widget.file);
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: c)),
        if (widget.interactive && _progress < 100)
          Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(value: _progress / 100, minHeight: 2)),
      ],
    );
  }
}

/// Full-screen, in-app view of a file the agent made.
class ArtifactViewerPage extends StatefulWidget {
  final String path; // absolute
  final String workspace;
  final NativeBridge native;
  const ArtifactViewerPage({super.key, required this.path, required this.workspace, this.native = const NativeBridge()});
  @override
  State<ArtifactViewerPage> createState() => _ArtifactViewerPageState();
}

class _ArtifactViewerPageState extends State<ArtifactViewerPage> {
  WebViewController? _web;
  bool _source = false;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final full = widget.path;
    final kind = artifactKindOf(full);
    Widget body;
    switch (kind) {
      case ArtifactKind.html when !_source:
        body = kIsWeb || !Platform.isAndroid
            ? webPreviewBuilder(context, full, interactive: true, workspace: widget.workspace)
            : SiteWebView(file: full, workspace: widget.workspace, onController: (c) => _web = c);
      case ArtifactKind.markdown when !_source:
        String md;
        try {
          md = File(full).readAsStringSync();
        } catch (_) {
          md = '';
        }
        body = SelectionArea(
          child: Markdown(
            data: md,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            styleSheet: markdownStyle(pal),
            onTapLink: (_, href, _) {
              if (href != null && (href.startsWith('http://') || href.startsWith('https://'))) widget.native.openUrl(href);
            },
          ),
        );
      case ArtifactKind.html || ArtifactKind.markdown || ArtifactKind.code || ArtifactKind.text:
        String text;
        try {
          final f = File(full);
          text = f.lengthSync() > 1 << 20 ? '${f.readAsStringSync().substring(0, 1 << 20)}\n…' : f.readAsStringSync();
        } catch (_) {
          text = l.previewUnavailable;
        }
        body = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          child: SelectableText(
            text,
            textDirection: TextDirection.ltr,
            style: TextStyle(fontFamily: 'monospace', fontFamilyFallback: const ['Vazirmatn'], fontSize: 13, height: 1.55, color: pal.text),
          ),
        );
      default:
        body = Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(artifactIcon(kind), size: 48, color: pal.muted),
                const SizedBox(height: 16),
                Text(l.previewUnavailable, textAlign: TextAlign.center, style: TextStyle(color: pal.muted)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _openWith(context, widget.native, full),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(l.openWith),
                ),
              ],
            ),
          ),
        );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(p.basename(full), maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
        actions: [
          if (kind == ArtifactKind.html && !_source)
            IconButton(tooltip: l.reload, icon: const Icon(Icons.refresh_rounded), onPressed: () => _web?.reload()),
          if (kind == ArtifactKind.html || kind == ArtifactKind.markdown)
            IconButton(
              tooltip: _source ? l.artifactView : l.viewSource,
              icon: Icon(_source ? Icons.visibility_outlined : Icons.code_rounded),
              onPressed: () => setState(() => _source = !_source),
            ),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'open' => _openWith(context, widget.native, full),
              'share' => _openWith(context, widget.native, full, share: true),
              _ => _save(context, widget.native, full),
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'open', child: Text(l.openWith)),
              PopupMenuItem(value: 'share', child: Text(l.share)),
              PopupMenuItem(value: 'save', child: Text(l.saveToPhone)),
            ],
          ),
        ],
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}
