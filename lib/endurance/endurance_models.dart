import '../app/format.dart' show parseInstant, parseInstantOrNull;
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import '../training/training_models.dart' show Json, jsonDouble, jsonList, jsonStrings;

// `EnduranceModels.cs`: espelho dos DTOs de /api/endurance. Enums em texto minúsculo ("run",
// "percentofthreshold"). Unidades SI: segundos, metros, m/s, W, bpm — pace é só formatação
// (`endurance_format.dart`). `decimal` vira `double`; `DateOnly` vira `DateTime` à meia-noite
// local; `TimeOnly` fica no texto "HH:mm:ss" que a API manda.

int? _int(Object? v) => (v as num?)?.toInt();
DateTime _date(Object? v) => parseDateOnly(v)!;
List<double> _doubles(Object? v) => [for (final x in (v as List?) ?? const []) (x as num).toDouble()];
List<int> _ints(Object? v) => [for (final x in (v as List?) ?? const []) (x as num).toInt()];
List<double?> _nullableDoubles(Object? v) => [for (final x in (v as List?) ?? const []) (x as num?)?.toDouble()];
String? _dateOrNull(DateTime? d) => d == null ? null : formatDateOnly(d);

class EnduranceStepDuration {
  const EnduranceStepDuration(this.type, this.value);
  final String type;
  final double? value;

  factory EnduranceStepDuration.fromJson(Json j) => EnduranceStepDuration(j['type'] as String, jsonDouble(j['value']));
  Json toJson() => {'type': type, 'value': value};
}

class EnduranceStepTarget {
  const EnduranceStepTarget(this.metric, this.mode, this.low, this.high);
  final String metric, mode;
  final double? low, high;

  factory EnduranceStepTarget.fromJson(Json j) =>
      EnduranceStepTarget(j['metric'] as String, j['mode'] as String, jsonDouble(j['low']), jsonDouble(j['high']));
  Json toJson() => {'metric': metric, 'mode': mode, 'low': low, 'high': high};

  /// O `with { Metric = ... }` do record.
  EnduranceStepTarget copyWith({String? metric}) => EnduranceStepTarget(metric ?? this.metric, mode, low, high);
}

class EnduranceSwimDetails {
  const EnduranceSwimDetails(this.stroke, this.equipment, this.restSeconds);
  final String stroke;
  final List<String>? equipment;
  final int? restSeconds;

  factory EnduranceSwimDetails.fromJson(Json j) =>
      EnduranceSwimDetails(j['stroke'] as String, jsonStrings(j['equipment']), _int(j['restSeconds']));
  Json toJson() => {'stroke': stroke, 'equipment': equipment, 'restSeconds': restSeconds};
}

/// Bloco: [type] "step" ou "repeat" (com [items] e [count]). Mutável: o editor altera no lugar.
class EnduranceWorkoutItem {
  EnduranceWorkoutItem({
    this.type = 'step',
    this.id = '',
    this.kind,
    this.duration,
    this.target,
    this.secondaryTarget,
    this.notes,
    this.swim,
    this.count,
    this.items,
    this.skipLastRecovery,
  });

  String type, id;
  String? kind;
  EnduranceStepDuration? duration;
  EnduranceStepTarget? target, secondaryTarget;
  String? notes;
  EnduranceSwimDetails? swim;
  int? count;
  List<EnduranceWorkoutItem>? items;
  bool? skipLastRecovery;

  bool get isRepeat => type == 'repeat';

  EnduranceWorkoutItem clone() => EnduranceWorkoutItem(
        type: type,
        id: id,
        kind: kind,
        duration: duration,
        target: target,
        secondaryTarget: secondaryTarget,
        notes: notes,
        swim: swim,
        count: count,
        skipLastRecovery: skipLastRecovery,
        items: items?.map((i) => i.clone()).toList(),
      );

  factory EnduranceWorkoutItem.fromJson(Json j) => EnduranceWorkoutItem(
        type: j['type'] as String? ?? 'step',
        id: j['id'] as String? ?? '',
        kind: j['kind'] as String?,
        duration: j['duration'] == null ? null : EnduranceStepDuration.fromJson(j['duration'] as Json),
        target: j['target'] == null ? null : EnduranceStepTarget.fromJson(j['target'] as Json),
        secondaryTarget: j['secondaryTarget'] == null ? null : EnduranceStepTarget.fromJson(j['secondaryTarget'] as Json),
        notes: j['notes'] as String?,
        swim: j['swim'] == null ? null : EnduranceSwimDetails.fromJson(j['swim'] as Json),
        count: _int(j['count']),
        items: j['items'] == null ? null : jsonList(j['items'], EnduranceWorkoutItem.fromJson),
        skipLastRecovery: j['skipLastRecovery'] as bool?,
      );

  Json toJson() => {
        'type': type,
        'id': id,
        'kind': kind,
        'duration': duration?.toJson(),
        'target': target?.toJson(),
        'secondaryTarget': secondaryTarget?.toJson(),
        'notes': notes,
        'swim': swim?.toJson(),
        'count': count,
        'items': items?.map((i) => i.toJson()).toList(),
        'skipLastRecovery': skipLastRecovery,
      };
}

