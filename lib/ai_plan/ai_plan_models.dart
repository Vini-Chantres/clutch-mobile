import 'dart:math' as math;

import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;

// `AiPlanModels.cs`: questionário, rascunho e pedido do plano por IA. JSON em camelCase
// (padrão web do System.Text.Json); escolhas vão como códigos, nunca como rótulo.

List<String>? _strings(Object? v) => v is List ? [for (final x in v) x as String] : null;
double? _dec(Object? v) => (v as num?)?.toDouble();
int? _int(Object? v) => (v as num?)?.toInt();

/// `AiPlanPain`: região = chave do mapa de dor; label = o que vai para a IA.
class AiPlanPain {
  const AiPlanPain(this.region, this.label, this.intensity);
  final String region;
  final String? label;
  final int intensity;

  factory AiPlanPain.fromJson(Map<String, dynamic> j) =>
      AiPlanPain(j['region'] as String, j['label'] as String?, _int(j['intensity']) ?? 0);
  Map<String, dynamic> toJson() => {'region': region, 'label': label, 'intensity': intensity};
}

/// `AiPlanAnswers`: tudo opcional; o app salva fase a fase e a API só exige o conjunto no envio.
class AiPlanAnswers {
  AiPlanAnswers();

  // Fase 1 — objetivo e histórico
  String? scope, goal, secondaryGoal, trainingHistory, level;
  double? weightKg, heightCm, bodyFatPercent;

  // Fase 2 — rotina
  int? daysPerWeek, sessionMinutes;
  String? location, trainingTime;
  List<String>? equipment;

  // Fase 3 — saúde
  /// As 7 do PAR-Q+ na ordem (true = Sim); nulo = ainda não respondeu.
  List<bool>? parq;
  List<AiPlanPain>? pains;
  String? surgeries;
  List<String>? conditions, medications;

  // Fase 4 — alimentação
  int? mealsPerDay;
  List<String>? mealTimes, allergies, supplements;
  String? dietRestriction, allergyNotes, budget, cooks, alcohol;
  List<String>? avoidFoodIds;
  double? waterLiters;

  // Fase 5 — preferências
  List<String>? likedExerciseIds, avoidExerciseIds, priorityGroups;
  bool? acceptsCardio;

  /// `strength` e/ou `endurance`; nulo = só musculação.
  List<String>? trainingTypes;

  // Endurance (cards na fase Rotina)
  List<String>? enduranceSports;
  String? enduranceGoal, runVariant, rideVariant, swimVariant;
  double? raceDistanceKm, recentTestDistanceKm;
  DateTime? raceDate;
  int? enduranceDaysPerWeek, enduranceWeeklyMinutes, enduranceLongestMinutes, recentTestMinutes, poolLengthMeters;

  bool get wantsTraining => scope == 'both' || scope == 'training';
  bool get wantsDiet => scope == 'both' || scope == 'diet';
  bool get wantsStrength =>
      wantsTraining && (trainingTypes == null || trainingTypes!.isEmpty || trainingTypes!.contains('strength'));
  bool get wantsEndurance => wantsTraining && (trainingTypes?.contains('endurance') ?? false);
  bool does(String sport) => enduranceSports?.contains(sport) ?? false;

  /// Itens que o pedido gasta da cota do mês (musculação, endurance e dieta valem 1 cada).
  int get quotaUnits => (wantsStrength ? 1 : 0) + (wantsEndurance ? 1 : 0) + (wantsDiet ? 1 : 0);

  /// Mesma trava da API (PAR-Q com algum Sim, gestação ou cardiopatia); quem decide é o servidor.
  bool get healthBlocked =>
      (parq?.any((x) => x) ?? false) ||
      (conditions?.contains('pregnancy') ?? false) ||
      (conditions?.contains('heart_disease') ?? false);

