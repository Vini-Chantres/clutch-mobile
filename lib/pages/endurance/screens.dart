import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'endurance_activity_page.dart';
import 'endurance_page.dart';

Widget _hub(GoRouterState s) => EndurancePage(
      key: ValueKey(s.uri.toString()),
      tab: s.pathParameters['tab'],
      aluno: s.uri.queryParameters['aluno'],
      concluir: s.uri.queryParameters['concluir'],
      erro: s.uri.queryParameters['erro'],
    );

/// Telas da F7 — Endurance (frente HUB), pelo padrão da rota (entram no `kScreens`).
final Map<String, Widget Function(GoRouterState state)> enduranceScreens = {
  '/endurance': _hub,
  '/endurance/:tab': _hub,
  '/endurance/atividades/:id': (s) => EnduranceActivityPage(key: ValueKey(s.uri.path), id: s.pathParameters['id']!),
};
