/// Voice input (speech to text) and read-aloud (text to speech) through the
/// phone's own engines (Kotlin VoiceController). Nothing is recorded or sent
/// by the app itself.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;

import 'native.dart';

/// The recognizer language for the app language: Persian → fa-IR, else en-US.
String sttLangFor(String appLanguageCode) => appLanguageCode == 'fa' ? 'fa-IR' : 'en-US';

/// The voice for a reply: Persian text → fa-IR, anything else → en-US.
String ttsLangFor(String text) {
  final t = text.trim();
  if (t.isEmpty) return 'en-US';
  return intl.Bidi.detectRtlDirectionality(t.length > 600 ? t.substring(0, 600) : t) ? 'fa-IR' : 'en-US';
}

/// Markdown → what is worth saying: code blocks, images, tables' rules and
/// markup are dropped; link text is kept, URLs are not; LaTeX is skipped.
String speakableText(String md) {
  var t = md.replaceAll('\r\n', '\n');
  t = t.replaceAll(RegExp(r'```[\s\S]*?(```|$)'), ' ');
  t = t.replaceAll(RegExp(r'\$\$[\s\S]*?\$\$|\\\[[\s\S]*?\\\]'), ' ');
  t = t.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ');
  t = t.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!);
  t = t.replaceAll(RegExp(r'https?://\S+'), ' ');
  t = t.replaceAll(RegExp(r'^\s*\|?\s*:?-{3,}.*$', multiLine: true), ' ');
  t = t.replaceAll(RegExp(r'^\s{0,3}(#{1,6}|>|[-*+]|\d+[.)])\s+', multiLine: true), '');
  t = t.replaceAll(RegExp(r'[*_~`|#]'), ' ');
  t = t.replaceAll(RegExp(r'[ \t]+'), ' ');
  t = t.replaceAll(RegExp(r'\n\s*\n+'), '\n');
  return t.trim();
}

enum SttResult { started, denied, unavailable, busy }

/// Speech to text. [partial] follows what is heard; [listening] is true
/// from start until the recognizer ends (final text, error or cancel).
class SpeechInput {
  final NativeBridge native;
  final ValueNotifier<bool> listening = ValueNotifier(false);
  final ValueNotifier<String> partial = ValueNotifier('');

  /// Called with the final text, and with an error code (Android
  /// SpeechRecognizer.ERROR_*) when recognition fails.
  void Function(String text)? onFinal;
  void Function(int code)? onError;

  SpeechInput(this.native) {
    NativeEvents.listenArgs('sttPartial', _partial);
    NativeEvents.listenArgs('sttFinal', _final);
    NativeEvents.listenArgs('sttError', _error);
    NativeEvents.listenArgs('sttEnd', _end);
  }

  void _partial(Object? a) {
    if (listening.value && a is String) partial.value = a;
  }

  void _final(Object? a) {
    if (a is String && a.trim().isNotEmpty) onFinal?.call(a.trim());
  }

  void _error(Object? a) => onError?.call(a is int ? a : -1);

  void _end(Object? _) {
    listening.value = false;
    partial.value = '';
  }

  Future<SttResult> start(String lang) async {
    if (listening.value) return SttResult.busy;
    String r;
    try {
      r = await native.sttStart(lang);
    } on PlatformException {
      r = 'unavailable';
    } on MissingPluginException {
      r = 'unavailable';
    }
    final res = SttResult.values.firstWhere((e) => e.name == r, orElse: () => SttResult.unavailable);
    if (res == SttResult.started) {
      partial.value = '';
      listening.value = true;
    }
    return res;
  }

  /// Stops listening; the final text still arrives.
  Future<void> stop() async {
    try {
      await native.sttStop();
    } catch (_) {
      _end(null);
    }
  }

  Future<void> cancel() async {
    try {
      await native.sttCancel();
    } catch (_) {}
    _end(null);
  }

  void dispose() {
    NativeEvents.cancelArgs('sttPartial', _partial);
    NativeEvents.cancelArgs('sttFinal', _final);
    NativeEvents.cancelArgs('sttError', _error);
    NativeEvents.cancelArgs('sttEnd', _end);
  }
}

enum TtsResult { ok, nolang, unavailable, busy }

/// Text to speech. [speakingId] is the message being read, or null.
class SpeechOutput {
  final NativeBridge native;
  final ValueNotifier<String?> speakingId = ValueNotifier(null);

  SpeechOutput(this.native) {
    NativeEvents.listenArgs('ttsDone', _done);
  }

  void _done(Object? _) => speakingId.value = null;

  /// Reads [markdown] (message [id]) aloud; a second call for the same id stops it.
  Future<TtsResult> toggle(String id, String markdown) async {
    if (speakingId.value == id) {
      await stop();
      return TtsResult.ok;
    }
    final text = speakableText(markdown);
    if (text.isEmpty) return TtsResult.ok;
    String r;
    try {
      r = await native.ttsSpeak(text, ttsLangFor(text));
    } on PlatformException {
      r = 'unavailable';
    } on MissingPluginException {
      r = 'unavailable';
    }
    final res = TtsResult.values.firstWhere((e) => e.name == r, orElse: () => TtsResult.unavailable);
    if (res == TtsResult.ok) speakingId.value = id;
    return res;
  }

  Future<void> stop() async {
    speakingId.value = null;
    try {
      await native.ttsStop();
    } catch (_) {}
  }

  void dispose() => NativeEvents.cancelArgs('ttsDone', _done);
}
