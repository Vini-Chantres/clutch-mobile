import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import '../training/training_models.dart' show Json, jsonList;

// Espelho dos DTOs de /api/seasons (periodização). O motor roda na API: aqui só desenhamos.

DateTime _date(Object? v) => parseDateOnly(v)!;
List<String> _strings(Object? v) => [for (final s in (v as List?) ?? const []) s as String];

@immutable
class SeasonOption {
  const SeasonOption(this.id, this.name);
  factory SeasonOption.fromJson(Json j) => SeasonOption(j['id'] as String, j['name'] as String);
  final String id, name;
}

@immutable
class SeasonModalityOption {
  const SeasonModalityOption({
    required this.id,
    required this.name,
    required this.category,
    required this.family,
    required this.events,
    required this.available,
    required this.objectives,
  });

  factory SeasonModalityOption.fromJson(Json j) => SeasonModalityOption(
    id: j['id'] as String,
    name: j['name'] as String,
    category: j['category'] as String,
    family: j['family'] as String,
    events: _strings(j['events']),
    available: j['available'] as bool,
    objectives: jsonList(j['objectives'], SeasonOption.fromJson),
  );

  final String id, name, category, family;
  final List<String> events;
  final bool available;
  final List<SeasonOption> objectives;
}

@immutable
class SeasonEvidence {
  const SeasonEvidence(this.finding, this.rule, this.source);
  factory SeasonEvidence.fromJson(Json j) => SeasonEvidence(j['finding'] as String, j['rule'] as String, j['source'] as String);
  final String finding, rule, source;
}

@immutable
class SeasonCatalog {
  const SeasonCatalog({
    required this.categories,
    required this.modalities,
    required this.experiences,
    required this.sessions,
    required this.minutes,
    required this.durations,
    required this.eventObjectives,
    required this.evidence,
  });

  factory SeasonCatalog.fromJson(Json j) => SeasonCatalog(
    categories: jsonList(j['categories'], SeasonOption.fromJson),
    modalities: jsonList(j['modalities'], SeasonModalityOption.fromJson),
    experiences: jsonList(j['experiences'], SeasonOption.fromJson),
    sessions: [for (final n in j['sessions'] as List) n as int],
    minutes: [for (final n in j['minutes'] as List) n as int],
    durations: [for (final n in j['durations'] as List) n as int],
    eventObjectives: _strings(j['eventObjectives']),
    evidence: jsonList(j['evidence'], SeasonEvidence.fromJson),
  );

  final List<SeasonOption> categories, experiences;
  final List<SeasonModalityOption> modalities;
  final List<int> sessions, minutes, durations;
  final List<String> eventObjectives;
  final List<SeasonEvidence> evidence;

  SeasonModalityOption? find(String id) => modalities.where((m) => m.id == id).firstOrNull;

  /// Se o objetivo pede data (prova, campeonato ou início da temporada).
  bool needsEvent(String family, String objective) => eventObjectives.contains('$family:$objective');

  String name(String id) => find(id)?.name ?? id;
}

@immutable
class SeasonModality {
  const SeasonModality(this.id, this.principal, this.experience, this.sessions, this.minutes);
  factory SeasonModality.fromJson(Json j) =>
      SeasonModality(j['id'] as String, j['principal'] as bool, j['experience'] as String, j['sessions'] as int, j['minutes'] as int);

  final String id;
  final bool principal;
  final String experience;
  final int sessions, minutes;

  SeasonModality copyWith({bool? principal, String? experience, int? sessions, int? minutes}) =>
      SeasonModality(id, principal ?? this.principal, experience ?? this.experience, sessions ?? this.sessions, minutes ?? this.minutes);

  Json toJson() => {'id': id, 'principal': principal, 'experience': experience, 'sessions': sessions, 'minutes': minutes};

  @override
  bool operator ==(Object other) =>
      other is SeasonModality &&
      other.id == id &&
      other.principal == principal &&
      other.experience == experience &&
      other.sessions == sessions &&
      other.minutes == minutes;

  @override
  int get hashCode => Object.hash(id, principal, experience, sessions, minutes);
}

@immutable
class SeasonEvent {
  const SeasonEvent(this.name, this.date, this.endDate, this.distance, this.priority);
  factory SeasonEvent.fromJson(Json j) =>
      SeasonEvent(j['name'] as String, _date(j['date']), parseDateOnly(j['endDate']), j['distance'] as String, j['priority'] as String);

  final String name;
  final DateTime date;
  final DateTime? endDate;
  final String distance, priority;

  SeasonEvent copyWith({String? name, DateTime? date, DateTime? endDate, String? distance, String? priority}) =>
      SeasonEvent(name ?? this.name, date ?? this.date, endDate ?? this.endDate, distance ?? this.distance, priority ?? this.priority);

