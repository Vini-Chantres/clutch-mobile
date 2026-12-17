import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_page.dart';
import 'settings_page.dart';
import 'watches_page.dart';

/// Telas da F2 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> profileScreens = {
  '/perfil': (_) => const ProfilePage(),
  '/configuracoes': (_) => const SettingsPage(),
  '/configuracoes/relogios': (s) => WatchesPage(
        key: ValueKey(s.uri.toString()),
        ticket: s.uri.queryParameters['concluir'],
        callbackError: s.uri.queryParameters['erro'],
        provider: s.uri.queryParameters['provedor'],
      ),
};
