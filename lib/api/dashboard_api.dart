import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import 'api_client.dart';
import 'api_result.dart';
import '../training/achievement_models.dart';

export '../training/achievement_models.dart' show Achievement;
import 'schedule_api.dart';
export 'schedule_api.dart' show Appointment;

// Modelos do início (`DashboardModels.cs`, `AchievementModels.cs`) e, no fim, só os campos
// que os painéis do início leem de outras APIs (agenda, vínculos, dieta, progresso). As
// fases dessas telas trazem os modelos completos; aí estes leitores passam a usar os delas.

double _d(Object? v) => (v as num).toDouble();
double? _dn(Object? v) => (v as num?)?.toDouble();
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) =>
    [for (final i in (v as List?) ?? const []) f(i as Map<String, dynamic>)];

/// `Dashboard`: a seção do papel vem preenchida; admin e gestor recebem todas nulas.
class Dashboard {
  const Dashboard({required this.role, this.student, this.trainer, this.nutritionist, this.nextEndurance});

  factory Dashboard.fromJson(Map<String, dynamic> j) => Dashboard(
        role: j['role'] as String,
        student: j['student'] == null ? null : StudentDashboard.fromJson(j['student'] as Map<String, dynamic>),
        trainer: j['trainer'] == null ? null : TrainerDashboard.fromJson(j['trainer'] as Map<String, dynamic>),
        nutritionist: j['nutritionist'] == null
            ? null
            : NutritionistDashboard.fromJson(j['nutritionist'] as Map<String, dynamic>),
        nextEndurance: j['nextEndurance'] == null
            ? null
            : NextEnduranceWorkout.fromJson(j['nextEndurance'] as Map<String, dynamic>),
      );

  final String role;
  final StudentDashboard? student;
  final TrainerDashboard? trainer;
  final NutritionistDashboard? nutritionist;
  final NextEnduranceWorkout? nextEndurance;
}

/// `NextEnduranceWorkout`: o primeiro endurance de hoje ainda por fazer, para qualquer papel.
/// Feito ou pulado, a API manda o seguinte do dia; sem pendente, vem nulo.
class NextEnduranceWorkout {
  const NextEnduranceWorkout({
    required this.id,
    required this.name,
    required this.sport,
    this.plannedStartTime,
    this.estimatedDurationSeconds,
    this.estimatedDistanceMeters,
    required this.position,
    required this.totalToday,
    required this.hasStructure,
  });

  factory NextEnduranceWorkout.fromJson(Map<String, dynamic> j) => NextEnduranceWorkout(
        id: j['id'] as String,
        name: j['name'] as String,
        sport: j['sport'] as String,
        plannedStartTime: (j['plannedStartTime'] as String?)?.substring(0, 5), // "HH:mm:ss" → "HH:mm"
        estimatedDurationSeconds: j['estimatedDurationSeconds'] as int?,
        estimatedDistanceMeters: j['estimatedDistanceMeters'] as int?,
        position: j['position'] as int,
        totalToday: j['totalToday'] as int,
        hasStructure: j['hasStructure'] as bool? ?? false,
      );

  final String id, name, sport;
  final String? plannedStartTime;
  final int? estimatedDurationSeconds, estimatedDistanceMeters;
  final int position, totalToday;
  final bool hasStructure;
}

class TrainingDay {
  const TrainingDay(this.date, this.trained);
  final DateTime date;
  final bool trained;
}

class NextRoutine {
  const NextRoutine({required this.routineId, required this.routineName, required this.planName, required this.isFirstEver});
  final String routineId, routineName, planName;
  final bool isFirstEver;
}

class StudentDashboard {
  const StudentDashboard({
    required this.week,
    required this.trainedThisWeek,
    this.next,
    this.lastWorkoutAt,
    this.workoutsPerWeek = 0,
    this.weeksOnTarget = 0,
    this.recentDays = const [],
  });

  factory StudentDashboard.fromJson(Map<String, dynamic> j) => StudentDashboard(
        week: _list(j['week'], (w) => TrainingDay(parseDateOnly(w['date'])!, w['trained'] as bool)),
        trainedThisWeek: j['trainedThisWeek'] as int,
        next: j['next'] == null
            ? null
            : (() {
                final n = j['next'] as Map<String, dynamic>;
                return NextRoutine(
                  routineId: n['routineId'] as String,
                  routineName: n['routineName'] as String,
                  planName: n['planName'] as String,
                  isFirstEver: n['isFirstEver'] as bool,
                );
              })(),
        lastWorkoutAt: parseInstantOrNull(j['lastWorkoutAt']),
        workoutsPerWeek: j['workoutsPerWeek'] as int? ?? 0,
        weeksOnTarget: j['weeksOnTarget'] as int? ?? 0,
        recentDays: [for (final d in (j['recentDays'] as List?) ?? const []) parseDateOnly(d)!],
      );

