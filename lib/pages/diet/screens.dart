import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'diet_page.dart';

Widget _owned(GoRouterState s, DietScope scope) => DietPage(
      key: ValueKey(s.uri.path),
      ownerId: s.pathParameters['ownerId'],
      scope: scope,
      openEditing: s.uri.queryParameters['editar'] == 'true',
    );

/// Telas da F4 (dieta), pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> dietScreens = {
  '/dieta': (s) => DietPage(openEditing: s.uri.queryParameters['editar'] == 'true'),
  '/alunos/:ownerId/dieta': (s) => _owned(s, DietScope.student),
  '/pacientes/:ownerId/dieta': (s) => _owned(s, DietScope.patient),
  '/admin/users/:ownerId/dieta': (s) => _owned(s, DietScope.admin),
};
