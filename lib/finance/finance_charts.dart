import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'finance_models.dart';

/// `FinanceCharts.cs`: gráficos do Resumo. A geometria é a do SVG do APP (viewBox 960×300 e
/// 640×240), desenhada escalada na largura da tela. Recebido sólido, em atraso em tinta neutra,
/// a receber/previsto listrado. No celular os meses alternados somem (o atual nunca).
abstract final class FinanceCharts {
  /// Teto "redondo" do eixo (2, 2,5, 5 ou 10 × potência de 10), em centavos.
  static double niceMax(double cents) {
    if (cents <= 0) return 10000;
    final p = math.pow(10, (math.log(cents) / math.ln10).floor()).toDouble();
    final n = cents / p;
    return (n <= 2
            ? 2
            : n <= 2.5
            ? 2.5
            : n <= 5
            ? 5
            : 10) *
        p;
  }

  /// Rótulo do eixo em milhares ("12,5 mil"; "12,5k" compacto).
  static String thousands(double cents, {bool compact = false}) {
    final reais = cents / 100;
    if (reais == 0) return '0';
    return '${FinanceText.decimal(reais / 1000)}${compact ? 'k' : ' mil'}';
  }

  /// O `<title>` de cada barra (vira o rótulo de acessibilidade).
  static String tip(FinanceMonth m, FinanceMonth? prev) {
    final parts = [
      '${FinanceText.monthName(m.month)} ${m.year}',
      'Recebido ${FinanceText.money(m.receivedCents, withCents: false)}',
      if (m.lateCents > 0) 'Em atraso ${FinanceText.money(m.lateCents, withCents: false)}',
      if (m.toReceiveCents > 0)
        '${m.kind == 'forecast' ? 'Previsto' : 'A receber'} ${FinanceText.money(m.toReceiveCents, withCents: false)}',
      if (prev != null && prev.total > 0)
        '${FinanceText.percent(((m.total / prev.total - 1) * 1000).round() / 10)} vs mês anterior',
    ];
    return parts.join(' · ');
  }

  /// Mês que some no celular: alternados contando do último, nunca o atual.
  static bool hiddenOnMobile(int index, int count, {bool isNow = false}) => (count - 1 - index) % 2 == 1 && !isNow;
}

/// `FinanceCharts.Bars`: faturamento mês a mês e previsão.
class FinanceBarsChart extends StatelessWidget {
  const FinanceBarsChart(this.months, {super.key});
  final List<FinanceMonth> months;

  @override
  Widget build(BuildContext context) {
    if (months.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label:
          'Faturamento mês a mês e previsão. '
          '${[for (final (i, m) in months.indexed) FinanceCharts.tip(m, i > 0 ? months[i - 1] : null)].join('. ')}',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: _BarsPainter.w / _BarsPainter.h,
        child: CustomPaint(painter: _BarsPainter(months, context.colors, mono(context))),
      ),
    );
  }
}

/// `FinanceCharts.Line`: alunos pagantes nos últimos 12 meses.
class FinanceLineChart extends StatelessWidget {
  const FinanceLineChart(this.points, {super.key});
  final List<FinanceGrowthPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return const SizedBox.shrink();
    return Semantics(
      label:
          'Alunos pagantes nos últimos 12 meses: '
          '${points.map((p) => '${FinanceText.monthShort(p.month)} ${p.payingStudents}').join(', ')}',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: _LinePainter.w / _LinePainter.h,
        child: CustomPaint(painter: _LinePainter(points, context.colors, mono(context))),
      ),
    );
  }
}

