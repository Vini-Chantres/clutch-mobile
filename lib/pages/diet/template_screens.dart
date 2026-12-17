import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'diet_templates_page.dart';

/// `/dietas-padrao` (F4, frente do editor).
final Map<String, Widget Function(GoRouterState state)> dietTemplateScreens = {
  '/dietas-padrao': (_) => const DietTemplatesPage(),
};