  factory AiPlanAnswers.fromJson(Map<String, dynamic> j) => AiPlanAnswers()
    ..scope = j['scope'] as String?
    ..goal = j['goal'] as String?
    ..secondaryGoal = j['secondaryGoal'] as String?
    ..trainingHistory = j['trainingHistory'] as String?
    ..level = j['level'] as String?
    ..weightKg = _dec(j['weightKg'])
    ..heightCm = _dec(j['heightCm'])
    ..bodyFatPercent = _dec(j['bodyFatPercent'])
    ..daysPerWeek = _int(j['daysPerWeek'])
    ..sessionMinutes = _int(j['sessionMinutes'])
    ..location = j['location'] as String?
    ..equipment = _strings(j['equipment'])
    ..trainingTime = j['trainingTime'] as String?
    ..parq = j['parq'] is List ? [for (final x in j['parq'] as List) x as bool] : null
    ..pains = j['pains'] is List
        ? [for (final p in j['pains'] as List) AiPlanPain.fromJson(p as Map<String, dynamic>)]
        : null
    ..surgeries = j['surgeries'] as String?
    ..conditions = _strings(j['conditions'])
    ..medications = _strings(j['medications'])
    ..mealsPerDay = _int(j['mealsPerDay'])
    ..mealTimes = _strings(j['mealTimes'])
    ..dietRestriction = j['dietRestriction'] as String?
    ..allergies = _strings(j['allergies'])
    ..allergyNotes = j['allergyNotes'] as String?
    ..avoidFoodIds = _strings(j['avoidFoodIds'])
    ..budget = j['budget'] as String?
    ..cooks = j['cooks'] as String?
    ..waterLiters = _dec(j['waterLiters'])
    ..supplements = _strings(j['supplements'])
    ..alcohol = j['alcohol'] as String?
    ..likedExerciseIds = _strings(j['likedExerciseIds'])
    ..avoidExerciseIds = _strings(j['avoidExerciseIds'])
    ..priorityGroups = _strings(j['priorityGroups'])
    ..acceptsCardio = j['acceptsCardio'] as bool?
    ..trainingTypes = _strings(j['trainingTypes'])
    ..enduranceSports = _strings(j['enduranceSports'])
    ..enduranceGoal = j['enduranceGoal'] as String?
    ..raceDistanceKm = _dec(j['raceDistanceKm'])
    ..raceDate = parseDateOnly(j['raceDate'])
    ..enduranceDaysPerWeek = _int(j['enduranceDaysPerWeek'])
    ..enduranceWeeklyMinutes = _int(j['enduranceWeeklyMinutes'])
    ..enduranceLongestMinutes = _int(j['enduranceLongestMinutes'])
    ..recentTestDistanceKm = _dec(j['recentTestDistanceKm'])
    ..recentTestMinutes = _int(j['recentTestMinutes'])
    ..runVariant = j['runVariant'] as String?
    ..rideVariant = j['rideVariant'] as String?
    ..swimVariant = j['swimVariant'] as String?
    ..poolLengthMeters = _int(j['poolLengthMeters']);

  Map<String, dynamic> toJson() => {
        'scope': scope,
        'goal': goal,
        'secondaryGoal': secondaryGoal,
        'trainingHistory': trainingHistory,
        'level': level,
        'weightKg': weightKg,
        'heightCm': heightCm,
        'bodyFatPercent': bodyFatPercent,
        'daysPerWeek': daysPerWeek,
        'sessionMinutes': sessionMinutes,
        'location': location,
        'equipment': equipment,
        'trainingTime': trainingTime,
        'parq': parq,
        'pains': pains?.map((p) => p.toJson()).toList(),
        'surgeries': surgeries,
        'conditions': conditions,
        'medications': medications,
        'mealsPerDay': mealsPerDay,
        'mealTimes': mealTimes,
        'dietRestriction': dietRestriction,
        'allergies': allergies,
        'allergyNotes': allergyNotes,
        'avoidFoodIds': avoidFoodIds,
        'budget': budget,
        'cooks': cooks,
        'waterLiters': waterLiters,
        'supplements': supplements,
        'alcohol': alcohol,
        'likedExerciseIds': likedExerciseIds,
        'avoidExerciseIds': avoidExerciseIds,
        'priorityGroups': priorityGroups,
        'acceptsCardio': acceptsCardio,
        'trainingTypes': trainingTypes,
        'enduranceSports': enduranceSports,
        'enduranceGoal': enduranceGoal,
        'raceDistanceKm': raceDistanceKm,
        'raceDate': raceDate == null ? null : formatDateOnly(raceDate!),
        'enduranceDaysPerWeek': enduranceDaysPerWeek,
        'enduranceWeeklyMinutes': enduranceWeeklyMinutes,
        'enduranceLongestMinutes': enduranceLongestMinutes,
        'recentTestDistanceKm': recentTestDistanceKm,
        'recentTestMinutes': recentTestMinutes,
        'runVariant': runVariant,
        'rideVariant': rideVariant,
        'swimVariant': swimVariant,
        'poolLengthMeters': poolLengthMeters,
      };
}

