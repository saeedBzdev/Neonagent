import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../tools/file_tools.dart' show isInsideReal;
import 'artifacts.dart' show mimeOfPath;

/// Content-Security-Policy for previews: scripts, styles, fonts and images
/// may come from the site itself or https CDNs, but the page can only talk
/// (fetch, XHR, WebSocket, forms) to its own folder on this server.
const kPreviewCsp =
    "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; "
    "script-src 'self' 'unsafe-inline' 'unsafe-eval' blob: https:; "
    "style-src 'self' 'unsafe-inline' https:; "
    "font-src 'self' data: https:; "
    "img-src 'self' data: blob: https:; "
    "media-src 'self' data: blob:; "
    "connect-src 'self'; "
    "form-action 'self'; "
    "frame-src 'self'; "
    "object-src 'none'; "
    "base-uri 'self'";

/// A tiny HTTP server on this phone's loopback that serves a website the
/// agent wrote into the workspace, so its relative CSS, JS (including ES
/// modules) and images load in the in-app preview exactly as on a real host.
///
/// Each served folder gets a random path prefix (`/<token>/…`); nothing
/// outside the registered folders is reachable (symbolic links included),
/// and the server only listens on 127.0.0.1. A page directly in the
/// workspace root, in `uploads/`, or outside the workspace is served alone
/// (single-file mode), never with its whole folder.
class SiteServer {
  SiteServer._();
  static final SiteServer instance = SiteServer._();

  HttpServer? _server;
  final Map<String, String> _roots = {}; // token -> absolute folder
  final Map<String, String> _single = {}; // token -> the one absolute file it serves
  final _rand = Random.secure();

  /// Port the server listens on (null until the first [urlFor]).
  int? get port => _server?.port;

  String _token() => List.generate(16, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[_rand.nextInt(36)]).join();

  /// URL of [file] (absolute). With [workspace], the file's folder is served
  /// only when it is a sub-folder of the workspace other than `uploads/`;
  /// otherwise just the file itself.
  Future<Uri> urlFor(String file, {String? workspace}) async {
    final abs = p.normalize(p.absolute(file));
    final root = p.dirname(abs);
    final s = await _start();
    if (workspace != null && !_folderIsSafe(root, p.normalize(p.absolute(workspace)))) {
      var token = _single.entries.where((e) => e.value == abs).map((e) => e.key).firstOrNull;
      if (token == null) _single[token = _token()] = abs;
      return Uri.parse('http://127.0.0.1:${s.port}/$token/${Uri.encodeComponent(p.basename(abs))}');
    }
    var token = _roots.entries.where((e) => e.value == root).map((e) => e.key).firstOrNull;
    if (token == null) _roots[token = _token()] = root;
    final rel = p.split(p.relative(abs, from: root)).map(Uri.encodeComponent).join('/');
    return Uri.parse('http://127.0.0.1:${s.port}/$token/$rel');
  }

  static bool _folderIsSafe(String folder, String ws) {
    if (!p.isWithin(ws, folder)) return false; // the root itself or outside it
    final uploads = p.join(ws, 'uploads');
    return folder != uploads && !p.isWithin(uploads, folder);
  }

  Future<HttpServer> _start() async {
    final running = _server;
    if (running != null) return running;
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen(_handle, onError: (_) {});
    return _server = s;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final parts = req.uri.pathSegments;
      final single = parts.isEmpty ? null : _single[parts.first];
      final root = parts.isEmpty ? null : (_roots[parts.first] ?? (single == null ? null : p.dirname(single)));
      if (root == null || (req.method != 'GET' && req.method != 'HEAD')) {
        res.statusCode = HttpStatus.notFound;
        await res.close();
        return;
      }
      var path = p.normalize(p.joinAll([root, ...parts.skip(1)]));
      if (single != null && path != single) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      if (path != root && !p.isWithin(root, path)) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      if (await Directory(path).exists()) path = p.join(path, 'index.html');
      if (!isInsideReal(root, path) || (single != null && !isInsideReal(p.dirname(single), path))) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }
      final f = File(path);
      if (!await f.exists()) {
        res.statusCode = HttpStatus.notFound;
        res.headers.contentType = ContentType.html;
        res.write('<!doctype html><meta charset="utf-8"><p style="font-family:sans-serif">Not found: ${p.basename(path)}</p>');
        await res.close();
        return;
      }
      final mime = mimeOfPath(path);
      final text = mime.startsWith('text/') || mime == 'application/json' || mime == 'image/svg+xml' || mime == 'application/xml';
      res.headers
        ..set(HttpHeaders.contentTypeHeader, text ? '$mime; charset=utf-8' : mime)
        ..set(HttpHeaders.cacheControlHeader, 'no-store')
        ..set('Content-Security-Policy', kPreviewCsp)
        ..set('X-Content-Type-Options', 'nosniff')
        ..set('Referrer-Policy', 'no-referrer');
      res.contentLength = await f.length();
      if (req.method == 'HEAD') {
        await res.close();
        return;
      }
      await res.addStream(f.openRead());
      await res.close();
    } catch (_) {
      try {
        res.statusCode = HttpStatus.internalServerError;
        await res.close();
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
