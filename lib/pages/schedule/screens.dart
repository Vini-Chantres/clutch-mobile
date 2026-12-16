import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'agenda_page.dart';

Widget _agenda(GoRouterState s) => AgendaPage(
      key: ValueKey(s.uri.toString()),
      students: s.uri.queryParametersAll['aluno'] ?? const [],
      kind: s.uri.queryParameters['tipo'],
      when: s.uri.queryParameters['quando'],
    );

/// Tela da F6 (agenda), pelo padrão da rota (entra no `kScreens` do router). /calendario é a
/// mesma página: o aluno a vê como "Calendário", com os treinos agendados (2026-12-15).
final Map<String, Widget Function(GoRouterState state)> scheduleScreens = {
  '/agenda': _agenda,
  '/calendario': _agenda,
};
