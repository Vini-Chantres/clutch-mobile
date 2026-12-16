import 'package:material_ui/material_ui.dart';

import '../../theme/motion.dart';
import '../../theme/tokens.dart';

/// `.modal-backdrop` + `.modal-card` do APP para os modais de treino (instruções, seletor
/// de exercício): o fundo da página cobre tudo e o cartão fica sozinho, com raio 16.
/// Tocar fora ou voltar fecha devolvendo `null`.
Future<T?> showTrainingModal<T>(
  BuildContext context, {
  required String label,
  required double maxWidth,
  required WidgetBuilder builder,
  EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpace.x3),
}) {
  final c = context.colors;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: c.bg,
    transitionDuration: AppMotion.of(context, AppMotion.base),
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.x2),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: label,
                child: Container(
                  padding: padding,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: c.modalSurface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Builder(builder: builder),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: AppMotion.standard);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(curved), child: child),
      );
    },
  );
}
