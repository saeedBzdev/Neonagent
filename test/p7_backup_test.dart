// Feature 7: encrypted local backup (.neonbak) export / import.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/backup.dart';
import 'package:neonagent/core/mcp.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/settings/backup_page.dart';
import 'package:neonagent/ui/theme.dart';

const pw = 'correct horse battery';

Future<AppState> newState(MemorySecretStore secrets) async {
  final d = Directory.systemTemp.createTempSync('na_p7');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  final s = AppState(secrets: secrets);
  await s.init(d.path);
  return s;
}

/// Index of [needle] in [hay], or -1.
int indexOf(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

/// Offset of the encrypted body (after the header).
int bodyOffset(Uint8List b) => 8 + 1 + 1 + 4 + 1 + 16 + 1 + 12 + 16;

BackupPayload sample() => BackupPayload(
  appVersion: '0.1.8',
  chats: [
    Chat(title: 'Hello', messages: [ChatMessage(role: 'user', content: 'سلام')], pinned: true, pinnedAt: DateTime(2026)).toJson(),
  ],
  memory: [
    {'id': 'm1', 'text': 'likes tea', 'createdAt': 1, 'updatedAt': 1},
  ],
  settings: AppSettings(language: 'fa', maxSteps: 12).toJson(),
);

void main() {
  group('crypto', () {
    test('round trip keeps chats, pins, memory and settings; header is versioned', () {
      final bytes = encryptBackup(sample(), pw);
      expect(bytes.sublist(0, 8), kBackupMagic);
      expect(bytes[8], kBackupVersion);
      expect(bytes[9], kBackupKdfPbkdf2Sha256);
      expect(ByteData.sublistView(bytes, 10, 14).getUint32(0), greaterThanOrEqualTo(310000));
      expect(bytes[14], 16); // salt length
      // Nothing readable in the file.
      expect(indexOf(bytes, utf8.encode('likes tea')), -1);
      final b = decryptBackup(bytes, pw);
      final c = Chat.fromJson(b.chats.single);
      expect(c.title, 'Hello');
      expect(c.pinned, isTrue);
      expect(c.messages.single.content, 'سلام');
      expect(b.memory.single['text'], 'likes tea');
      expect(AppSettings.fromJson(b.settings).maxSteps, 12);
      expect(b.hasSecrets, isFalse);
      // Fresh salt + nonce every time.
      expect(encryptBackup(sample(), pw), isNot(bytes));
    });

    test('runs off the UI isolate', () async {
      final bytes = await encryptBackupAsync(sample(), pw);
      final b = await decryptBackupAsync(bytes, pw);
      expect(b.memory.single['id'], 'm1');
    });

    test('wrong password, short password, not a backup, newer version', () {
      final bytes = encryptBackup(sample(), pw);
      expect(
        () => decryptBackup(bytes, 'wrong password!'),
        throwsA(isA<BackupException>().having((e) => e.kind, 'kind', BackupErrorKind.wrongPassword)),
      );
      expect(() => encryptBackup(sample(), 'short'), throwsA(isA<BackupException>().having((e) => e.kind, 'kind', BackupErrorKind.weakPassword)));
      expect(
        () => decryptBackup(Uint8List.fromList(utf8.encode('{"not":"a backup"}')), pw),
        throwsA(isA<BackupException>().having((e) => e.kind, 'kind', BackupErrorKind.notBackup)),
      );
      final newer = Uint8List.fromList(bytes)..[8] = kBackupVersion + 1;
      expect(() => decryptBackup(newer, pw), throwsA(isA<BackupException>().having((e) => e.kind, 'kind', BackupErrorKind.newerVersion)));
    });

    test('tampering is detected (body byte, nonce byte, truncation, low iterations)', () {
      final bytes = encryptBackup(sample(), pw);
      Matcher tampered() => throwsA(isA<BackupException>().having((e) => e.kind, 'kind', BackupErrorKind.tampered));
      final body = Uint8List.fromList(bytes);
      body[bodyOffset(bytes) + 5] ^= 0x01;
      expect(() => decryptBackup(body, pw), tampered());
      final nonce = Uint8List.fromList(bytes);
      nonce[8 + 1 + 1 + 4 + 1 + 16 + 1] ^= 0x80; // first nonce byte (header = AAD)
      expect(() => decryptBackup(nonce, pw), tampered());
      final tag = Uint8List.fromList(bytes);
      tag[tag.length - 1] ^= 0x01;
      expect(() => decryptBackup(tag, pw), tampered());
      expect(() => decryptBackup(Uint8List.sublistView(bytes, 0, 30), pw), tampered());
      final weak = Uint8List.fromList(bytes);
      ByteData.sublistView(weak, 10, 14).setUint32(0, 1000);
      expect(() => decryptBackup(weak, pw), tampered());
    });

    test('a file can only carry allow-listed secret ids (never the database key)', () {
      final b = BackupPayload.fromJson({
        ...sample().toJson(),
        'secrets': {'apikey:p1': 'sk-1', 'hive:key': 'AAAA', 'other': 'x'},
      });
      expect(b.secrets, {'apikey:p1': 'sk-1'});
    });
  });

  group('app state', () {
    Future<AppState> seeded(MemorySecretStore secrets) async {
      final s = await newState(secrets);
      final pc = ProviderConfig(name: 'P', baseUrl: 'https://api.example.com/v1', model: 'm');
      s.providers.add(pc);
      await s.saveProviders();
      await secrets.write(apiKeyId(pc.id), 'sk-SECRET-123');
      s.mcpServers.add(McpServerConfig(name: 'M', url: 'https://mcp.example.com'));
      await s.saveMcpServers();
      await secrets.write(mcpSecretId(s.mcpServers.single.id), 'mcp-TOKEN-456');
      final saved = Chat(title: 'Saved', messages: [ChatMessage(role: 'user', content: 'keep me')]);
      s.chats[saved.id] = saved;
      await s.restoreChat(saved);
      await s.setPinned(saved.id, true);
      s.startTemporaryChat();
      s.tempChat!.messages.add(ChatMessage(role: 'user', content: 'TEMP-ONLY'));
      await s.addMemory('prefers short answers');
      s.settings.maxSteps = 15;
      await s.saveSettings();
      return s;
    }

    test('secrets excluded by default; temporary chats never exported', () async {
      final secrets = MemorySecretStore();
      final s = await seeded(secrets);
      final b = await s.buildBackup();
      expect(b.secrets, isEmpty);
      expect(b.chats.single['title'], 'Saved');
      expect(b.chats.single['pinned'], isTrue);
      expect(b.memory.single['text'], 'prefers short answers');
      final raw = jsonEncode(b.toJson());
      expect(raw, isNot(contains('sk-SECRET-123')));
      expect(raw, isNot(contains('mcp-TOKEN-456')));
      expect(raw, isNot(contains('TEMP-ONLY')));
      expect(raw, isNot(contains(secrets.data[AppState.kDbKeyId]!)));

      final withKeys = await s.buildBackup(includeSecrets: true);
      expect(withKeys.secrets.values, containsAll(['sk-SECRET-123', 'mcp-TOKEN-456']));
      expect(withKeys.secrets.keys, isNot(contains(AppState.kDbKeyId)));
      expect(jsonEncode(withKeys.toJson()), isNot(contains('TEMP-ONLY')));
    });

    test('merge skips duplicates by id; replace swaps everything; secrets only when confirmed', () async {
      final src = await seeded(MemorySecretStore());
      final bytes = encryptBackup(await src.buildBackup(includeSecrets: true), pw);
      final payload = decryptBackup(bytes, pw);
      final savedId = src.chats.keys.single;
      await Hive.close();

      final secrets = MemorySecretStore();
      final dst = await newState(secrets);
      final mine = Chat(title: 'Mine');
      await dst.restoreChat(mine);
      await dst.addMemory('lives in Tehran');
      dst.settings.maxSteps = 3;
      await dst.saveSettings();

      // Merge, keys declined.
      var r = await dst.applyBackup(payload, replace: false);
      expect(r.chats, 1);
      expect(r.memory, 1);
      expect(r.secrets, 0);
      expect(dst.chats.keys, containsAll([mine.id, savedId]));
      expect(dst.chats[savedId]!.pinned, isTrue);
      expect(dst.memory.items.map((m) => m.text), unorderedEquals(['lives in Tehran', 'prefers short answers']));
      expect(dst.settings.maxSteps, 3); // merge keeps local settings
      expect(dst.providers, hasLength(1));
      expect(secrets.data.values, isNot(contains('sk-SECRET-123')));

      // Merging again adds nothing.
      r = await dst.applyBackup(payload, replace: false);
      expect((r.chats, r.memory), (0, 0));
      expect(dst.chats, hasLength(2));
      expect(dst.providers, hasLength(1));

      // Replace, keys accepted.
      final dbKey = secrets.data[AppState.kDbKeyId];
      r = await dst.applyBackup(payload, replace: true, importSecrets: true);
      expect(dst.chats.keys, [savedId]);
      expect(dst.memory.items.map((m) => m.text), ['prefers short answers']);
      expect(dst.settings.maxSteps, 15);
      expect(r.secrets, 2);
      expect(secrets.data[apiKeyId(dst.providers.single.id)], 'sk-SECRET-123');
      expect(secrets.data[AppState.kDbKeyId], dbKey); // database key untouched
      expect(dst.tempChat, isNull);

      // Survives a restart.
      await Hive.close();
      final again = AppState(secrets: secrets);
      await again.init(dst.dataDir);
      expect(again.chats.keys, [savedId]);
      expect(again.memory.items.single.text, 'prefers short answers');
      expect(again.settings.maxSteps, 15);
    });
  });

  group('ui', () {
    for (final lang in ['en', 'fa']) {
      testWidgets('backup page ($lang): secrets switch warns first; password dialog validates', (tester) async {
        late AppState s;
        await tester.runAsync(() async => s = await newState(MemorySecretStore()));
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: Locale(lang),
            supportedLocales: L.supportedLocales,
            localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
            home: BackupPage(state: s),
          ),
        );
        await tester.pumpAndSettle();
        final l = await L.delegate.load(Locale(lang));
        expect(find.text(l.backupExport), findsOneWidget);
        expect(find.text(l.backupImport), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('backup-include-secrets')));
        await tester.pumpAndSettle();
        expect(find.text(l.backupIncludeSecretsConfirm), findsOneWidget);
        await tester.tap(find.text(l.cancel));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('backup-include-secrets'))).value, isFalse);

        await tester.tap(find.byKey(const ValueKey('backup-include-secrets')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.backupIncludeSecretsConfirm));
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('backup-include-secrets'))).value, isTrue);

        await tester.tap(find.byKey(const ValueKey('backup-export')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('backup-password')), 'short');
        await tester.enterText(find.byKey(const ValueKey('backup-password-repeat')), 'short');
        await tester.tap(find.byKey(const ValueKey('backup-password-ok')));
        await tester.pumpAndSettle();
        expect(find.text(l.backupPasswordShort(kBackupMinPasswordLength)), findsWidgets);
        await tester.enterText(find.byKey(const ValueKey('backup-password')), 'long enough 1');
        await tester.enterText(find.byKey(const ValueKey('backup-password-repeat')), 'long enough 2');
        await tester.tap(find.byKey(const ValueKey('backup-password-ok')));
        await tester.pumpAndSettle();
        expect(find.text(l.backupPasswordMismatch), findsOneWidget);
        await tester.tap(find.text(l.cancel));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    test('error texts exist for every kind in both languages', () async {
      for (final lang in ['en', 'fa']) {
        final l = await L.delegate.load(Locale(lang));
        for (final k in BackupErrorKind.values) {
          expect(backupErrorText(l, k), isNotEmpty);
        }
      }
    });
  });
}
