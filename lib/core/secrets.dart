import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where API keys, SSH passwords and private keys live. Values never leave
/// this class except to the request that needs them, and are never logged.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
  Future<void> delete(String key);
}

/// Android Keystore-backed storage (flutter_secure_storage).
class SecureSecretStore implements SecretStore {
  final FlutterSecureStorage _s = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String? value) => value == null || value.isEmpty ? _s.delete(key: key) : _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

/// In-memory store for tests and screenshots.
class MemorySecretStore implements SecretStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String? value) async => value == null || value.isEmpty ? data.remove(key) : data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
}

String apiKeyId(String providerId) => 'apikey:$providerId';
String sshSecretId(String hostId) => 'ssh:$hostId';
String sshPassphraseId(String hostId) => 'sshpass:$hostId';
