import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'achievements_page.dart';
import 'evolution_pages.dart';
import 'history_page.dart';
import 'statistics_page.dart';

/// Telas da F3 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> progressScreens = {
  '/historico': (s) => HistoryPage(endurance: _endurance(s)),
  '/alunos/:ownerId/historico': (s) => HistoryPage(ownerId: s.pathParameters['ownerId'], endurance: _endurance(s)),
  '/pacientes/:ownerId/historico': (s) =>
      HistoryPage(ownerId: s.pathParameters['ownerId'], patient: true, endurance: _endurance(s)),
  '/estatisticas': (_) => const StatisticsPage(),
  '/alunos/:studentId/estatisticas': (s) =>
      StatisticsPage(key: ValueKey(s.pathParameters['studentId']), studentId: s.pathParameters['studentId']),
  '/evolucao': (_) => const EvolutionPage(),
  '/alunos/:studentId/evolucao': (s) =>
      StudentProgressPage(key: ValueKey(s.pathParameters['studentId']), studentId: s.pathParameters['studentId']!),
  '/evolucao/treinos': (_) => const RoutineProgressPage(),
  '/alunos/:studentId/evolucao/treinos': (s) =>
      RoutineProgressPage(key: ValueKey(s.pathParameters['studentId']), studentId: s.pathParameters['studentId']),
  '/pacientes/:studentId/evolucao/treinos': (s) =>
      RoutineProgressPage(key: ValueKey('p${s.pathParameters['studentId']}'), studentId: s.pathParameters['studentId']),
  '/conquistas': (s) =>
      AchievementsPage(nova: s.uri.queryParameters['nova'], de: double.tryParse(s.uri.queryParameters['de'] ?? '')),
};

bool _endurance(GoRouterState s) => s.uri.queryParameters['tipo'] == 'endurance';