  final List<TrainingDay> week;
  final int trainedThisWeek, workoutsPerWeek, weeksOnTarget;
  final NextRoutine? next;
  final DateTime? lastWorkoutAt;
  final List<DateTime> recentDays;
}

class DailyCount {
  const DailyCount(this.date, this.count);
  factory DailyCount.fromJson(Map<String, dynamic> j) => DailyCount(parseDateOnly(j['date'])!, j['count'] as int);
  final DateTime date;
  final int count;
}

class StudentActivity {
  const StudentActivity({
    required this.studentId,
    required this.studentName,
    required this.routineName,
    required this.endedAt,
    required this.exercises,
    required this.sets,
    required this.volume,
    this.perceivedEffort,
    this.records = const [],
    this.observation,
  });

  factory StudentActivity.fromJson(Map<String, dynamic> j) => StudentActivity(
        studentId: j['studentId'] as String,
        studentName: j['studentName'] as String,
        routineName: j['routineName'] as String,
        endedAt: parseInstant(j['endedAt']),
        exercises: j['exercises'] as int,
        sets: j['sets'] as int,
        volume: _d(j['volume']),
        perceivedEffort: j['perceivedEffort'] as int?,
        records: [for (final r in (j['records'] as List?) ?? const []) r as String],
        observation: j['observation'] as String?,
      );

  final String studentId, studentName, routineName;
  final DateTime endedAt;
  final int exercises, sets;
  final double volume;
  final int? perceivedEffort;
  final List<String> records;
  final String? observation;
}

class TrainerDashboard {
  const TrainerDashboard({
    required this.activeStudents,
    required this.sessionsThisWeek,
    this.dailySessions = const [],
    this.recentActivity = const [],
  });

  factory TrainerDashboard.fromJson(Map<String, dynamic> j) => TrainerDashboard(
        activeStudents: j['activeStudents'] as int,
        sessionsThisWeek: j['sessionsThisWeek'] as int,
        dailySessions: _list(j['dailySessions'], DailyCount.fromJson),
        recentActivity: _list(j['recentActivity'], StudentActivity.fromJson),
      );

  final int activeStudents, sessionsThisWeek;
  final List<DailyCount> dailySessions;
  final List<StudentActivity> recentActivity;
}

class PatientAlert {
  const PatientAlert(this.patientId, this.name, this.kind, this.value);
  factory PatientAlert.fromJson(Map<String, dynamic> j) =>
      PatientAlert(j['patientId'] as String, j['name'] as String, j['kind'] as String, j['value'] as int?);
  final String patientId, name, kind;
  final int? value;
}

class KcalBuckets {
  const KcalBuckets(this.onTarget, this.above, this.below, this.noLog);
  final int onTarget, above, below, noLog;
}

class WeightChange {
  const WeightChange(this.patientId, this.name, this.deltaKg);
  final String patientId, name;
  final double deltaKg;
}

class NutritionistDashboard {
  const NutritionistDashboard({
    required this.patients,
    required this.loggedToday,
    required this.loggedYesterday,
    required this.withoutLog,
    this.onTargetPercent,
    required this.alerts,
    required this.dailyMeals,
    required this.kcal,
    required this.weights,
  });

  factory NutritionistDashboard.fromJson(Map<String, dynamic> j) {
    final k = j['kcal'] as Map<String, dynamic>;
    return NutritionistDashboard(
      patients: j['patients'] as int,
      loggedToday: j['loggedToday'] as int,
      loggedYesterday: j['loggedYesterday'] as int,
      withoutLog: j['withoutLog'] as int,
      onTargetPercent: j['onTargetPercent'] as int?,
      alerts: _list(j['alerts'], PatientAlert.fromJson),
      dailyMeals: _list(j['dailyMeals'], DailyCount.fromJson),
      kcal: KcalBuckets(k['onTarget'] as int, k['above'] as int, k['below'] as int, k['noLog'] as int),
      weights: _list(j['weights'], (w) => WeightChange(w['patientId'] as String, w['name'] as String, _d(w['deltaKg']))),
    );
  }

  final int patients, loggedToday, loggedYesterday, withoutLog;
  final int? onTargetPercent;
  final List<PatientAlert> alerts;
  final List<DailyCount> dailyMeals;
  final KcalBuckets kcal;
  final List<WeightChange> weights;
}

// ───────────── Leitores de outras APIs, só com o que o início usa ─────────────

