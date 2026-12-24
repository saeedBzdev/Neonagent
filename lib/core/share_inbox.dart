/// Text shared to Neon Agent from other apps (Android share sheet).
///
/// The text is untrusted: it is cleaned here and only ever placed in the
/// composer as a draft for the user to read, edit and send themselves.
library;

import 'package:flutter/services.dart';

/// Longest shared text kept (the native side caps at the same size).
const int kMaxSharedChars = 20000;

/// Cleans shared text: CRLF → LF, control characters and invisible bidi
/// overrides (which could disguise what the text says) removed, runs of
/// blank lines squeezed, trimmed and capped. Null when nothing is left.
String? cleanSharedText(String? raw) {
  if (raw == null) return null;
  var t = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  t = t.replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F\u202A-\u202E\u2066-\u2069\uFEFF]'), '');
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (t.isEmpty) return null;
  if (t.length > kMaxSharedChars) t = t.substring(0, kMaxSharedChars);
  return t;
}

/// Pulls shared text from the native side: once at start (cold start from the
/// share sheet) and again whenever Android hands a new share to the running
/// app (warm start), then calls [onText] with the cleaned text.
class ShareInbox {
  static const _events = MethodChannel('neonagent/events');
  final Future<String?> Function() take;
  final void Function(String text) onText;
  bool _closed = false;

  ShareInbox({required this.take, required this.onText});

  /// Starts listening and checks for a share that launched the app.
  Future<void> start() async {
    _events.setMethodCallHandler((call) async {
      if (call.method == 'shareReceived') await check();
      return null;
    });
    await check();
  }

  Future<void> check() async {
    if (_closed) return;
    String? raw;
    try {
      raw = await take();
    } on PlatformException {
      return;
    } on MissingPluginException {
      return; // not on Android (tests, desktop)
    }
    final t = cleanSharedText(raw);
    if (t != null && !_closed) onText(t);
  }

  void dispose() {
    _closed = true;
    _events.setMethodCallHandler(null);
  }
}
