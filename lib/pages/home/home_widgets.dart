import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/coupon_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';

// Peças comuns dos painéis do início (`.home-*`, `.sh-*`). Celular primeiro: no APP, abaixo
// de 900 px todo card ocupa a linha inteira, então os painéis são uma coluna.

/// Número em pt-BR (`ToString("0.#")`, `"N0"`, `"#,0"`): vírgula decimal, ponto de milhar.
String fmtNum(num v, {int decimals = 1, int minDecimals = 0, bool group = false}) {
  var s = v.toDouble().toStringAsFixed(decimals);
  if (decimals > minDecimals && s.contains('.')) {
    while (s.endsWith('0') && s.split('.')[1].length > minDecimals) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  if (s == '-0') s = '0';
  final neg = s.startsWith('-');
  if (neg) s = s.substring(1);
  final parts = s.split('.');
  var whole = parts[0];
  if (group) whole = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${neg ? '-' : ''}$whole${parts.length > 1 ? ',${parts[1]}' : ''}';
}

/// `Math.Round(x).ToString("N0")`: inteiro com milhar.
String fmtInt(num v) => fmtNum(v.round(), decimals: 0, group: true);

/// `.unit`: unidade em mono, a 40% do número (regra 3), apagada.
TextSpan unitSpan(BuildContext context, String text, double numberSize) =>
    TextSpan(text: text, style: mono(context, size: numberSize * 0.4, color: context.colors.textMuted));

/// Percentual para largura/altura de barra, entre 0 e 1.
double frac(num value, num total) => total <= 0 ? 0 : (value / total).clamp(0, 1).toDouble();

/// Segunda-feira da semana de [d] (sem hora).
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// `ddd` do pt-BR do .NET (ICU): "seg.", "ter."...
const kWeekdayAbbrPt = ['seg.', 'ter.', 'qua.', 'qui.', 'sex.', 'sáb.', 'dom.'];

String firstWord(String name) => name.split(' ').firstWhere((p) => p.isNotEmpty, orElse: () => name);

String initials(String name) =>
    name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

TextStyle muted(BuildContext context, [double size = 14]) => TextStyle(color: context.colors.textMuted, fontSize: size);

/// `.home-card` / `.sh-card`: superfície, linha de 1 px, raio 16, padding 16 no celular.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, this.title, this.trailing, required this.children, this.titleSize = 16.8, this.semantics});

  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final double titleSize;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: semantics,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.x2),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title!, style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: c.text)),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// `chip-btn` que é link (`<a class="chip-btn" href>`).
class LinkChip extends StatelessWidget {
  const LinkChip(this.label, this.href, {super.key, this.selected = false});

  final String label, href;
  final bool selected;

  @override
  Widget build(BuildContext context) =>
      ChipButton(selected: selected, onPressed: () => context.go(href), child: Text(label));
}

/// Grade `repeat(auto-fit, minmax(min, 1fr))`: quantas colunas couberem.
class AutoGrid extends StatelessWidget {
  const AutoGrid({super.key, required this.minWidth, required this.children, this.gap = AppSpace.x1});

  final double minWidth, gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = math.max(1, ((box.maxWidth + gap) / (minWidth + gap)).floor());
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final child in children) SizedBox(width: w, child: child)],
        );
      });
}

/// `.home-kpi`: rótulo, número grande em mono e uma nota opcional.
class Kpi extends StatelessWidget {
  const Kpi({super.key, required this.label, required this.value, this.note});

  final InlineSpan label;
  final InlineSpan value;
  final InlineSpan? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(label, style: TextStyle(fontSize: 12, color: c.textMuted)),
          const SizedBox(height: 4),
          Text.rich(value, style: mono(context, size: 28, weight: FontWeight.w700)),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text.rich(note!, style: TextStyle(fontSize: 12, color: c.textMuted)),
          ],
        ],
      ),
    );
  }
}

/// `<span class="mono">n</span>` dentro de um texto.
TextSpan monoSpan(BuildContext context, String text, {double? size, Color? color, FontWeight? weight}) =>
    TextSpan(text: text, style: mono(context, size: size, color: color, weight: weight));

/// `.home-list`: linhas com linha de 1 px entre elas.
class HomeList extends StatelessWidget {
  const HomeList({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: context.colors.border)),
              ),
              child: rows[i],
            ),
        ],
      );
}

/// Linha da `.home-list`: título forte e detalhe apagado à esquerda, ação à direita.
class HomeListRow extends StatelessWidget {
  const HomeListRow({super.key, required this.title, this.detail, this.trailing});

  final String title;
  final Widget? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: context.colors.text)),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  DefaultTextStyle.merge(style: muted(context, 12.8), child: detail!),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: AppSpace.x2), trailing!],
        ],
      );
}

/// `.mya-badge`: pílula com contorno na cor do texto (vermelho ou laranja).
class AlertBadge extends StatelessWidget {
  const AlertBadge(this.text, {super.key, required this.bad});

  final String text;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final color = bad ? context.colors.dangerText : context.colors.warningText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600, height: 20 / 11.5)),
    );
  }
}

