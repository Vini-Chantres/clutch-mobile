import 'package:flutter/foundation.dart' show immutable;

import '../auth/models.dart' show parseDateOnly;
import '../training/training_models.dart' show Json, PlannedSetInput, PlannedSetStage, RoutineExerciseInput, RoutineInput, jsonDouble, jsonList;

// Fase 2 da temporada: os treinos gerados (/api/seasons/{id}/trainings). A API guarda só o que
// o personal mudou por cima do gerado; aqui só desenhamos e mandamos as mudanças.

DateTime _date(Object? v) => parseDateOnly(v)!;

@immutable
class SeasonTrainingExercise {
  const SeasonTrainingExercise({
    required this.exerciseId,
    required this.name,
    required this.pattern,
    required this.patternName,
    required this.sets,
    required this.reps,
    required this.rir,
    this.percent1Rm,
    this.targetKg,
    this.alert,
  });

  factory SeasonTrainingExercise.fromJson(Json j) => SeasonTrainingExercise(
    exerciseId: j['exerciseId'] as String?,
    name: j['name'] as String,
    pattern: j['pattern'] as String,
    patternName: j['patternName'] as String,
    sets: j['sets'] as int,
    reps: j['reps'] as String,
    rir: j['rir'] as int,
    percent1Rm: j['percent1Rm'] as int?,
    targetKg: (j['targetKg'] as num?)?.toDouble(),
    alert: j['alert'] as String?,
  );

  final String? exerciseId;
  final String name, pattern, patternName, reps;
  final int sets, rir;
  final int? percent1Rm;

  /// Só vem quando há 1RM estimado; sem ele a tela não mostra o %.
  final double? targetKg;

  /// Só avisa o personal (queixa da avaliação ou fora do catálogo): nada é trocado sozinho.
  final String? alert;

  /// [swapped]: a carga e o aviso eram do exercício antigo.
  SeasonTrainingExercise copyWith({String? exerciseId, String? name, int? sets, int? rir, bool swapped = false}) =>
      SeasonTrainingExercise(
        exerciseId: exerciseId ?? this.exerciseId,
        name: name ?? this.name,
        pattern: pattern,
        patternName: patternName,
        sets: sets ?? this.sets,
        reps: reps,
        rir: rir ?? this.rir,
        percent1Rm: percent1Rm,
        targetKg: swapped ? null : targetKg,
        alert: swapped ? null : alert,
      );

  Json toRequest() => {
    'exerciseId': exerciseId,
    'pattern': pattern,
    'sets': sets,
    'reps': reps,
    'rir': rir,
    'percent1Rm': percent1Rm,
  };
}

/// Bloco de endurance. `count` nulo = contínuo; unidade min ou m (natação).
@immutable
class SeasonBlock {
  const SeasonBlock({required this.title, this.count, required this.duration, required this.zone, this.rest, required this.unit});

  factory SeasonBlock.fromJson(Json j) => SeasonBlock(
    title: j['title'] as String,
    count: j['count'] as int?,
    duration: (j['duration'] as num).toDouble(),
    zone: j['zone'] as String,
    rest: j['rest'] as String?,
    unit: j['unit'] as String,
  );

  final String title, zone, unit;
  final int? count;
  final double duration;
  final String? rest;

  SeasonBlock copyWith({int? count, double? duration, String? zone}) =>
      SeasonBlock(title: title, count: count ?? this.count, duration: duration ?? this.duration, zone: zone ?? this.zone, rest: rest, unit: unit);

  Json toJson() => {'title': title, 'count': count, 'duration': duration, 'zone': zone, 'rest': rest, 'unit': unit};
}

@immutable
class SeasonTrainingSession {
  const SeasonTrainingSession({
    required this.key,
    required this.week,
    required this.modalityId,
    required this.modalityIndex,
    required this.day,
    required this.date,
    required this.title,
    required this.quality,
    required this.gym,
    required this.phase,
    required this.status,
    required this.edited,
    required this.moved,
    this.fromWeek,
    required this.released,
    this.note,
    required this.load,
    this.exercises,
    this.blocks,
    this.routine,
    this.guide,
  });

