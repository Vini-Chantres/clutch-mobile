// Regras puras da `AvaliacaoFisica.razor` (prévias e cálculos que a tela mostra enquanto se
// digita). O resto — % de gordura, massas — a API calcula ao salvar.

/// IMC com o que foi digitado (`PreviewImc`), 1 casa.
double? previewImc(double? weightKg, double? heightCm) {
  if (weightKg == null || heightCm == null || heightCm <= 0) return null;
  final m = heightCm / 100;
  return _round(weightKg / (m * m), 1);
}

/// Relação cintura/quadril (`PreviewRcq`), 2 casas.
double? previewRcq(double? waist, double? hip) {
  if (waist == null || hip == null || hip <= 0) return null;
  return _round(waist / hip, 2);
}

/// Soma das 7 dobras (`PreviewSoma`): só com as sete preenchidas e positivas.
double? previewSkinfoldSum(List<double?> folds) =>
    folds.any((d) => d == null || d <= 0) ? null : folds.fold<double>(0, (a, d) => a + d!);

/// Assimetria % = |dir − esq| / maior · 100, 1 casa.
double? asymmetry(double? right, double? left) {
  if (right == null || left == null) return null;
  final max = right > left ? right : left;
  if (max <= 0) return null;
  return _round((right - left).abs() / max * 100, 1);
}

/// VO₂ estimado (ACSM, 1% inclinação): 3,5 + vel(m/min)·0,209.
double? vo2Estimate(double? speedKmh) {
  if (speedKmh == null || speedKmh <= 0) return null;
  return _round(3.5 + speedKmh * 1000 / 60 * 0.209, 1);
}

/// Próxima velocidade do protocolo rampa: começa em 5 km/h, +1 por estágio.
double nextStageSpeed(double? lastSpeed, {required bool first}) => first ? 5 : (lastSpeed ?? 4) + 1;

/// `Math.Round` do .NET para `decimal`: o meio vai para o par.
double _round(double v, int places) {
  var f = 1.0;
  for (var i = 0; i < places; i++) {
    f *= 10;
  }
  final scaled = v * f;
  final r = scaled.roundToDouble();
  final half = (scaled - scaled.truncateToDouble()).abs() == 0.5;
  return (half && r % 2 != 0 ? r - scaled.sign : r) / f;
}
