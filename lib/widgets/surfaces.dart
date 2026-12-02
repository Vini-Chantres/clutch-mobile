import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// `.card`: painel com raio 16, sem sombra (regra 4).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding, this.outlined = false, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// Linha de 1 px dos cards que precisam de separação (`.routine-card`, `.diet-meal`).
  final bool outlined;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final box = Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: outlined ? Border.all(color: c.border) : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Semantics(button: true, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box));
  }
}

enum AlertKind { error, info, success }

/// `.auth-error` / `.auth-info` / `.auth-success`: aviso em bloco com linha de 1 px.
/// Erro é anunciado ao leitor de tela, como o `role="alert"` do APP.
class AlertBox extends StatelessWidget {
  const AlertBox(String this.message, {super.key, this.kind = AlertKind.error}) : span = null;

  /// Aviso com trecho em negrito ou link (`<strong>` dentro do `.auth-info`).
  const AlertBox.rich(InlineSpan this.span, {super.key, this.kind = AlertKind.error}) : message = null;

  final String? message;
  final InlineSpan? span;
  final AlertKind kind;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, line) = switch (kind) {
      AlertKind.error => (c.dangerBg, c.dangerText, c.dangerText),
      AlertKind.info || AlertKind.success => (c.successBg, c.successText, c.border),
    };
    return Semantics(
      liveRegion: kind == AlertKind.error,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text.rich(span ?? TextSpan(text: message), style: TextStyle(color: fg, fontSize: 14.4)),
      ),
    );
  }
}
