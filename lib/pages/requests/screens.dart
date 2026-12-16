import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'requests_page.dart';

/// Tela da F6 (solicitações), pelo padrão da rota (entra no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> requestsScreens = {
  '/solicitacoes': (_) => const RequestsPage(),
};
