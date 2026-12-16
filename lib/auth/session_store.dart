import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

/// Sessão persistida entre execuções (sem o `expiresIn`, que não vale depois de reabrir).
class StoredSession {
  const StoredSession(this.accessToken, this.refreshToken, this.user);

  final String accessToken;
  final String? refreshToken;
  final AuthUser user;
}

/// `ISessionStore` do APP. Duas implementações: a segura do aparelho e a de memória dos testes.
abstract class SessionStore {
  Future<void> save(StoredSession session);
  Future<StoredSession?> load();
  Future<void> clear();
}

/// `SecureStorageSessionStore` do MAUI: Keychain no iOS, Keystore no Android. Mesmos
/// limites de tamanho e a mesma limpeza de sessão corrompida.
class SecureSessionStore implements SessionStore {
  static const _key = 'sistemapersonal.session';
  static const _maxLength = 64 * 1024;
  final _storage = const FlutterSecureStorage();

  @override
  Future<void> save(StoredSession s) async {
    final json = jsonEncode({'accessToken': s.accessToken, 'refreshToken': s.refreshToken, 'user': s.user.toJson()});
    if (json.length > _maxLength) throw StateError('A sessão excede o tamanho seguro para persistência local.');
    await _storage.write(key: _key, value: json);
  }

  @override
  Future<StoredSession?> load() async {
    final String? json;
    try {
      json = await _storage.read(key: _key);
    } catch (_) {
      // Chave do Keystore perdida (restauração de backup, troca de aparelho): sessão ilegível.
      await clear();
      return null;
    }
    if (json == null || json.trim().isEmpty) return null;
    final session = json.length > _maxLength ? null : decode(json);
    if (session == null) await clear();
    return session;
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);

  /// `null` quando o conteúdo não é uma sessão válida.
  static StoredSession? decode(String json) {
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      final access = j['accessToken'], refresh = j['refreshToken'], user = j['user'];
      if (access is! String || access.trim().isEmpty || access.length > 16 * 1024) return null;
      if (refresh is! String || refresh.trim().isEmpty || refresh.length > 1024) return null;
      if (user is! Map<String, dynamic>) return null;
      final parsed = AuthUser.fromJson(user);
      if (parsed.id.isEmpty || parsed.id == '00000000-0000-0000-0000-000000000000') return null;
      return StoredSession(access, refresh, parsed);
    } catch (_) {
      return null;
    }
  }
}

class MemorySessionStore implements SessionStore {
  StoredSession? stored;

  @override
  Future<void> save(StoredSession session) async => stored = session;

  @override
  Future<StoredSession?> load() async => stored;

  @override
  Future<void> clear() async => stored = null;
}