  Json toJson() => {
    'name': name,
    'date': formatDateOnly(date),
    'endDate': endDate == null ? null : formatDateOnly(endDate!),
    'distance': distance,
    'priority': priority,
  };

  @override
  bool operator ==(Object other) =>
      other is SeasonEvent &&
      other.name == name &&
      other.date == date &&
      other.endDate == endDate &&
      other.distance == distance &&
      other.priority == priority;

  @override
  int get hashCode => Object.hash(name, date, endDate, distance, priority);
}

/// Escolhas do construtor (o que vai para a API).
@immutable
class SeasonDraft {
  const SeasonDraft({
    required this.objective,
    required this.startDate,
    required this.durationWeeks,
    required this.deloadMode,
    required this.distribution,
    required this.firstPhaseSource,
    required this.modalities,
    required this.events,
    this.basePlanId,
  });

  final String objective;
  final DateTime startDate;
  final int durationWeeks;
  final String deloadMode, distribution;
  final String? firstPhaseSource;
  final List<SeasonModality> modalities;
  final List<SeasonEvent> events;

  /// Plano que serve de base da musculação (o atual do aluno ou um modelo).
  final String? basePlanId;

  SeasonModality? get principal => modalities.where((m) => m.principal).firstOrNull;

  SeasonDraft copyWith({
    String? objective,
    DateTime? startDate,
    int? durationWeeks,
    String? deloadMode,
    String? distribution,
    String? firstPhaseSource,
    List<SeasonModality>? modalities,
    List<SeasonEvent>? events,
  }) => SeasonDraft(
    objective: objective ?? this.objective,
    startDate: startDate ?? this.startDate,
    durationWeeks: durationWeeks ?? this.durationWeeks,
    deloadMode: deloadMode ?? this.deloadMode,
    distribution: distribution ?? this.distribution,
    firstPhaseSource: firstPhaseSource ?? this.firstPhaseSource,
    modalities: modalities ?? this.modalities,
    events: events ?? this.events,
    basePlanId: basePlanId,
  );

  /// Troca a base; [planId] nulo tira o plano (o `copyWith` não apaga campo).
  SeasonDraft withBase(String? source, [String? planId]) => SeasonDraft(
    objective: objective,
    startDate: startDate,
    durationWeeks: durationWeeks,
    deloadMode: deloadMode,
    distribution: distribution,
    firstPhaseSource: source,
    modalities: modalities,
    events: events,
    basePlanId: planId,
  );

  Json toJson() => {
    'objective': objective,
    'startDate': formatDateOnly(startDate),
    'durationWeeks': durationWeeks,
    'deloadMode': deloadMode,
    'distribution': distribution,
    'firstPhaseSource': firstPhaseSource,
    'modalities': [for (final m in modalities) m.toJson()],
    'events': [for (final e in events) e.toJson()],
    'basePlanId': basePlanId,
  };

  @override
  bool operator ==(Object other) =>
      other is SeasonDraft &&
      other.objective == objective &&
      other.startDate == startDate &&
      other.durationWeeks == durationWeeks &&
      other.deloadMode == deloadMode &&
      other.distribution == distribution &&
      other.firstPhaseSource == firstPhaseSource &&
      other.basePlanId == basePlanId &&
      listEquals(other.modalities, modalities) &&
      listEquals(other.events, events);

  @override
  int get hashCode => Object.hash(
    objective,
    startDate,
    durationWeeks,
    deloadMode,
    distribution,
    firstPhaseSource,
    basePlanId,
    Object.hashAll(modalities),
    Object.hashAll(events),
  );
}

@immutable
class SeasonWeekPart {
  const SeasonWeekPart(this.modalityId, this.complementaryPhase, this.sessions, this.load);
  factory SeasonWeekPart.fromJson(Json j) =>
      SeasonWeekPart(j['modalityId'] as String, j['complementaryPhase'] as String?, j['sessions'] as int, j['load'] as int);
  final String modalityId;
  final String? complementaryPhase;
  final int sessions, load;
}

@immutable
class SeasonWeek {
  const SeasonWeek(this.index, this.start, this.end, this.phase, this.isLight, this.load, this.parts);
  factory SeasonWeek.fromJson(Json j) => SeasonWeek(
    j['index'] as int,
    _date(j['start']),
    _date(j['end']),
    j['phase'] as String,
    j['isLight'] as bool,
    j['load'] as int,
    jsonList(j['parts'], SeasonWeekPart.fromJson),
  );
  final int index;
  final DateTime start, end;
  final String phase;
  final bool isLight;
  final int load;
  final List<SeasonWeekPart> parts;
}

@immutable
class SeasonSession {
  const SeasonSession(this.name, this.quality);
  factory SeasonSession.fromJson(Json j) => SeasonSession(j['name'] as String, j['quality'] as bool);
  final String name;
  final bool quality;
}

