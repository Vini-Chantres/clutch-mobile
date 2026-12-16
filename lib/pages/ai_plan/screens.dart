import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'plano_ia_page.dart';

/// Telas da F7 (plano com IA), pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> aiPlanScreens = {
  '/plano-ia': (_) => const PlanoIaPage(),
};
