import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'plan_pages.dart';

/// Telas da F3 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> planBuilderScreens = {
  '/treinos/:planId': (s) => PlanViewPage(
        planId: s.pathParameters['planId']!,
        openEditing: s.uri.queryParameters['editar'] == 'true',
      ),
  '/alunos/:studentId/treinos': (s) => StudentPlansPage(studentId: s.pathParameters['studentId']!),
  '/pacientes/:studentId/treinos': (s) => StudentPlansPage(studentId: s.pathParameters['studentId']!),
  '/treinos-padrao': (_) => const TemplatePlansPage(),
};