class EnduranceWorkoutStructure {
  EnduranceWorkoutStructure({this.sport = 'run', this.variant = 'none', this.poolLengthMeters, List<EnduranceWorkoutItem>? items})
      : items = items ?? [];

  String sport, variant;
  double? poolLengthMeters;
  List<EnduranceWorkoutItem> items;

  EnduranceWorkoutStructure clone() => EnduranceWorkoutStructure(
      sport: sport, variant: variant, poolLengthMeters: poolLengthMeters, items: items.map((i) => i.clone()).toList());

  factory EnduranceWorkoutStructure.fromJson(Json j) => EnduranceWorkoutStructure(
        sport: j['sport'] as String? ?? 'run',
        variant: j['variant'] as String? ?? 'none',
        poolLengthMeters: jsonDouble(j['poolLengthMeters']),
        items: jsonList(j['items'], EnduranceWorkoutItem.fromJson),
      );

  Json toJson() => {
        'sport': sport,
        'variant': variant,
        'poolLengthMeters': poolLengthMeters,
        'items': items.map((i) => i.toJson()).toList(),
      };
}

class EnduranceProfileBar {
  const EnduranceProfileBar(this.seconds, this.intensity, this.zone);
  final int seconds;
  final double intensity;
  final int zone;

  factory EnduranceProfileBar.fromJson(Json j) =>
      EnduranceProfileBar(_int(j['seconds']) ?? 0, jsonDouble(j['intensity']) ?? 0, _int(j['zone']) ?? 1);
}

List<EnduranceProfileBar> _profile(Object? v) => jsonList(v, EnduranceProfileBar.fromJson);

class EnduranceZones {
  const EnduranceZones(this.power, this.heartRate, this.pace, this.css);
  final List<double> power, heartRate, pace, css;

  factory EnduranceZones.fromJson(Json j) =>
      EnduranceZones(_doubles(j['power']), _doubles(j['heartRate']), _doubles(j['pace']), _doubles(j['css']));
  Json toJson() => {'power': power, 'heartRate': heartRate, 'pace': pace, 'css': css};
}

class EnduranceThresholds {
  const EnduranceThresholds({
    required this.id,
    required this.ownerId,
    required this.sport,
    required this.effectiveFrom,
    this.maxHeartRate,
    this.restingHeartRate,
    this.thresholdHeartRate,
    this.thresholdSpeed,
    this.criticalSwimSpeed,
    this.ftp,
    required this.zones,
    required this.source,
    required this.createdAt,
  });

  final String id, ownerId, sport, source;
  final DateTime effectiveFrom, createdAt;
  final int? maxHeartRate, restingHeartRate, thresholdHeartRate, ftp;
  final double? thresholdSpeed, criticalSwimSpeed;
  final EnduranceZones zones;

  factory EnduranceThresholds.fromJson(Json j) => EnduranceThresholds(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        sport: j['sport'] as String,
        effectiveFrom: _date(j['effectiveFrom']),
        maxHeartRate: _int(j['maxHeartRate']),
        restingHeartRate: _int(j['restingHeartRate']),
        thresholdHeartRate: _int(j['thresholdHeartRate']),
        thresholdSpeed: jsonDouble(j['thresholdSpeed']),
        criticalSwimSpeed: jsonDouble(j['criticalSwimSpeed']),
        ftp: _int(j['ftp']),
        zones: EnduranceZones.fromJson(j['zones'] as Json),
        source: j['source'] as String? ?? '',
        createdAt: parseInstant(j['createdAt']),
      );
}

class CreateEnduranceThresholdsRequest {
  const CreateEnduranceThresholdsRequest({
    this.ownerId,
    required this.sport,
    required this.effectiveFrom,
    this.maxHeartRate,
    this.restingHeartRate,
    this.thresholdHeartRate,
    this.thresholdSpeed,
    this.criticalSwimSpeed,
    this.ftp,
    this.zones,
    this.source,
  });

  final String? ownerId, source;
  final String sport;
  final DateTime effectiveFrom;
  final int? maxHeartRate, restingHeartRate, thresholdHeartRate, ftp;
  final double? thresholdSpeed, criticalSwimSpeed;
  final EnduranceZones? zones;

  Json toJson() => {
        'ownerId': ownerId,
        'sport': sport,
        'effectiveFrom': formatDateOnly(effectiveFrom),
        'maxHeartRate': maxHeartRate,
        'restingHeartRate': restingHeartRate,
        'thresholdHeartRate': thresholdHeartRate,
        'thresholdSpeed': thresholdSpeed,
        'criticalSwimSpeed': criticalSwimSpeed,
        'ftp': ftp,
        'zones': zones?.toJson(),
        'source': source,
      };
}

class EnduranceTemplateSummary {
  const EnduranceTemplateSummary({
    required this.id,
    required this.ownerId,
    this.folderId,
    required this.name,
    required this.sport,
    required this.variant,
    this.tags = const [],
    required this.estimatedDurationSeconds,
    required this.estimatedDistanceMeters,
    required this.estimatedLoad,
    required this.isGlobal,
    this.profile = const [],
  });

