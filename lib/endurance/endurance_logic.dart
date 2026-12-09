import 'dart:math' as math;

import '../app/format.dart' show roundHalfEven;
import 'endurance_models.dart';

// Regras puras que mais de uma tela do Endurance usa (calendário, atividade, editor, execução).

/// Segunda-feira da semana de [d] (`Monday` do calendário e da atividade).
DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Passos de uma lista, com as repetições abertas uma vez só (`Flatten` do editor).
Iterable<EnduranceWorkoutItem> flattenSteps(Iterable<EnduranceWorkoutItem> items) =>
    items.expand((i) => i.isRepeat ? flattenSteps(i.items ?? const []) : [i]);

/// Etapa da execução: [index] liga a volta gravada ao passo do treino.
typedef RunStep = ({int index, EnduranceWorkoutItem item});

/// `EnduranceRun.Expand`: a mesma expansão do WorkoutExpander da API (repetições abertas; com
/// [EnduranceWorkoutItem.skipLastRecovery], a última volta perde a recuperação/descanso final).
List<RunStep> expandSteps(List<EnduranceWorkoutItem> items) {
  final output = <RunStep>[];
  void walk(List<EnduranceWorkoutItem> list) {
    for (final item in list) {
      if (!item.isRepeat) {
        output.add((index: output.length, item: item));
        continue;
      }
      final body = item.items ?? const <EnduranceWorkoutItem>[];
      final count = item.count ?? 1;
      for (var i = 1; i <= count; i++) {
        final last = body.isEmpty ? null : body.last;
        final dropLast = item.skipLastRecovery == true &&
            i == item.count &&
            body.length > 1 &&
            !last!.isRepeat &&
            (last.kind == 'recovery' || last.kind == 'rest');
        walk(dropLast ? body.sublist(0, body.length - 1) : body);
      }
    }
  }

  walk(items);
  return output;
}

/// Zona (1–5) da faixa colorida de um passo em `EnduranceSteps`: a zona quando o alvo é por
/// zona; % do limiar em degraus; senão pelo tipo do passo.
int stepZone(EnduranceWorkoutItem step) {
  final t = step.target;
  if (t != null && t.mode == 'zone' && t.low != null) return t.low!.toInt().clamp(1, 5);
  if (t != null && t.mode == 'percentofthreshold' && t.low != null) {
    final p = t.low!;
    return p >= 100 ? 5 : p >= 95 ? 4 : p >= 88 ? 3 : p >= 78 ? 2 : 1;
  }
  return switch (step.kind) { 'active' => 4, 'warmup' || 'cooldown' => 2, _ => 1 };
}

/// Distância em metros entre dois pontos (a mesma fórmula do `endurance-run.js`).
double haversine(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371008.8, rad = math.pi / 180;
  final dLat = (lat2 - lat1) * rad, dLon = (lon2 - lon1) * rad;
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * rad) * math.cos(lat2 * rad) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h)));
}

/// `EnduranceRun.ParseKm`: km digitados com vírgula ou ponto ("5,3", "5.3", ",5"); vazio,
/// inválido ou fora de 0–1000 vira nulo.
double? parseKm(String? text) {
  var normalized = (text ?? '').trim().replaceAll('.', ',');
  if (normalized.startsWith(',')) normalized = '0$normalized';
  if (!RegExp(r'^\d+(,\d*)?$').hasMatch(normalized)) return null;
  final km = double.parse(normalized.replaceAll(',', '.').replaceAll(RegExp(r'\.$'), ''));
  return km > 0 && km <= 1000 ? km : null;
}

/// `ToString("0.#", InvariantCulture)` para coordenadas de SVG.
String _svg(double v) {
  final s = ((v * 10).round() / 10).toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// `EnduranceActivityPage.Track`: percurso em caminho SVG puro (viewBox `0 0 width 300`), sem
/// mapa de fundo — o app roda offline. Pontos nulos (pontas escondidas pela API) quebram a
/// linha. Nulo = sem GPS suficiente.
({String path, int width})? trackPath(List<double?>? lat, List<double?>? lng) {
  if (lat == null || lng == null) return null;
  final n = math.min(lat.length, lng.length);
  final known = [
    for (var i = 0; i < n; i++)
      if (lat[i] != null && lng[i] != null) (lat: lat[i]!, lng: lng[i]!),
  ];
  if (known.length < 2) return null;
  // Equirretangular: a longitude encolhe com o cosseno da latitude (basta para um treino).
  final k = math.cos(known.map((p) => p.lat).reduce((a, b) => a + b) / known.length * math.pi / 180);
  final xs = known.map((p) => p.lng * k), ys = known.map((p) => p.lat);
  final minX = xs.reduce(math.min), maxX = xs.reduce(math.max), minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
  const height = 300.0, pad = 16.0;
  final w = math.max(1e-9, maxX - minX), h = math.max(1e-9, maxY - minY);
  final width = roundHalfEven(w * (height - 2 * pad) / h + 2 * pad).clamp(160, 600);
  final scale = math.min((height - 2 * pad) / h, (width - 2 * pad) / w);
  final path = StringBuffer();
  var pen = false;
  for (var i = 0; i < n; i++) {
    final pLat = lat[i], pLng = lng[i];
    if (pLat == null || pLng == null) {
      pen = false;
      continue;
    }
    final x = pad + (pLng * k - minX) * scale;
    final y = height - pad - (pLat - minY) * scale;
    path
      ..write(pen ? 'L' : 'M')
      ..write(_svg(x))
      ..write(' ')
      ..write(_svg(y));
    pen = true;
  }
  return (path: path.toString(), width: width);
}

/// `EnduranceActivityPage.Path`: uma série do gráfico (viewBox `0 0 600 200`), cada uma na
/// própria escala; [area] = altitude como área no terço de baixo. Nulo = menos de 2 valores.
String? seriesPath(List<double?> values, {bool area = false}) {
  final present = [for (final v in values) ?v];
  if (present.length < 2) return null;
  final lo = present.reduce(math.min), hi = present.reduce(math.max);
  final pad = (hi - lo) * 0.08 + 1e-6;
  final top = area ? 130.0 : 0.0, height = area ? 70.0 : 200.0;
  String x(int i) => _svg(i * 600.0 / math.max(1, values.length - 1));
  final sb = StringBuffer(area ? 'M0,200 ' : '');
  var started = area;
  for (var i = 0; i < values.length; i++) {
    final v = values[i];
    if (v == null) continue;
    final y = top + height - (v - lo + pad) / (hi - lo + 2 * pad) * height;
    sb
      ..write(started ? 'L' : 'M')
      ..write(x(i))
      ..write(',')
      ..write(_svg(y))
      ..write(' ');
    started = true;
  }
  if (area) sb.write('L600,200 Z');
  return sb.toString();
}