/// Texto no espaço do viewBox, com corpo fixo na tela (11 px), como o `.fin-axis` do CSS.
void _text(
  Canvas canvas,
  double scale,
  TextStyle base,
  String text,
  Offset at,
  Color color, {
  TextAlign align = TextAlign.left,
  FontWeight? weight,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: base.copyWith(fontSize: 11 / scale, color: color, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = switch (align) {
    TextAlign.right => tp.width,
    TextAlign.center => tp.width / 2,
    _ => 0.0,
  };
  // `y` do SVG é a linha de base.
  tp.paint(canvas, Offset(at.dx - dx, at.dy - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
}

void _dashed(Canvas canvas, Offset a, Offset b, Paint paint, double scale) {
  final dash = 4 / scale, gap = 4 / scale;
  final len = (b - a).distance;
  final dir = (b - a) / len;
  for (var d = 0.0; d < len; d += dash + gap) {
    canvas.drawLine(a + dir * d, a + dir * math.min(d + dash, len), paint);
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.months, this.c, this.base);
  static const w = 960.0, h = 300.0, padL = 72.0, padR = 8.0, padT = 28.0, padB = 40.0;

  final List<FinanceMonth> months;
  final AppColors c;
  final TextStyle base;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / w;
    canvas.scale(scale);
    final max = FinanceCharts.niceMax(months.map((m) => m.total).reduce(math.max) * 1.08);
    const iw = w - padL - padR, ih = h - padT - padB;
    final band = iw / months.length;
    final bw = math.min(36.0, band * .62);
    double y(double cents) => padT + ih - cents / max * ih;

    final grid = Paint()
      ..color = c.grid
      ..strokeWidth = 1 / scale;
    for (var i = 0; i <= 4; i++) {
      final v = max / 4 * i;
      final yy = y(v);
      i == 0
          ? canvas.drawLine(Offset(padL, yy), Offset(w - padR, yy), grid)
          : _dashed(canvas, Offset(padL, yy), Offset(w - padR, yy), grid, scale);
      _text(
        canvas,
        scale,
        base,
        FinanceCharts.thousands(v),
        Offset(padL - 8, yy + 5),
        c.textFaint,
        align: TextAlign.right,
      );
    }

    final forecastStart = months.indexWhere((m) => m.kind == 'forecast');
    if (forecastStart > 0) {
      final x = padL + band * forecastStart;
      _dashed(
        canvas,
        Offset(x, padT - 8),
        Offset(x, padT + ih),
        Paint()
          ..color = c.textFaint
          ..strokeWidth = 1 / scale,
        scale,
      );
      _text(canvas, scale, base, 'previsão', Offset(x + 6, padT - 10), c.textFaint);
    }

    for (final (i, m) in months.indexed) {
      final x = padL + band * i + (band - bw) / 2;
      var baseCents = 0.0;
      for (final (cents, kind) in [(m.receivedCents, 0), (m.lateCents, 1), (m.toReceiveCents, 2)]) {
        if (cents <= 0) continue;
        final y0 = y(baseCents), y1 = y(baseCents + cents);
        final gap = baseCents > 0 ? 2 : 0;
        final rect = Rect.fromLTWH(x, y1, bw, math.max(1, y0 - y1 - gap));
        if (kind == 2) {
          _hatch(canvas, rect, scale);
        } else {
          canvas.drawRect(rect, Paint()..color = kind == 0 ? c.accent : c.sand);
        }
        baseCents += cents;
      }

      final isNow = m.kind == 'now';
      if (m.kind != 'past' && m.total > 0) {
        _text(
          canvas,
          scale,
          base,
          FinanceCharts.thousands(m.total.toDouble(), compact: true),
          Offset(x + bw / 2, y(m.total.toDouble()) - 6),
          isNow ? c.text : c.textMuted,
          align: TextAlign.center,
          weight: FontWeight.w700,
        );
      }
      if (!FinanceCharts.hiddenOnMobile(i, months.length, isNow: isNow)) {
        _text(
          canvas,
          scale,
          base,
          FinanceText.monthShort(m.month),
          Offset(x + bw / 2, h - 12),
          isNow ? c.text : c.textFaint,
          align: TextAlign.center,
          weight: isNow ? FontWeight.w700 : null,
        );
      }
    }
  }

  /// `.fin-due`: listras a 45° sobre o terracota suave, com contorno.
  void _hatch(Canvas canvas, Rect r, double scale) {
    canvas.drawRect(r, Paint()..color = c.accentSoft);
    canvas.save();
    canvas.clipRect(r);
    final stripe = Paint()
      ..color = c.accent.withValues(alpha: .55)
      ..strokeWidth = 2;
    for (var d = -r.height; d < r.width; d += 6) {
      canvas.drawLine(Offset(r.left + d, r.bottom), Offset(r.left + d + r.height, r.top), stripe);
    }
    canvas.restore();
    canvas.drawRect(
      r.deflate(.5 / scale),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = c.accent
        ..strokeWidth = 1 / scale,
    );
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.months != months || old.c != c;
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.c, this.base);
  static const w = 640.0, h = 240.0, pl = 36.0, pr = 12.0, pt = 16.0, pb = 34.0;

  final List<FinanceGrowthPoint> points;
  final AppColors c;
  final TextStyle base;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / w;
    canvas.scale(scale);
    final values = points.map((p) => p.payingStudents);
    final min = math.max(0, values.reduce(math.min) - 2);
    final max = math.max(min + 4, values.reduce(math.max) + 1);
    final step = (w - pl - pr) / (points.length - 1);
    double x(int i) => pl + step * i;
    double y(int v) => pt + (h - pt - pb) * (1 - (v - min) / (max - min));

    final grid = Paint()
      ..color = c.grid
      ..strokeWidth = 1 / scale;
    for (final v in [min, (min + max) ~/ 2, max]) {
      _dashed(canvas, Offset(pl, y(v)), Offset(w - pr, y(v)), grid, scale);
      _text(canvas, scale, base, '$v', Offset(pl - 6, y(v) + 5), c.textFaint, align: TextAlign.right);
    }

    final path = Path();
    for (final (i, p) in points.indexed) {
      i == 0 ? path.moveTo(x(i), y(p.payingStudents)) : path.lineTo(x(i), y(p.payingStudents));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = c.accent
        ..strokeWidth = 2.5 / scale
        ..strokeJoin = StrokeJoin.round,
    );
    final last = points.length - 1;
    canvas.drawCircle(Offset(x(last), y(points[last].payingStudents)), 5 / scale, Paint()..color = c.accent);
    for (var i = 0; i < points.length; i++) {
      if (FinanceCharts.hiddenOnMobile(i, points.length)) continue;
      _text(
        canvas,
        scale,
        base,
        FinanceText.monthShort(points[i].month),
        Offset(x(i), h - 8),
        c.textFaint,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points || old.c != c;
}