  final String id, ownerId, name, sport, variant;
  final String? folderId;
  final List<String> tags;
  final int estimatedDurationSeconds, estimatedDistanceMeters;
  final double estimatedLoad;
  final bool isGlobal;
  final List<EnduranceProfileBar> profile;

  factory EnduranceTemplateSummary.fromJson(Json j) => EnduranceTemplateSummary(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        folderId: j['folderId'] as String?,
        name: j['name'] as String,
        sport: j['sport'] as String,
        variant: j['variant'] as String? ?? 'none',
        tags: jsonStrings(j['tags']) ?? const [],
        estimatedDurationSeconds: _int(j['estimatedDurationSeconds']) ?? 0,
        estimatedDistanceMeters: _int(j['estimatedDistanceMeters']) ?? 0,
        estimatedLoad: jsonDouble(j['estimatedLoad']) ?? 0,
        isGlobal: j['isGlobal'] as bool? ?? false,
        profile: _profile(j['profile']),
      );
}

class EnduranceTemplate {
  const EnduranceTemplate({
    required this.id,
    required this.ownerId,
    this.folderId,
    required this.name,
    this.description,
    required this.sport,
    required this.variant,
    this.tags = const [],
    required this.structure,
    required this.estimatedDurationSeconds,
    required this.estimatedDistanceMeters,
    required this.estimatedLoad,
    required this.isGlobal,
    required this.version,
    this.profile = const [],
  });

  final String id, ownerId, name, sport, variant;
  final String? folderId, description;
  final List<String> tags;
  final EnduranceWorkoutStructure structure;
  final int estimatedDurationSeconds, estimatedDistanceMeters, version;
  final double estimatedLoad;
  final bool isGlobal;
  final List<EnduranceProfileBar> profile;

  factory EnduranceTemplate.fromJson(Json j) => EnduranceTemplate(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        folderId: j['folderId'] as String?,
        name: j['name'] as String,
        description: j['description'] as String?,
        sport: j['sport'] as String,
        variant: j['variant'] as String? ?? 'none',
        tags: jsonStrings(j['tags']) ?? const [],
        structure: EnduranceWorkoutStructure.fromJson(j['structure'] as Json),
        estimatedDurationSeconds: _int(j['estimatedDurationSeconds']) ?? 0,
        estimatedDistanceMeters: _int(j['estimatedDistanceMeters']) ?? 0,
        estimatedLoad: jsonDouble(j['estimatedLoad']) ?? 0,
        isGlobal: j['isGlobal'] as bool? ?? false,
        version: _int(j['version']) ?? 1,
        profile: _profile(j['profile']),
      );
}

class EnduranceTemplatePage {
  const EnduranceTemplatePage(this.items, this.total, this.page, this.pageSize);
  final List<EnduranceTemplateSummary> items;
  final int total, page, pageSize;

  factory EnduranceTemplatePage.fromJson(Json j) => EnduranceTemplatePage(jsonList(j['items'], EnduranceTemplateSummary.fromJson),
      _int(j['total']) ?? 0, _int(j['page']) ?? 1, _int(j['pageSize']) ?? 50);
}

class SaveEnduranceTemplateRequest {
  const SaveEnduranceTemplateRequest({this.folderId, required this.name, this.description, this.tags, required this.structure, this.expectedVersion});
  final String? folderId, description;
  final String name;
  final List<String>? tags;
  final EnduranceWorkoutStructure structure;
  final int? expectedVersion;

  Json toJson() => {
        'folderId': folderId,
        'name': name,
        'description': description,
        'tags': tags,
        'structure': structure.toJson(),
        'expectedVersion': expectedVersion,
      };
}

class CreateScheduledWorkoutRequest {
  const CreateScheduledWorkoutRequest({
    this.ownerId,
    required this.date,
    this.templateId,
    this.name,
    this.description,
    this.sport,
    this.variant,
    this.structure,
    this.targetDurationSeconds,
    this.targetDistanceMeters,
    this.targetLoad,
    this.plannedStartTime,
  });

  final String? ownerId, templateId, name, description, sport, variant;
  final DateTime date;
  final EnduranceWorkoutStructure? structure;
  final int? targetDurationSeconds, targetDistanceMeters;
  final double? targetLoad;

  /// `TimeOnly`: "HH:mm:ss".
  final String? plannedStartTime;

  Json toJson() => {
        'ownerId': ownerId,
        'date': formatDateOnly(date),
        'templateId': templateId,
        'name': name,
        'description': description,
        'sport': sport,
        'variant': variant,
        'structure': structure?.toJson(),
        'targetDurationSeconds': targetDurationSeconds,
        'targetDistanceMeters': targetDistanceMeters,
        'targetLoad': targetLoad,
        'plannedStartTime': plannedStartTime,
      };
}