/// `MyTrainer` (vínculos): o card do personal no início do aluno.
class MyTrainer {
  const MyTrainer({required this.name, this.whatsappForLink, this.avatarUrl, required this.linkedSince});

  factory MyTrainer.fromJson(Map<String, dynamic> j) => MyTrainer(
        name: j['name'] as String,
        whatsappForLink: j['whatsappForLink'] as String?,
        avatarUrl: j['avatarUrl'] as String?,
        linkedSince: parseInstant(j['linkedSince']),
      );

  final String name;
  final String? whatsappForLink, avatarUrl;
  final DateTime linkedSince;

  /// `wa.me` abre o app instalado ou o WhatsApp Web.
  String? get whatsappUrl => whatsappForLink == null ? null : 'https://wa.me/$whatsappForLink';
}

class WeeklyAdherence {
  const WeeklyAdherence(this.done, this.target);
  final int done, target;
}

class SelfAssessmentAlert {
  const SelfAssessmentAlert(this.kind, this.text, this.bad);
  final String kind, text;
  final bool bad;
}

/// `StudentRosterItem` (`/api/trainer/students`).
class StudentRosterItem {
  const StudentRosterItem({
    required this.studentId,
    required this.name,
    this.email = '',
    this.objetivo,
    this.planName,
    this.hasNutritionist = false,
    this.linkId,
    this.linkKind = 'aluno',
    this.lastWorkoutAt,
    this.weeks = const [],
    this.planId,
    this.planUpdatedAt,
    this.workoutsPerWeek = 0,
    this.lastAssessmentAt,
    this.whatsapp,
    this.selfAssessmentAlerts = const [],
    this.missingBirthDate = false,
    this.atendimento,
  });

  factory StudentRosterItem.fromJson(Map<String, dynamic> j) => StudentRosterItem(
        studentId: j['studentId'] as String,
        name: j['name'] as String,
        email: j['email'] as String? ?? '',
        objetivo: j['objetivo'] as String?,
        planName: j['planName'] as String?,
        hasNutritionist: j['hasNutritionist'] as bool? ?? false,
        linkId: j['linkId'] as String?,
        linkKind: j['linkKind'] as String? ?? 'aluno',
        lastWorkoutAt: parseInstantOrNull(j['lastWorkoutAt']),
        weeks: _list(j['weeks'], (w) => WeeklyAdherence(w['done'] as int, w['target'] as int)),
        planId: j['planId'] as String?,
        planUpdatedAt: parseInstantOrNull(j['planUpdatedAt']),
        workoutsPerWeek: j['workoutsPerWeek'] as int? ?? 0,
        lastAssessmentAt: parseInstantOrNull(j['lastAssessmentAt']),
        whatsapp: j['whatsapp'] as String?,
        selfAssessmentAlerts: _list(j['selfAssessmentAlerts'],
            (a) => SelfAssessmentAlert(a['kind'] as String, a['text'] as String, a['bad'] as bool)),
        missingBirthDate: j['missingBirthDate'] as bool? ?? false,
        atendimento: j['atendimento'] as String?,
      );

  /// O mesmo aluno com outro atendimento (a lista troca só o campo depois de gravar).
  StudentRosterItem withAtendimento(String? value) => StudentRosterItem(
        studentId: studentId,
        name: name,
        email: email,
        objetivo: objetivo,
        planName: planName,
        hasNutritionist: hasNutritionist,
        linkId: linkId,
        linkKind: linkKind,
        lastWorkoutAt: lastWorkoutAt,
        weeks: weeks,
        planId: planId,
        planUpdatedAt: planUpdatedAt,
        workoutsPerWeek: workoutsPerWeek,
        lastAssessmentAt: lastAssessmentAt,
        whatsapp: whatsapp,
        selfAssessmentAlerts: selfAssessmentAlerts,
        missingBirthDate: missingBirthDate,
        atendimento: value,
      );

  final String studentId, name, email, linkKind;
  final String? objetivo, planName, linkId;
  final bool hasNutritionist;
  final DateTime? lastWorkoutAt, planUpdatedAt, lastAssessmentAt;
  final List<WeeklyAdherence> weeks;
  final String? planId, whatsapp;
  final int workoutsPerWeek;
  final List<SelfAssessmentAlert> selfAssessmentAlerts;
  final bool missingBirthDate;

  /// "Presencial", "Online", "Hibrido" ou nulo (sem marcar), do vínculo (PROMPT 13).
  final String? atendimento;
}

/// Convite pendente do personal: vínculo do app ou cadastro assistido.
class PendingInvite {
  const PendingInvite(this.name, this.detail);
  final String name, detail;
}

