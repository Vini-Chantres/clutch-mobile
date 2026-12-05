import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/set_types.dart';
import '../app_icon.dart';

/// `SetMethodHelp.razor`: o nome do método (ou o ícone de info, [compact]) que abre um
/// balão curto acima dele com o que é e, quando houver, "Como fazer". Toque fora fecha;
/// não é modal (sem fundo escurecido).
class SetMethodHelp extends StatefulWidget {
  const SetMethodHelp({
    super.key,
    this.value,
    this.compact = false,
    this.label,
    this.description,
    this.howTo,
    this.alignStart = false,
  });

  /// Tipo de série (`SetTypes`); ignorado quando [label] vem preenchido.
  final String? value;
  final bool compact;

  /// Método do exercício e combinação: mesmo balão, com nome e texto próprios.
  final String? label, description, howTo;

  /// Balão alinhado à esquerda do botão, para etiquetas no começo da linha.
  final bool alignStart;

  @override
  State<SetMethodHelp> createState() => _SetMethodHelpState();
}

class _SetMethodHelpState extends State<SetMethodHelp> {
  final _portal = OverlayPortalController();
  Rect? _anchor;

  String get _name => widget.label ?? SetTypes.label(widget.value);

  String get _text =>
      (widget.label == null ? SetTypes.description(widget.value) : widget.description) ??
      'Explicação detalhada ainda não cadastrada.';

  void _open() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    setState(() => _anchor = box.localToGlobal(Offset.zero) & box.size);
    _portal.show();
  }

  void _close() {
    _portal.hide();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final open = _portal.isShowing;
    final trigger = Semantics(
      button: true,
      expanded: open,
      label: 'Entender o método $_name',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        // Alvo de 48 (Fitts) sem mudar o desenho: etiqueta ou quadrado de 32.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch, minWidth: kMinTouch),
          child: Center(
            widthFactor: 1,
            child: widget.compact
                ? Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: AppIcon('info-circle', size: 20, color: c.text),
                  )
                // `.set-method-help.set-tag`: etiqueta mono em caixa alta, sublinhada.
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: c.surface, border: Border.all(color: c.border)),
                    child: Text(
                      _name.toUpperCase(),
                      style: mono(context, size: 9.9, color: c.textMuted).copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: c.textMuted,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (overlay) => _Popover(
        anchor: _anchor!,
        alignStart: widget.alignStart,
        name: _name,
        text: _text,
        howTo: widget.howTo,
        onClose: _close,
      ),
      child: trigger,
    );
  }
}

class _Popover extends StatelessWidget {
  const _Popover({
    required this.anchor,
    required this.alignStart,
    required this.name,
    required this.text,
    required this.howTo,
    required this.onClose,
  });

  final Rect anchor;
  final bool alignStart;
  final String name, text;
  final String? howTo;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final screen = MediaQuery.sizeOf(context);
    // `width: min(22rem, 100vw - 2rem)`; `.is-start`: `min(20rem, 100vw - 5rem)`.
    final width = alignStart ? (screen.width - 80).clamp(0, 320).toDouble() : (screen.width - 32).clamp(0, 352).toDouble();
    final desired = alignStart ? anchor.left : anchor.center.dx - width / 2;
    // Centrado, o balão podia sair pela borda; no app ele encosta a 16 da borda.
    final left = desired.clamp(AppSpace.x2, screen.width - AppSpace.x2 - width).toDouble();

    final body = DefaultTextStyle.merge(
      style: TextStyle(color: c.text, height: 1.45),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.x1,
        children: [
          Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(text),
          if (howTo != null && howTo!.isNotEmpty)
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Como fazer: ', style: TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: howTo),
            ])),
        ],
      ),
    );

    return Stack(
      children: [
        // `.set-method-dismiss-layer`: toque em qualquer lugar fecha.
        Positioned.fill(
          child: Semantics(
            label: 'Fechar explicação',
            button: true,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onClose),
          ),
        ),
        Positioned(
          left: left,
          width: width,
          bottom: screen.height - anchor.top + AppSpace.x1,
          child: GestureDetector(
            onTap: onClose,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: AppMotion.of(context, AppMotion.quick),
              curve: AppMotion.standard,
              builder: (context, t, child) => Opacity(opacity: t, child: child),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: c.surface,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Padding(padding: const EdgeInsets.all(AppSpace.x2), child: body),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