class UpdateScheduledWorkoutRequest {
  const UpdateScheduledWorkoutRequest({
    required this.expectedVersion,
    required this.name,
    this.description,
    this.sport,
    this.variant,
    this.structure,
    this.targetDurationSeconds,
    this.targetDistanceMeters,
    this.targetLoad,
    this.plannedStartTime,
  });

  final int expectedVersion;
  final String name;
  final String? description, sport, variant, plannedStartTime;
  final EnduranceWorkoutStructure? structure;
  final int? targetDurationSeconds, targetDistanceMeters;
  final double? targetLoad;

  Json toJson() => {
        'expectedVersion': expectedVersion,
        'name': name,
        'description': description,
        'sport': sport,
        'variant': variant,
        'structure': structure?.toJson(),
        'targetDurationSeconds': targetDurationSeconds,
        'targetDistanceMeters': targetDistanceMeters,
        'targetLoad': targetLoad,
        'plannedStartTime': plannedStartTime,
      };
}

/// Status: planned, completed, skipped ou missed (planejado com data passada).
class ScheduledWorkoutSummary {
  const ScheduledWorkoutSummary({
    required this.id,
    required this.ownerId,
    required this.date,
    required this.orderInDay,
    required this.sport,
    required this.variant,
    required this.name,
    required this.status,
    this.estimatedDurationSeconds,
    this.estimatedDistanceMeters,
    this.estimatedLoad,
    this.completedActivityId,
    required this.version,
    this.profile = const [],
    this.generatedByAi = false,
  });

  final String id, ownerId, sport, variant, name, status;
  final DateTime date;
  final int orderInDay, version;
  final int? estimatedDurationSeconds, estimatedDistanceMeters;
  final double? estimatedLoad;
  final String? completedActivityId;
  final List<EnduranceProfileBar> profile;
  final bool generatedByAi;

  factory ScheduledWorkoutSummary.fromJson(Json j) => ScheduledWorkoutSummary(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        date: _date(j['date']),
        orderInDay: _int(j['orderInDay']) ?? 0,
        sport: j['sport'] as String,
        variant: j['variant'] as String? ?? 'none',
        name: j['name'] as String,
        status: j['status'] as String,
        estimatedDurationSeconds: _int(j['estimatedDurationSeconds']),
        estimatedDistanceMeters: _int(j['estimatedDistanceMeters']),
        estimatedLoad: jsonDouble(j['estimatedLoad']),
        completedActivityId: j['completedActivityId'] as String?,
        version: _int(j['version']) ?? 1,
        profile: _profile(j['profile']),
        generatedByAi: j['generatedByAi'] as bool? ?? false,
      );
}

/// Treino no relógio (só para o dono). [status]: nulo, pending, sent, failed, deleting.
class EnduranceWatch {
  const EnduranceWatch(this.connected, this.sendEnabled, this.status, this.error, this.inWindow);
  final bool connected, sendEnabled, inWindow;
  final String? status, error;

  factory EnduranceWatch.fromJson(Json j) => EnduranceWatch(j['connected'] as bool? ?? false, j['sendEnabled'] as bool? ?? false,
      j['status'] as String?, j['error'] as String?, j['inWindow'] as bool? ?? false);
}

class ScheduledWorkout {
  const ScheduledWorkout({
    required this.id,
    required this.ownerId,
    required this.date,
    this.plannedStartTime,
    required this.orderInDay,
    required this.sport,
    required this.variant,
    required this.name,
    this.description,
    required this.status,
    this.skipReason,
    this.structure,
    this.targetDurationSeconds,
    this.targetDistanceMeters,
    this.targetLoad,
    this.estimatedDurationSeconds,
    this.estimatedDistanceMeters,
    this.estimatedLoad,
    this.completedActivityId,
    this.sourceTemplateId,
    required this.createdById,
    required this.lastModifiedById,
    required this.version,
    this.profile = const [],
    this.activity,
    required this.canEdit,
    this.watch,
  });

  final String id, ownerId, sport, variant, name, status, createdById, lastModifiedById;
  final DateTime date;
  final String? plannedStartTime, description, skipReason, completedActivityId, sourceTemplateId;
  final int orderInDay, version;
  final EnduranceWorkoutStructure? structure;
  final int? targetDurationSeconds, targetDistanceMeters, estimatedDurationSeconds, estimatedDistanceMeters;
  final double? targetLoad, estimatedLoad;
  final List<EnduranceProfileBar> profile;
  final EnduranceActivitySummary? activity;
  final bool canEdit;
  final EnduranceWatch? watch;

