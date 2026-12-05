import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'train_page.dart';

/// Telas da F3 desta pasta, pelo padrão da rota (entram no `kScreens` do router).
final Map<String, Widget Function(GoRouterState state)> trainScreens = {
  '/treinar/:routineId': (s) => TrainPage(routineId: s.pathParameters['routineId']!),
};
