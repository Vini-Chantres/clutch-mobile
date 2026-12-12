import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'season_page.dart';

/// Periodização (temporada do aluno), pelo padrão da rota (entram no `kScreens`).
final Map<String, Widget Function(GoRouterState state)> seasonScreens = {
  '/temporada': (_) => const SeasonPage(),
  '/alunos/:studentId/temporada': (s) => SeasonPage(key: ValueKey(s.uri.path), studentId: s.pathParameters['studentId']),
  '/pacientes/:studentId/temporada': (s) => SeasonPage(key: ValueKey(s.uri.path), studentId: s.pathParameters['studentId']),
};
