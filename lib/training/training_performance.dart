import 'dart:math' as math;

import 'training_models.dart';
import 'training_volume.dart';

// `TrainingPerformance.cs`: métricas de desempenho a partir dos check-ins (séries feitas),
// sem I/O. Aquecimento não conta. Valor da série: 1RM estimado (Epley) com carga,
// repetições no peso corporal, segundos em isometria. PR = a melhor série da sessão supera
// a melhor marca anterior do exercício; a primeira sessão do exercício é a linha de base.
//
// `DateOnly` vira `DateTime` à meia-noite local (use [dateOnly]).

/// O dia (meia-noite local) de um instante.
DateTime dateOnly(DateTime d) {
  final l = d.isUtc ? d.toLocal() : d;
  return DateTime(l.year, l.month, l.day);
}

/// `DateOnly.DayNumber`: contagem de dias imune a horário de verão.
int dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

enum PerformancePeriod { week, month, all }

/// Faixa do período; [weeks] é o divisor das médias semanais (a semana atual não tira média).
class PeriodRange {
  const PeriodRange(this.kind, this.from, this.to, this.weeks, this.description);
  final PerformancePeriod kind;
  final DateTime from, to;
  final double weeks;
  final String description;
}

/// [kind]: "kg" (carga e reps), "reps" (peso corporal) ou "s" (tempo).
class ExerciseEntry {
  const ExerciseEntry(this.session, this.exercise, this.kind, this.sets, this.top, this.score, this.tonnage, this.isPr,
      this.previousBest);
  final PerformanceSession session;
  final PerformanceExercise exercise;
  final String kind;
  final List<PerformanceSet> sets;
  final PerformanceSet? top;
  final double score, tonnage;
  final bool isPr;
  final double? previousBest;

  DateTime get date => dateOnly(session.date);
}

class RankingRow {
  const RankingRow(this.exerciseId, this.exerciseName, this.kind, this.tonnage, this.sets, this.sessions, this.progress);
  final String exerciseId, exerciseName, kind;
  final double tonnage, progress;
  final int sets, sessions;
}

class PerformanceSummary {
  const PerformanceSummary(this.done, this.planned, this.sets, this.tonnage, this.records);
  final int done, planned, sets, records;
  final double tonnage;
}

abstract final class TrainingPerformance {
  static PeriodRange rangeOf(PerformancePeriod period, DateTime today, DateTime? firstSession) {
    today = dateOnly(today);
    return switch (period) {
      PerformancePeriod.week => PeriodRange(period, mondayOf(today), today, 1, 'semana atual, até hoje'),
      PerformancePeriod.month => PeriodRange(period, _addDays(today, -27), today, 4, 'últimas 4 semanas'),
      PerformancePeriod.all => PeriodRange(
          period,
          dateOnly(firstSession ?? today),
          today,
          math.max(1, (dayNumber(today) - dayNumber(firstSession ?? today) + 1) / 7),
          'desde o primeiro check-in'),
    };
  }

  static DateTime mondayOf(DateTime date) => _addDays(dateOnly(date), -(date.weekday - 1));

  static String kindOf(PerformanceExercise exercise) => switch (exercise.trackingType.toLowerCase()) {
        'duration' || 'durationspeed' => 's',
        'repsonly' => 'reps',
        _ => exercise.sets.any((s) => (s.usedWeight ?? 0) > 0) ? 'kg' : 'reps',
      };

  static double? score(String kind, PerformanceSet set) => switch (kind) {
        'kg' when (set.usedWeight ?? 0) > 0 && (set.performedReps ?? 0) > 0 => epley(set.usedWeight!, set.performedReps!),
        'reps' when (set.performedReps ?? 0) > 0 => set.performedReps!.toDouble(),
        's' when (set.executionTimeSeconds ?? 0) > 0 => set.executionTimeSeconds!.toDouble(),
        _ => null,
      };

  static double epley(double weight, int reps) => reps <= 1 ? weight : weight * (1 + reps / 30);

  /// As sessões em ordem cronológica, um registro por exercício feito. Com só um período,
  /// [baseline] traz a melhor marca de antes dele, e o PR continua contra todo o histórico.
  static List<ExerciseEntry> analyze(Iterable<PerformanceSession> sessions, [List<PerformanceBaseline>? baseline]) {
    final best = <String, double>{};
    final entries = <ExerciseEntry>[];
    final ordered = sessions.toList()..sort((a, b) => a.date.compareTo(b.date));
    for (final session in ordered) {
      for (final exercise in session.exercises) {
        final sets = exercise.sets.where((s) => !TrainingVolume.isWarmup(s.setType)).toList()
          ..sort((a, b) => a.setNumber.compareTo(b.setNumber));
        if (sets.isEmpty) continue;
        final kind = kindOf(exercise);
        PerformanceSet? top;
        for (final s in sets) {
          final v = score(kind, s);
          if (v != null && (top == null || v > score(kind, top)!)) top = s;
        }
        final value = top == null ? 0.0 : score(kind, top)!;
        final tonnage = sets
            .where((s) => (s.usedWeight ?? 0) > 0 && (s.performedReps ?? 0) > 0)
            .fold(0.0, (sum, s) => sum + s.usedWeight! * s.performedReps!);

        if (!best.containsKey(exercise.exerciseId)) {
          final before = baselineBest(baseline, exercise.exerciseId, kind);
          if (before != null) best[exercise.exerciseId] = before;
        }
        final previous = best[exercise.exerciseId];
        // Duas casas: a marca de antes do período vem calculada no banco, e uma série
        // repetida não pode virar recorde por diferença de arredondamento.
        final isPr = previous != null && top != null && _round2(value) > _round2(previous);
        if (top != null && (previous == null || value > previous)) best[exercise.exerciseId] = value;
        entries.add(ExerciseEntry(session, exercise, kind, sets, top, value, tonnage, isPr, previous));
      }
    }
    return entries;
  }

