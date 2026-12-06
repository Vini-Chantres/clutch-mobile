import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'avaliacao_fisica_page.dart';

Widget _of(GoRouterState s) =>
    AvaliacaoFisicaPage(key: ValueKey(s.uri.path), studentId: s.pathParameters['studentId'], routePath: s.uri.path);

/// Telas da F5 — avaliação física (frente A), pelo padrão da rota (entram no `kScreens`).
final Map<String, Widget Function(GoRouterState state)> assessmentScreens = {
  '/avaliacao': _of,
  '/alunos/:studentId/avaliacao': _of,
  '/pacientes/:studentId/avaliacao': _of,
};
