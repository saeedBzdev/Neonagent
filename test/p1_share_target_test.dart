// Priority 1 / item 3: Android share target (text and links) as a composer draft.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/core/share_inbox.dart';
import 'package:neonagent/main.dart';

const native = MethodChannel('neonagent/native');

/// Fakes MainActivity: [pending] is handed out once by takeSharedText.
String? pending;
void fakeNative(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, (call) async {
    if (call.method == 'takeSharedText') {
      final t = pending;
      pending = null;
      return t;
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
}

/// What MainActivity.onNewIntent does on a warm start.
Future<void> nudge(WidgetTester tester) async {
  const codec = StandardMethodCodec();
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'neonagent/events',
    codec.encodeMethodCall(const MethodCall('shareReceived')),
    (_) {},
  );
}

String composerText(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField).last).controller!.text;

void main() {
  group('cleanSharedText', () {
    test('keeps text and links, drops control and bidi-override characters', () {
      expect(cleanSharedText('  Read this\r\nhttps://example.com/a?b=1  '), 'Read this\nhttps://example.com/a?b=1');
      expect(cleanSharedText('pay\u202Eexe.txt\u0007'), 'payexe.txt');
      expect(cleanSharedText('a\n\n\n\n\nb'), 'a\n\nb');
      expect(cleanSharedText('سلام دنیا'), 'سلام دنیا');
    });

    test('empty or whitespace is nothing; long text is capped', () {
      expect(cleanSharedText(null), isNull);
      expect(cleanSharedText(' \n\t '), isNull);
      expect(cleanSharedText('x' * 50000)!.length, kMaxSharedChars);
    });
  });

  test('the manifest has a text/plain share entry and adds no permission for it', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final share = RegExp(r'<activity\s+android:name="\.ShareReceiverActivity"[\s\S]*?</activity>').firstMatch(m)![0]!;
    expect(share, contains('android.intent.action.SEND'));
    expect(share, contains('android:mimeType="text/plain"'));
    expect(share, isNot(contains('SEND_MULTIPLE')));
    expect(share, contains('android:excludeFromRecents="true"'));
    // MainActivity itself does not take ACTION_SEND (one engine, one database).
    final main = RegExp(r'<activity\s+android:name="\.MainActivity"[\s\S]*?</activity>').firstMatch(m)![0]!;
    expect(main, isNot(contains('android.intent.action.SEND')));
    final kt = File('android/app/src/main/kotlin/com/saeedbz/neonagent/ShareIntake.kt').readAsStringSync();
    expect(kt, contains('FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY'));
    expect(kt, isNot(contains('EXTRA_STREAM')));
  });

  group('in the app', () {
    late AppState state;
    setUpAll(() async {
      state = AppState(secrets: MemorySecretStore());
      await state.init(Directory.systemTemp.createTempSync('na_share').path);
      state.providers.add(ProviderConfig(name: 'Test', baseUrl: 'https://x.test/v1', model: 'm'));
    });
    setUp(() {
      state.chats.clear();
      state.openChat(null);
      state.settings.language = 'en';
    });

    testWidgets('cold start: shared link lands in a new chat composer, not sent', (tester) async {
      fakeNative(tester);
      pending = 'Look at https://example.com/news';
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      expect(composerText(tester), 'Look at https://example.com/news');
      expect(state.chats, isEmpty, reason: 'nothing was sent');
      expect(state.isRunning, isFalse);
      expect(find.textContaining('shared text is in the message box'), findsOneWidget);
    });

    testWidgets('warm start with an open chat: the user picks where it goes', (tester) async {
      fakeNative(tester);
      final c = Chat(title: 'Open one', messages: [ChatMessage(role: 'user', content: 'hi'), ChatMessage(role: 'assistant', content: 'hello')]);
      state.chats[c.id] = c;
      state.openChat(c.id);
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();

      pending = 'note to self';
      await nudge(tester);
      await tester.pumpAndSettle();
      expect(find.text('Shared text'), findsOneWidget);
      await tester.tap(find.text('Add to this chat'));
      await tester.pumpAndSettle();
      expect(state.currentId, c.id);
      expect(composerText(tester), 'note to self');
      expect(c.messages, hasLength(2));

      pending = 'second share';
      await nudge(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chat').last);
      await tester.pumpAndSettle();
      expect(state.currentId, isNull);
      expect(composerText(tester), 'note to self\n\nsecond share', reason: 'an unsent draft is kept, not replaced');
      expect(c.messages, hasLength(2));
    });

    testWidgets('dismissing the sheet drops the share', (tester) async {
      fakeNative(tester);
      final c = Chat(title: 'x', messages: [ChatMessage(role: 'user', content: 'hi')]);
      state.chats[c.id] = c;
      state.openChat(c.id);
      await tester.pumpWidget(NeonAgentApp(state: state));
      await tester.pumpAndSettle();
      pending = 'ignored';
      await nudge(tester);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(composerText(tester), isEmpty);
    });
  });
}
