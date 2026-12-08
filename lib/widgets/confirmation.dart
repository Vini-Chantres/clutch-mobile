import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'buttons.dart';

/// Diálogo único de confirmação (`ConfirmationService` + o modal do `MainLayout`).
/// Devolve `true` só quando a pessoa confirma; tocar fora ou voltar conta como cancelar.
/// Ordem dos botões igual ao APP: confirmar (perigo) em cima, cancelar embaixo.
Future<bool> askConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Cancelar',
}) async {
  final c = context.colors;
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    // `.modal-backdrop` pinta o fundo da página por inteiro: o diálogo fica sozinho na tela.
    barrierColor: c.bg,
    transitionDuration: AppMotion.of(context, AppMotion.base),
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.x2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 416),
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                label: title,
                child: Container(
                  padding: const EdgeInsets.all(AppSpace.x3),
                  decoration: BoxDecoration(
                    color: c.modalSurface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Text(message, style: TextStyle(color: c.textMuted, fontSize: 16)),
                      const SizedBox(height: 20),
                      AppButton.danger(
                          label: confirmLabel, expand: true, onPressed: () => Navigator.of(context).pop(true)),
                      const SizedBox(height: 10),
                      AppButton(label: cancelLabel, expand: true, onPressed: () => Navigator.of(context).pop(false)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppMotion.standard),
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(CurvedAnimation(parent: animation, curve: AppMotion.standard)),
        child: child,
      ),
    ),
  );
  return result ?? false;
}
