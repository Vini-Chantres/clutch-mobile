import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_plans_page.dart';
import 'coupons_page.dart';
import 'playlist_page.dart';
import 'stores_page.dart';

/// Telas da F9 (admin: planos, cupons, playlist e lojas), pelo padrão da rota.
final Map<String, Widget Function(GoRouterState state)> adminCommerceScreens = {
  '/admin/planos': (_) => const AdminPlansPage(),
  '/admin/cupons': (_) => const CouponsPage(),
  '/admin/playlist': (_) => const PlaylistAdminPage(),
  '/admin/lojas': (_) => const StoresPage(),
};
