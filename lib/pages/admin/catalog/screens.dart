import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_exercises_page.dart';
import 'admin_foods_page.dart';

/// Telas da F9 (catálogo do admin), pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> adminCatalogScreens = {
  '/admin/exercises': (_) => const AdminExercisesPage(),
  '/admin/alimentos': (_) => const AdminFoodsPage(),
};
