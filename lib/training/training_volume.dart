import 'dart:collection';
import 'dart:math' as math;

import 'text_key.dart';
import 'training_models.dart';

/// Mapa com chave sem diferença de maiúscula (`StringComparer.OrdinalIgnoreCase`). A chave
/// guardada é a da primeira inserção.
LinkedHashMap<String, V> caseInsensitiveMap<V>() =>
    LinkedHashMap<String, V>(equals: (a, b) => a.toLowerCase() == b.toLowerCase(), hashCode: (k) => k.toLowerCase().hashCode);

/// `TrainingVolume.Item`.
class VolumeItem {
  const VolumeItem(this.exerciseId, this.exerciseName, this.muscleGroup, this.sets);
  final String exerciseId, exerciseName;
  final String? muscleGroup;
  final double sets;
}

/// Quanto um exercício somou numa parte: séries (já com o fator) e o peso (1 ou ½).
class VolumeContribution {
  const VolumeContribution(this.exerciseId, this.exerciseName, this.sets, this.weight);
  final String exerciseId, exerciseName;
  final double sets, weight;
}

class VolumeResult {
  const VolumeResult(this.totalSets, this.byPart, this.byGroup, this.contributionsByPart);
  static final empty = VolumeResult(0, caseInsensitiveMap(), caseInsensitiveMap(), caseInsensitiveMap());
  final double totalSets;
  final Map<String, double> byPart, byGroup;
  final Map<String, List<VolumeContribution>> contributionsByPart;
}

/// `TrainingVolume.cs`: volume semanal por músculo (parte) e por grande grupo, programado
/// (plano) ou realizado (check-ins). Principal 1 série, secundário ½; aquecimento não
/// conta; alongamento, mobilidade, liberação miofascial, cardio e yoga ficam fora; no
/// grande grupo cada exercício entra 1× com o maior peso entre as partes que ele acerta.
abstract final class TrainingVolume {
  static const secondaryWeight = 0.5;
  static const otherGroup = 'Outros';

  /// Grandes grupos e as partes (nomes do catálogo) que entram em cada um.
  static const groups = [
    (group: 'Peito', parts: ['Peitoral maior', 'Peitoral (porção clavicular)', 'Peitoral (porção inferior)']),
    (
      group: 'Costas',
      parts: ['Latíssimo do dorso', 'Romboides', 'Trapézio médio', 'Trapézio superior', 'Levantador da escápula', 'Eretores da espinha']
    ),
    (group: 'Ombros', parts: ['Deltoide anterior', 'Deltoide lateral', 'Deltoide posterior', 'Manguito rotador']),
    (group: 'Bíceps', parts: ['Bíceps braquial', 'Braquial / braquiorradial']),
    (group: 'Tríceps', parts: ['Tríceps braquial']),
    (group: 'Antebraço', parts: ['Antebraço']),
    (group: 'Quadríceps', parts: ['Quadríceps']),
    (group: 'Posterior de coxa', parts: ['Posteriores de coxa']),
    (group: 'Glúteos', parts: ['Glúteo máximo', 'Glúteo médio', 'Piriforme', 'Rotadores do quadril']),
    (group: 'Adutores', parts: ['Adutores']),
    (group: 'Panturrilha', parts: ['Panturrilha (gastrocnêmio)', 'Panturrilha (sóleo)']),
    (group: 'Abdômen / Core', parts: ['Reto abdominal', 'Oblíquos', 'Core']),
  ];

  static final Map<String, String> _groupByPart = {
    for (final g in groups)
      for (final part in g.parts) _fold(part): g.group,
  };

  // ponytail: categoria vem do campo BodyPart do catálogo oficial; comparado sem acento e caixa.
  static const _excludedCategories = {'alongamento', 'mobilidade', 'liberacao miofascial', 'cardio', 'yoga'};

  static String _fold(String value) => TextKey.fold(value.trim());

  static String groupOf(String part) => _groupByPart[_fold(part)] ?? otherGroup;

