import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'admin_user_detail_page.dart';
import 'admin_users_page.dart';
import 'review_moderation_page.dart';

/// Telas da F9 — contas e moderação (frente A), pelo padrão da rota.
final Map<String, Widget Function(GoRouterState state)> adminUsersScreens = {
  '/admin/users': (_) => const AdminUsersPage(),
  '/admin/users/:id': (s) => AdminUserDetailPage(key: ValueKey(s.uri.path), id: s.pathParameters['id']!),
  '/admin/avaliacoes-profissionais': (_) => const ReviewModerationPage(),
};
