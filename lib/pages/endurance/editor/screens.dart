import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../auth/models.dart' show parseDateOnly;
import 'endurance_editor_page.dart';
import 'endurance_run_page.dart';

Widget _editor(GoRouterState s, {bool library = false}) => EnduranceEditorPage(
      key: ValueKey(s.uri.toString()),
      id: s.pathParameters['id'],
      templateId: s.pathParameters['templateId'],
      library: library,
      date: parseDateOnly(s.uri.queryParameters['data']),
      aluno: s.uri.queryParameters['aluno'],
    );

/// Telas da F7 — editor e execução do Endurance (frente EDITOR), pelo padrão da rota.
final Map<String, Widget Function(GoRouterState state)> enduranceEditorScreens = {
  '/endurance/treino/novo': _editor,
  '/endurance/treino/:id': _editor,
  '/endurance/biblioteca/novo': (s) => _editor(s, library: true),
  '/endurance/biblioteca/:templateId': (s) => _editor(s, library: true),
  '/endurance/executar/:id': (s) => EnduranceRunPage(key: ValueKey(s.uri.path), id: s.pathParameters['id']!),
};