  /// Partes de um grupo, inclusive "Outros" (as partes que não estão no mapa).
  static List<String> partsOf(String group, Iterable<String> knownParts) => group == otherGroup
      ? knownParts.where((p) => groupOf(p) == otherGroup).toList()
      : groups.where((g) => g.group == group).map((g) => g.parts).firstOrNull ?? const [];

  static bool isWarmup(String? setType) => setType?.toLowerCase() == 'warmup';

  static bool countsForVolume(Exercise? exercise) {
    final category = exercise?.bodyPart;
    return category == null || !_excludedCategories.contains(_fold(category));
  }

  /// Soma os itens com o fator semanal; fora do catálogo vale o grupo do item, como principal.
  static VolumeResult compute(Iterable<VolumeItem> items, List<Exercise> catalog, double factor,
      [double secondary = secondaryWeight]) {
    final byId = <String, Exercise>{};
    for (final e in catalog) {
      byId.putIfAbsent(e.id, () => e);
    }
    final parts = caseInsensitiveMap<double>();
    final groupTotals = caseInsensitiveMap<double>();
    final contributions = caseInsensitiveMap<List<VolumeContribution>>();
    var total = 0.0;

    for (final item in items) {
      final exercise = byId[item.exerciseId];
      if (item.sets <= 0 || !countsForVolume(exercise)) continue;

      final sets = item.sets * factor;
      total += sets;
      final muscles = _muscles(exercise, item.muscleGroup, secondary);
      for (final (part, weight) in muscles) {
        parts[part] = (parts[part] ?? 0) + sets * weight;
        (contributions[part] ??= []).add(VolumeContribution(item.exerciseId, item.exerciseName, sets, weight));
      }
      final byGroup = <String, double>{};
      for (final (part, weight) in muscles) {
        final g = groupOf(part);
        byGroup[g] = math.max(byGroup[g] ?? 0, weight);
      }
      for (final MapEntry(key: group, value: weight) in byGroup.entries) {
        groupTotals[group] = (groupTotals[group] ?? 0) + sets * weight;
      }
    }
    return VolumeResult(total, parts, groupTotals, contributions);
  }

  /// Séries do plano por semana: × (treinos por semana ÷ nº de rotinas).
  static VolumeResult programmed(WorkoutPlan plan, List<Exercise> catalog, [String? routineId]) => compute(
      plan.routines
          .where((r) => routineId == null || r.id == routineId)
          .expand((r) => r.exercises)
          .map((e) => VolumeItem(e.exerciseId, e.exerciseName, e.muscleGroup,
              e.sets.where((s) => !isWarmup(s.setType)).length.toDouble())),
      catalog,
      weeklyFactor(plan));

  /// Séries feitas no período, divididas pelas semanas (a semana atual não tira média).
  static VolumeResult performed(Iterable<PerformanceSession> sessions, List<Exercise> catalog, double weeks) => compute(
      sessions.expand((s) => s.exercises).map((e) =>
          VolumeItem(e.exerciseId, e.exerciseName, null, e.sets.where((s) => !isWarmup(s.setType)).length.toDouble())),
      catalog,
      weeks <= 0 ? 1 : 1 / weeks);

  static double weeklyFactor(WorkoutPlan plan) {
    final routines = math.max(1, plan.routines.length);
    final perWeek = plan.workoutsPerWeek > 0 ? plan.workoutsPerWeek : routines;
    return perWeek / routines;
  }

  static List<(String, double)> _muscles(Exercise? exercise, String? fallback, double secondary) {
    final weights = caseInsensitiveMap<double>();
    void add(String? part, double weight) {
      if (part == null || part.trim().isEmpty) return;
      final key = part.trim();
      weights[key] = math.max(weights[key] ?? 0, weight);
    }

    if (exercise == null) {
      add(fallback, 1);
    } else {
      add(exercise.muscleGroup ?? fallback, 1);
      for (final s in exercise.secondaryMuscles ?? const <String>[]) {
        add(s, secondary);
      }
    }
    return [for (final e in weights.entries) (e.key, e.value)];
  }
}