class AiPlanPrefill {
  const AiPlanPrefill({this.sex, this.age, this.weightKg, this.heightCm, this.bodyFatPercent, this.measuredAt});
  final String? sex;
  final int? age;
  final double? weightKg, heightCm, bodyFatPercent;
  final DateTime? measuredAt;

  factory AiPlanPrefill.fromJson(Map<String, dynamic> j) => AiPlanPrefill(
        sex: j['sex'] as String?,
        age: _int(j['age']),
        weightKg: _dec(j['weightKg']),
        heightCm: _dec(j['heightCm']),
        bodyFatPercent: _dec(j['bodyFatPercent']),
        measuredAt: parseInstantOrNull(j['measuredAt']),
      );
}

class AiPlanTargets {
  const AiPlanTargets(this.basalKcal, this.maintenanceKcal, this.targetKcal, this.proteinGrams);
  final int basalKcal, maintenanceKcal, targetKcal, proteinGrams;

  factory AiPlanTargets.fromJson(Map<String, dynamic> j) => AiPlanTargets(
      _int(j['basalKcal']) ?? 0, _int(j['maintenanceKcal']) ?? 0, _int(j['targetKcal']) ?? 0, _int(j['proteinGrams']) ?? 0);
}

class AiPlanAvailability {
  const AiPlanAvailability({
    required this.enabled,
    required this.trainingIncluded,
    required this.dietIncluded,
    required this.hasBirthDate,
    required this.isAdult,
    required this.monthlyLimit,
    required this.usedThisMonth,
    this.usedStrength = 0,
    this.usedEndurance = 0,
    this.usedDiet = 0,
    required this.hasRequestInProgress,
    required this.consentVersion,
  });
  final bool enabled, trainingIncluded, dietIncluded, hasBirthDate, isAdult, hasRequestInProgress;
  final int monthlyLimit, usedThisMonth;
  // Cota por item (15/12/2026): o limite vale para cada um; usedThisMonth é a soma.
  final int usedStrength, usedEndurance, usedDiet;
  final String consentVersion;

  int left(int used) => math.max(0, monthlyLimit - used);

  /// Todos os itens do plano assinado esgotaram: a tela vira o bloqueio do mês.
  bool get allItemsUsed =>
      (!trainingIncluded || (left(usedStrength) == 0 && left(usedEndurance) == 0)) && (!dietIncluded || left(usedDiet) == 0);

  /// O primeiro item pedido que já não tem geração no mês.
  String? itemOverLimit(AiPlanAnswers a) => a.wantsStrength && left(usedStrength) == 0
      ? 'musculação'
      : a.wantsEndurance && left(usedEndurance) == 0
          ? 'endurance'
          : a.wantsDiet && left(usedDiet) == 0
              ? 'dieta'
              : null;

  /// "musculação 2 · endurance 3 · dieta 1", só os itens do plano.
  String get quotaText => [
        if (trainingIncluded) 'musculação ${left(usedStrength)}',
        if (trainingIncluded) 'endurance ${left(usedEndurance)}',
        if (dietIncluded) 'dieta ${left(usedDiet)}',
      ].join(' · ');

  factory AiPlanAvailability.fromJson(Map<String, dynamic> j) => AiPlanAvailability(
        enabled: j['enabled'] as bool? ?? false,
        trainingIncluded: j['trainingIncluded'] as bool? ?? false,
        dietIncluded: j['dietIncluded'] as bool? ?? false,
        hasBirthDate: j['hasBirthDate'] as bool? ?? false,
        isAdult: j['isAdult'] as bool? ?? false,
        monthlyLimit: _int(j['monthlyLimit']) ?? 0,
        usedThisMonth: _int(j['usedThisMonth']) ?? 0,
        usedStrength: _int(j['usedStrength']) ?? 0,
        usedEndurance: _int(j['usedEndurance']) ?? 0,
        usedDiet: _int(j['usedDiet']) ?? 0,
        hasRequestInProgress: j['hasRequestInProgress'] as bool? ?? false,
        consentVersion: j['consentVersion'] as String? ?? '',
      );
}

