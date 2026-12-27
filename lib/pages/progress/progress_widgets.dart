import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../layout/main_shell.dart' show goBackTo;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';

// Peças comuns às telas de histórico, estatísticas e evolução (F3).

const pagePadding = EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4);

/// `.admin-toolbar` com o chip de voltar.
class BackChip extends StatelessWidget {
  const BackChip(this.label, this.href, {super.key});
  final String label, href;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: ChipButton(onPressed: () => goBackTo(context, href), child: Text(label)),
  );
}

/// `h2` das seções (`.progress-section h2`, `.session-history h2`): 1,15 rem.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: context.colors.text),
    ),
  );
}

TextStyle mutedStyle(BuildContext context, [double size = 14]) =>
    TextStyle(color: context.colors.textMuted, fontSize: size);

/// `.badge-status` (accepted / pending / rejected): selo em pílula.
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.kind});
  final String text;

  /// 'accepted', 'pending', 'rejected' ou nulo (neutro).
  final String? kind;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (kind) {
      'accepted' => (c.successBg, c.successText),
      'pending' => (c.warningBg, c.warningText),
      'rejected' => (c.dangerBg, c.dangerText),
      _ => (c.surface2, c.text),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(text, style: TextStyle(fontSize: 14, color: fg)),
    );
  }
}

/// `.admin-table` dentro de `.table-scroll`: cabeçalho mono em caixa alta, linhas com
/// linha de 1 px, rolagem lateral quando não cabe. Cada célula já vem montada.
class ScrollTable extends StatelessWidget {
  const ScrollTable({super.key, required this.headers, required this.rows, this.numeric = const {}});

  final List<String> headers;
  final List<List<Widget>> rows;

  /// Colunas alinhadas à direita.
  final Set<int> numeric;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final line = BorderSide(color: c.border);
    Widget cell(Widget child, int i) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9.6, vertical: AppSpace.x1),
      child: Align(alignment: numeric.contains(i) ? Alignment.centerRight : Alignment.centerLeft, child: child),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(border: Border(bottom: line)),
            children: [
              for (final (i, h) in headers.indexed)
                cell(
                  Text(
                    h.toUpperCase(),
                    style: mono(
                      context,
                      size: 11,
                      weight: FontWeight.w500,
                      color: c.textFaint,
                    ).copyWith(letterSpacing: 0.88),
                  ),
                  i,
                ),
            ],
          ),
          for (final r in rows)
            TableRow(
              decoration: BoxDecoration(border: Border(bottom: line)),
              children: [for (final (i, w) in r.indexed) cell(w, i)],
            ),
        ],
      ),
    );
  }
}

/// Texto de célula: mono para número/data, Inter para o resto.
Widget cellText(BuildContext context, String text, {bool isMono = true}) => Text(
  text,
  style: isMono ? mono(context, size: 14, color: context.colors.text) : TextStyle(color: context.colors.text),
);

/// Um ponto do gráfico de evolução (`progress-chart`): data e valor.
typedef DatedValue = ({DateTime date, double value});

/// Gráfico de linha da evolução e da progressão (`.progress-chart`): eixo, mínimo e máximo
/// à esquerda, primeira e última data embaixo, linha e pontos no `--text`. X proporcional
/// ao tempo, como no APP. Mesmos 640 × 220 do viewBox, escalado à largura.
class ProgressLineChart extends StatelessWidget {
  const ProgressLineChart({
    super.key,
    required this.points,
    required this.axisLabel,
    required this.semanticsLabel,
    required this.dateLabel,
  });