  factory ScheduledWorkout.fromJson(Json j) => ScheduledWorkout(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        date: _date(j['date']),
        plannedStartTime: j['plannedStartTime'] as String?,
        orderInDay: _int(j['orderInDay']) ?? 0,
        sport: j['sport'] as String,
        variant: j['variant'] as String? ?? 'none',
        name: j['name'] as String,
        description: j['description'] as String?,
        status: j['status'] as String,
        skipReason: j['skipReason'] as String?,
        structure: j['structure'] == null ? null : EnduranceWorkoutStructure.fromJson(j['structure'] as Json),
        targetDurationSeconds: _int(j['targetDurationSeconds']),
        targetDistanceMeters: _int(j['targetDistanceMeters']),
        targetLoad: jsonDouble(j['targetLoad']),
        estimatedDurationSeconds: _int(j['estimatedDurationSeconds']),
        estimatedDistanceMeters: _int(j['estimatedDistanceMeters']),
        estimatedLoad: jsonDouble(j['estimatedLoad']),
        completedActivityId: j['completedActivityId'] as String?,
        sourceTemplateId: j['sourceTemplateId'] as String?,
        createdById: j['createdById'] as String? ?? '',
        lastModifiedById: j['lastModifiedById'] as String? ?? '',
        version: _int(j['version']) ?? 1,
        profile: _profile(j['profile']),
        activity: j['activity'] == null ? null : EnduranceActivitySummary.fromJson(j['activity'] as Json),
        canEdit: j['canEdit'] as bool? ?? false,
        watch: j['watch'] == null ? null : EnduranceWatch.fromJson(j['watch'] as Json),
      );
}

class EnduranceCalendar {
  const EnduranceCalendar(this.ownerId, this.from, this.to, this.workouts, this.activities, this.canEdit);
  final String ownerId;
  final DateTime from, to;
  final List<ScheduledWorkoutSummary> workouts;
  final List<EnduranceActivitySummary> activities;
  final bool canEdit;

  factory EnduranceCalendar.fromJson(Json j) => EnduranceCalendar(
        j['ownerId'] as String,
        _date(j['from']),
        _date(j['to']),
        jsonList(j['workouts'], ScheduledWorkoutSummary.fromJson),
        jsonList(j['activities'], EnduranceActivitySummary.fromJson),
        j['canEdit'] as bool? ?? false,
      );
}

class EnduranceActivitySummary {
  const EnduranceActivitySummary({
    required this.id,
    required this.ownerId,
    required this.localDate,
    required this.startedAt,
    required this.sport,
    required this.variant,
    required this.name,
    required this.source,
    required this.elapsedSeconds,
    required this.movingSeconds,
    this.distanceMeters,
    this.avgSpeed,
    this.avgHeartRate,
    this.load,
    this.scheduledWorkoutId,
    this.plannedName,
    this.durationCompliance,
  });

  final String id, ownerId, sport, variant, name, source;
  final DateTime localDate;

  /// Já na hora local.
  final DateTime startedAt;
  final int elapsedSeconds, movingSeconds;
  final double? distanceMeters, avgSpeed, load;
  final int? avgHeartRate, durationCompliance;
  final String? scheduledWorkoutId, plannedName;

  factory EnduranceActivitySummary.fromJson(Json j) => EnduranceActivitySummary(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        localDate: _date(j['localDate']),
        startedAt: parseInstant(j['startedAt']),
        sport: j['sport'] as String,
        variant: j['variant'] as String? ?? 'none',
        name: j['name'] as String,
        source: j['source'] as String? ?? '',
        elapsedSeconds: _int(j['elapsedSeconds']) ?? 0,
        movingSeconds: _int(j['movingSeconds']) ?? 0,
        distanceMeters: jsonDouble(j['distanceMeters']),
        avgSpeed: jsonDouble(j['avgSpeed']),
        avgHeartRate: _int(j['avgHeartRate']),
        load: jsonDouble(j['load']),
        scheduledWorkoutId: j['scheduledWorkoutId'] as String?,
        plannedName: j['plannedName'] as String?,
        durationCompliance: _int(j['durationCompliance']),
      );
}

class EnduranceLap {
  const EnduranceLap({
    required this.index,
    required this.startOffsetSeconds,
    required this.elapsedSeconds,
    required this.movingSeconds,
    this.distanceMeters,
    this.avgSpeed,
    this.avgHeartRate,
    this.maxHeartRate,
    this.avgPower,
    this.avgCadence,
    required this.trigger,
    this.workoutStepIndex,
    required this.isRest,
  });

  final int index, startOffsetSeconds, elapsedSeconds, movingSeconds;
  final double? distanceMeters, avgSpeed;
  final int? avgHeartRate, maxHeartRate, avgPower, avgCadence, workoutStepIndex;
  final String trigger;
  final bool isRest;

  factory EnduranceLap.fromJson(Json j) => EnduranceLap(
        index: _int(j['index']) ?? 0,
        startOffsetSeconds: _int(j['startOffsetSeconds']) ?? 0,
        elapsedSeconds: _int(j['elapsedSeconds']) ?? 0,
        movingSeconds: _int(j['movingSeconds']) ?? 0,
        distanceMeters: jsonDouble(j['distanceMeters']),
        avgSpeed: jsonDouble(j['avgSpeed']),
        avgHeartRate: _int(j['avgHeartRate']),
        maxHeartRate: _int(j['maxHeartRate']),
        avgPower: _int(j['avgPower']),
        avgCadence: _int(j['avgCadence']),
        trigger: j['trigger'] as String? ?? '',
        workoutStepIndex: _int(j['workoutStepIndex']),
        isRest: j['isRest'] as bool? ?? false,
      );
}