@immutable
class SeasonPhaseDetail {
  const SeasonPhaseDetail(this.modalityId, this.principal, this.phaseName, this.parameters, this.why, this.source, this.typicalWeek);
  factory SeasonPhaseDetail.fromJson(Json j) => SeasonPhaseDetail(
    j['modalityId'] as String,
    j['principal'] as bool,
    j['phaseName'] as String,
    j['parameters'] as String,
    j['why'] as String,
    j['source'] as String,
    jsonList(j['typicalWeek'], SeasonSession.fromJson),
  );
  final String modalityId;
  final bool principal;
  final String phaseName, parameters, why, source;
  final List<SeasonSession> typicalWeek;
}

@immutable
class SeasonNote {
  const SeasonNote(this.text, this.source);
  factory SeasonNote.fromJson(Json j) => SeasonNote(j['text'] as String, j['source'] as String);
  final String text, source;
}

@immutable
class SeasonMesocycle {
  const SeasonMesocycle(
    this.phase,
    this.name,
    this.color,
    this.forStudent,
    this.from,
    this.to,
    this.start,
    this.end,
    this.details,
    this.notes,
  );
  factory SeasonMesocycle.fromJson(Json j) => SeasonMesocycle(
    j['phase'] as String,
    j['name'] as String,
    j['color'] as String,
    j['forStudent'] as String,
    j['from'] as int,
    j['to'] as int,
    _date(j['start']),
    _date(j['end']),
    jsonList(j['details'], SeasonPhaseDetail.fromJson),
    jsonList(j['notes'], SeasonNote.fromJson),
  );
  final String phase, name, color, forStudent;
  final int from, to;
  final DateTime start, end;
  final List<SeasonPhaseDetail> details;
  final List<SeasonNote> notes;

  int get weeks => to - from + 1;
}

@immutable
class SeasonMark {
  const SeasonMark(this.week, this.kind, this.label);
  factory SeasonMark.fromJson(Json j) => SeasonMark(j['week'] as int, j['kind'] as String, j['label'] as String);
  final int week;
  final String kind, label;
}

@immutable
class SeasonSummary {
  const SeasonSummary(this.weeks, this.end, this.averageLoad, this.peakWeek, this.averageSessions, this.evaluations, this.events);
  factory SeasonSummary.fromJson(Json j) => SeasonSummary(
    j['weeks'] as int,
    _date(j['end']),
    j['averageLoad'] as int,
    j['peakWeek'] as int,
    (j['averageSessions'] as num).toDouble(),
    j['evaluations'] as int,
    j['events'] as int,
  );
  final int weeks;
  final DateTime end;
  final int averageLoad, peakWeek;
  final double averageSessions;
  final int evaluations, events;
}

@immutable
class SeasonPlan {
  const SeasonPlan(this.family, this.summary, this.weeks, this.mesocycles, this.marks, this.warnings, [this.evidence]);
  factory SeasonPlan.fromJson(Json j) => SeasonPlan(
    j['family'] as String,
    SeasonSummary.fromJson(j['summary'] as Json),
    jsonList(j['weeks'], SeasonWeek.fromJson),
    jsonList(j['mesocycles'], SeasonMesocycle.fromJson),
    jsonList(j['marks'], SeasonMark.fromJson),
    _strings(j['warnings']),
    j['evidence'] == null ? null : jsonList(j['evidence'], SeasonEvidence.fromJson),
  );
  final String family;
  final SeasonSummary summary;
  final List<SeasonWeek> weeks;
  final List<SeasonMesocycle> mesocycles;
  final List<SeasonMark> marks;
  final List<String> warnings;

  /// Só as fontes que valem para esta temporada; nulo = API anterior ao campo.
  final List<SeasonEvidence>? evidence;
}

@immutable
class SeasonInfo {
  const SeasonInfo({
    required this.id,
    required this.version,
    required this.draft,
    required this.studentWasNew,
    required this.plan,
    required this.currentWeek,
    this.appliedAt,
    this.approvalMode = 'week',
    this.rules = 1,
  });

  factory SeasonInfo.fromJson(Json j) => SeasonInfo(
    id: j['id'] as String,
    version: j['version'] as int,
    draft: SeasonDraft(
      objective: j['objective'] as String,
      startDate: _date(j['startDate']),
      durationWeeks: j['durationWeeks'] as int,
      deloadMode: j['deloadMode'] as String,
      distribution: j['distribution'] as String,
      firstPhaseSource: j['firstPhaseSource'] as String?,
      modalities: jsonList(j['modalities'], SeasonModality.fromJson),
      events: jsonList(j['events'], SeasonEvent.fromJson),
      basePlanId: j['basePlanId'] as String?,
    ),
    studentWasNew: j['studentWasNew'] as bool,
    plan: SeasonPlan.fromJson(j['plan'] as Json),
    currentWeek: j['currentWeek'] as int,
    appliedAt: j['appliedAt'] == null ? null : DateTime.parse(j['appliedAt'] as String),
    approvalMode: j['approvalMode'] as String? ?? 'week',
    rules: j['rules'] as int? ?? 1,
  );