  final List<DatedValue> points;
  final String Function(double) axisLabel;
  final String Function(DateTime) dateLabel;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      image: true,
      label: semanticsLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
          ),
          child: AspectRatio(
            aspectRatio: 640 / 220,
            child: CustomPaint(
              painter: _ProgressPainter(points, axisLabel, dateLabel, c, mono(context, size: 13, color: c.textMuted)),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.points, this.axisLabel, this.dateLabel, this.c, this.label);
  final List<DatedValue> points;
  final String Function(double) axisLabel;
  final String Function(DateTime) dateLabel;
  final AppColors c;
  final TextStyle label;

  static const w = 640.0, h = 220.0, padLeft = 44.0, padRight = 20.0, padTop = 16.0, padBottom = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / w, size.height / h);
    var min = points.map((p) => p.value).reduce(math.min);
    var max = points.map((p) => p.value).reduce(math.max);
    var span = max - min;
    if (span == 0) {
      // Todos iguais: faixa simbólica para não achatar a linha.
      min -= 1;
      max += 1;
      span = 2;
    }
    final axis = Paint()
      ..color = c.border
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(padLeft, padTop), const Offset(padLeft, h - padBottom), axis);
    canvas.drawLine(const Offset(padLeft, h - padBottom), const Offset(w - padRight, h - padBottom), axis);
    drawText(canvas, axisLabel(max), label, Offset(padLeft - 6, padTop + 4), TextAlign.right);
    drawText(canvas, axisLabel(min), label, Offset(padLeft - 6, h - padBottom), TextAlign.right);
    drawText(canvas, dateLabel(points.first.date), label, Offset(padLeft, h - padBottom + 16), TextAlign.left);
    drawText(canvas, dateLabel(points.last.date), label, Offset(w - padRight, h - padBottom + 16), TextAlign.right);

    final minT = points.first.date.millisecondsSinceEpoch ~/ 1000;
    final tSpan = (points.last.date.millisecondsSinceEpoch ~/ 1000) - minT;
    final plotW = w - padLeft - padRight, plotH = h - padTop - padBottom;
    final xy = [
      for (final (i, p) in points.indexed)
        Offset(
          padLeft +
              (tSpan == 0 ? i / (points.length - 1) : ((p.date.millisecondsSinceEpoch ~/ 1000) - minT) / tSpan) * plotW,
          padTop + (max - p.value) / span * plotH,
        ),
    ];
    canvas.drawPath(
      Path()..addPolygon(xy, false),
      Paint()
        ..color = c.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final o in xy) {
      canvas.drawCircle(o, 3, Paint()..color = c.text);
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter old) => old.points != points || old.c != c;
}

/// Texto no canvas com âncora SVG: [at] é a linha de base; [align] = text-anchor.
void drawText(Canvas canvas, String text, TextStyle style, Offset at, TextAlign align) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  final dx = switch (align) {
    TextAlign.right || TextAlign.end => at.dx - tp.width,
    TextAlign.center => at.dx - tp.width / 2,
    _ => at.dx,
  };
  tp.paint(canvas, Offset(dx, at.dy - baseline));
}

/// `Sparkline.razor`: linha mínima das semanas. [zeroBased] = base no zero (contagens);
/// [muted] = areia. Sem [labels] é só enfeite (fora da leitura de tela).
class PerfSparkline extends StatelessWidget {
  const PerfSparkline({
    super.key,
    required this.values,
    this.labels = const [],
    this.unit = '',
    this.height = 28,
    this.muted = false,
    this.zeroBased = true,
    this.semanticsLabel = 'Evolução',
    this.format,
  });

  final List<double> values;
  final List<String> labels;
  final String unit, semanticsLabel;
  final double height;
  final bool muted, zeroBased;
  final String Function(double)? format;

  @override
  Widget build(BuildContext context) {
    final chart = SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparkPainter(
          values,
          muted ? context.colors.sand : context.colors.accent,
          zeroBased,
          labels.isNotEmpty ? 2 : 1.6,
        ),
      ),
    );
    if (labels.isEmpty) return ExcludeSemantics(child: chart);
    final f = format ?? (v) => v.toStringAsFixed(1);
    return Semantics(
      image: true,
      label:
          '$semanticsLabel: ${[for (var i = 0; i < values.length; i++) '${i < labels.length ? labels[i] : ''}: ${f(values[i])}$unit'].join(', ')}',
      child: chart,
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, this.color, this.zeroBased, this.stroke);
  final List<double> values;
  final Color color;
  final bool zeroBased;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final hi = values.reduce(math.max), lo = values.reduce(math.min);
    final max = zeroBased ? math.max(hi, 1) : hi;
    final min = zeroBased ? math.min(lo, 0) : lo;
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
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}

/// Ponto do `PerfChart`.
class PerfPoint {
  const PerfPoint(this.label, this.value, [this.highlight = false]);
  final String label;
  final double value;
  final bool highlight;
}

/// `PerfChart.razor`: linha por sessão (PR com ponto cheio) ou barras por semana (semanas
/// do período em destaque). viewBox 520 × 236, escalado à largura.
class PerfChart extends StatelessWidget {
  const PerfChart({
    super.key,
    required this.points,
    this.bars = false,
    this.unit = '',
    this.semanticsLabel = 'Gráfico',
  });

  final List<PerfPoint> points;
  final bool bars;
  final String unit, semanticsLabel;

  /// `Fmt(double, decimals)` do PerfChart: arredonda e escreve com vírgula.
  static String fmt(double v, [int decimals = 1]) {
    final r = (v * math.pow(10, decimals)).round() / math.pow(10, decimals);
    var s = r.toStringAsFixed(decimals);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s.replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text('Sem dados para o gráfico.', style: TextStyle(color: c.textMuted, fontSize: 13.5)),
      );
    }
    return Semantics(
      image: true,
      label: '$semanticsLabel: ${[for (final p in points) '${p.label}: ${fmt(p.value)} $unit'].join(', ')}',
      child: AspectRatio(
        aspectRatio: 520 / 236,
        child: CustomPaint(painter: _PerfPainter(points, bars, unit, c, mono(context, size: 11, color: c.textMuted))),
      ),
    );
  }
}

