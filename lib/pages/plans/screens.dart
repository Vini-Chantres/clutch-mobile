import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'library_page.dart';
import 'personal_plans_page.dart';
import 'plans_page.dart';
import 'student_activities_page.dart';

/// Telas da F3 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> plansScreens = {
  '/treinos': (_) => const PlansPage(endurance: false),
  '/treinos/endurance': (_) => const PlansPage(endurance: true),
  '/treinos/endurance/:enduranceTab': (s) =>
      PlansPage(endurance: true, enduranceTab: s.pathParameters['enduranceTab']),
  '/biblioteca-treinos': (s) =>
      LibraryPage(endurance: false, queryStudents: s.uri.queryParametersAll['aluno'] ?? const []),
  '/biblioteca-treinos/endurance': (_) => const LibraryPage(endurance: true),
  '/alunos': (s) => PersonalPlansPage(sheet: s.uri.queryParameters['ficha'], tab: s.uri.queryParameters['aba']),
  '/atividades': (s) => StudentActivitiesPage(studentId: s.uri.queryParameters['aluno']),
};