  factory SeasonTrainingSession.fromJson(Json j) => SeasonTrainingSession(
    key: j['key'] as String,
    week: j['week'] as int,
    modalityId: j['modalityId'] as String,
    modalityIndex: j['modalityIndex'] as int,
    day: j['day'] as int,
    date: _date(j['date']),
    title: j['title'] as String,
    quality: j['quality'] as bool,
    gym: j['gym'] as bool,
    phase: j['phase'] as String,
    status: j['status'] as String,
    edited: j['edited'] as bool,
    moved: j['moved'] as bool,
    fromWeek: j['fromWeek'] as int?,
    released: j['released'] as bool,
    note: j['note'] as String?,
    load: j['load'] as int,
    exercises: j['exercises'] == null ? null : jsonList(j['exercises'], SeasonTrainingExercise.fromJson),
    blocks: j['blocks'] == null ? null : jsonList(j['blocks'], SeasonBlock.fromJson),
    routine: j['routine'] == null ? null : _routine(j['routine'] as Json),
    guide: j['guide'] as String?,
  );

  final String key, modalityId, title, phase, status;
  final int week, modalityIndex, day, load;
  final DateTime date;
  final bool quality, gym, edited, moved, released;

  /// Adiada da semana anterior: o dia gravado é relativo à semana dela (soma 7).
  final int? fromWeek;
  final String? note;
  final List<SeasonTrainingExercise>? exercises;
  final List<SeasonBlock>? blocks;

  /// Treino montado no montador da Biblioteca (`CreateRoutineRequest`); nulo = como foi gerado.
  final RoutineInput? routine;

  /// Faixas da fase (séries, repetições, RIR).
  final String? guide;
}

RoutineInput _routine(Json j) => RoutineInput(
  name: j['name'] as String? ?? '',
  notes: j['notes'] as String?,
  studentTitle: j['studentTitle'] as String?,
  coverExerciseId: j['coverExerciseId'] as String?,
  exercises: jsonList(j['exercises'], (Json e) => RoutineExerciseInput(
    exerciseId: e['exerciseId'] as String,
    notes: e['notes'] as String?,
    circuitId: e['circuitId'] as String?,
    combinationType: e['combinationType'] as String?,
    exerciseMethod: e['exerciseMethod'] as String?,
    methodParams: e['methodParams'] as String?,
    sets: jsonList(e['sets'], (Json s) => PlannedSetInput(
      setNumber: s['setNumber'] as int,
      targetReps: s['targetReps'] as int?,
      targetLoad: jsonDouble(s['targetLoad']),
      setType: s['setType'] as String?,
      restSeconds: s['restSeconds'] as int?,
      targetDurationSeconds: s['targetDurationSeconds'] as int?,
      targetRepsMax: s['targetRepsMax'] as int?,
      targetSpeed: jsonDouble(s['targetSpeed']),
      targetDistanceMeters: s['targetDistanceMeters'] as int?,
      rir: s['rir'] as String?,
      factor: jsonDouble(s['factor']),
      deltaReps: s['deltaReps'] as int? ?? 0,
      lockedManual: s['lockedManual'] as bool? ?? false,
      methodKey: s['methodKey'] as String?,
      stages: s['stages'] == null ? null : jsonList(s['stages'], PlannedSetStage.fromJson),
    )),
  )),
);

@immutable
class SeasonTrainingWeek {
  const SeasonTrainingWeek({
    required this.week,
    required this.weeks,
    required this.start,
    required this.end,
    required this.phaseName,
    required this.due,
    required this.plannedLoad,
    required this.generatedLoad,
    required this.pending,
    required this.approved,
    required this.raceDays,
    required this.sessions,
    this.notices = const [],
    this.previousPlan,
    this.keepsModel = false,
  });

  factory SeasonTrainingWeek.fromJson(Json j) => SeasonTrainingWeek(
    week: j['week'] as int,
    weeks: j['weeks'] as int,
    start: _date(j['start']),
    end: _date(j['end']),
    phaseName: j['phaseName'] as String,
    due: _date(j['due']),
    plannedLoad: j['plannedLoad'] as int,
    generatedLoad: j['generatedLoad'] as int,
    pending: j['pending'] as int,
    approved: j['approved'] as int,
    raceDays: [for (final d in (j['raceDays'] as List?) ?? const []) d as int],
    sessions: jsonList(j['sessions'], SeasonTrainingSession.fromJson),
    notices: [for (final n in (j['notices'] as List?) ?? const []) n as String],
    previousPlan: j['previousPlan'] as String?,
    keepsModel: j['keepsModel'] as bool? ?? false,
  );

  final int week, weeks, plannedLoad, generatedLoad, pending, approved;
  final DateTime start, end, due;
  final String phaseName;
  final List<int> raceDays;
  final List<SeasonTrainingSession> sessions;
  final List<String> notices;

  /// Plano antigo à espera de "arquivar ou manter os dois".
  final String? previousPlan;

  /// A edição pode valer para as próximas semanas (temporadas das regras novas).
  final bool keepsModel;
}