  // `decimal.Round(x, 2)` do C# é o arredondamento bancário (meio vai para o par).
  static double _round2(double v) {
    final scaled = double.parse((v * 100).toStringAsFixed(6));
    final floor = scaled.floorToDouble();
    final diff = scaled - floor;
    final r = diff > 0.5 ? floor + 1 : diff < 0.5 ? floor : (floor % 2 == 0 ? floor : floor + 1);
    return r / 100;
  }

  static bool inRange(DateTime date, PeriodRange range) =>
      dayNumber(date) >= dayNumber(range.from) && dayNumber(date) <= dayNumber(range.to);

  /// Melhor marca do exercício antes do período, na medida da entrada (kg, reps ou s).
  static double? baselineBest(List<PerformanceBaseline>? baseline, String exerciseId, String kind) {
    final values = (baseline ?? const <PerformanceBaseline>[])
        .where((b) => b.exerciseId == exerciseId)
        .map((b) => _measure(b, kind, first: false))
        .whereType<double>()
        .toList();
    return values.isEmpty ? null : values.reduce(math.max);
  }

  /// Valor da primeira sessão do exercício (base do "progresso desde o início").
  static double firstScore(
      List<ExerciseEntry> entries, List<PerformanceBaseline>? baseline, String exerciseId, String kind) {
    final fromBaseline = (baseline ?? const <PerformanceBaseline>[]).where((b) => b.exerciseId == exerciseId).toList()
      ..sort((a, b) => a.firstDate.compareTo(b.firstDate));
    if (fromBaseline.isNotEmpty) {
      final v = _measure(fromBaseline.first, kind, first: true);
      if (v != null) return v;
    }
    return entries.firstWhere((e) => e.exercise.exerciseId == exerciseId).score;
  }

  /// Primeira data entre as entradas e a linha de base (o início do histórico do plano).
  static DateTime? firstDate(List<ExerciseEntry> entries, List<PerformanceBaseline>? baseline) {
    final fromEntries = entries.isEmpty ? null : entries.first.date;
    final fromBaseline = baseline == null || baseline.isEmpty
        ? null
        : dateOnly(baseline.map((b) => b.firstDate).reduce((a, b) => a.isBefore(b) ? a : b));
    if (fromEntries == null) return fromBaseline;
    if (fromBaseline == null) return fromEntries;
    return fromBaseline.isBefore(fromEntries) ? fromBaseline : fromEntries;
  }

  static double? _measure(PerformanceBaseline b, String kind, {required bool first}) => switch (kind) {
        'kg' => first ? b.firstWeightScore : b.bestWeightScore,
        'reps' => (first ? b.firstReps : b.bestReps)?.toDouble(),
        's' => (first ? b.firstSeconds : b.bestSeconds)?.toDouble(),
        _ => null,
      };

  /// Treinos programados no período: treinos por semana × dias ÷ 7, arredondado para cima.
  static int plannedWorkouts(PeriodRange range, int workoutsPerWeek) {
    final days = dayNumber(range.to) - dayNumber(range.from) + 1;
    final planned = (workoutsPerWeek * days / 7 - 1e-9).ceil();
    return range.kind == PerformancePeriod.week ? math.min(planned, workoutsPerWeek) : planned;
  }

  static PerformanceSummary summarize(List<ExerciseEntry> entries, PeriodRange range, int workoutsPerWeek) {
    final inPeriod = entries.where((e) => inRange(e.date, range)).toList();
    return PerformanceSummary(
      inPeriod.map((e) => e.session.id).toSet().length,
      plannedWorkouts(range, workoutsPerWeek),
      inPeriod.fold(0, (sum, e) => sum + e.sets.length),
      inPeriod.fold(0.0, (sum, e) => sum + e.tonnage),
      inPeriod.where((e) => e.isPr).length,
    );
  }

  /// Melhor valor no período ÷ valor da primeira sessão do exercício − 1.
  static List<RankingRow> ranking(List<ExerciseEntry> entries, PeriodRange range, [List<PerformanceBaseline>? baseline]) {
    final groups = <String, List<ExerciseEntry>>{};
    for (final e in entries.where((e) => inRange(e.date, range))) {
      (groups[e.exercise.exerciseId] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: id, value: g) in groups.entries)
        () {
          final first = firstScore(entries, baseline, id, g.last.kind);
          final bestInPeriod = g.map((e) => e.score).reduce(math.max);
          return RankingRow(
            id,
            g.last.exercise.exerciseName,
            g.last.kind,
            g.fold(0.0, (sum, e) => sum + e.tonnage),
            g.fold(0, (sum, e) => sum + e.sets.length),
            g.map((e) => e.session.id).toSet().length,
            first > 0 ? bestInPeriod / first - 1 : 0,
          );
        }(),
    ];
  }

  /// Semanas (segunda-feira) do primeiro check-in até hoje, no máximo as [max] últimas.
  static List<DateTime> weeks(DateTime? firstSession, DateTime today, [int max = 12]) {
    final last = mondayOf(today);
    final first = mondayOf(firstSession ?? today);
    final weeks = <DateTime>[];
    for (var week = last; dayNumber(week) >= dayNumber(first) && weeks.length < max; week = _addDays(week, -7)) {
      weeks.insert(0, week);
    }
    return weeks;
  }

  /// "1,2 t" ou "850 kg", em pt-BR.
  static String formatTonnage(double kg) =>
      kg >= 1000 ? '${formatDecimalPt(kg / 1000, 1)} t' : '${formatDecimalPt(kg, 0)} kg';
}
