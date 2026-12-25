// Feature 8: optional biometric app lock (Settings → Security), off by default.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_lock.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/native.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/app_lock_gate.dart';
import 'package:neonagent/ui/settings/security_page.dart';
import 'package:neonagent/ui/theme.dart';

const native = MethodChannel('neonagent/native');

/// Fakes MainActivity's app-lock methods.
class FakeLockChannel {
  String status = 'ok';
  final List<String> answers = []; // one per lockAuthenticate; 'ok' when empty
  final List<MethodCall> calls = [];
  bool? secure;

  int get prompts => calls.where((c) => c.method == 'lockAuthenticate').length;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, (c) async {
      calls.add(c);
      switch (c.method) {
        case 'lockStatus':
          return status;
        case 'lockAuthenticate':
          return answers.isEmpty ? 'ok' : answers.removeAt(0);
        case 'setSecureScreen':
          secure = (c.arguments as Map)['on'] as bool;
          return true;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(native, null));
  }
}

class Harness {
  final settings = AppSettings();
  var saves = 0;
  var clock = DateTime(2026, 1, 1, 12);
  late final AppLock lock = AppLock(
    native: const NativeBridge(),
    settings: () => settings,
    save: () async => saves++,
    now: () => clock,
  );
  void wait(Duration d) => clock = clock.add(d);
}

