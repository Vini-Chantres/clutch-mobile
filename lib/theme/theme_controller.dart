import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tema do aparelho, como o `app-shell.js` do APP: vale o escolhido ("light"/"dark") e,
/// sem escolha, o do sistema. A chave `theme` é a mesma do localStorage do site.
class ThemeController extends ChangeNotifier {
  ThemeController(this._prefs) : _mode = _parse(_prefs.getString(_key));

  static const _key = 'theme';
  final SharedPreferences _prefs;
  ThemeMode _mode;

  ThemeMode get mode => _mode;

  /// O alternador de Configurações (CIMENTO/FERRO) mostra o tema em uso, inclusive o do sistema.
  bool isDark(BuildContext context) => switch (_mode) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      };

  Future<void> setDark(bool dark) async {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    if (next == _mode) return;
    _mode = next;
    notifyListeners();
    // A preferência visual é opcional: se o armazenamento falhar, o tema vale até fechar o app.
    try {
      await _prefs.setString(_key, dark ? 'dark' : 'light');
    } catch (_) {}
  }

  static ThemeMode _parse(String? v) => switch (v) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
}
