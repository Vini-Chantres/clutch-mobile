import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'season_page.dart';

SeasonPage _of(GoRouterState s) => SeasonPage(
  key: ValueKey(s.uri.path),
  studentId: s.pathParameters['studentId'],
  view: s.uri.queryParameters['visao'],
  week: int.tryParse(s.uri.queryParameters['semana'] ?? ''),
);

/// Periodização (temporada do aluno), pelo padrão da rota (entram no `kScreens`).
final Map<String, Widget Function(GoRouterState state)> seasonScreens = {
  '/temporada': (s) => SeasonPage(view: s.uri.queryParameters['visao']),
  '/alunos/:studentId/temporada': _of,
  '/pacientes/:studentId/temporada': _of,
};