class AiPlanDraft {
  const AiPlanDraft({this.id, required this.answers, required this.prefill, this.targets, required this.availability, this.updatedAt});
  final String? id;
  final AiPlanAnswers answers;
  final AiPlanPrefill prefill;
  final AiPlanTargets? targets;
  final AiPlanAvailability availability;
  final DateTime? updatedAt;

  factory AiPlanDraft.fromJson(Map<String, dynamic> j) => AiPlanDraft(
        id: j['id'] as String?,
        answers: AiPlanAnswers.fromJson((j['answers'] as Map<String, dynamic>?) ?? const {}),
        prefill: AiPlanPrefill.fromJson((j['prefill'] as Map<String, dynamic>?) ?? const {}),
        targets: j['targets'] == null ? null : AiPlanTargets.fromJson(j['targets'] as Map<String, dynamic>),
        availability: AiPlanAvailability.fromJson(j['availability'] as Map<String, dynamic>),
        updatedAt: parseInstantOrNull(j['updatedAt']),
      );
}

/// Justificativa e alertas devolvidos pela IA.
class AiPlanNotes {
  const AiPlanNotes(this.justificativa, this.alertas);
  final String justificativa;
  final List<String> alertas;

  factory AiPlanNotes.fromJson(Map<String, dynamic> j) =>
      AiPlanNotes(j['justificativa'] as String? ?? '', _strings(j['alertas']) ?? const []);
}

/// Status: draft · pending · processing · completed · failed.
class AiPlanRequestSummary {
  const AiPlanRequestSummary({
    required this.id,
    required this.status,
    required this.createdAt,
    this.submittedAt,
    this.workoutPlanId,
    this.dietId,
    this.error,
    this.notes,
    this.enduranceWorkoutCount = 0,
    this.enduranceStartDate,
  });
  final String id, status;
  final DateTime createdAt;
  final DateTime? submittedAt, enduranceStartDate;
  final String? workoutPlanId, dietId, error;
  final AiPlanNotes? notes;
  final int enduranceWorkoutCount;

  bool get isFinished => status == 'completed' || status == 'failed';

  factory AiPlanRequestSummary.fromJson(Map<String, dynamic> j) => AiPlanRequestSummary(
        id: j['id'] as String,
        status: j['status'] as String,
        createdAt: parseInstant(j['createdAt']),
        submittedAt: parseInstantOrNull(j['submittedAt']),
        workoutPlanId: j['workoutPlanId'] as String?,
        dietId: j['dietId'] as String?,
        error: j['error'] as String?,
        notes: j['notes'] == null ? null : AiPlanNotes.fromJson(j['notes'] as Map<String, dynamic>),
        enduranceWorkoutCount: _int(j['enduranceWorkoutCount']) ?? 0,
        enduranceStartDate: parseDateOnly(j['enduranceStartDate']),
      );
}

typedef AiOption = (String code, String label);