class EnduranceCompliance {
  const EnduranceCompliance(this.duration, this.distance, this.load);
  final int? duration, distance, load;

  factory EnduranceCompliance.fromJson(Json j) => EnduranceCompliance(_int(j['duration']), _int(j['distance']), _int(j['load']));
}

class EnduranceActivityDetail {
  const EnduranceActivityDetail({
    required this.summary,
    this.deviceName,
    this.elevationGainMeters,
    this.maxHeartRate,
    this.maxSpeed,
    this.avgPower,
    this.maxPower,
    this.normalizedPower,
    this.avgCadence,
    this.calories,
    this.poolLengthMeters,
    this.lengths,
    required this.loadMethod,
    this.intensityFactor,
    this.timeInZones,
    this.rpe,
    this.feel,
    this.notes,
    this.laps = const [],
    this.planned,
    this.compliance,
    this.streamsUrl,
    required this.hasRawFile,
    required this.isOwner,
    required this.canEdit,
    this.steps,
    this.stepsMatched = false,
  });

  final EnduranceActivitySummary summary;
  final String? deviceName, notes, streamsUrl;
  final double? elevationGainMeters, maxSpeed, poolLengthMeters, intensityFactor;
  final int? maxHeartRate, avgPower, maxPower, normalizedPower, avgCadence, calories, lengths, rpe, feel;
  final String loadMethod;
  final List<int>? timeInZones;
  final List<EnduranceLap> laps;
  final ScheduledWorkout? planned;
  final EnduranceCompliance? compliance;
  final bool hasRawFile, isOwner, canEdit;

  /// Etapas do planejado (repetições abertas) com a volta feita em cada uma.
  final List<EnduranceStepResult>? steps;

  /// Falso quando há mais voltas que etapas (volta automática ou manual): sem pareamento.
  final bool stepsMatched;

  factory EnduranceActivityDetail.fromJson(Json j) => EnduranceActivityDetail(
        summary: EnduranceActivitySummary.fromJson(j['summary'] as Json),
        deviceName: j['deviceName'] as String?,
        elevationGainMeters: jsonDouble(j['elevationGainMeters']),
        maxHeartRate: _int(j['maxHeartRate']),
        maxSpeed: jsonDouble(j['maxSpeed']),
        avgPower: _int(j['avgPower']),
        maxPower: _int(j['maxPower']),
        normalizedPower: _int(j['normalizedPower']),
        avgCadence: _int(j['avgCadence']),
        calories: _int(j['calories']),
        poolLengthMeters: jsonDouble(j['poolLengthMeters']),
        lengths: _int(j['lengths']),
        loadMethod: j['loadMethod'] as String? ?? '',
        intensityFactor: jsonDouble(j['intensityFactor']),
        timeInZones: j['timeInZones'] == null ? null : _ints(j['timeInZones']),
        rpe: _int(j['rpe']),
        feel: _int(j['feel']),
        notes: j['notes'] as String?,
        laps: jsonList(j['laps'], EnduranceLap.fromJson),
        planned: j['planned'] == null ? null : ScheduledWorkout.fromJson(j['planned'] as Json),
        compliance: j['compliance'] == null ? null : EnduranceCompliance.fromJson(j['compliance'] as Json),
        streamsUrl: j['streamsUrl'] as String?,
        hasRawFile: j['hasRawFile'] as bool? ?? false,
        isOwner: j['isOwner'] as bool? ?? false,
        canEdit: j['canEdit'] as bool? ?? false,
        steps: j['steps'] == null ? null : jsonList(j['steps'], EnduranceStepResult.fromJson),
        stepsMatched: j['stepsMatched'] as bool? ?? false,
      );
}

/// `StepResultResponse`: etapa planejada e o índice da volta feita nela; nulo = não feita.
class EnduranceStepResult {
  const EnduranceStepResult(this.index, this.step, this.lapIndex);
  final int index;
  final EnduranceWorkoutItem step;
  final int? lapIndex;

  factory EnduranceStepResult.fromJson(Json j) =>
      EnduranceStepResult(j['index'] as int, EnduranceWorkoutItem.fromJson(j['step'] as Json), j['lapIndex'] as int?);
}

class EnduranceActivityPage {
  const EnduranceActivityPage(this.items, this.nextCursor);
  final List<EnduranceActivitySummary> items;
  final String? nextCursor;

  factory EnduranceActivityPage.fromJson(Json j) =>
      EnduranceActivityPage(jsonList(j['items'], EnduranceActivitySummary.fromJson), j['nextCursor'] as String?);
}

class UpdateEnduranceActivityRequest {
  const UpdateEnduranceActivityRequest({this.name, this.rpe, this.feel, this.notes, this.sport});
  final String? name, notes, sport;
  final int? rpe, feel;

  Json toJson() => {'name': name, 'rpe': rpe, 'feel': feel, 'notes': notes, 'sport': sport};
}

