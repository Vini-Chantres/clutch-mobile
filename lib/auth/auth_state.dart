import 'package:material_ui/material_ui.dart';

import 'auth_api.dart';
import 'models.dart';
import 'session_store.dart';

export 'models.dart' show AuthUser;

/// Papéis da API, com os mesmos nomes das `Roles` do `[Authorize]` do APP.
abstract final class Roles {
  static const student = 'student';
  static const personal = 'personal';
  static const nutritionist = 'nutritionist';
  static const manager = 'manager';
  static const admin = 'admin';
}

/// `AuthState` do APP: a sessão (usuário e tokens), persistida no [SessionStore], e o aviso
/// de mudança para a guarda de rotas, o menu e o portão dos Termos.
class AuthState extends ChangeNotifier {
  AuthState(this._store, [this._authApi]);

  final SessionStore _store;
  final AuthApi? _authApi;

  AuthUser? _user;
  String? _accessToken, _refreshToken;

  AuthUser? get currentUser => _user;
  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  bool get isAuthenticated => _user != null;

  /// A guarda só avalia depois de reidratar a sessão, senão derrubaria quem já estava logado.
  bool _initialized = false;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    final stored = await _store.load();
    if (stored != null) {
      _user = stored.user;
      _accessToken = stored.accessToken;
      _refreshToken = stored.refreshToken;
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setSession(AuthResponse r) async {
    _user = r.user;
    _accessToken = r.accessToken;
    _refreshToken = r.refreshToken;
    await _store.save(StoredSession(r.accessToken, r.refreshToken, r.user));
    notifyListeners();
  }

  /// Troca os dados do usuário mantendo a sessão (ex.: depois de aceitar os Termos).
  Future<void> updateUser(AuthUser user) async {
    if (_accessToken == null) return;
    _user = user;
    await _store.save(StoredSession(_accessToken!, _refreshToken, user));
    notifyListeners();
  }

  Future<void> clear() async {
    _user = null;
    _accessToken = null;
    _refreshToken = null;
    await _store.clear();
    notifyListeners();
  }

  /// Revoga o refresh na API. Se a API recusar, a sessão continua (igual ao APP).
  Future<void> logout() async {
    if (_authApi != null) {
      final result = await _authApi.logout(_refreshToken);
      if (!result.isSuccess) return;
    }
    await clear();
  }
}
