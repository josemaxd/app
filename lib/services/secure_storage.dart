import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Secure storage implementation for Supabase auth session and PKCE flow.
class SecureLocalStorage implements LocalStorage, GotrueAsyncStorage {
  final FlutterSecureStorage _secureStorage;
  static const _sessionKey = 'supabase_session';

  SecureLocalStorage(this._secureStorage);

  // ---------- LocalStorage (session persistence) ----------
  @override
  Future<bool> hasAccessToken() async => await _secureStorage.containsKey(key: _sessionKey);

  @override
  Future<String?> accessToken() async => await _secureStorage.read(key: _sessionKey);

  @override
  Future<void> persistSession(String value) async => await _secureStorage.write(key: _sessionKey, value: value);

  @override
  Future<void> removePersistedSession() async => await _secureStorage.delete(key: _sessionKey);

  @override
  Future<void> initialize() async {
    // No special initialization needed.
  }

  // ---------- GotrueAsyncStorage (PKCE temporary storage) ----------
  @override
  Future<String?> getItem({required String key}) async => await _secureStorage.read(key: key);

  @override
  Future<void> setItem({required String key, required String value}) async => await _secureStorage.write(key: key, value: value);

  @override
  Future<void> removeItem({required String key}) async => await _secureStorage.delete(key: key);
}
