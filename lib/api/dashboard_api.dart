import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import 'api_client.dart';
import 'api_result.dart';

// Modelos do início (`DashboardModels.cs`, `AchievementModels.cs`) e, no fim, só os campos
// que os painéis do início leem de outras APIs (agenda, vínculos, dieta, progresso). As
// fases dessas telas trazem os modelos completos; aí estes leitores passam a usar os delas.

double _d(Object? v) => (v as num).toDouble();
double? _dn(Object? v) => (v as num?)?.toDouble();
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) =>
    [for (final i in (v as List?) ?? const []) f(i as Map<String, dynamic>)];

/// `Dashboard`: a seção do papel vem preenchida; admin e gestor recebem todas nulas.
class Dashboard {
  const Dashboard({required this.role, this.student, this.trainer, this.nutritionist});

  factory Dashboard.fromJson(Map<String, dynamic> j) => Dashboard(
        role: j['role'] as String,
        student: j['student'] == null ? null : StudentDashboard.fromJson(j['student'] as Map<String, dynamic>),
        trainer: j['trainer'] == null ? null : TrainerDashboard.fromJson(j['trainer'] as Map<String, dynamic>),
        nutritionist: j['nutritionist'] == null
            ? null
            : NutritionistDashboard.fromJson(j['nutritionist'] as Map<String, dynamic>),
      );

  final String role;
  final StudentDashboard? student;
  final TrainerDashboard? trainer;
  final NutritionistDashboard? nutritionist;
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

/// `Achievement`: cada conquista é uma anilha de [weightKg].
class Achievement {
  const Achievement({
    required this.code,
    required this.title,
    required this.description,
    required this.current,
    required this.target,
    required this.unit,
    required this.unlocked,
    this.unlockedAt,
    this.weightKg = 0,
  });

  factory Achievement.fromJson(Map<String, dynamic> j) => Achievement(
        code: j['code'] as String,
        title: j['title'] as String,
        description: j['description'] as String,
        current: _d(j['current']),
        target: _d(j['target']),
        unit: j['unit'] as String? ?? '',
        unlocked: j['unlocked'] as bool,
        unlockedAt: parseInstantOrNull(j['unlockedAt']),
        weightKg: _dn(j['weightKg']) ?? 0,
      );

  final String code, title, description, unit;
  final double current, target, weightKg;
  final bool unlocked;
  final DateTime? unlockedAt;

  /// Fração da meta já cumprida, de 0 a 1.
  double get progress => unlocked ? 1 : target <= 0 ? 0 : (current / target).clamp(0, 1).toDouble();
}

// ───────────── Leitores de outras APIs, só com o que o início usa ─────────────

/// `Appointment` da agenda (F6): o necessário para "hoje" e a grade da semana.
class Appointment {
  const Appointment({required this.studentName, required this.status, required this.startsAt, this.notes});

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        studentName: j['studentName'] as String,
        status: j['status'] as String,
        startsAt: parseInstant(j['startsAt']),
        notes: j['notes'] as String?,
      );

  final String studentName, status;
  final String? notes;

  /// Já na hora local (`LocalStart`).
  final DateTime startsAt;

  DateTime get day => DateTime(startsAt.year, startsAt.month, startsAt.day);
  bool get isOpen => status == 'proposed' || status == 'confirmed';
}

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
    this.lastWorkoutAt,
    this.weeks = const [],
    this.planId,
    this.planUpdatedAt,
    this.workoutsPerWeek = 0,
    this.lastAssessmentAt,
    this.whatsapp,
    this.selfAssessmentAlerts = const [],
    this.missingBirthDate = false,
  });

  factory StudentRosterItem.fromJson(Map<String, dynamic> j) => StudentRosterItem(
        studentId: j['studentId'] as String,
        name: j['name'] as String,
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
      );

  final String studentId, name;
  final DateTime? lastWorkoutAt, planUpdatedAt, lastAssessmentAt;
  final List<WeeklyAdherence> weeks;
  final String? planId, whatsapp;
  final int workoutsPerWeek;
  final List<SelfAssessmentAlert> selfAssessmentAlerts;
  final bool missingBirthDate;
}

/// Limites dos alertas das `ProfessionalPreferences` (com os padrões do record).
class AlertLimits {
  const AlertLimits({
    this.inactiveDays = 7,
    this.neverTrainedDays = 3,
    this.planStaleDays = 42,
    this.assessmentDays = 90,
    this.lowAdherencePercent = 50,
  });

  factory AlertLimits.fromJson(Map<String, dynamic> j) => AlertLimits(
        inactiveDays: j['alertInactiveDays'] as int? ?? 7,
        neverTrainedDays: j['alertNeverTrainedDays'] as int? ?? 3,
        planStaleDays: j['alertPlanStaleDays'] as int? ?? 42,
        assessmentDays: j['alertAssessmentDays'] as int? ?? 90,
        lowAdherencePercent: j['alertLowAdherencePercent'] as int? ?? 50,
      );

  final int inactiveDays, neverTrainedDays, planStaleDays, assessmentDays, lowAdherencePercent;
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

String _offsetIso(DateTime local) {
  String two(int v) => v.toString().padLeft(2, '0');
  final o = local.timeZoneOffset;
  final sign = o.isNegative ? '-' : '+';
  final m = o.inMinutes.abs();
  final frac = (local.millisecond * 10000 + local.microsecond * 10).toString().padLeft(7, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}'
      'T${two(local.hour)}:${two(local.minute)}:${two(local.second)}.$frac$sign${two(m ~/ 60)}:${two(m % 60)}';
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
      'api/agenda?from=${Uri.encodeQueryComponent(_offsetIso(from))}&to=${Uri.encodeQueryComponent(_offsetIso(to))}',
      parse: (d) => _list((d as Map<String, dynamic>)['appointments'], Appointment.fromJson));

  Future<ApiResult<MyTrainer>> myTrainer() => _api.call('GET', 'api/trainer-student-links/meu-personal',
      parse: (d) => MyTrainer.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<List<StudentRosterItem>>> studentRoster() =>
      _api.call('GET', 'api/trainer/students', parse: (d) => _list(d, StudentRosterItem.fromJson));

  Future<ApiResult<AlertLimits>> alertLimits() => _api.call('GET', 'api/professional-preferences',
      parse: (d) => AlertLimits.fromJson(d as Map<String, dynamic>));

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
