import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'apresentacao_page.dart';
import 'presencial_flow_page.dart';

Widget _flow(GoRouterState s) => PresencialFlowPage(
      key: ValueKey(s.uri.toString()),
      studentId: s.pathParameters['studentId'],
      retroativa: s.uri.queryParameters['retroativa'],
      ver: s.uri.queryParameters['ver'],
      editar: s.uri.queryParameters['editar'],
    );

Widget _show(GoRouterState s) => ApresentacaoPage(
      key: ValueKey(s.uri.path),
      id: s.pathParameters['id']!,
      studentId: s.pathParameters['studentId'],
    );

/// Telas da F5 — presencial e apresentação (frente B), pelo padrão da rota.
final Map<String, Widget Function(GoRouterState state)> presencialScreens = {
  '/avaliacao/presencial': _flow,
  '/alunos/:studentId/avaliacao/presencial': _flow,
  '/pacientes/:studentId/avaliacao/presencial': _flow,
  '/avaliacao/:id/apresentacao': _show,
  '/alunos/:studentId/avaliacao/:id/apresentacao': _show,
  '/pacientes/:studentId/avaliacao/:id/apresentacao': _show,
};
