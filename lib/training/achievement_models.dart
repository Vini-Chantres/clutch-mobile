import '../app/format.dart';

// `AchievementModels.cs`. O início (F2) usa esta mesma classe pelo `dashboard_api.dart`.

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Uma conquista do ponto de vista da tela: [unlockedAt] nulo = ainda bloqueada. Cada uma
/// é uma anilha de [weightKg]; [isNew] = conquistada e ainda não vista (etiqueta NOVA).
class Achievement {
  const Achievement({
    required this.code,
    required this.family,
    required this.title,
    required this.description,
    required this.current,
    required this.target,
    required this.unit,
    required this.unlocked,
    this.unlockedAt,
    this.weightKg = 0,
    this.isNew = false,
  });

  factory Achievement.fromJson(Map<String, dynamic> j) => Achievement(
        code: j['code'] as String,
        family: j['family'] as String? ?? '',
        title: j['title'] as String,
        description: j['description'] as String? ?? '',
        current: _d(j['current']),
        target: _d(j['target']),
        unit: j['unit'] as String? ?? '',
        unlocked: j['unlocked'] as bool? ?? false,
        unlockedAt: parseInstantOrNull(j['unlockedAt']),
        weightKg: _d(j['weightKg']),
        isNew: j['isNew'] as bool? ?? false,
      );

  final String code, family, title, description, unit;
  final double current, target, weightKg;
  final bool unlocked, isNew;
  final DateTime? unlockedAt;

  /// Fração da meta já cumprida, de 0 a 1. Alvo zero não existe no catálogo.
  double get progress => unlocked ? 1 : target <= 0 ? 0 : (current / target).clamp(0, 1).toDouble();
}

/// Conquista que o treino acabou de completar (a forja): o molde começa em
/// [progressBefore] e a barra vai de [barBeforeKg] a [barAfterKg].
class AchievementUnlocked {
  const AchievementUnlocked({
    required this.code,
    required this.family,
    required this.title,
    required this.description,
    required this.weightKg,
    required this.progressBefore,
    required this.barBeforeKg,
    required this.barAfterKg,
  });

  factory AchievementUnlocked.fromJson(Map<String, dynamic> j) => AchievementUnlocked(
        code: j['code'] as String,
        family: j['family'] as String? ?? '',
        title: j['title'] as String,
        description: j['description'] as String? ?? '',
        weightKg: _d(j['weightKg']),
        progressBefore: _d(j['progressBefore']),
        barBeforeKg: _d(j['barBeforeKg']),
        barAfterKg: _d(j['barAfterKg']),
      );

  final String code, family, title, description;
  final double weightKg, progressBefore, barBeforeKg, barAfterKg;
}
