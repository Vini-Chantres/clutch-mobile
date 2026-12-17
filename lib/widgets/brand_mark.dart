import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// Símbolo CLUTCH (`BrandMark.razor`): linha de sinal em areia com o pico em terracota.
/// A geometria é a do manual (viewBox 320), traço uniforme, junções em canto reto. A
/// terracota é a mesma linha recortada pela região do pico, não um segundo traço.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size, this.stroke = 18});

  final double size;

  /// Espessura no viewBox 320. O manual manda engrossar para ficar legível até 28 px.
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _BrandPainter(line: c.brandLine, peak: c.brandPeak, stroke: stroke),
      ),
    );
  }
}

class _BrandPainter extends CustomPainter {
  _BrandPainter({required this.line, required this.peak, required this.stroke});

  final Color line, peak;
  final double stroke;

  static const _points = [
    Offset(32, 196), Offset(84, 196), Offset(106, 212), Offset(128, 168),
    Offset(172, 262), Offset(208, 54), Offset(232, 196), Offset(288, 196),
  ];

  /// Mesma conta do `PeakRegion` do APP: começa na borda esquerda da subida e termina onde
  /// a borda direita da descida toca o pé da linha de base. Depende da espessura.
  Path _peakRegion() {
    final half = stroke / 2;
    const ux = 36.0, uy = -208.0;
    final ul = math.sqrt(ux * ux + uy * uy);
    final lx = 172 + uy / ul * half, ly = 262 - ux / ul * half;
    double xLeft(double y) => lx + (y - ly) * ux / uy;
    const vx = 24.0, vy = 142.0;
    final vl = math.sqrt(vx * vx + vy * vy);
    final px = 208 + vy / vl * half, py = 54 - vx / vl * half;
    final xCut = px + (196 + half - py) * vx / vy;
    return Path()
      ..moveTo(xLeft(0), 0)
      ..lineTo(xCut, 0)
      ..lineTo(xCut, 320)
      ..lineTo(xLeft(320), 320)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 320, size.height / 320);
    final path = Path()..addPolygon(_points, false);
    Paint stroked(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;

    canvas.drawPath(path, stroked(line));
    canvas.save();
    canvas.clipPath(_peakRegion());
    canvas.drawPath(path, stroked(peak));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrandPainter old) => old.line != line || old.peak != peak || old.stroke != stroke;
}
