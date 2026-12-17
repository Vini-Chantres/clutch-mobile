import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'device_inbox_page.dart';
import 'finance_commission_page.dart';
import 'news_sources_page.dart';

/// Telas da F9 (admin: notícias, relógios, comissão), pelo padrão da rota (entram no `kScreens`).
final Map<String, Widget Function(GoRouterState state)> adminSystemScreens = {
  '/admin/noticias': (_) => const NewsSourcesPage(),
  '/admin/relogios': (_) => const DeviceInboxAdminPage(),
  '/admin/comissao': (_) => const FinanceCommissionPage(),
};
