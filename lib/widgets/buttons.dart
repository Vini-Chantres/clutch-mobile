import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

enum AppButtonKind {
  /// `.btn-primary`: o único terracota da composição (regra 2).
  primary,

  /// `.btn-secondary` / `.btn`: bloco elevado com linha de 1 px.
  secondary,

  /// `.btn-danger`: contorno e texto de perigo, fundo transparente.
  danger,
}

/// Botão do APP. 48 dp de altura mínima (Fitts), raio 8, escala 0,98 ao pressionar
/// (antecipação) e troca de cor em 180 ms (Doherty: o retorno sai no mesmo quadro do toque).
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.secondary,
    this.icon,
    this.expand = false,
  });

  const AppButton.primary({super.key, required this.label, required this.onPressed, this.icon, this.expand = false})
      : kind = AppButtonKind.primary;

  const AppButton.danger({super.key, required this.label, required this.onPressed, this.icon, this.expand = false})
      : kind = AppButtonKind.danger;

  final String label;

  /// `null` desabilita, como o `disabled` do APP.
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final Widget? icon;
  final bool expand;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = widget.onPressed != null;

    final (Color bg, Color fg, Color line, Color pressedBg) = switch (widget.kind) {
      AppButtonKind.primary => (c.accent, c.onAccent, c.accent, c.accentHover),
      AppButtonKind.secondary => (c.surface2, c.text, c.border, c.raise),
      AppButtonKind.danger => (Colors.transparent, c.dangerText, c.dangerText, c.dangerBg),
    };

    // Desabilitado mantém a forma e apaga (Bootstrap: opacity .65).
    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: fg),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? AppMotion.pressedScale : 1,
          duration: AppMotion.of(context, const Duration(milliseconds: 100)),
          curve: AppMotion.standard,
          child: AnimatedOpacity(
            opacity: enabled ? 1 : 0.65,
            duration: AppMotion.of(context, AppMotion.base),
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.base),
              curve: AppMotion.standard,
              constraints: const BoxConstraints(minHeight: kMinTouch, minWidth: kMinTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 10),
              decoration: BoxDecoration(
                color: _pressed ? pressedBg : bg,
                border: Border.all(color: line),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    IconTheme.merge(data: IconThemeData(color: fg, size: 20), child: widget.icon!),
                    const SizedBox(width: AppSpace.x1),
                  ],
                  Flexible(child: label),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.chip-btn`: pílula com contorno; ativo (`aria-pressed="true"`) vira terracota.
class ChipButton extends StatelessWidget {
  const ChipButton({super.key, required this.child, required this.onPressed, this.selected = false});

  final Widget child;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.onAccent : c.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onPressed != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        // Pílula de 32 visual dentro de alvo de 48 (Fitts) sem mudar o desenho do APP.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Center(
            widthFactor: 1,
            child: AnimatedOpacity(
              opacity: onPressed == null ? 0.65 : 1,
              duration: AppMotion.of(context, AppMotion.base),
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.quick),
                curve: AppMotion.standard,
                constraints: const BoxConstraints(minHeight: 32),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: selected ? c.accent : Colors.transparent,
                  border: Border.all(color: selected ? c.accent : c.border),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14),
                  child: IconTheme.merge(data: IconThemeData(color: fg, size: 16), child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