Future<AppLock> enabledLock(Harness h, FakeLockChannel ch, {int timeout = 30}) async {
  expect(await h.lock.enable(title: 'Unlock'), LockOutcome.ok);
  h.settings.lockTimeout = timeout;
  ch.calls.clear();
  return h.lock;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeLockChannel ch;
  setUp(() {
    ExternalUi.reset();
    ch = FakeLockChannel()..install();
  });

  group('settings', () {
    test('app lock is off by default; timeout 30 s; FLAG_SECURE off', () {
      final s = AppSettings();
      expect(s.appLock, isFalse);
      expect(s.lockTimeout, 30);
      expect(s.secureScreen, isFalse);
      final old = AppSettings.fromJson({'language': 'fa'});
      expect(old.appLock, isFalse);
      expect(old.lockTimeout, 30);
      expect(AppSettings.fromJson({'lockTimeout': 7}).lockTimeout, 30, reason: 'unknown timeouts fall back');
      final round = AppSettings.fromJson((AppSettings()
            ..appLock = true
            ..lockTimeout = 300
            ..secureScreen = true)
          .toJson());
      expect([round.appLock, round.lockTimeout, round.secureScreen], [true, 300, true]);
    });

    test('a cold start with the lock off never locks or prompts', () {
      final h = Harness();
      h.lock.coldStart();
      expect(h.lock.locked, isFalse);
      h.lock.onHidden();
      h.wait(const Duration(hours: 1));
      h.lock.onResumed();
      expect(h.lock.locked, isFalse);
      expect(ch.prompts, 0);
    });
  });

  group('enable', () {
    test('needs one successful prompt; cancel or failure keeps it off', () async {
      final h = Harness();
      ch.answers.addAll(['cancel', 'error', 'lockout']);
      expect(await h.lock.enable(title: 'Unlock'), LockOutcome.cancelled);
      expect(await h.lock.enable(title: 'Unlock'), LockOutcome.failed);
      expect(await h.lock.enable(title: 'Unlock'), LockOutcome.lockout);
      expect(h.settings.appLock, isFalse);
      expect(h.saves, 0);
      expect(await h.lock.enable(title: 'Unlock', subtitle: 'Confirm'), LockOutcome.ok);
      expect(h.settings.appLock, isTrue);
      expect(h.saves, 1);
      expect(h.lock.locked, isFalse, reason: 'enabling does not lock the open app');
      final last = ch.calls.lastWhere((c) => c.method == 'lockAuthenticate');
      expect(last.arguments, {'title': 'Unlock', 'subtitle': 'Confirm'});
    });

    test('no biometric / screen lock, or unsupported phone: cannot enable, no prompt', () async {
      final h = Harness();
      for (final (s, o) in [
        ('none', LockOutcome.notEnrolled),
        ('unsupported', LockOutcome.unsupported),
        ('unavailable', LockOutcome.unavailable),
      ]) {
        ch.status = s;
        expect(await h.lock.enable(title: 'Unlock'), o);
      }
      expect(ch.prompts, 0);
      expect(h.settings.appLock, isFalse);
    });

    test('disable asks first while the phone can verify; cancel keeps it on', () async {
      final h = Harness();
      await enabledLock(h, ch);
      ch.answers.add('cancel');
      expect(await h.lock.disable(title: 'Unlock'), LockOutcome.cancelled);
      expect(h.settings.appLock, isTrue);
      expect(await h.lock.disable(title: 'Unlock'), LockOutcome.ok);
      expect(h.settings.appLock, isFalse);
    });
  });

  group('timeout', () {
    test('locks on cold start, and on return after at least the timeout', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch);
      lock.coldStart();
      expect(lock.locked, isTrue);
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.ok);

      lock.onHidden();
      h.wait(const Duration(seconds: 29));
      lock.onResumed();
      expect(lock.locked, isFalse, reason: '29 s < 30 s');

      lock.onHidden();
      h.wait(const Duration(seconds: 30));
      lock.onResumed();
      expect(lock.locked, isTrue);
    });

    test('each choice: immediately, 30 s, 1 min, 5 min', () async {
      for (final t in AppSettings.lockTimeouts) {
        final h = Harness();
        final lock = await enabledLock(h, ch);
        await lock.setTimeoutSeconds(t);
        expect(h.settings.lockTimeout, t);
        lock.onHidden();
        if (t > 0) h.wait(Duration(seconds: t - 1));
        lock.onResumed();
        expect(lock.locked, t == 0, reason: 'just under $t s');
        if (t == 0) continue;
        lock.onHidden();
        h.wait(Duration(seconds: t));
        lock.onResumed();
        expect(lock.locked, isTrue, reason: '$t s');
      }
    });

    test('a resume without going to the background (shade, dialog) never locks', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch, timeout: 0);
      h.wait(const Duration(minutes: 30));
      lock.onResumed();
      expect(lock.locked, isFalse);
    });

    test('grace: a file picker / share sheet / permission dialog does not lock on return', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch, timeout: 0);
      ExternalUi.now = () => h.clock;
      // The picker opens (the app goes to the background) and returns 2 minutes later.
      ExternalUi.begin();
      lock.onHidden();
      h.wait(const Duration(minutes: 2));
      ExternalUi.end();
      lock.onResumed();
      expect(lock.locked, isFalse);

      // The share sheet: the call returns at once, the app leaves right after.
      ExternalUi.begin();
      ExternalUi.end();
      h.wait(const Duration(seconds: 1));
      lock.onHidden();
      h.wait(const Duration(minutes: 1));
      lock.onResumed();
      expect(lock.locked, isFalse);

      // ...but not forever.
      ExternalUi.begin();
      lock.onHidden();
      h.wait(const Duration(minutes: 11));
      ExternalUi.end();
      lock.onResumed();
      expect(lock.locked, isTrue);
    });

    test('a native call that opens a system screen counts as external (bridge)', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch, timeout: 0);
      final pending = const NativeBridge().pickFile();
      expect(ExternalUi.active, isTrue);
      lock.onHidden();
      await pending;
      lock.onResumed();
      expect(lock.locked, isFalse);
    });
  });

  group('unlock', () {
    test('cancel stays locked; success opens', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch);
      lock.coldStart();
      ch.answers.addAll(['cancel', 'lockout']);
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.cancelled);
      expect(lock.locked, isTrue);
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.lockout);
      expect(lock.locked, isTrue);
      expect(lock.lastOutcome, LockOutcome.lockout);
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.ok);
      expect(lock.locked, isFalse);
      expect(lock.lastOutcome, isNull);
    });

    test('a native error stays locked', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch);
      lock.coldStart();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        native,
        (c) async => throw PlatformException(code: 'native'),
      );
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.failed);
      expect(lock.locked, isTrue);
    });

    test('the screen lock was removed from the phone: the lock turns itself off', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch);
      lock.coldStart();
      ch
        ..status = 'none'
        ..answers.add('none');
      await lock.unlock(title: 'Unlock');
      expect(lock.locked, isFalse);
      expect(h.settings.appLock, isFalse);
    });

    test('the open prompt is not stacked by a second tap', () async {
      final h = Harness();
      final lock = await enabledLock(h, ch);
      lock.coldStart();
      final a = lock.unlock(title: 'Unlock');
      expect(lock.busy, isTrue);
      expect(await lock.unlock(title: 'Unlock'), LockOutcome.failed);
      await a;
      expect(ch.prompts, 1);
    });
  });

  test('FLAG_SECURE toggle goes to the window and is saved', () async {
    final h = Harness();
    expect(await h.lock.setSecureScreen(true), isTrue);
    expect(ch.secure, isTrue);
    expect(h.settings.secureScreen, isTrue);
    expect(await h.lock.setSecureScreen(false), isTrue);
    expect(ch.secure, isFalse);
  });

  group('backup', () {
    Future<AppState> newState() async {
      final d = Directory.systemTemp.createTempSync('na_p8');
      addTearDown(() async {
        await Hive.close();
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      final s = AppState(secrets: MemorySecretStore());
      await s.init(d.path);
      return s;
    }

    test('lock settings are device-local: not exported, kept on replace', () async {
      final s = await newState();
      s.settings
        ..appLock = true
        ..lockTimeout = 60
        ..secureScreen = true;
      final b = await s.buildBackup();
      expect(b.settings.keys, isNot(contains('appLock')));
      expect(b.settings.keys, isNot(contains('lockTimeout')));
      expect(b.settings.keys, isNot(contains('secureScreen')));

      s.settings
        ..appLock = false
        ..lockTimeout = 0;
      // A file from elsewhere that does carry them (e.g. edited by hand).
      b.settings.addAll({'appLock': true, 'lockTimeout': 300});
      await s.applyBackup(b, replace: true);
      expect(s.settings.appLock, isFalse, reason: 'a backup never turns the lock on');
      expect(s.settings.lockTimeout, 0);
    });
  });

  group('lock screen', () {
    Future<Harness> pumpGate(WidgetTester tester, {String lang = 'en'}) async {
      final h = Harness();
      await enabledLock(h, ch);
      ch.answers.add('cancel'); // the automatic prompt on the cold start
      h.lock.coldStart();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: Locale(lang),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          builder: (context, child) => AppLockGate(lock: h.lock, child: child!),
          home: const Scaffold(body: Text('secret chat')),
        ),
      );
      await tester.pumpAndSettle();
      return h;
    }

    for (final lang in ['en', 'fa']) {
      testWidgets('($lang) covers content, prompts once; cancel keeps it covered; Unlock opens', (tester) async {
        final h = await pumpGate(tester, lang: lang);
        expect(ch.prompts, 1, reason: 'automatic prompt on cold start');
        expect(find.byKey(const ValueKey('app-lock-cover')), findsOneWidget);
        expect(h.lock.locked, isTrue);
        // The chat is hidden from accessibility and covered by an opaque surface.
        expect(find.bySemanticsLabel('secret chat'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('app-lock-unlock')));
        await tester.pumpAndSettle();
        expect(ch.prompts, 2);
        expect(find.byKey(const ValueKey('app-lock-cover')), findsNothing);
        expect(find.text('secret chat'), findsOneWidget);
      });
    }

    testWidgets('relocks after the timeout in the background and prompts again', (tester) async {
      final h = await pumpGate(tester);
      await tester.tap(find.byKey(const ValueKey('app-lock-unlock')));
      await tester.pumpAndSettle();
      expect(h.lock.locked, isFalse);

      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      h.wait(const Duration(minutes: 1));
      ch.answers.add('cancel');
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(h.lock.locked, isTrue);
      expect(find.byKey(const ValueKey('app-lock-cover')), findsOneWidget);
      expect(ch.prompts, 3);
    });
  });

  group('Security page', () {
    Future<AppState> pumpPage(WidgetTester tester, String lang) async {
      final d = Directory.systemTemp.createTempSync('na_p8ui');
      final s = await tester.runAsync(() async {
        final s = AppState(secrets: MemorySecretStore());
        await s.init(d.path);
        return s;
      });
      addTearDown(() async {
        await tester.runAsync(Hive.close);
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: Locale(lang),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          home: SecurityPage(state: s!),
        ),
      );
      await tester.pumpAndSettle();
      return s;
    }

    for (final lang in ['en', 'fa']) {
      testWidgets('($lang) no biometric or screen lock: explains and keeps the switch disabled', (tester) async {
        ch.status = 'none';
        final s = await pumpPage(tester, lang);
        final l = lookupL(Locale(lang));
        expect(find.text(l.lockNotEnrolled), findsOneWidget);
        final sw = tester.widget<SwitchListTile>(find.byKey(const ValueKey('security-app-lock')));
        expect(sw.value, isFalse);
        expect(sw.onChanged, isNull);
        expect(s.settings.appLock, isFalse);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('turning it on asks once; the timeout choice appears', (tester) async {
      final s = await pumpPage(tester, 'en');
      expect(find.byKey(const ValueKey('security-lock-timeout')), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('security-app-lock')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(ch.prompts, 1);
      expect(s.settings.appLock, isTrue);
      expect(find.byKey(const ValueKey('security-lock-timeout')), findsOneWidget);
    });
  });

  test('native wiring: FragmentActivity, biometric 1.1.0, authenticators per API level', () {
    const dir = 'android/app/src/main/kotlin/com/saeedbz/neonagent';
    final main = File('$dir/MainActivity.kt').readAsStringSync();
    expect(main, contains('class MainActivity : FlutterFragmentActivity()'));
    expect(main, isNot(contains('import io.flutter.embedding.android.FlutterActivity\n')));
    for (final m in ['"lockStatus"', '"lockAuthenticate"', '"setSecureScreen"']) {
      expect(main, contains(m));
    }
    final auth = File('$dir/AppLockAuth.kt').readAsStringSync();
    expect(auth, contains('SDK_INT >= 30 -> BIOMETRIC_STRONG or DEVICE_CREDENTIAL'));
    expect(auth, contains('SDK_INT >= 28 -> BIOMETRIC_WEAK or DEVICE_CREDENTIAL'));
    expect(auth, contains('isStateSaved'), reason: 'never leave Dart waiting on a prompt that cannot show');
    expect(auth, isNot(contains('setNegativeButtonText')), reason: 'not allowed with DEVICE_CREDENTIAL');
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('implementation("androidx.biometric:biometric:1.1.0")'));
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(), contains('android.permission.USE_BIOMETRIC'));
  });
}
