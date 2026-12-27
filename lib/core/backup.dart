/// Encrypted local backup (`.neonbak`): saved chats (with pins), memory
/// items, personas, skills and settings; API keys, MCP tokens and SSH credentials only when
/// the user explicitly asks for them.
///
/// File layout (all integers big-endian):
///
///     magic    8  "NEONBAK\0"
///     version  1  [kBackupVersion]
///     kdf      1  1 = PBKDF2-HMAC-SHA256
///     iters    4  PBKDF2 iterations (≥ [kBackupMinIterations])
///     saltLen  1  16, then the random salt
///     nonceLen 1  12, then the random AES-GCM nonce
///     check   16  password check: HMAC-SHA256(master, "neonbak/check")[:16]
///     body     …  AES-256-GCM(JSON payload) with its 16-byte tag
///
/// Everything before the body is the header and is authenticated as AAD,
/// so changing the version or the KDF parameters breaks the tag. The
/// password check only lets import tell "wrong password" from "damaged
/// file"; it reveals nothing an attacker could not test against the body.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

const kBackupExtension = 'neonbak';
const kBackupMagic = [0x4E, 0x45, 0x4F, 0x4E, 0x42, 0x41, 0x4B, 0x00]; // NEONBAK\0
const kBackupVersion = 1;
const kBackupKdfPbkdf2Sha256 = 1;

/// OWASP 2023 floor for PBKDF2-HMAC-SHA256.
const kBackupMinIterations = 310000;

/// Files asking for more are refused (a crafted file must not hang the app).
const kBackupMaxIterations = 5000000;
const kBackupMinPasswordLength = 8;

/// Largest backup file read on import.
const kBackupMaxBytes = 128 << 20;

/// Secret ids a backup may carry, by prefix. The database key (`hive:key`)
/// and anything else is never exported or imported.
const kBackupSecretPrefixes = ['apikey:', 'mcp:', 'ssh:', 'sshpass:', 'search:'];

bool isBackupSecretId(String id) => kBackupSecretPrefixes.any(id.startsWith);

enum BackupErrorKind {
  /// Not a NeonAgent backup (bad magic or too short).
  notBackup,

  /// Made by a newer app version (or an unknown KDF).
  newerVersion,

  /// The password does not match.
  wrongPassword,

  /// The password matches but the content was changed or is corrupt.
  tampered,

  /// The password is too short (export).
  weakPassword,
}

class BackupException implements Exception {
  final BackupErrorKind kind;
  const BackupException(this.kind);
  @override
  String toString() => 'BackupException(${kind.name})';
}

/// The decrypted content of a backup.
class BackupPayload {
  final DateTime createdAt;
  final String appVersion;

  /// Chat JSON objects (as `Chat.toJson`), saved chats only.
  final List<Map<String, dynamic>> chats;

  /// Memory item JSON objects (as `MemoryItem.toJson`).
  final List<Map<String, dynamic>> memory;

  /// `Persona.toJson` objects; empty in backups made before personas (their
  /// chats and memory belong to the Default persona).
  final List<Map<String, dynamic>> personas;

  /// Knowledge-base files (`KbBackupEntry.toJson`): metadata, with the text
  /// when the total stayed under the size limit. Empty in older backups.
  final List<Map<String, dynamic>> kb;

  /// `ScheduledTask.toJson` objects (imported switched off). Empty in older backups.
  final List<Map<String, dynamic>> tasks;

  /// Imported skills (`Skill.toJson`). Empty in older backups.
  final List<Map<String, dynamic>> skills;

  /// `AppSettings.toJson`.
  final Map<String, dynamic> settings;
  final List<Map<String, dynamic>> providers;
  final List<Map<String, dynamic>> mcpServers;
  final List<Map<String, dynamic>> sshHosts;

  /// Secret id → value; empty unless the user chose to include secrets.
  final Map<String, String> secrets;

