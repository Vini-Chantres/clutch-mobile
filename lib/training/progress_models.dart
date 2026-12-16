import '../app/format.dart';
import 'training_models.dart';

// `ProgressModels.cs` (métricas corporais e check-ins) e `MetricMeasures.cs`.
// [ownerId] nulo = o próprio aluno registra; informado = personal registra pelo aluno.

class BodyMetric {
  const BodyMetric({
    required this.id,
    required this.ownerId,
    this.weight,
    this.bodyFat,
    this.chest,
    this.waist,
    this.arm,
    this.thigh,
    this.calf,
    required this.measuredAt,
    this.bodyFatTape,
  });
  factory BodyMetric.fromJson(Json j) => BodyMetric(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        weight: jsonDouble(j['weight']),
        bodyFat: jsonDouble(j['bodyFat']),
        chest: jsonDouble(j['chest']),
        waist: jsonDouble(j['waist']),
        arm: jsonDouble(j['arm']),
        thigh: jsonDouble(j['thigh']),
        calf: jsonDouble(j['calf']),
        measuredAt: parseInstant(j['measuredAt']),
        bodyFatTape: jsonDouble(j['bodyFatTape']),
      );
  final String id, ownerId;
  final double? weight, bodyFat, chest, waist, arm, thigh, calf;
  final DateTime measuredAt;

  /// [bodyFat] é pelas dobras; este, pela fita. Séries só dentro do mesmo método.
  final double? bodyFatTape;
}

/// `CreateBodyMetricRequest` (com [ownerId]) e `UpdateBodyMetricRequest` (sem).
class BodyMetricInput {
  const BodyMetricInput({this.ownerId, this.weight, this.bodyFat, this.chest, this.waist, this.arm, this.thigh, this.calf, this.measuredAt});
  final String? ownerId;
  final double? weight, bodyFat, chest, waist, arm, thigh, calf;
  final DateTime? measuredAt;
  Json toJson({bool withOwner = true}) => {
        if (withOwner) 'ownerId': ownerId,
        'weight': weight,
        'bodyFat': bodyFat,
        'chest': chest,
        'waist': waist,
        'arm': arm,
        'thigh': thigh,
        'calf': calf,
        'measuredAt': measuredAt == null ? null : instantToJson(measuredAt!),
      };
}

class Checkin {
  const Checkin({
    required this.id,
    required this.ownerId,
    this.energyLevel,
    this.fatigueLevel,
    this.sorenessLevel,
    this.sleepHours,
    this.notes,
    required this.createdAt,
  });
  factory Checkin.fromJson(Json j) => Checkin(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        energyLevel: j['energyLevel'] as int?,
        fatigueLevel: j['fatigueLevel'] as int?,
        sorenessLevel: j['sorenessLevel'] as int?,
        sleepHours: jsonDouble(j['sleepHours']),
        notes: j['notes'] as String?,
        createdAt: parseInstant(j['createdAt']),
      );
  final String id, ownerId;
  final int? energyLevel, fatigueLevel, sorenessLevel;
  final double? sleepHours;
  final String? notes;
  final DateTime createdAt;
}

/// `CreateCheckinRequest` (com [ownerId]) e `UpdateCheckinRequest` (sem).
class CheckinInput {
  const CheckinInput({this.ownerId, this.energyLevel, this.fatigueLevel, this.sorenessLevel, this.sleepHours, this.notes});
  final String? ownerId;
  final int? energyLevel, fatigueLevel, sorenessLevel;
  final double? sleepHours;
  final String? notes;
  Json toJson({bool withOwner = true}) => {
        if (withOwner) 'ownerId': ownerId,
        'energyLevel': energyLevel,
        'fatigueLevel': fatigueLevel,
        'sorenessLevel': sorenessLevel,
        'sleepHours': sleepHours,
        'notes': notes,
      };
}

/// Uma medida corporal (rótulo, unidade e como extraí-la de uma ficha).
class MetricMeasure {
  const MetricMeasure(this.key, this.label, this.unit, this.selector);
  final String key, label, unit;
  final double? Function(BodyMetric) selector;
}

/// Catálogo das medidas corporais, compartilhado pelo gráfico e pela comparação.
abstract final class MetricMeasures {
  static final all = <MetricMeasure>[
    MetricMeasure('weight', 'Peso', 'kg', (m) => m.weight),
    MetricMeasure('bodyFat', '% Gordura', '%', (m) => m.bodyFat),
    MetricMeasure('chest', 'Peito', 'cm', (m) => m.chest),
    MetricMeasure('waist', 'Cintura', 'cm', (m) => m.waist),
    MetricMeasure('arm', 'Braço', 'cm', (m) => m.arm),
    MetricMeasure('thigh', 'Coxa', 'cm', (m) => m.thigh),
    MetricMeasure('calf', 'Panturrilha', 'cm', (m) => m.calf),
  ];
}