class _PerfPainter extends CustomPainter {
  _PerfPainter(this.points, this.bars, this.unit, this.c, this.text);
  final List<PerfPoint> points;
  final bool bars;
  final String unit;
  final AppColors c;
  final TextStyle text;

  static const w = 520.0, h = 236.0, l = 44.0, r = 24.0, t = 22.0, b = 40.0, iw = w - l - r, ih = h - t - b;

  double _x(int i) =>
      l +
      (points.length == 1
          ? iw / 2
          : bars
          ? (i + .5) * iw / points.length
          : i * iw / (points.length - 1));
  static double _y(double v, double min, double max) => t + ih - (v - min) / (max - min == 0 ? 1 : max - min) * ih;

  (double, double, double, int) _scale() {
    final values = points.map((p) => p.value).toList();
    var min = bars ? 0.0 : values.reduce(math.min);
    var max = math.max(values.reduce(math.max), 1.0);
    if (!bars) {
      var pad = (max - min) * .15;
      if (pad == 0) pad = max * .1;
      if (pad == 0) pad = 1;
      min = math.max(0, min - pad);
      max += pad;
    }
    final raw = (max - min) / 4;
    final p10 = math.pow(10, (math.log(raw > 0 ? raw : 1) / math.ln10).floorToDouble()).toDouble();
    final step = [1, 2, 2.5, 5, 10].map((k) => k * p10).firstWhere((k) => k >= raw, orElse: () => raw);
    min = (min / step).floorToDouble() * step;
    max = (max / step).ceilToDouble() * step;
    return (min, max, step, ((max - min) / step).round());
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / w, size.height / h);
    final (min, max, step, ticks) = _scale();
    final grid = Paint()
      ..color = c.grid
      ..strokeWidth = 1;
    final axis = Paint()
      ..color = c.textMuted
      ..strokeWidth = 1;
    for (var i = 0; i <= ticks; i++) {
      final v = min + step * i;
      final y = _y(v, min, max);
      if (i == 0) {
        canvas.drawLine(Offset(l, y), Offset(w - r, y), axis);
      } else {
        // stroke-dasharray: 3 4
        for (var x = l; x < w - r; x += 7) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 3, w - r), y), grid);
        }
      }
      drawText(canvas, PerfChart.fmt(v, step < 1 ? 1 : 0), text, Offset(l - 8, y + 4), TextAlign.right);
    }
    canvas.drawLine(const Offset(l, t), const Offset(l, t + ih), axis);
    final every = (points.length / 7).ceil();
    for (var i = 0; i < points.length; i++) {
      if (i % every == 0 || i == points.length - 1) {
        drawText(canvas, points[i].label, text, Offset(_x(i), h - 16), TextAlign.center);
      }
    }
    if (bars) {
      final bw = math.min(28.0, iw / points.length * .6);
      for (var i = 0; i < points.length; i++) {
        final p = points[i];
        final y = _y(p.value, min, max);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(_x(i) - bw / 2, y, bw, t + ih - y), const Radius.circular(2)),
          Paint()..color = p.highlight ? c.accent : c.below,
        );
      }
      return;
    }
    final pts = [for (var i = 0; i < points.length; i++) Offset(_x(i), _y(points[i].value, min, max))];
    final area = Path()..moveTo(pts.first.dx, t + ih);
    for (final p in pts) {
      area.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      area
        ..lineTo(pts.last.dx, t + ih)
        ..close(),
      Paint()..color = c.accentSoft,
    );
    canvas.drawPath(
      Path()..addPolygon(pts, false),
      Paint()
        ..color = c.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    for (var i = 0; i < points.length; i++) {
      final pr = points[i].highlight;
      canvas.drawCircle(pts[i], pr ? 5 : 3.5, Paint()..color = pr ? c.accent : c.surface);
      canvas.drawCircle(
        pts[i],
        pr ? 5 : 3.5,
        Paint()
          ..color = c.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    drawText(
      canvas,
      '${PerfChart.fmt(points.last.value)} $unit',
      text.copyWith(color: c.text, fontWeight: FontWeight.w600),
      Offset(math.min(pts.last.dx, w - r - 4), pts.last.dy - 10),
      TextAlign.right,
    );
  }

  @override
  bool shouldRepaint(_PerfPainter old) => old.points != points || old.c != c || old.bars != bars;
}
