import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';

// Peças do protótipo de Desempenho (`.perf-*` do app.css) usadas pelos gráficos de treino.

/// `.perf-card`: painel com raio 16, cabeçalho separado por linha de 1 px.
class PerfCard extends StatelessWidget {
  const PerfCard({super.key, required this.eyebrow, required this.title, this.trailing, required this.children});

  final String eyebrow;
  final Widget title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
            child: Wrap(
              spacing: 20,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PerfEyebrow(eyebrow),
                    const SizedBox(height: 4),
                    DefaultTextStyle.merge(
                      style: TextStyle(color: c.text, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.19),
                      child: Semantics(header: true, child: title),
                    ),
                  ],
                ),
                ?trailing,
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: children),
          ),
        ],
      ),
    );
  }
}

/// `.perf-eyebrow`: mono 11, caixa alta, apagado.
class PerfEyebrow extends StatelessWidget {
  const PerfEyebrow(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: mono(context, size: 11, weight: FontWeight.w500, color: context.colors.textFaint).copyWith(letterSpacing: 1.32));
}

/// `.perf-seg`: controle segmentado (fonte do volume, período).
class PerfSegmented<T> extends StatelessWidget {
  const PerfSegmented({super.key, required this.options, required this.value, required this.onChanged, this.label});

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(10)),
        child: Wrap(
          spacing: 2,
          children: [
            for (final (v, text) in options)
              Semantics(
                button: true,
                selected: v == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: kMinTouch - 6),
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.quick),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: v == value ? c.raise : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(text,
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600, color: v == value ? c.text : c.textMuted)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.perf-chip`: pílula com contorno; ativa em terracota.
class PerfChip extends StatelessWidget {
  const PerfChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Center(
            widthFactor: 1,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.quick),
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: selected ? c.accent : Colors.transparent,
                border: Border.all(color: selected ? c.accent : c.border),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(label,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? c.onAccent : c.textMuted)),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.perf-btn` (e `.quiet`): bloco elevado pequeno, nunca terracota.
class PerfButton extends StatelessWidget {
  const PerfButton({super.key, required this.label, required this.onTap, this.quiet = false, this.expanded});
  final String label;
  final VoidCallback? onTap;
  final bool quiet;

  /// `aria-expanded` quando o botão abre um painel.
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: onTap != null,
      expanded: expanded,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Center(
            widthFactor: 1,
            child: Opacity(
              opacity: onTap == null ? 0.65 : 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: quiet ? Colors.transparent : c.surface2,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(label,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: quiet ? c.textMuted : c.text)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Item da `.perf-legend`: quadradinho de 10 px (cheio, tracejado ou faixa) e o texto.
class PerfLegendItem extends StatelessWidget {
  const PerfLegendItem({super.key, required this.label, this.color, this.dashed, this.fill});
  final String label;
  final Color? color;

  /// Cor do tracejado (`.ghostk` areia, `.bandk` linha da faixa).
  final Color? dashed;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 10,
          height: 10,
          child: dashed == null
              ? DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)))
              : CustomPaint(painter: DashedBoxPainter(color: dashed!, fill: fill)),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: c.textMuted)),
      ],
    );
  }
}

/// Contorno tracejado de 1 px (o `border: 1px dashed` do CSS), lado a lado.
class DashedBoxPainter extends CustomPainter {
  const DashedBoxPainter({
    required this.color,
    this.fill,
    this.top = true,
    this.bottom = true,
    this.left = true,
    this.right = true,
    this.radius = 0,
  });

  final Color color;
  final Color? fill;
  final bool top, bottom, left, right;
  final double radius;

  static void dashLine(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 3, double gap = 3}) {
    final total = (b - a).distance;
    if (total == 0) return;
    final dir = (b - a) / total;
    for (var d = 0.0; d < total; d += dash + gap) {
      canvas.drawLine(a + dir * d, a + dir * (d + dash > total ? total : d + dash), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (fill != null) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(Offset.zero & size,
            topLeft: Radius.circular(radius), topRight: Radius.circular(radius)),
        Paint()..color = fill!,
      );
    }
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    final w = size.width - 0.5, h = size.height - 0.5;
    if (top) dashLine(canvas, const Offset(0.5, 0.5), Offset(w, 0.5), p);
    if (bottom) dashLine(canvas, Offset(0.5, h), Offset(w, h), p);
    if (left) dashLine(canvas, const Offset(0.5, 0.5), Offset(0.5, h), p);
    if (right) dashLine(canvas, Offset(w, 0.5), Offset(w, h), p);
  }

  @override
  bool shouldRepaint(DashedBoxPainter old) =>
      old.color != color || old.fill != fill || old.top != top || old.bottom != bottom;
}
