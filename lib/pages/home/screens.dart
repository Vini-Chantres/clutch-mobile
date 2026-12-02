import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'home_page.dart';

/// Telas da F2 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> homeScreens = {
  '/inicio': (_) => const HomePage(),
};
