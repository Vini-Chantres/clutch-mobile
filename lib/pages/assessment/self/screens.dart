import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'autoavaliacao_page.dart';

/// Telas da F5 — autoavaliação (frente C), pelo padrão da rota.
final Map<String, Widget Function(GoRouterState state)> selfAssessmentScreens = {
  '/autoavaliacao': (s) => AutoavaliacaoPage(
        key: ValueKey(s.uri.toString()),
        retroativa: s.uri.queryParameters['retroativa'],
        aluno: s.uri.queryParameters['aluno'],
      ),
};