  BackupPayload({
    DateTime? createdAt,
    this.appVersion = '',
    this.chats = const [],
    this.memory = const [],
    this.personas = const [],
    this.kb = const [],
    this.tasks = const [],
    this.skills = const [],
    this.settings = const {},
    this.providers = const [],
    this.mcpServers = const [],
    this.sshHosts = const [],
    this.secrets = const {},
  }) : createdAt = createdAt ?? DateTime.now();

  bool get hasSecrets => secrets.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'format': 'neonagent-backup',
    'version': kBackupVersion,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'appVersion': appVersion,
    'chats': chats,
    'memory': memory,
    if (personas.isNotEmpty) 'personas': personas,
    if (kb.isNotEmpty) 'kb': kb,
    if (tasks.isNotEmpty) 'tasks': tasks,
    if (skills.isNotEmpty) 'skills': skills,
    'settings': settings,
    'providers': providers,
    'mcpServers': mcpServers,
    'sshHosts': sshHosts,
    if (secrets.isNotEmpty) 'secrets': secrets,
  };

  static List<Map<String, dynamic>> _list(Object? v) => [
    for (final e in (v is List ? v : const []))
      if (e is Map) Map<String, dynamic>.from(e),
  ];

  factory BackupPayload.fromJson(Map<String, dynamic> j) {
    if (j['format'] != 'neonagent-backup') throw const BackupException(BackupErrorKind.tampered);
    final v = j['version'];
    if (v is! int) throw const BackupException(BackupErrorKind.tampered);
    if (v > kBackupVersion) throw const BackupException(BackupErrorKind.newerVersion);
    final s = j['secrets'];
    return BackupPayload(
      createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int? ?? 0),
      appVersion: j['appVersion'] as String? ?? '',
      chats: _list(j['chats']),
      memory: _list(j['memory']),
      personas: _list(j['personas']),
      kb: _list(j['kb']),
      tasks: _list(j['tasks']),
      skills: _list(j['skills']),
      settings: j['settings'] is Map ? Map<String, dynamic>.from(j['settings'] as Map) : const {},
      providers: _list(j['providers']),
      mcpServers: _list(j['mcpServers']),
      sshHosts: _list(j['sshHosts']),
      secrets: {
        if (s is Map)
          for (final e in s.entries)
            if (e.key is String && e.value is String && isBackupSecretId(e.key as String)) e.key as String: e.value as String,
      },
    );
  }
}

// ------------------------------------------------------------------ crypto

Uint8List _random(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

Uint8List _hmac(Uint8List key, String label) {
  final h = HMac(SHA256Digest(), 64)..init(KeyParameter(key));
  return h.process(Uint8List.fromList(utf8.encode(label)));
}

/// PBKDF2-HMAC-SHA256 → 32-byte master key → (AES key, password check).
({Uint8List key, Uint8List check}) _derive(String password, Uint8List salt, int iterations) {
  final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))..init(Pbkdf2Parameters(salt, iterations, 32));
  final master = d.process(Uint8List.fromList(utf8.encode(password)));
  return (key: _hmac(master, 'neonbak/aes-256-gcm'), check: Uint8List.sublistView(_hmac(master, 'neonbak/check'), 0, 16));
}

bool _constEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var x = 0;
  for (var i = 0; i < a.length; i++) {
    x |= a[i] ^ b[i];
  }
  return x == 0;
}

Uint8List _gcm(bool encrypt, Uint8List key, Uint8List nonce, Uint8List aad, Uint8List data) {
  final c = GCMBlockCipher(AESEngine())..init(encrypt, AEADParameters(KeyParameter(key), 128, nonce, aad));
  return c.process(data);
}

