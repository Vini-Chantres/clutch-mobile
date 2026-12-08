import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'checkout_return_page.dart';
import 'my_subscription_page.dart';
import 'plans_page.dart';

/// Telas da F8 (assinatura), pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> billingScreens = {
  '/planos': (_) => const PlansPage(),
  '/assinatura': (_) => const MySubscriptionPage(),
  '/assinatura/retorno': (_) => const CheckoutReturnPage(),
};