/// Dieta de hoje do aluno: metas e o que já foi registrado.
class DietToday {
  const DietToday({
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.mealCount,
  });

  final double calories, protein, carbohydrates, fat;
  final int mealCount;
}

class MealLogLite {
  const MealLogLite(this.mealSortOrder, this.calories, this.protein, this.carbohydrates, this.fat);
  final int mealSortOrder;
  final double calories, protein, carbohydrates, fat;
}

class BodyMetricLite {
  const BodyMetricLite(this.measuredAt, this.weight, this.bodyFatTape);
  final DateTime measuredAt;
  final double? weight, bodyFatTape;
}
/// Chamadas do início, cada uma no caminho e com a mensagem da API de origem no APP.
class DashboardApi {
  const DashboardApi(this._api);
  final ApiClient _api;

  Future<ApiResult<Dashboard>> getDashboard() =>
      _api.call('GET', 'api/dashboard', parse: (d) => Dashboard.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<List<Achievement>>> getAchievements() =>
      _api.call('GET', 'api/achievements', parse: (d) => _list(d, Achievement.fromJson));

  /// `ScheduleApi.GetAsync`: datas no formato "O" (com o deslocamento).
  Future<ApiResult<List<Appointment>>> schedule(DateTime from, DateTime to) => _api.call(
      'GET',
      'api/agenda?from=${Uri.encodeQueryComponent(offsetIso(from))}&to=${Uri.encodeQueryComponent(offsetIso(to))}',
      parse: (d) => _list((d as Map<String, dynamic>)['appointments'], Appointment.fromJson));

  Future<ApiResult<MyTrainer>> myTrainer() => _api.call('GET', 'api/trainer-student-links/meu-personal',
      parse: (d) => MyTrainer.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<List<StudentRosterItem>>> studentRoster() =>
      _api.call('GET', 'api/trainer/students', parse: (d) => _list(d, StudentRosterItem.fromJson));

  /// Vínculos do app ainda pendentes (`ListTrainerStudentAsync`).
  Future<ApiResult<List<PendingInvite>>> pendingLinks() => _api.call('GET', 'api/trainer-student-links',
      parse: (d) => [
            for (final l in d as List)
              if (l['status'] == 'pending')
                PendingInvite(l['studentName'] as String,
                    l['awaitingMyResponse'] == true ? 'enviou um convite' : 'no app · aguardando resposta'),
          ]);

  /// Cadastros assistidos pendentes (`ListAssistedStudentRegistrationsAsync`).
  Future<ApiResult<List<PendingInvite>>> pendingAssisted() => _api.call('GET', 'api/invitations/students',
      parse: (d) => [
            for (final a in d as List)
              if (a['status'] == 'pending')
                PendingInvite(a['name'] as String,
                    '${(a['channel'] ?? 'email') == 'whatsapp' ? 'WhatsApp' : 'E-mail'} · aguardando validação'),
          ]);

  Future<ApiResult<List<BodyMetricLite>>> bodyMetrics() => _api.call('GET', 'api/body-metrics',
      parse: (d) => _list(d,
          (m) => BodyMetricLite(parseInstant(m['measuredAt']), _dn(m['weight']), _dn(m['bodyFatTape']))));

  /// Quantas avaliações o aluno tem (`AssessmentApi.ListAsync`).
  Future<ApiResult<int>> assessmentCount() =>
      _api.call('GET', 'api/avaliacoes', parse: (d) => (d as List).length);

  /// `true` = há autoavaliação pela metade.
  Future<ApiResult<bool>> hasSelfDraft() =>
      _api.call('GET', 'api/avaliacoes/autoavaliacao', parse: (d) => d != null, allowNull: true);

  Future<ApiResult<DietToday>> currentDiet() => _api.call('GET', 'api/diets/current', parse: (d) {
        final c = (d as Map<String, dynamic>)['content'] as Map<String, dynamic>;
        return DietToday(
          calories: _d(c['calories']),
          protein: _d(c['protein']),
          carbohydrates: _d(c['carbohydrates']),
          fat: _d(c['fat']),
          mealCount: ((c['meals'] as List?) ?? const []).length,
        );
      });

  Future<ApiResult<List<MealLogLite>>> mealLogs(DateTime day) {
    final date = formatDateOnly(day);
    return _api.call('GET', 'api/diets/logs?from=$date&to=$date',
        parse: (d) => _list(
            d,
            (l) => MealLogLite(l['mealSortOrder'] as int, _d(l['calories']), _d(l['protein']),
                _d(l['carbohydrates']), _d(l['fat']))));
  }
}