/// Treino feito no app. [clientId] fixo por gravação: reenviar não duplica.
class RecordEnduranceActivityRequest {
  const RecordEnduranceActivityRequest({
    required this.clientId,
    this.scheduledWorkoutId,
    required this.sport,
    this.variant,
    this.name,
    required this.startedAt,
    required this.timeZoneOffsetMinutes,
    required this.elapsedSeconds,
    required this.movingSeconds,
    this.distanceMeters,
    this.rpe,
    this.laps = const [],
    this.points = const [],
  });

  final String clientId, sport;
  final String? scheduledWorkoutId, variant, name;

  /// `DateTimeOffset`: vai em ISO-8601 UTC, como o `toISOString()` do APP.
  final DateTime startedAt;
  final int timeZoneOffsetMinutes, elapsedSeconds, movingSeconds;
  final double? distanceMeters;
  final int? rpe;
  final List<RecordedLap> laps;
  final List<TrackPoint> points;

  Json toJson() => {
        'clientId': clientId,
        'scheduledWorkoutId': scheduledWorkoutId,
        'sport': sport,
        'variant': variant,
        'name': name,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'timeZoneOffsetMinutes': timeZoneOffsetMinutes,
        'elapsedSeconds': elapsedSeconds,
        'movingSeconds': movingSeconds,
        'distanceMeters': distanceMeters,
        'rpe': rpe,
        'laps': laps.map((l) => l.toJson()).toList(),
        'points': points.map((p) => p.toJson()).toList(),
      };
}

class RecordedLap {
  const RecordedLap(this.startOffsetSeconds, this.elapsedSeconds, this.workoutStepIndex, this.isRest);
  final int startOffsetSeconds, elapsedSeconds;
  final int? workoutStepIndex;
  final bool isRest;

  Json toJson() => {
        'startOffsetSeconds': startOffsetSeconds,
        'elapsedSeconds': elapsedSeconds,
        'workoutStepIndex': workoutStepIndex,
        'isRest': isRest,
      };
}

/// Ponto do GPS: [t] em segundos desde o início; [resumed] = primeiro ponto depois de retomar
/// (a API não soma a distância até ele).
class TrackPoint {
  const TrackPoint(this.t, this.lat, this.lon, this.alt, this.acc, [this.resumed = false]);
  final int t;
  final double lat, lon;
  final double? alt, acc;
  final bool resumed;

  Json toJson() => {'t': t, 'lat': lat, 'lon': lon, 'alt': alt, 'acc': acc, 'resumed': resumed};
}

/// Treino lido no Health Connect / Apple Saúde (`ImportActivityRequest` da API).
class ImportEnduranceActivityRequest {
  const ImportEnduranceActivityRequest({
    required this.source,
    required this.externalId,
    required this.sport,
    this.variant,
    this.name,
    required this.startedAt,
    required this.timeZoneOffsetMinutes,
    required this.elapsedSeconds,
    this.distanceMeters,
    this.calories,
    this.deviceName,
    this.heartRate = const [],
  });

  /// Mesma versão do consentimento dos relógios (`DeviceIntegrationService.ConsentVersion`).
  static const consentVersion = '2026-11-21';

  final String source, externalId, sport;
  final String? variant, name, deviceName;
  final DateTime startedAt;
  final int timeZoneOffsetMinutes, elapsedSeconds;
  final double? distanceMeters;
  final int? calories;
  final List<HeartRateSample> heartRate;

  Json toJson() => {
        'source': source,
        'externalId': externalId,
        'consentVersion': consentVersion,
        'sport': sport,
        'variant': variant,
        'name': name,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'timeZoneOffsetMinutes': timeZoneOffsetMinutes,
        'elapsedSeconds': elapsedSeconds,
        'distanceMeters': distanceMeters,
        'calories': calories,
        'deviceName': deviceName,
        'heartRate': heartRate.map((h) => {'t': h.t, 'bpm': h.bpm}).toList(),
      };
}

class HeartRateSample {
  const HeartRateSample(this.t, this.bpm);
  final int t, bpm;
}

class EnduranceUploadResult {
  const EnduranceUploadResult(this.activityId, this.duplicate, this.linkedScheduledWorkoutId);
  final String activityId;
  final bool duplicate;
  final String? linkedScheduledWorkoutId;

  factory EnduranceUploadResult.fromJson(Json j) => EnduranceUploadResult(
      j['activityId'] as String, j['duplicate'] as bool? ?? false, j['linkedScheduledWorkoutId'] as String?);
}

/// Séries reduzidas do gráfico (≤ 1000 pontos), formato colunar.
class EnduranceStreams {
  const EnduranceStreams({
    required this.v,
    required this.t,
    required this.hr,
    required this.spd,
    required this.pwr,
    required this.cad,
    required this.alt,
    required this.dist,
    this.lat,
    this.lng,
  });

  final int v;
  final List<int> t;
  final List<double?> hr, spd, pwr, cad, alt, dist;
  final List<double?>? lat, lng;