/// Encrypts [payload] with [password] (synchronous; see [encryptBackupAsync]).
Uint8List encryptBackup(BackupPayload payload, String password, {int iterations = kBackupMinIterations}) {
  if (password.length < kBackupMinPasswordLength) throw const BackupException(BackupErrorKind.weakPassword);
  if (iterations < kBackupMinIterations || iterations > kBackupMaxIterations) throw ArgumentError.value(iterations, 'iterations');
  final salt = _random(16);
  final nonce = _random(12);
  final k = _derive(password, salt, iterations);
  final head = BytesBuilder()
    ..add(kBackupMagic)
    ..addByte(kBackupVersion)
    ..addByte(kBackupKdfPbkdf2Sha256)
    ..add((ByteData(4)..setUint32(0, iterations)).buffer.asUint8List())
    ..addByte(salt.length)
    ..add(salt)
    ..addByte(nonce.length)
    ..add(nonce)
    ..add(k.check);
  final header = head.toBytes();
  final body = _gcm(true, k.key, nonce, header, Uint8List.fromList(utf8.encode(jsonEncode(payload.toJson()))));
  return (BytesBuilder(copy: false)
        ..add(header)
        ..add(body))
      .toBytes();
}

/// Decrypts a `.neonbak` file. Throws [BackupException].
BackupPayload decryptBackup(Uint8List bytes, String password) {
  BackupException bad() => const BackupException(BackupErrorKind.notBackup);
  if (bytes.length < kBackupMagic.length + 2) throw bad();
  for (var i = 0; i < kBackupMagic.length; i++) {
    if (bytes[i] != kBackupMagic[i]) throw bad();
  }
  var o = kBackupMagic.length;
  final version = bytes[o++];
  final kdf = bytes[o++];
  if (version > kBackupVersion || kdf != kBackupKdfPbkdf2Sha256) throw const BackupException(BackupErrorKind.newerVersion);
  if (version < 1) throw const BackupException(BackupErrorKind.tampered);
  const tamper = BackupException(BackupErrorKind.tampered);
  if (bytes.length < o + 4 + 1) throw tamper;
  final iterations = ByteData.sublistView(bytes, o, o + 4).getUint32(0);
  o += 4;
  if (iterations < kBackupMinIterations || iterations > kBackupMaxIterations) throw tamper;
  final saltLen = bytes[o++];
  if (saltLen != 16 || bytes.length < o + saltLen + 1) throw tamper;
  final salt = Uint8List.fromList(bytes.sublist(o, o + saltLen));
  o += saltLen;
  final nonceLen = bytes[o++];
  if (nonceLen != 12 || bytes.length < o + nonceLen + 16 + 16) throw tamper;
  final nonce = Uint8List.fromList(bytes.sublist(o, o + nonceLen));
  o += nonceLen;
  final check = bytes.sublist(o, o + 16);
  o += 16;
  final header = Uint8List.fromList(bytes.sublist(0, o));
  final k = _derive(password, salt, iterations);
  if (!_constEq(k.check, check)) throw const BackupException(BackupErrorKind.wrongPassword);
  final Uint8List plain;
  try {
    plain = _gcm(false, k.key, nonce, header, Uint8List.fromList(bytes.sublist(o)));
  } catch (_) {
    throw tamper; // InvalidCipherTextException: the tag does not match
  }
  try {
    final j = jsonDecode(utf8.decode(plain));
    if (j is! Map) throw tamper;
    return BackupPayload.fromJson(Map<String, dynamic>.from(j));
  } on BackupException {
    rethrow;
  } catch (_) {
    throw tamper;
  }
}

/// [encryptBackup] on a background isolate (PBKDF2 takes about a second).
Future<Uint8List> encryptBackupAsync(BackupPayload payload, String password) {
  final json = payload.toJson();
  return Isolate.run(() => encryptBackup(BackupPayload.fromJson(json), password));
}

/// [decryptBackup] on a background isolate.
Future<BackupPayload> decryptBackupAsync(Uint8List bytes, String password) => Isolate.run(() => decryptBackup(bytes, password));

/// A file name such as `neonagent-2026-12-25.neonbak`.
String backupFileName(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'neonagent-${t.year}-${two(t.month)}-${two(t.day)}.$kBackupExtension';
}
