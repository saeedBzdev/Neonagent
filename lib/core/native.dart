import 'package:flutter/services.dart';

/// Thin wrapper over the app's own Kotlin code (MainActivity). No
/// third-party plugins involved, and no access to the phone screen.
class NativeBridge {
  static const _ch = MethodChannel('neonagent/native');
  const NativeBridge();

  Future<T?> _call<T>(String m, [Map<String, dynamic>? a]) => _ch.invokeMethod<T>(m, a);

  Future<String> filesDir() async => (await _call<String>('filesDir')) ?? '';

  /// Text another app shared to Neon (share sheet), once; null when none is waiting.
  Future<String?> takeSharedText() => _call<String>('takeSharedText');

  /// Opens the system file picker (SAF). Returns {name, size, text} or null if cancelled.
  Future<Map<String, dynamic>?> pickFile({int maxBytes = 1 << 20}) async {
    final r = await _call<Map>('pickFile', {'maxBytes': maxBytes});
    return r == null ? null : Map<String, dynamic>.from(r);
  }

  /// SAF "save as": the user chooses where. Returns the content URI or null.
  Future<String?> saveFile(String name, String content) => _call<String>('saveFile', {'name': name, 'content': content});

  /// Opens the system picker for one or more attachments. Each picked file is
  /// copied into [dir]; images are downscaled to at most [maxDim] px and about
  /// [maxImageBytes]. Returns one map per file: {name, path, mime, size, kind
  /// (image | pdf | other), binary, pdfText?, error?}; empty if cancelled.
  /// [source]: `gallery` (Android Photo Picker, several images), `camera`
  /// (one photo) or `files` (system document picker, any type, several).
  Future<List<Map<String, dynamic>>> pickAttachments({
    required String dir,
    String source = 'files',
    int maxItems = 4,
    int maxImageBytes = 1536 * 1024,
    int maxDim = 1600,
    int maxFileBytes = 20 << 20,
  }) async {
    final r = await _call<List>('pickAttachments', {
      'dir': dir,
      'source': source,
      'maxItems': maxItems,
      'maxImageBytes': maxImageBytes,
      'maxDim': maxDim,
      'maxFileBytes': maxFileBytes,
    });
    return [for (final e in r ?? const []) Map<String, dynamic>.from(e as Map)];
  }

  /// SAF "save as" for an existing file (e.g. a generated image). Returns the content URI or null.
  Future<String?> saveFileFrom(String path, String name, String mime) => _call<String>('saveFileFrom', {'path': path, 'name': name, 'mime': mime});

  /// Hands a workspace file to another app: "Open with…" chooser, or the
  /// share sheet when [share] is true (FileProvider content URI, read-only).
  Future<bool> openFile(String path, {String? mime, bool share = false, String? title}) async =>
      (await _call<bool>('openFile', {'path': path, 'mime': mime ?? '', 'share': share, 'title': ?title})) ?? false;

  /// Opens a link in the phone's browser.
  Future<bool> openUrl(String url) async => (await _call<bool>('openUrl', {'url': url})) ?? false;

  /// Launcher apps whose label or package contains [name].
  Future<List<Map<String, String>>> findApps(String name) async {
    final r = await _call<List>('findApps', {'name': name}) ?? [];
    return [for (final e in r) Map<String, String>.from(e as Map)];
  }

  Future<bool> launch(String pkg) async => (await _call<bool>('launch', {'pkg': pkg})) ?? false;
}