  factory EnduranceStreams.fromJson(Json j) => EnduranceStreams(
        v: _int(j['v']) ?? 1,
        t: _ints(j['t']),
        hr: _nullableDoubles(j['hr']),
        spd: _nullableDoubles(j['spd']),
        pwr: _nullableDoubles(j['pwr']),
        cad: _nullableDoubles(j['cad']),
        alt: _nullableDoubles(j['alt']),
        dist: _nullableDoubles(j['dist']),
        lat: j['lat'] == null ? null : _nullableDoubles(j['lat']),
        lng: j['lng'] == null ? null : _nullableDoubles(j['lng']),
      );
}

class EnduranceBulkResult {
  const EnduranceBulkResult(this.affected, this.skipped);
  final int affected, skipped;

  factory EnduranceBulkResult.fromJson(Json j) => EnduranceBulkResult(_int(j['affected']) ?? 0, _int(j['skipped']) ?? 0);
}

class EnduranceStructurePreview {
  const EnduranceStructurePreview(
      this.estimatedDurationSeconds, this.estimatedDistanceMeters, this.estimatedLoad, this.isPartial, this.steps, this.profile);
  final int estimatedDurationSeconds, estimatedDistanceMeters, steps;
  final double estimatedLoad;
  final bool isPartial;
  final List<EnduranceProfileBar> profile;

  factory EnduranceStructurePreview.fromJson(Json j) => EnduranceStructurePreview(
        _int(j['estimatedDurationSeconds']) ?? 0,
        _int(j['estimatedDistanceMeters']) ?? 0,
        jsonDouble(j['estimatedLoad']) ?? 0,
        j['isPartial'] as bool? ?? false,
        _int(j['steps']) ?? 0,
        _profile(j['profile']),
      );
}

// ── Relógios ──

class DeviceProviderInfo {
  const DeviceProviderInfo(this.provider, this.name, this.receiveActivities, this.sendWorkouts, this.backfill);
  final String provider, name;
  final bool receiveActivities, sendWorkouts, backfill;

  factory DeviceProviderInfo.fromJson(Json j) => DeviceProviderInfo(j['provider'] as String, j['name'] as String,
      j['receiveActivities'] as bool? ?? false, j['sendWorkouts'] as bool? ?? false, j['backfill'] as bool? ?? false);
}

/// Campos nulos = quem vê é o profissional (só estado e última sincronização).
class DeviceConnectionInfo {
  const DeviceConnectionInfo({
    required this.id,
    required this.provider,
    required this.status,
    this.lastSyncAt,
    this.receiveActivities,
    this.sendWorkouts,
    this.canSendWorkouts,
    this.connectedAt,
    this.lastError,
  });

  final String id, provider, status;
  final DateTime? lastSyncAt, connectedAt;
  final bool? receiveActivities, sendWorkouts, canSendWorkouts;
  final String? lastError;

  factory DeviceConnectionInfo.fromJson(Json j) => DeviceConnectionInfo(
        id: j['id'] as String,
        provider: j['provider'] as String,
        status: j['status'] as String,
        lastSyncAt: parseInstantOrNull(j['lastSyncAt']),
        receiveActivities: j['receiveActivities'] as bool?,
        sendWorkouts: j['sendWorkouts'] as bool?,
        canSendWorkouts: j['canSendWorkouts'] as bool?,
        connectedAt: parseInstantOrNull(j['connectedAt']),
        lastError: j['lastError'] as String?,
      );
}

class DeviceConnectStart {
  const DeviceConnectStart(this.authorizeUrl);
  final String authorizeUrl;

  factory DeviceConnectStart.fromJson(Json j) => DeviceConnectStart(j['authorizeUrl'] as String);
}

class DeviceInboxEvent {
  const DeviceInboxEvent({
    required this.id,
    required this.provider,
    required this.eventType,
    required this.status,
    required this.attempts,
    this.lastError,
    required this.receivedAt,
    this.processedAt,
    required this.nextAttemptAt,
  });

  final String id, provider, eventType, status;
  final int attempts;
  final String? lastError;
  final DateTime receivedAt, nextAttemptAt;
  final DateTime? processedAt;

  factory DeviceInboxEvent.fromJson(Json j) => DeviceInboxEvent(
        id: j['id'] as String,
        provider: j['provider'] as String,
        eventType: j['eventType'] as String,
        status: j['status'] as String,
        attempts: _int(j['attempts']) ?? 0,
        lastError: j['lastError'] as String?,
        receivedAt: parseInstant(j['receivedAt']),
        processedAt: parseInstantOrNull(j['processedAt']),
        nextAttemptAt: parseInstant(j['nextAttemptAt']),
      );
}

class DeviceInboxPage {
  const DeviceInboxPage(this.items, this.total);
  final List<DeviceInboxEvent> items;
  final int total;

  factory DeviceInboxPage.fromJson(Json j) => DeviceInboxPage(jsonList(j['items'], DeviceInboxEvent.fromJson), _int(j['total']) ?? 0);
}

/// `DateOnly` opcional em query/corpo.
String? dateOnlyOrNull(DateTime? d) => _dateOrNull(d);
