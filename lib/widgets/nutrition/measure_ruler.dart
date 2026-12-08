import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../pages/home/home_widgets.dart' show fmtNum, unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show roundHalfAway;
import '../form.dart' show parseDecimal;

/// `MeasureRuler.razor`: número grande + régua de arrastar. −/+ no passo, tocar no número
/// para digitar (vírgula ou ponto), arrastar ou rolar a régua. A última medida aparece
/// marcada, e a diferença vai embaixo com o aviso "confere a fita?".
class MeasureRuler extends StatefulWidget {
  const MeasureRuler({
    super.key,
    required this.value,
    this.onChanged,
    required this.label,
    required this.unit,
    this.min = 0,
    this.max = 300,
    this.step = 0.1,
    this.decimals = 1,
    this.pxPerUnit = 60,
    this.major = 1,
    this.mid = 0.5,
    this.medium = false,
    this.last,
    this.lastLabel,
    this.warn,
    this.better = 0,
    this.hint,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final String label, unit;
  final double min, max, step;
  final int decimals;

  /// Pixels por unidade: quanto o dedo precisa andar.
  final double pxPerUnit;
  final double major, mid;
  final bool medium;
  final double? last;
  final String? lastLabel;

  /// Acima desta diferença para a última, pede para conferir a fita.
  final double? warn;

  /// −1 = diminuir é bom; +1 = aumentar é bom; 0 = neutro.
  final int better;
  final String? hint;

  /// Largura virtual da régua (o `viewBox` do APP): até ela a escala é 1:1.
  static const width = 600.0;

  @override
  State<MeasureRuler> createState() => _MeasureRulerState();
}

class _MeasureRulerState extends State<MeasureRuler> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  double? _dragX;
  double _dragFrom = 0;

  String _fmt(double v) => fmtNum(v, decimals: widget.decimals, minDecimals: widget.decimals, group: true);

  @override
  void initState() {
    super.initState();
    _text.text = _fmt(widget.value);
    _focus.addListener(() {
      if (!_focus.hasFocus) _typed(_text.text);
    });
  }

  @override
  void didUpdateWidget(MeasureRuler old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _text.text = _fmt(widget.value);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  double _snap(double v) => roundHalfAway((v / widget.step).round() * widget.step, 6).clamp(widget.min, widget.max).toDouble();

  void _set(double v) {
    v = _snap(v);
    if (v != widget.value) widget.onChanged?.call(v);
  }

  /// Texto inválido volta ao valor atual.
  void _typed(String raw) {
    final v = parseDecimal(raw);
    if (v != null) _set(v);
    _text.text = _fmt(v == null ? widget.value : _snap(v));
  }

  Widget _pm(String symbol, String action, double delta) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: '$action ${widget.label}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => _set(widget.value + delta),
        child: Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(symbol, style: mono(context, size: 26, weight: FontWeight.w400)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = widget;
    final size = w.medium ? 40.0 : 48.0;
    final last = w.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _pm('−', 'Diminuir', -w.step),
            const SizedBox(width: AppSpace.x1),
            Expanded(
              // Em 390 px o número de 48 com a unidade não cabe entre os botões: encolhe.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  IntrinsicWidth(
                    child: Semantics(
                      label: w.label,
                      child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.center,
                      style: mono(context, size: size, weight: FontWeight.w700).copyWith(height: 1),
                      onSubmitted: _typed,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: c.accent)),
                      ),
                    ),
                    ),
                  ),
                  Text.rich(unitSpan(context, w.unit, size)),
                ],
              ),
              ),
            ),
            const SizedBox(width: AppSpace.x1),
            _pm('+', 'Aumentar', w.step),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              final d = e.scrollDelta.dy != 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
              _set(w.value + d.sign * w.step);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (e) {
              _dragX = e.globalPosition.dx;
              _dragFrom = w.value;
            },
            onHorizontalDragUpdate: (e) {
              if (_dragX case final x0?) _set(_dragFrom - (e.globalPosition.dx - x0) / w.pxPerUnit);
            },
            onHorizontalDragEnd: (_) => _dragX = null,
            onHorizontalDragCancel: () => _dragX = null,
            child: SizedBox(
              height: 60,
              child: CustomPaint(painter: _RulerPainter(w, c, mono(context, size: 11, color: c.textMuted))),
            ),
          ),
        ),
        DefaultTextStyle.merge(
          style: mono(context, size: 12, weight: FontWeight.w600, color: c.textMuted),
          textAlign: TextAlign.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 18),
            child: last != null ? _delta(context, last) : Text(w.hint ?? ''),
          ),
        ),
      ],
    );
  }

  Widget _delta(BuildContext context, double previous) {
    final c = context.colors;
    final w = widget;
    final d = roundHalfAway(w.value - previous, 6);
    final good = w.better != 0 && d != 0 && d.sign.toInt() == w.better;
    final sign = d > 0 ? '+' : d < 0 ? '−' : '±';
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
              decoration: BoxDecoration(
                color: good ? c.successBg : c.surface2,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text('$sign${_fmt(d.abs())} ${w.unit}', style: TextStyle(color: good ? c.good : null)),
            ),
            Text(' desde ${w.lastLabel ?? ''} (${_fmt(previous)})'),
          ],
        ),
        if (w.warn case final warn? when d.abs() > warn)
          Container(
            margin: const EdgeInsets.only(top: AppSpace.x1),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
            decoration: BoxDecoration(color: c.warningBg, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.x1,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.above, shape: BoxShape.circle),
                  child: Text('!', style: mono(context, size: 12, weight: FontWeight.w700, color: c.onAccent)),
                ),
                Expanded(
                  child: Text('Diferença grande desde a última. Confere a posição da fita e mede de novo?',
                      textAlign: TextAlign.left,
                      style: TextStyle(fontFamily: AppFonts.sans, fontSize: 13, fontWeight: FontWeight.w400, color: c.text)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.w, this.c, this.label);

  final MeasureRuler w;
  final AppColors c;
  final TextStyle label;

  static bool _multiple(double v, double m) => m > 0 && ((v / m) - (v / m).round()).abs() < 1e-6;

  void _text(Canvas canvas, String s, double x, double y, TextStyle style) {
    final p = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
    // `y` do SVG é a linha de base.
    p.paint(canvas, Offset(x - p.width / 2, y - p.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // `xMidYMid slice` com altura 60: 1:1 até 600 px, depois a régua estica.
    final scale = math.max(size.width / MeasureRuler.width, 1.0);
    canvas.save();
    canvas.translate(size.width / 2, 0);
    canvas.scale(scale);
    double x(double v) => (v - w.value) * w.pxPerUnit;

    final half = MeasureRuler.width / 2 / w.pxPerUnit;
    final from = ((w.value - half) / w.step).floor();
    final to = ((w.value + half) / w.step).ceil();
    for (var k = from; k <= to; k++) {
      final v = roundHalfAway(k * w.step, 6);
      if (v < w.min || v > w.max) continue;
      final major = _multiple(v, w.major), mid = _multiple(v, w.mid);
      final paint = Paint()
        ..color = major ? c.sand : mid ? c.textMuted : c.textFaint
        ..strokeWidth = major ? 1.5 : 1;
      canvas.drawLine(Offset(x(v), 0), Offset(x(v), major ? 24 : mid ? 16 : 9), paint);
      if (major) _text(canvas, fmtNum(v, decimals: 0), x(v), 40, label);
    }

    final last = w.last;
    if (last != null && ((last - w.value) * w.pxPerUnit).abs() < MeasureRuler.width / 2) {
      final paint = Paint()
        ..color = c.above
        ..strokeWidth = 2;
      for (var y = 0.0; y < 30; y += 5) {
        canvas.drawLine(Offset(x(last), y), Offset(x(last), math.min(y + 3, 30)), paint);
      }
      _text(canvas, 'última', x(last), 56, label.copyWith(color: c.above, fontSize: 9));
    }
    canvas.restore();

    // `.sa-caret`: 3 px no meio, de cima até 14 px do fim.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(size.width / 2 - 1.5, 0, size.width / 2 + 1.5, size.height - 14),
          const Radius.circular(2)),
      Paint()..color = c.accent,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) => true;
}