  final String id;
  final int version;
  final SeasonDraft draft;
  final bool studentWasNew;
  final SeasonPlan plan;

  /// 0 = ainda não começou; além do fim = encerrada.
  final int currentWeek;

  /// Fase 2: quando os treinos foram gerados (nulo = ainda não).
  final DateTime? appliedAt;
  final String approvalMode;

  /// 1 = temporada criada antes das regras novas: continua como estava.
  final int rules;

  SeasonInfo withApplied(DateTime? at) => SeasonInfo(
    id: id,
    version: version,
    draft: draft,
    studentWasNew: studentWasNew,
    plan: plan,
    currentWeek: currentWeek,
    appliedAt: at,
    approvalMode: approvalMode,
    rules: rules,
  );
}

@immutable
class SeasonCurrent {
  const SeasonCurrent({
    required this.ownerId,
    required this.ownerName,
    required this.ownerAge,
    required this.canManage,
    required this.isNewStudent,
    required this.currentPlanName,
    required this.season,
    this.needsPlan = false,
  });

  factory SeasonCurrent.fromJson(Json j) => SeasonCurrent(
    ownerId: j['ownerId'] as String,
    ownerName: j['ownerName'] as String,
    ownerAge: j['ownerAge'] as int?,
    canManage: j['canManage'] as bool,
    isNewStudent: j['isNewStudent'] as bool,
    currentPlanName: j['currentPlanName'] as String?,
    season: j['season'] == null ? null : SeasonInfo.fromJson(j['season'] as Json),
    needsPlan: j['needsPlan'] as bool? ?? false,
  );

  final String ownerId, ownerName;
  final int? ownerAge;
  final bool canManage, isNewStudent;
  final String? currentPlanName;
  final SeasonInfo? season;

  /// Personal do aluno sem plano pago: lê, mas não monta (a tela mostra o aviso).
  final bool needsPlan;

  SeasonCurrent withSeason(SeasonInfo? s) => SeasonCurrent(
    ownerId: ownerId,
    ownerName: ownerName,
    ownerAge: ownerAge,
    canManage: canManage,
    isNewStudent: isNewStudent,
    currentPlanName: currentPlanName,
    season: s,
    needsPlan: needsPlan,
  );
}

/// Plano que pode ser a base da musculação. [kind]: atual, arquivado ou modelo.
@immutable
class SeasonBaseOption {
  const SeasonBaseOption(this.planId, this.name, this.kind, this.workoutsPerWeek);
  factory SeasonBaseOption.fromJson(Json j) =>
      SeasonBaseOption(j['planId'] as String, j['name'] as String, j['kind'] as String, j['workoutsPerWeek'] as int? ?? 0);
  final String planId, name, kind;
  final int workoutsPerWeek;
}

@immutable
class SeasonBaseIssue {
  const SeasonBaseIssue(this.routine, this.exercise, this.text);
  factory SeasonBaseIssue.fromJson(Json j) => SeasonBaseIssue(j['routine'] as String, j['exercise'] as String, j['text'] as String);
  final String routine, exercise, text;
}

/// Conferência antes de gerar: problemas da base e cuidados da última avaliação.
@immutable
class SeasonBaseReview {
  const SeasonBaseReview({this.issues = const [], this.pains = const [], this.sides = const [], this.newStudentNote});
  factory SeasonBaseReview.fromJson(Json j) => SeasonBaseReview(
    issues: jsonList(j['issues'], SeasonBaseIssue.fromJson),
    pains: _strings(j['pains']),
    sides: _strings(j['sides']),
    newStudentNote: j['newStudentNote'] as String?,
  );
  final List<SeasonBaseIssue> issues;
  final List<String> pains, sides;
  final String? newStudentNote;
}

// ── Formatação ──

const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// "14 dez".
String seasonDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// "Prova: Meia de SP"; o nome padrão ("Prova · 10 km") já diz que é prova.
String seasonEventText(String label) => label.toLowerCase().startsWith('prova') ? label : 'Prova: $label';

String seasonMarkText(SeasonMark m, bool newStudent) => switch (m.kind) {
  'aval' when m.week == 1 => newStudent ? 'Avaliação inicial · agendar' : 'Avaliação inicial',
  'aval' => 'Avaliação · Antes × Depois',
  'prova' => seasonEventText(m.label),
  _ => m.label,
};