/// `AiPlanCatalog`: códigos aceitos pela API (`AiPlanCodes`) com o rótulo da tela.
abstract final class AiPlanCatalog {
  static const List<AiOption> scopes = [('both', 'Treino e dieta'), ('training', 'Só treino'), ('diet', 'Só dieta')];
  static const List<AiOption> goals = [
    ('lose_fat', 'Emagrecer'), ('gain_muscle', 'Ganhar massa'), ('conditioning', 'Condicionamento'),
    ('health', 'Saúde e qualidade de vida'), ('strength', 'Força'),
  ];
  static const List<AiOption> trainingHistories = [
    ('never', 'Nunca'), ('lt6m', 'Menos de 6 meses'), ('6to24m', '6 a 24 meses'), ('gt2y', 'Mais de 2 anos'),
  ];
  static const List<AiOption> levels = [('beginner', 'Iniciante'), ('intermediate', 'Intermediário'), ('advanced', 'Avançado')];
  static const sessionMinutes = [30, 45, 60, 75, 90];
  static const List<AiOption> trainingTypes = [('strength', 'Musculação'), ('endurance', 'Endurance')];
  static const List<AiOption> enduranceSports = [('run', 'Corrida'), ('ride', 'Bike'), ('swim', 'Natação')];
  static const List<AiOption> enduranceGoals = [
    ('fitness', 'Condicionamento e saúde'), ('first_race', 'Primeira prova'), ('improve_time', 'Melhorar meu tempo'),
  ];
  static const List<AiOption> runVariants = [('road', 'Rua'), ('treadmill', 'Esteira'), ('trail', 'Trilha'), ('track', 'Pista')];
  static const List<AiOption> rideVariants = [
    ('outdoor', 'Rua / estrada'), ('indoor', 'Rolo'), ('mtb', 'Mountain bike'), ('gravel', 'Gravel'),
  ];
  static const List<AiOption> swimVariants = [('pool', 'Piscina'), ('openwater', 'Águas abertas')];
  static const List<AiOption> locations = [
    ('full_gym', 'Academia completa'), ('condo_gym', 'Academia de condomínio'), ('home', 'Em casa'), ('outdoor', 'Ao ar livre'),
  ];
  static const List<AiOption> equipment = [
    ('dumbbells', 'Halteres'), ('barbell', 'Barra'), ('plates', 'Anilhas'), ('bands', 'Elásticos'), ('bench', 'Banco'),
    ('cable', 'Polia'), ('kettlebell', 'Kettlebell'), ('pullup_bar', 'Barra fixa'), ('none', 'Nenhum'),
  ];
  static const List<AiOption> trainingTimes = [('morning', 'Manhã'), ('afternoon', 'Tarde'), ('evening', 'Noite')];

  /// PAR-Q+ (7 perguntas gerais), na ordem que a API espera.
  static const parq = [
    'Algum médico já disse que você tem problema no coração ou pressão alta?',
    'Sente dor no peito em repouso, no dia a dia ou quando faz atividade física?',
    'Perdeu o equilíbrio por tontura ou desmaiou nos últimos 12 meses?',
    'Tem alguma doença crônica diagnosticada além de coração ou pressão alta?',
    'Toma remédio receitado para alguma doença crônica?',
    'Tem problema em osso, articulação ou tecido mole que piora com atividade física?',
    'Algum médico disse que você só deve fazer atividade física com supervisão médica?',
  ];
  static const List<AiOption> conditions = [
    ('hypertension', 'Hipertensão'), ('diabetes', 'Diabetes'), ('heart_disease', 'Cardiopatia'), ('asthma', 'Asma'),
    ('hernia', 'Hérnia'), ('pregnancy', 'Gestação'), ('other', 'Outra'),
  ];
  static const List<AiOption> dietRestrictions = [
    ('none', 'Nenhuma'), ('vegetarian', 'Vegetariano'), ('vegan', 'Vegano'), ('lactose_free', 'Sem lactose'),
    ('gluten_free', 'Sem glúten'), ('other', 'Outra'),
  ];
  static const List<AiOption> allergies = [
    ('peanut', 'Amendoim'), ('seafood', 'Frutos do mar'), ('egg', 'Ovo'), ('milk', 'Leite'), ('soy', 'Soja'), ('other', 'Outra'),
  ];
  static const List<AiOption> budgets = [('low', 'Econômico'), ('medium', 'Médio'), ('unrestricted', 'Sem restrição')];
  static const List<AiOption> cooks = [('yes', 'Sim'), ('sometimes', 'Às vezes'), ('no', 'Não')];
  static const List<AiOption> supplements = [('whey', 'Whey'), ('creatine', 'Creatina'), ('other', 'Outro')];
  static const List<AiOption> alcohol = [('never', 'Nunca'), ('weekends', 'Fim de semana'), ('frequent', 'Frequente')];
  static const List<AiOption> muscleGroups = [
    ('glutes', 'Glúteos'), ('back', 'Costas'), ('chest', 'Peito'), ('arms', 'Braços'), ('legs', 'Pernas'), ('abs', 'Abdômen'),
  ];

  static String label(List<AiOption> options, String? code) {
    for (final o in options) {
      if (o.$1 == code) return o.$2;
    }
    return '—';
  }
}
