import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:path/path.dart' as p;

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_store');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

/// Writes the plain (v0.1.5) boxes an older install left behind.
Future<void> writeLegacyBoxes(String dir, {required Chat chat, required AppSettings settings}) async {
  Hive.init(p.join(dir, 'db'));
  final cfg = await Hive.openBox<String>('config');
  final chats = await Hive.openBox<String>('chats');
  await cfg.put('settings', jsonEncode(settings.toJson()..remove('denyListVersion'))); // as v0.1.5 wrote it
  await chats.put(chat.id, jsonEncode(chat.toJson()));
  await cfg.close();
  await chats.close();
}

bool fileContains(File f, String needle) => latin1.decode(f.readAsBytesSync(), allowInvalid: true).contains(needle);

void main() {
  group('Hive encryption + migration', () {
    test('plain boxes from an older version move into encrypted boxes without data loss', () async {
      final d = tempDir();
      final chat = Chat(title: 'SecretTitleXYZ', messages: [ChatMessage(role: 'user', content: 'MyPrivateMessage123')]);
      final settings = AppSettings(customInstructions: 'I live in Shiraz', denyList: ['bank']);
      await writeLegacyBoxes(d.path, chat: chat, settings: settings);
      final db = Directory(p.join(d.path, 'db'));
      expect(File(p.join(db.path, 'chats.hive')).existsSync(), isTrue);

      final secrets = MemorySecretStore();
      final s = AppState(secrets: secrets);
      await s.init(d.path);

      // Data survived.
      expect(s.chats[chat.id]?.title, 'SecretTitleXYZ');
      expect(s.chats[chat.id]?.messages.single.content, 'MyPrivateMessage123');
      expect(s.settings.customInstructions, 'I live in Shiraz');
      // Old plain files are gone, new ones are encrypted (no plaintext on disk).
      expect(File(p.join(db.path, 'chats.hive')).existsSync(), isFalse);
      expect(File(p.join(db.path, 'config.hive')).existsSync(), isFalse);
      final enc = File(p.join(db.path, 'chats_enc.hive'));
      expect(enc.existsSync(), isTrue);
      expect(fileContains(enc, 'MyPrivateMessage123'), isFalse);
      expect(fileContains(File(p.join(db.path, 'config_enc.hive')), 'Shiraz'), isFalse);
      // The key lives in secure storage, 32 bytes.
      expect(base64Decode(secrets.data[AppState.kDbKeyId]!), hasLength(32));
      // An old deny list gets the messaging apps once.
      expect(s.settings.denyList, containsAll(['bank', 'com.whatsapp', 'org.telegram']));

      // Second launch with the same key reads the encrypted data back.
      await Hive.close();
      final s2 = AppState(secrets: secrets);
      await s2.init(d.path);
      expect(s2.chats[chat.id]?.messages.single.content, 'MyPrivateMessage123');
    });

    test('a fresh install writes only encrypted boxes', () async {
      final d = tempDir();
      final s = AppState(secrets: MemorySecretStore());
      await s.init(d.path);
      s.settings.customInstructions = 'PlainTextCanary';
      await s.saveSettings();
      final db = Directory(p.join(d.path, 'db'));
      expect(File(p.join(db.path, 'config.hive')).existsSync(), isFalse);
      expect(fileContains(File(p.join(db.path, 'config_enc.hive')), 'PlainTextCanary'), isFalse);
    });

    test('a lost key starts empty instead of crashing', () async {
      final d = tempDir();
      final s = AppState(secrets: MemorySecretStore());
      await s.init(d.path);
      final c = Chat(title: 't');
      s.chats[c.id] = c;
      await s.restoreChat(c);
      await Hive.close();
      final s2 = AppState(secrets: MemorySecretStore()); // different key
      await s2.init(d.path);
      expect(s2.chats.containsKey(c.id), isFalse);
    });
  });
}