/// `.home-bar-row`: rótulo, trilho com preenchimento e valor.
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    this.hit = false,
    this.diverging = false,
    this.left = 0,
  });

  final String label;
  final InlineSpan value;
  final double fraction;
  final bool hit;

  /// `.home-diverging`: zero no meio; o preenchimento começa em [left] (0–1).
  final bool diverging;
  final double left;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      child: Row(
        children: [
          SizedBox(
            width: 88,
            // Quebra em 2 linhas como o `.home-bar-row` do site ("Abaixo de 50%" não cabe em 88 px).
            child: Text(label, style: TextStyle(fontSize: 13.6, color: c.text)),
          ),
          const SizedBox(width: AppSpace.x1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SizedBox(
                height: 12,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    if (diverging)
                      Positioned(left: box.maxWidth / 2, top: -2, bottom: -2, child: Container(width: 1, color: c.textFaint)),
                    Positioned(
                      left: box.maxWidth * left,
                      top: 2,
                      bottom: 2,
                      width: box.maxWidth * fraction,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: hit ? c.accent : c.sand,
                          borderRadius: diverging
                              ? BorderRadius.circular(4)
                              : const BorderRadius.horizontal(right: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.x1),
          SizedBox(
            width: 64,
            child: Text.rich(value, textAlign: TextAlign.right, style: mono(context, size: 13.6)),
          ),
        ],
      ),
    );
  }
}

/// `.home-columns` + `.home-columns-axis`: colunas por dia (a última em terracota) e as
/// datas de 7 em 7.
class DailyColumns extends StatelessWidget {
  const DailyColumns({super.key, required this.dates, required this.counts, required this.semantics});

  final List<DateTime> dates;
  final List<int> counts;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final top = math.max(1, counts.fold(0, math.max));
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 140,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < counts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    child: FractionallySizedBox(
                      heightFactor: frac(counts[i], top),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 1),
                        decoration: BoxDecoration(
                          color: i == counts.length - 1 ? c.accent : c.sand,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 20,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < dates.length; i += 7)
                    Positioned(
                      left: box.maxWidth * frac(i, dates.length - 1),
                      child: FractionalTranslation(
                        translation: Offset(i == 0 ? 0 : -0.5, 0),
                        child: Text(fmtDayMonth(dates[i]), style: mono(context, size: 11.2, color: c.textFaint)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Borda tracejada de 1 px (o APP usa `border: 1px dashed`; a marca não usa listra).
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({required this.color, this.radius = 0, this.top = true, this.bottom = true});

  final Color color;
  final double radius;
  final bool top, bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final r = Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1);
    final Path path;
    if (top && bottom) {
      path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    } else {
      // Sem a base (`.sh-col-area i.is-current`): sobe, cruza o topo e desce.
      path = Path()
        ..moveTo(r.left, r.bottom)
        ..lineTo(r.left, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.bottom);
    }
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 3, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) => old.color != color;
}

/// Linha horizontal tracejada (`.sh-goal`).
class DashedLine extends StatelessWidget {
  const DashedLine({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 1,
        width: double.infinity,
        child: CustomPaint(painter: _DashLinePainter(color)),
      );
}

class _DashLinePainter extends CustomPainter {
  const _DashLinePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 3, 1), p);
    }
  }

  @override
  bool shouldRepaint(_DashLinePainter old) => old.color != color;
}

/// `Sparkline`: linha mínima; [muted] = areia. Base nos valores (peso, gordura).
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.labels, required this.unit, required this.semantics, this.height = 48, this.muted = true});

  final List<double> values;
  final List<String> labels;
  final String unit, semantics;
  final double height;
  final bool muted;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$semantics: ${[
          for (var i = 0; i < values.length; i++) '${labels[i]}: ${fmtNum(values[i])}$unit'
        ].join(', ')}',
        excludeSemantics: true,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _SparkPainter(values, muted ? context.colors.sand : context.colors.accent),
          ),
        ),
      );
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, this.color);
  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final max = values.reduce(math.max), min = values.reduce(math.min);
    final span = max - min == 0 ? 1 : max - min;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = i / (values.length - 1) * size.width;
      final y = (26 - (values[i] - min) / span * 24) / 28 * size.height;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}

/// `.home-block`: seção com título pequeno em caixa alta.
class HomeBlock extends StatelessWidget {
  const HomeBlock({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Semantics(
                header: true,
                child: Text(title.toUpperCase(),
                    style: TextStyle(fontSize: 13.6, letterSpacing: 0.8, color: context.colors.textMuted, fontWeight: FontWeight.w800)),
              ),
            ),
            ...children,
          ],
        ),
      );
}

/// `PlaylistPanel`: só o atalho para a playlist, que abre no Spotify.
class PlaylistPanel extends StatelessWidget {
  const PlaylistPanel({super.key, required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final url = safeHttpLink(playlist.url);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('A playlist do treino abre no Spotify.', style: muted(context, 13.1)),
          if (url != null) ...[
            const SizedBox(height: 10),
            ChipButton(onPressed: () => openExternal(url), child: const Text('Ouvir no Spotify')),
          ],
        ],
      ),
    );
  }
}
