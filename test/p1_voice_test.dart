// Priority 1 / item 5: voice input (STT) and read aloud (TTS).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/voice.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:neonagent/ui/theme.dart';
import 'package:neonagent/ui/voice_widgets.dart';

const native = MethodChannel('neonagent/native');

final calls = <MethodCall>[];
String sttReply = 'started';
String ttsReply = 'ok';

void fakeNative(WidgetTester tester) {
  calls.clear();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, (c) async {
    calls.add(c);
    return switch (c.method) {
      'sttStart' => sttReply,
      'ttsSpeak' => ttsReply,
      _ => true,
    };
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
}

Future<void> event(WidgetTester tester, String name, [Object? args]) async {
  await NativeEvents.dispatch(MethodCall(name, args));
  await tester.pump();
}

Widget host(Widget child, {String lang = 'en'}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  locale: Locale(lang),
  supportedLocales: L.supportedLocales,
  localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('text helpers', () {
    test('recognizer language follows the app language', () {
      expect(sttLangFor('fa'), 'fa-IR');
      expect(sttLangFor('en'), 'en-US');
    });

    test('the reading voice follows the reply text', () {
      expect(ttsLangFor('سلام، حالت چطوره؟'), 'fa-IR');
      expect(ttsLangFor('Hello there'), 'en-US');
    });

    test('speakable text drops code, math, URLs and markup but keeps words', () {
      const md = '# Title\n\nSee [the docs](https://x.test/a) and **bold** text.\n\n```dart\nvoid main() {}\n```\n\n'
          '| a | b |\n|---|---|\n| 1 | 2 |\n\n\$\$x^2\$\$\n\n- item one\n> quote https://y.test';
      final t = speakableText(md);
      expect(t, contains('Title'));
      expect(t, contains('the docs'));
      expect(t, contains('bold'));
      expect(t, contains('item one'));
      expect(t, isNot(contains('void main')));
      expect(t, isNot(contains('https://')));
      expect(t, isNot(contains('x^2')));
      expect(t, isNot(contains('**')));
      expect(t, isNot(contains('---')));
    });
  });

  group('mic button', () {
    testWidgets('dictates live after typed text, in fa-IR for the Persian UI; nothing is sent', (tester) async {
      fakeNative(tester);
      sttReply = 'started';
      final sp = SpeechInput(const NativeBridge());
      addTearDown(sp.dispose);
      final c = TextEditingController(text: 'سلام');
      await tester.pumpWidget(host(MicButton(speech: sp, controller: c), lang: 'fa'));
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(calls.single.method, 'sttStart');
      expect(calls.single.arguments, {'lang': 'fa-IR'});
      expect(sp.listening.value, isTrue);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

      await event(tester, 'sttPartial', 'حال');
      expect(c.text, 'سلام حال');
      await event(tester, 'sttPartial', 'حال شما');
      expect(c.text, 'سلام حال شما');
      await event(tester, 'sttFinal', 'حال شما چطور است');
      await event(tester, 'sttEnd');
      expect(c.text, 'سلام حال شما چطور است');
      expect(sp.listening.value, isFalse);
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);

      // Tap while listening stops (the final text still arrives).
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(calls.map((c) => c.method), ['sttStart', 'sttStart', 'sttStop']);
    });

    testWidgets('a denied microphone shows how to allow it', (tester) async {
      fakeNative(tester);
      sttReply = 'denied';
      final sp = SpeechInput(const NativeBridge());
      addTearDown(sp.dispose);
      await tester.pumpWidget(host(MicButton(speech: sp, controller: TextEditingController())));
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(sp.listening.value, isFalse);
      expect(find.textContaining('Microphone access was not allowed'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('recognizer errors become short messages', (tester) async {
      fakeNative(tester);
      sttReply = 'started';
      final sp = SpeechInput(const NativeBridge());
      addTearDown(sp.dispose);
      await tester.pumpWidget(host(MicButton(speech: sp, controller: TextEditingController())));
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      await event(tester, 'sttError', 7);
      await event(tester, 'sttEnd');
      expect(find.text("Didn't catch that. Try again."), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('read aloud', () {
    testWidgets('only on finished replies; toggles and follows ttsDone', (tester) async {
      fakeNative(tester);
      ttsReply = 'ok';
      final tts = SpeechOutput(const NativeBridge());
      addTearDown(tts.dispose);
      final msg = ChatMessage(role: 'assistant', content: 'Hello **world**');
      await tester.pumpWidget(host(SizedBox(
        width: 400,
        child: AssistantBlock(msg: msg, workspace: '', streaming: true, canRegenerate: false, onRegenerate: () {}, tts: tts),
      )));
      expect(find.byTooltip('Read aloud'), findsNothing, reason: 'not while streaming');

      await tester.pumpWidget(host(SizedBox(
        width: 400,
        child: AssistantBlock(msg: msg, workspace: '', streaming: false, canRegenerate: false, onRegenerate: () {}, tts: tts),
      )));
      await tester.tap(find.byTooltip('Read aloud'));
      await tester.pump();
      expect(calls.single.method, 'ttsSpeak');
      expect(calls.single.arguments, {'text': 'Hello world', 'lang': 'en-US'});
      expect(find.byTooltip('Stop reading'), findsOneWidget);
      await event(tester, 'ttsDone');
      expect(find.byTooltip('Read aloud'), findsOneWidget);

      await tester.tap(find.byTooltip('Read aloud'));
      await tester.pump();
      await tester.tap(find.byTooltip('Stop reading'));
      await tester.pump();
      expect(calls.last.method, 'ttsStop');
      expect(find.byTooltip('Read aloud'), findsOneWidget);
    });

    testWidgets('no installed voice for the language says so', (tester) async {
      fakeNative(tester);
      ttsReply = 'nolang';
      final tts = SpeechOutput(const NativeBridge());
      addTearDown(tts.dispose);
      await tester.pumpWidget(host(ReadAloudButton(tts: tts, messageId: 'm', text: 'سلام دنیا'), lang: 'fa'));
      await tester.tap(find.byType(IconButton));
      await tester.pump();
      expect(calls.single.arguments, {'text': 'سلام دنیا', 'lang': 'fa-IR'});
      expect(find.textContaining('صدایی برای این زبان نصب نیست'), findsOneWidget);
      expect(tts.speakingId.value, isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  test('manifest: RECORD_AUDIO and the speech/TTS service queries', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(m, contains('android.permission.RECORD_AUDIO'));
    expect(m, contains('<action android:name="android.speech.RecognitionService"/>'));
    expect(m, contains('<action android:name="android.intent.action.TTS_SERVICE"/>'));
    final kt = File('android/app/src/main/kotlin/com/saeedbz/neonagent/MainActivity.kt').readAsStringSync();
    expect(kt, contains('requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO)'));
  });
}
