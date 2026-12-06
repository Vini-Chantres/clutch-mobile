import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'professional_catalog_page.dart';
import 'professional_reviews_page.dart';

/// Telas da F2 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> professionalsScreens = {
  '/profissionais': (_) => const ProfessionalCatalogScreen(),
  '/profissionais/ranking': (_) => const ProfessionalCatalogScreen(ranking: true),
  '/profissionais/:professionalId/avaliacoes': (s) {
    final id = s.pathParameters['professionalId']!;
    return ProfessionalReviewsPage(key: ValueKey(id), professionalId: id);
  },
};
