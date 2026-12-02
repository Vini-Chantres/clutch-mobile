import 'package:material_ui/material_ui.dart';

/// Papéis da API, com os mesmos nomes das `Roles` do `[Authorize]` do APP.
abstract final class Roles {
  static const student = 'student';
  static const personal = 'personal';
  static const nutritionist = 'nutritionist';
  static const manager = 'manager';
  static const admin = 'admin';
}

/// Usuário da sessão (subconjunto de `AuthUser` que o shell usa). A F1 completa com o
/// resto dos campos ao trazer o contrato da API.
@immutable
class AuthUser {
  const AuthUser({required this.id, required this.email, required this.username, required this.role});

  final String id, email, username, role;
}

/// Sessão do app (`AuthState` do APP): quem está logado e o aviso de mudança para a guarda
/// de rotas e o menu. Na F0 é só memória; a F1 traz tokens, armazenamento seguro e refresh.
class AuthState extends ChangeNotifier {
  AuthUser? _user;

  AuthUser? get currentUser => _user;
  bool get isAuthenticated => _user != null;

  /// A guarda só avalia depois de reidratar a sessão, senão derrubaria quem já estava logado.
  bool _initialized = false;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    notifyListeners();
  }

  void setUser(AuthUser user) {
    _user = user;
    notifyListeners();
  }

  void clear() {
    _user = null;
    notifyListeners();
  }
}