@immutable
class SeasonTrainingWeekSummary {
  const SeasonTrainingWeekSummary(this.week, this.start, this.total, this.approved, this.pending);

  factory SeasonTrainingWeekSummary.fromJson(Json j) => SeasonTrainingWeekSummary(
    j['week'] as int,
    _date(j['start']),
    j['total'] as int,
    j['approved'] as int,
    j['pending'] as int,
  );

  final int week, total, approved, pending;
  final DateTime start;
}

@immutable
class SeasonTrainingOverview {
  const SeasonTrainingOverview({required this.appliedAt, required this.approvalMode, required this.currentWeek, required this.canManage, required this.weeks});

  factory SeasonTrainingOverview.fromJson(Json j) => SeasonTrainingOverview(
    appliedAt: j['appliedAt'] == null ? null : DateTime.parse(j['appliedAt'] as String),
    approvalMode: j['approvalMode'] as String,
    currentWeek: j['currentWeek'] as int,
    canManage: j['canManage'] as bool,
    weeks: jsonList(j['weeks'], SeasonTrainingWeekSummary.fromJson),
  );

  final DateTime? appliedAt;
  final String approvalMode;
  final int currentWeek;
  final bool canManage;
  final List<SeasonTrainingWeekSummary> weeks;
}

@immutable
class SeasonExerciseOption {
  const SeasonExerciseOption(this.id, this.name);
  factory SeasonExerciseOption.fromJson(Json j) => SeasonExerciseOption(j['id'] as String, j['name'] as String);
  final String id, name;
}

// ── Formatação (igual ao site, SeasonFormat) ──

const seasonWeekDays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
const seasonZones = ['Z1', 'Z2', 'Z3', 'Z4', 'Z5', 'Z6'];

/// Padrões que dá para acrescentar numa sessão de musculação.
const seasonPatterns = [
  ('agachar', 'Agachar'), ('unil', 'Unilateral'), ('quadril', 'Dobrar o quadril'), ('empH', 'Empurrar'),
  ('empV', 'Empurrar acima'), ('puxV', 'Puxar vertical'), ('puxH', 'Remar'), ('escap', 'Escápula'), ('core', 'Core'),
  ('isoQ', 'Quadríceps'), ('isoP', 'Posterior'), ('pant', 'Panturrilha'), ('bi', 'Bíceps'), ('tri', 'Tríceps'), ('adut', 'Adutores'),
];

String seasonStatusText(SeasonTrainingSession s) => switch (s.status) {
  'approved' => s.edited ? 'Aprovado · editado' : 'Aprovado',
  'skipped' => 'Pulado',
  'auto' => 'Libera sozinho',
  _ => s.moved ? 'Adiado · aguardando' : 'Rascunho',
};

String seasonNumber(double v, [int decimals = 0]) {
  final r = double.parse(v.toStringAsFixed(decimals));
  final whole = r.truncate().abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  final frac = (r - r.truncate()).abs();
  final dec = decimals == 0 || frac == 0 ? '' : ',${frac.toStringAsFixed(decimals).substring(2).replaceAll(RegExp(r'0+$'), '')}';
  return '${r < 0 ? '-' : ''}$whole$dec';
}

/// Minutos do bloco: repetições × duração + pausas (em s ou min).
double seasonBlockMinutes(SeasonBlock b) {
  if (b.unit == 'm') return 0;
  final n = b.count;
  if (n == null) return b.duration;
  final rest = double.tryParse(RegExp(r'^[\d.]+').stringMatch(b.rest ?? '') ?? '') ?? 1;
  return n * b.duration + (n - 1) * (rest > 0 ? rest : 1) * ((b.rest ?? '').endsWith('s') ? 1 / 60 : 1);
}

/// "6 exerc. · 3×8–12" ou "73 min · 6×1 min Z3".
String seasonSummary(List<SeasonTrainingExercise>? exercises, List<SeasonBlock>? blocks) {
  if (exercises != null && exercises.isNotEmpty) return '${exercises.length} exerc. · ${exercises.first.sets}×${exercises.first.reps}';
  if (blocks == null || blocks.isEmpty) return '';
  final meters = blocks.fold<double>(0, (a, b) => a + (b.unit == 'm' ? (b.count ?? 1) * b.duration : 0));
  final total = meters > 0 ? '${seasonNumber(meters)} m' : '${seasonNumber(blocks.fold<double>(0, (a, b) => a + seasonBlockMinutes(b)))} min';
  final interval = blocks.where((b) => b.count != null).firstOrNull;
  return interval == null ? total : '$total · ${interval.count}×${seasonNumber(interval.duration, 2)} ${interval.unit} ${interval.zone}';
}
