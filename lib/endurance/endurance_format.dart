import '../app/format.dart' show roundHalfEven;
import '../training/training_models.dart' show formatDecimalPt, roundHalfAway;
import 'endurance_models.dart';

/// `EnduranceFormat.cs`: formatação do Endurance num lugar só. A API fala SI (s, m, m/s) e o
/// app mostra pace, km, h:mm. Pace "menor é mais rápido" fica só aqui, nunca nas comparações.
/// Número em pt-BR (vírgula), como o APP no navegador brasileiro.
abstract final class EnduranceFormat {
  static const sports = ['run', 'ride', 'swim'];

  static String sportName(String sport) => switch (sport) {
        'run' => 'Corrida',
        'ride' => 'Bike',
        'swim' => 'Natação',
        _ => 'Outro',
      };

  /// Nome do ícone Iconoir.
  static String sportIcon(String sport) => switch (sport) {
        'run' => 'running',
        'ride' => 'cycling',
        'swim' => 'swimming',
        _ => 'activity',
      };

  static List<({String value, String label})> variants(String sport) => switch (sport) {
        'run' => const [(value: 'road', label: 'Rua'), (value: 'track', label: 'Pista'), (value: 'treadmill', label: 'Esteira'), (value: 'trail', label: 'Trilha')],
        'ride' => const [(value: 'outdoor', label: 'Outdoor'), (value: 'indoor', label: 'Indoor'), (value: 'mtb', label: 'MTB'), (value: 'gravel', label: 'Gravel')],
        'swim' => const [(value: 'pool', label: 'Piscina'), (value: 'openwater', label: 'Águas abertas')],
        _ => const [(value: 'none', label: '—')],
      };

  static String variantName(String sport, String variant) {
    for (final v in variants(sport)) {
      if (v.value == variant) return v.label;
    }
    return '';
  }

  static String kindName(String? kind) => switch (kind) {
        'warmup' => 'Aquecimento',
        'active' => 'Tiro',
        'recovery' => 'Recuperação',
        'rest' => 'Descanso',
        'cooldown' => 'Desaquecimento',
        _ => 'Bloco',
      };

  static const kinds = ['warmup', 'active', 'recovery', 'rest', 'cooldown', 'other'];

  static const zoneNames = ['Recuperação', 'Resistência', 'Tempo', 'Limiar', 'VO₂ máx'];

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// Duração curta: "45 min" ou "1:12 h" (número e unidade separados para a unidade menor).
  static ({String value, String unit}) duration(int? seconds) {
    final m = roundHalfEven((seconds ?? 0) / 60.0);
    return m < 60 ? (value: '$m', unit: 'min') : (value: '${m ~/ 60}:${_two(m % 60)}', unit: 'h');
  }

  /// Relógio: 3:20, 1:02:05.
  static String clock(double seconds) {
    final s = roundHalfEven(seconds);
    return s >= 3600 ? '${s ~/ 3600}:${_two(s % 3600 ~/ 60)}:${_two(s % 60)}' : '${s ~/ 60}:${_two(s % 60)}';
  }

  static ({String value, String unit}) distance(double? meters) {
    if (meters == null) return (value: '—', unit: '');
    if (meters >= 1000) {
      final km = meters / 1000;
      if (meters >= 20000) return (value: formatDecimalPt(km, 1), unit: 'km');
      final s = formatDecimalPt(km, 2);
      return (value: s.contains(',') ? s : '$s,0', unit: 'km'); // "0.0#"
    }
    return (value: '${roundHalfEven(meters)}', unit: 'm');
  }

  /// Ritmo: corrida em min/km, natação em min/100 m, bike em km/h.
  static ({String value, String unit}) pace(String sport, double? metersPerSecond) {
    if (metersPerSecond == null || metersPerSecond <= 0) return (value: '—', unit: '');
    return switch (sport) {
      'ride' => (value: roundHalfAway(metersPerSecond * 3.6, 1).toStringAsFixed(1).replaceAll('.', ','), unit: 'km/h'),
      'swim' => (value: clock(100 / metersPerSecond), unit: '/100 m'),
      _ => (value: clock(1000 / metersPerSecond), unit: '/km'),
    };
  }

  /// Valor e unidade juntos ("12,4 km"); sem unidade, só o valor.
  static String text(({String value, String unit}) v) => v.unit.isEmpty ? v.value : '${v.value} ${v.unit}';

  /// Converte o pace digitado (mm:ss) para m/s, pela modalidade.
  static double? speedFromPace(String sport, String? text) {
    final seconds = parseClock(text);
    if (seconds == null || seconds <= 0) return null;
    return roundHalfEven((sport == 'swim' ? 100 : 1000) / seconds * 1000) / 1000;
  }

  static int? parseClock(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final parts = text.trim().split(':');
    if (parts.isEmpty || parts.length > 3) return null;
    var acc = 0;
    for (final p in parts) {
      final n = int.tryParse(p.trim());
      if (n == null) return null;
      acc = acc * 60 + n;
    }
    return acc;
  }

  /// Faixa de cumprimento planejado × realizado: "below", "good", "above" ou "" (sem dado).
  static String band(int? percent) => switch (percent) {
        null => '',
        < 80 => 'below',
        > 120 => 'above',
        _ => 'good',
      };

  static String statusName(String status) => switch (status) {
        'completed' => 'Feito',
        'skipped' => 'Pulado',
        'missed' => 'Não feito',
        _ => 'Planejado',
      };

  static String _num(double? v) => v == null ? '' : formatDecimalPt(v, 1);

  /// Texto curto do alvo do passo, sem limiar (o detalhe resolve com o limiar do aluno).
  static String targetText(String sport, EnduranceStepTarget? t) {
    if (t == null) return 'livre';
    final range = t.low == t.high || t.high == null ? _num(t.low) : '${_num(t.low)}–${_num(t.high)}';
    return switch (t.mode) {
      'zone' => 'Z$range${t.metric == 'heartrate' ? ' de FC' : t.metric == 'power' ? ' de potência' : ''}',
      'percentofthreshold' =>
        '$range% do ${switch (t.metric) { 'power' => 'FTP', 'heartrate' => 'LTHR', 'css' => 'CSS', _ => 'limiar' }}',
      _ => switch (t.metric) {
          'pace' || 'css' => '${pace(sport, t.high ?? 0).value}–${pace(sport, t.low ?? 0).value}${pace(sport, 1).unit}',
          'speed' => '${_num((t.low ?? 0) * 3.6)}–${_num((t.high ?? 0) * 3.6)} km/h',
          'heartrate' => '$range bpm',
          'power' => '$range W',
          'cadence' => '$range rpm',
          'rpe' => 'RPE $range',
          _ => range,
        },
    };
  }

  static String durationText(EnduranceStepDuration? d) => switch (d?.type) {
        'time' => clock(d!.value ?? 0),
        'distance' => '${distance(d!.value).value} ${distance(d.value).unit}',
        _ => 'aberto',
      };
}
