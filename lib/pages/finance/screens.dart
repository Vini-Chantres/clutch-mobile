import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'finance_mine_page.dart';
import 'finance_page.dart';

/// Telas da F8 (financeiro), pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> financeScreens = {
  '/financeiro': (s) => FinancePage(aba: s.uri.queryParameters['aba']),
  '/financeiro/meu': (_) => const FinanceMinePage(),
};
