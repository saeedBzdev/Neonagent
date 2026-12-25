// Priority 1 / item 4: runs keep going in the background; notice when done.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/background_runs.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/secrets.dart';

/// Records what would reach the Kotlin side.
class FakeNative extends NativeBridge {
  final log = <String>[];
  final notices = <Map<String, String>>[];
  bool grant = true;
  bool throwOnRequest = false;
  bool refuseService = false;
  Future<void>? gateRequest;
  FakeNative();

  @override
  Future<bool> requestNotifications() async {
    log.add('request');
    if (gateRequest != null) await gateRequest;
    if (throwOnRequest) throw Exception('no activity');
    return grant;
  }

  @override
  Future<bool> runStart({required String title, required String text, required String runsChannel, required String repliesChannel}) async {
    log.add('start');
    return !refuseService;
  }

  @override
  Future<void> runStop() async => log.add('stop');

  @override
  Future<bool> notifyChat({required String chatId, required String title, required String text, required String runsChannel, required String repliesChannel}) async {
    notices.add({'chat': chatId, 'title': title, 'text': text});
    return grant;
  }

  @override
  Future<void> cancelChatNotice(String chatId) async => log.add('cancel:$chatId');
}

void main() {
  late FakeNative native;
  late bool asked;
  late bool front;
  BackgroundRuns make() => BackgroundRuns(
    native: native,
    askedBefore: () => asked,
    markAsked: () async => asked = true,
    isForeground: () => front,
  );
  setUp(() {
    native = FakeNative();
    asked = false;
    front = true;
  });

  test('the notification permission is asked once, on the first run only', () async {
    final b = make();
    await b.started('a');
    await b.finished('a', title: 't', outcome: RunOutcome.done);
    await b.started('b');
    expect(native.log.where((e) => e == 'request'), hasLength(1));
    expect(asked, isTrue);
  });

  test('the service runs while any run is active and stops after the last one', () async {
    asked = true;
    final b = make();
    await b.started('a');
    await b.started('b');
    expect(native.log.where((e) => e == 'start'), hasLength(1));
    expect(b.serviceOn, isTrue);
    await b.finished('a', title: 'A', outcome: RunOutcome.done);
    expect(native.log, isNot(contains('stop')));
    await b.finished('b', title: 'B', outcome: RunOutcome.done);
    expect(native.log.last, 'stop');
    expect(b.serviceOn, isFalse);
  });

  test('a notice only in the background, never for a run the user stopped; never the reply text', () async {
    asked = true;
    final b = make();
    await b.started('a');
    await b.finished('a', title: 'In front', outcome: RunOutcome.done);
    expect(native.notices, isEmpty);

    front = false;
    await b.started('b');
    await b.finished('b', title: 'Trip', outcome: RunOutcome.done);
    await b.started('c');
    await b.finished('c', title: '', outcome: RunOutcome.failed);
    await b.started('d');
    await b.finished('d', title: 'Stopped', outcome: RunOutcome.stopped);
    expect(native.notices, [
      {'chat': 'b', 'title': 'Trip', 'text': RunTexts.en.done},
      {'chat': 'c', 'title': RunTexts.en.untitled, 'text': RunTexts.en.failed},
    ]);
  });

  test('waiting for a permission sheet in the background asks for attention', () async {
    final b = make();
    await b.needsAttention('a', 'Chat');
    expect(native.notices, isEmpty);
    front = false;
    await b.needsAttention('a', 'Chat');
    expect(native.notices.single['text'], RunTexts.en.needsYou);
  });

  test('denied / unavailable permission or a refused service never stops the run path', () async {
    native.throwOnRequest = true;
    final b = make();
    await b.started('a');
    expect(native.log, contains('start'));
    await b.finished('a', title: 't', outcome: RunOutcome.done);

    native.refuseService = true;
    final b2 = make();
    await b2.started('x');
    expect(b2.serviceOn, isFalse);
    await b2.finished('x', title: 't', outcome: RunOutcome.done);
    expect(native.log.where((e) => e == 'stop'), hasLength(1), reason: 'only the first, started service is stopped');
  });

  test('a run that ends while the permission dialog is open leaves no service behind', () async {
    final gate = Future<void>.delayed(const Duration(milliseconds: 20));
    native.gateRequest = gate;
    final b = make();
    final s = b.started('a');
    await b.finished('a', title: 't', outcome: RunOutcome.done);
    await s;
    expect(native.log, isNot(contains('start')));
    expect(b.serviceOn, isFalse);
  });

  test('notifAsked is stored with the settings', () {
    expect(AppSettings.fromJson(AppSettings(notifAsked: true).toJson()).notifAsked, isTrue);
    expect(AppSettings.fromJson(AppSettings().toJson()).notifAsked, isFalse);
  });

  test('AppState starts the service for a run and stops it at the end', () async {
    final fake = FakeNative();
    final state = AppState(
      secrets: MemorySecretStore(),
      native: fake,
      httpClient: () => MockClient.streaming((req, body) async {
        await body.drain<void>();
        final chunks = [
          {'choices': [{'index': 0, 'delta': {'content': 'hello'}}]},
          {'choices': [{'index': 0, 'delta': <String, dynamic>{}, 'finish_reason': 'stop'}]},
        ];
        return http.StreamedResponse(
          Stream.fromIterable([for (final c in chunks) utf8.encode('data: ${jsonEncode(c)}\n\n'), utf8.encode('data: [DONE]\n\n')]),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    await state.init(Directory.systemTemp.createTempSync('na_bg').path);
    state.providers.add(ProviderConfig(name: 'P', baseUrl: 'https://p.test/v1', model: 'm'));
    await state.send('hi', defaultPrompt: 'sys');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(state.current!.messages.last.content, 'hello');
    expect(fake.log, containsAllInOrder(['request', 'start', 'stop']));
    expect(state.settings.notifAsked, isTrue);
  });

  test('manifest: exactly the permissions this needs, service not exported, type dataSync', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final perms = RegExp(r'uses-permission android:name="([^"]+)"').allMatches(m).map((e) => e[1]).toSet();
    expect(perms, {
      'android.permission.INTERNET',
      'android.permission.FOREGROUND_SERVICE',
      'android.permission.FOREGROUND_SERVICE_DATA_SYNC',
      'android.permission.POST_NOTIFICATIONS',
      'android.permission.RECORD_AUDIO', // item 5 (voice input)
      'android.permission.USE_BIOMETRIC', // feature 8 (optional app lock)
    });
    final svc = RegExp(r'<service[\s\S]*?/>').firstMatch(m)![0]!;
    expect(svc, contains('.AgentRunService'));
    expect(svc, contains('android:exported="false"'));
    expect(svc, contains('android:foregroundServiceType="dataSync"'));
    final kt = File('android/app/src/main/kotlin/com/saeedbz/neonagent/AgentRunService.kt').readAsStringSync();
    expect(kt, contains('FOREGROUND_SERVICE_TYPE_DATA_SYNC'));
    expect(kt, contains('onTimeout'));
    expect(kt, contains('VISIBILITY_PRIVATE'));
  });
}
