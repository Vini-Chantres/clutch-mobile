import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'agenda_page.dart';

/// Tela da F6 (agenda), pelo padrão da rota (entra no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> scheduleScreens = {
  '/agenda': (s) => AgendaPage(
        key: ValueKey(s.uri.toString()),
        students: s.uri.queryParametersAll['aluno'] ?? const [],
        kind: s.uri.queryParameters['tipo'],
        when: s.uri.queryParameters['quando'],
      ),
};
