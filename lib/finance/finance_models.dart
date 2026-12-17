import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import '../training/text_key.dart';
import '../training/training_models.dart' show Json, jsonList, jsonStrings;

// `FinanceModels.cs`: financeiro do profissional (PROMPT 9). Espelha os contratos de
// api/financeiro. Os enums viajam como número, na mesma ordem da API.

enum FinancePeriod { monthly, quarterly, semiannual, oneOff }

enum FinanceMode { outside, clutch }

enum FinanceMethod { pix, card, cash, transfer }

enum FinanceSubscriptionState { active, paused, ended }

enum ChargeEventType {
  created,
  noticeSent,
  whatsAppOpened,
  paid,
  paymentUndone,
  dueDateChanged,
  discount,
  canceled,
  studentReportedPayment,
  reversed,
}

enum FinancePayoutStatus { pending, completed, failed }

T _enum<T extends Enum>(List<T> values, Object? v) => values[(v as num?)?.toInt() ?? 0];
T? _enumOrNull<T extends Enum>(List<T> values, Object? v) => v == null ? null : values[(v as num).toInt()];

DateTime _date(Object? v) => parseDateOnly(v)!;
double _dec(Object? v) => (v as num).toDouble();
double? _decOrNull(Object? v) => (v as num?)?.toDouble();
List<String> _strings(Object? v) => jsonStrings(v) ?? const [];

class FinancePlan {
  const FinancePlan({
    required this.id,
    required this.name,
    required this.priceCents,
    required this.period,
    this.dueDay,
    this.includes = const [],
    this.defaultMode = FinanceMode.outside,
    this.recurringCard = false,
    this.active = true,
    this.activeStudents = 0,
  });

  factory FinancePlan.fromJson(Json j) => FinancePlan(
    id: j['id'] as String,
    name: j['name'] as String,
    priceCents: j['priceCents'] as int,
    period: _enum(FinancePeriod.values, j['period']),
    dueDay: j['dueDay'] as int?,
    includes: _strings(j['includes']),
    defaultMode: _enum(FinanceMode.values, j['defaultMode']),
    recurringCard: j['recurringCard'] as bool? ?? false,
    active: j['active'] as bool? ?? true,
    activeStudents: j['activeStudents'] as int? ?? 0,
  );

  final String id, name;
  final int priceCents;
  final FinancePeriod period;
  final int? dueDay;
  final List<String> includes;
  final FinanceMode defaultMode;
  final bool recurringCard, active;
  final int activeStudents;
}

class SaveFinancePlanRequest {
  const SaveFinancePlanRequest(
    this.name,
    this.priceCents,
    this.period,
    this.dueDay,
    this.includes,
    this.defaultMode,
    this.recurringCard, [
    this.applyToCurrent = false,
  ]);

  final String name;
  final int priceCents;
  final FinancePeriod period;
  final int? dueDay;
  final List<String> includes;
  final FinanceMode defaultMode;
  final bool recurringCard, applyToCurrent;

  Json toJson() => {
    'name': name,
    'priceCents': priceCents,
    'period': period.index,
    'dueDay': dueDay,
    'includes': includes,
    'defaultMode': defaultMode.index,
    'recurringCard': recurringCard,
    'applyToCurrent': applyToCurrent,
  };
}

class FinanceSubscription {
  const FinanceSubscription({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.planId,
    required this.planName,
    required this.period,
    required this.priceCents,
    required this.dueDay,
    required this.mode,
    required this.method,
    required this.startDate,
    required this.state,
    this.pausedUntil,
    this.endedOn,
    this.endReason,
    this.reminderPaused = false,
    this.nextDue,
  });

  factory FinanceSubscription.fromJson(Json j) => FinanceSubscription(
    id: j['id'] as String,
    studentId: j['studentId'] as String,
    studentName: j['studentName'] as String,
    planId: j['planId'] as String,
    planName: j['planName'] as String,
    period: _enum(FinancePeriod.values, j['period']),
    priceCents: j['priceCents'] as int,
    dueDay: j['dueDay'] as int,
    mode: _enum(FinanceMode.values, j['mode']),
    method: _enum(FinanceMethod.values, j['method']),
    startDate: _date(j['startDate']),
    state: _enum(FinanceSubscriptionState.values, j['state']),
    pausedUntil: parseDateOnly(j['pausedUntil']),
    endedOn: parseDateOnly(j['endedOn']),
    endReason: j['endReason'] as String?,
    reminderPaused: j['reminderPaused'] as bool? ?? false,
    nextDue: parseDateOnly(j['nextDue']),
  );

  final String id, studentId, studentName, planId, planName;
  final FinancePeriod period;
  final int priceCents, dueDay;
  final FinanceMode mode;
  final FinanceMethod method;
  final DateTime startDate;
  final FinanceSubscriptionState state;
  final DateTime? pausedUntil, endedOn, nextDue;
  final String? endReason;
  final bool reminderPaused;
}

class CreateFinanceSubscriptionRequest {
  const CreateFinanceSubscriptionRequest(
    this.studentId,
    this.planId,
    this.priceCents,
    this.dueDay,
    this.method,
    this.startDate, [
    this.mode,
  ]);

  final String studentId, planId;
  final int? priceCents, dueDay;
  final FinanceMethod method;
  final DateTime startDate;
  final FinanceMode? mode;

  Json toJson() => {
    'studentId': studentId,
    'planId': planId,
    'priceCents': priceCents,
    'dueDay': dueDay,
    'method': method.index,
    'startDate': formatDateOnly(startDate),
    'mode': mode?.index,
  };
}

class UpdateFinanceSubscriptionRequest {
  const UpdateFinanceSubscriptionRequest(
    this.planId,
    this.priceCents,
    this.dueDay,
    this.method,
    this.reminderPaused, [
    this.mode,
  ]);

  final String planId;
  final int priceCents, dueDay;
  final FinanceMethod method;
  final bool reminderPaused;
  final FinanceMode? mode;

  Json toJson() => {
    'planId': planId,
    'priceCents': priceCents,
    'dueDay': dueDay,
    'method': method.index,
    'reminderPaused': reminderPaused,
    'mode': mode?.index,
  };
}

class Charge {
  const Charge({
    required this.id,
    required this.studentId,
    required this.studentName,
    this.studentWhatsapp,
    this.subscriptionId,
    this.planName,
    required this.description,
    required this.competence,
    required this.dueDate,
    required this.amountCents,
    this.discountCents = 0,
    required this.netCents,
    required this.status,
    this.daysLate = 0,
    this.fineCents = 0,
    this.interestCents = 0,
    required this.updatedCents,
    this.mode = FinanceMode.outside,
    this.method = FinanceMethod.pix,
    this.paidOn,
    this.paidCents,
    this.paidWithCharges = false,
    this.note,
    this.reminderPaused = false,
    this.lastContact,
    this.lastContactAt,
    this.suggestedTemplate = 'lembrete',
    this.paidByClutch = false,
    this.professionalShareCents,
  });

  factory Charge.fromJson(Json j) => Charge(
    id: j['id'] as String,
    studentId: j['studentId'] as String,
    studentName: j['studentName'] as String,
    studentWhatsapp: j['studentWhatsapp'] as String?,
    subscriptionId: j['subscriptionId'] as String?,
    planName: j['planName'] as String?,
    description: j['description'] as String,
    competence: _date(j['competence']),
    dueDate: _date(j['dueDate']),
    amountCents: j['amountCents'] as int,
    discountCents: j['discountCents'] as int? ?? 0,
    netCents: j['netCents'] as int,
    status: j['status'] as String,
    daysLate: j['daysLate'] as int? ?? 0,
    fineCents: j['fineCents'] as int? ?? 0,
    interestCents: j['interestCents'] as int? ?? 0,
    updatedCents: j['updatedCents'] as int,
    mode: _enum(FinanceMode.values, j['mode']),
    method: _enum(FinanceMethod.values, j['method']),
    paidOn: parseDateOnly(j['paidOn']),
    paidCents: j['paidCents'] as int?,
    paidWithCharges: j['paidWithCharges'] as bool? ?? false,
    note: j['note'] as String?,
    reminderPaused: j['reminderPaused'] as bool? ?? false,
    lastContact: j['lastContact'] as String?,
    lastContactAt: parseInstantOrNull(j['lastContactAt']),
    suggestedTemplate: j['suggestedTemplate'] as String? ?? 'lembrete',
    paidByClutch: j['paidByClutch'] as bool? ?? false,
    professionalShareCents: j['professionalShareCents'] as int?,
  );

  final String id, studentId, studentName, description, status, suggestedTemplate;
  final String? studentWhatsapp, subscriptionId, planName, note, lastContact;
  final DateTime competence, dueDate;
  final int amountCents, discountCents, netCents, daysLate, fineCents, interestCents, updatedCents;
  final FinanceMode mode;
  final FinanceMethod method;
  final DateTime? paidOn, lastContactAt;
  final int? paidCents, professionalShareCents;
  final bool paidWithCharges, reminderPaused, paidByClutch;

  bool get isPaid => status == 'paga';
  bool get isLate => status == 'atrasada';

  /// O que o aluno deve hoje (com encargos se atrasada; o pago, se paga).
  int get shownCents => isPaid ? paidCents ?? netCents : updatedCents;
}

class ChargeEvent {
  const ChargeEvent(this.type, this.at, {this.step, this.channels, this.detail, this.byReminder = false});

  factory ChargeEvent.fromJson(Json j) => ChargeEvent(
    _enum(ChargeEventType.values, j['type']),
    parseInstant(j['at']),
    step: j['step'] as int?,
    channels: j['channels'] as String?,
    detail: j['detail'] as String?,
    byReminder: j['byReminder'] as bool? ?? false,
  );

  final ChargeEventType type;

  /// Já na hora local.
  final DateTime at;
  final int? step;
  final String? channels, detail;
  final bool byReminder;
}

class ChargeDetail {
  const ChargeDetail(this.charge, this.events);

  factory ChargeDetail.fromJson(Json j) =>
      ChargeDetail(Charge.fromJson(j['charge'] as Json), jsonList(j['events'], ChargeEvent.fromJson));

  final Charge charge;
  final List<ChargeEvent> events;
}

class CreateChargeRequest {
  const CreateChargeRequest(
    this.studentId,
    this.description,
    this.amountCents,
    this.dueDate,
    this.method,
    this.note, [
    this.mode,
    this.planId,
  ]);

  final String studentId, description;
  final int amountCents;
  final DateTime dueDate;
  final FinanceMethod method;
  final String? note, planId;
  final FinanceMode? mode;

  Json toJson() => {
    'studentId': studentId,
    'description': description,
    'amountCents': amountCents,
    'dueDate': formatDateOnly(dueDate),
    'method': method.index,
    'note': note,
    'mode': mode?.index,
    'planId': planId,
  };
}

class PayChargeRequest {
  const PayChargeRequest(this.paidOn, this.withCharges, this.method);

  final DateTime? paidOn;
  final bool withCharges;
  final FinanceMethod? method;

  Json toJson() => {
    'paidOn': paidOn == null ? null : formatDateOnly(paidOn!),
    'withCharges': withCharges,
    'method': method?.index,
  };
}

class SendNoticeRequest {
  const SendNoticeRequest(this.channel, this.template, this.text);

  final String channel, template;
  final String? text;

  Json toJson() => {'channel': channel, 'template': template, 'text': text};
}

class SendNoticeResult {
  const SendNoticeResult(this.text, this.whatsAppUrl, this.event);

  factory SendNoticeResult.fromJson(Json j) =>
      SendNoticeResult(j['text'] as String, j['whatsAppUrl'] as String?, ChargeEvent.fromJson(j['event'] as Json));

  final String text;
  final String? whatsAppUrl;
  final ChargeEvent event;
}

class NoticePreview {
  const NoticePreview(this.template, this.text, this.whatsAppUrl, this.emailSubject);

  factory NoticePreview.fromJson(Json j) => NoticePreview(
    j['template'] as String,
    j['text'] as String,
    j['whatsAppUrl'] as String?,
    j['emailSubject'] as String? ?? '',
  );

  final String template, text, emailSubject;
  final String? whatsAppUrl;
}

class ReminderStep {
  const ReminderStep(this.offset, this.name, this.on, this.channels, this.template);

  factory ReminderStep.fromJson(Json j) => ReminderStep(
    j['offset'] as int,
    j['name'] as String,
    j['on'] as bool,
    _strings(j['channels']),
    j['template'] as String,
  );

  final int offset;
  final String name, template;
  final bool on;
  final List<String> channels;

  ReminderStep copyWith({bool? on, List<String>? channels}) =>
      ReminderStep(offset, name, on ?? this.on, channels ?? this.channels, template);

  Json toJson() => {'offset': offset, 'name': name, 'on': on, 'channels': channels, 'template': template};
}

class FinanceSettings {
  const FinanceSettings({
    required this.finePercent,
    required this.interestPercentPerMonth,
    required this.punctualityDiscountPercent,
    this.pixKey,
    required this.sendHour,
    required this.sendOnSunday,
    required this.autoReceipt,
    this.steps = const [],
    this.templates = const {},
  });

  factory FinanceSettings.fromJson(Json j) => FinanceSettings(
    finePercent: _dec(j['finePercent']),
    interestPercentPerMonth: _dec(j['interestPercentPerMonth']),
    punctualityDiscountPercent: _dec(j['punctualityDiscountPercent']),
    pixKey: j['pixKey'] as String?,
    sendHour: j['sendHour'] as int,
    sendOnSunday: j['sendOnSunday'] as bool,
    autoReceipt: j['autoReceipt'] as bool,
    steps: jsonList(j['steps'], ReminderStep.fromJson),
    templates: {for (final e in ((j['templates'] as Map?) ?? const {}).entries) e.key as String: e.value as String},
  );

  final double finePercent, interestPercentPerMonth, punctualityDiscountPercent;
  final String? pixKey;
  final int sendHour;
  final bool sendOnSunday, autoReceipt;
  final List<ReminderStep> steps;
  final Map<String, String> templates;

  Json toJson() => {
    'finePercent': finePercent,
    'interestPercentPerMonth': interestPercentPerMonth,
    'punctualityDiscountPercent': punctualityDiscountPercent,
    'pixKey': pixKey,
    'sendHour': sendHour,
    'sendOnSunday': sendOnSunday,
    'autoReceipt': autoReceipt,
    'steps': [for (final s in steps) s.toJson()],
    'templates': templates,
  };
}

class FinanceMonth {
  const FinanceMonth(this.year, this.month, this.kind, this.receivedCents, this.lateCents, this.toReceiveCents);

  factory FinanceMonth.fromJson(Json j) => FinanceMonth(
    j['year'] as int,
    j['month'] as int,
    j['kind'] as String,
    j['receivedCents'] as int,
    j['lateCents'] as int,
    j['toReceiveCents'] as int,
  );

  final int year, month, receivedCents, lateCents, toReceiveCents;

  /// past · now · forecast
  final String kind;

  int get total => receivedCents + lateCents + toReceiveCents;
}

class FinancePlanRevenue {
  const FinancePlanRevenue(this.name, this.monthlyCents, this.students);

  factory FinancePlanRevenue.fromJson(Json j) =>
      FinancePlanRevenue(j['name'] as String, j['monthlyCents'] as int, j['students'] as int);

  final String name;
  final int monthlyCents, students;
}

class FinanceGrowthPoint {
  const FinanceGrowthPoint(this.year, this.month, this.payingStudents);

  factory FinanceGrowthPoint.fromJson(Json j) =>
      FinanceGrowthPoint(j['year'] as int, j['month'] as int, j['payingStudents'] as int);

  final int year, month, payingStudents;
}

class FinanceSummary {
  const FinanceSummary({
    required this.today,
    this.receivedCents = 0,
    this.toReceiveCents = 0,
    this.toReceiveCount = 0,
    this.lateThisMonthCents = 0,
    this.lateCents = 0,
    this.lateStudents = 0,
    this.delinquencyPercent = 0,
    this.expectedThisMonthCents = 0,
    this.mrrCents = 0,
    this.mrrGrowth12Percent,
    this.payingStudents = 0,
    this.averageTicketCents = 0,
    this.vsLastMonthPercent,
    this.nextMonthForecastCents = 0,
    this.months = const [],
    this.late = const [],
    this.next7Days = const [],
    this.revenueByPlan = const [],
    this.oneOffThisMonthCents = 0,
    this.growth = const [],
    this.newThisMonth = 0,
    this.endedThisMonth = 0,
    this.whatsAppQueue = 0,
  });

  factory FinanceSummary.fromJson(Json j) => FinanceSummary(
    today: _date(j['today']),
    receivedCents: j['receivedCents'] as int,
    toReceiveCents: j['toReceiveCents'] as int,
    toReceiveCount: j['toReceiveCount'] as int,
    lateThisMonthCents: j['lateThisMonthCents'] as int,
    lateCents: j['lateCents'] as int,
    lateStudents: j['lateStudents'] as int,
    delinquencyPercent: _dec(j['delinquencyPercent']),
    expectedThisMonthCents: j['expectedThisMonthCents'] as int,
    mrrCents: j['mrrCents'] as int,
    mrrGrowth12Percent: _decOrNull(j['mrrGrowth12Percent']),
    payingStudents: j['payingStudents'] as int,
    averageTicketCents: j['averageTicketCents'] as int,
    vsLastMonthPercent: _decOrNull(j['vsLastMonthPercent']),
    nextMonthForecastCents: j['nextMonthForecastCents'] as int,
    months: jsonList(j['months'], FinanceMonth.fromJson),
    late: jsonList(j['late'], Charge.fromJson),
    next7Days: jsonList(j['next7Days'], Charge.fromJson),
    revenueByPlan: jsonList(j['revenueByPlan'], FinancePlanRevenue.fromJson),
    oneOffThisMonthCents: j['oneOffThisMonthCents'] as int,
    growth: jsonList(j['growth'], FinanceGrowthPoint.fromJson),
    newThisMonth: j['newThisMonth'] as int,
    endedThisMonth: j['endedThisMonth'] as int,
    whatsAppQueue: j['whatsAppQueue'] as int,
  );

  final DateTime today;
  final int receivedCents, toReceiveCents, toReceiveCount, lateThisMonthCents, lateCents, lateStudents;
  final double delinquencyPercent;
  final int expectedThisMonthCents, mrrCents;
  final double? mrrGrowth12Percent, vsLastMonthPercent;
  final int payingStudents, averageTicketCents, nextMonthForecastCents;
  final List<FinanceMonth> months;
  final List<Charge> late, next7Days;
  final List<FinancePlanRevenue> revenueByPlan;
  final int oneOffThisMonthCents;
  final List<FinanceGrowthPoint> growth;
  final int newThisMonth, endedThisMonth, whatsAppQueue;
}

class WhatsAppQueueItem {
  const WhatsAppQueueItem(this.charge, this.stepName, this.template, this.text, this.whatsAppUrl);

  factory WhatsAppQueueItem.fromJson(Json j) => WhatsAppQueueItem(
    Charge.fromJson(j['charge'] as Json),
    j['stepName'] as String,
    j['template'] as String,
    j['text'] as String,
    j['whatsAppUrl'] as String?,
  );

  final Charge charge;
  final String stepName, template, text;
  final String? whatsAppUrl;
}

class LateStudent {
  const LateStudent(this.studentId, this.daysLate);

  factory LateStudent.fromJson(Json j) => LateStudent(j['studentId'] as String, j['daysLate'] as int);

  final String studentId;
  final int daysLate;
}

class StudentFinancePlan {
  const StudentFinancePlan(
    this.name,
    this.priceCents,
    this.period,
    this.dueDay,
    this.includes,
    this.state, [
    this.pausedUntil,
  ]);

  factory StudentFinancePlan.fromJson(Json j) => StudentFinancePlan(
    j['name'] as String,
    j['priceCents'] as int,
    _enum(FinancePeriod.values, j['period']),
    j['dueDay'] as int,
    _strings(j['includes']),
    _enum(FinanceSubscriptionState.values, j['state']),
    parseDateOnly(j['pausedUntil']),
  );

  final String name;
  final int priceCents, dueDay;
  final FinancePeriod period;
  final List<String> includes;
  final FinanceSubscriptionState state;
  final DateTime? pausedUntil;
}

class StudentCharge {
  const StudentCharge({
    required this.id,
    required this.description,
    required this.competence,
    required this.dueDate,
    required this.status,
    this.daysLate = 0,
    required this.netCents,
    this.fineCents = 0,
    this.interestCents = 0,
    required this.updatedCents,
    required this.punctualCents,
    this.paidOn,
    this.paidCents,
    this.reportedPaid = false,
    this.mode = FinanceMode.outside,
  });

  factory StudentCharge.fromJson(Json j) => StudentCharge(
    id: j['id'] as String,
    description: j['description'] as String,
    competence: _date(j['competence']),
    dueDate: _date(j['dueDate']),
    status: j['status'] as String,
    daysLate: j['daysLate'] as int? ?? 0,
    netCents: j['netCents'] as int,
    fineCents: j['fineCents'] as int? ?? 0,
    interestCents: j['interestCents'] as int? ?? 0,
    updatedCents: j['updatedCents'] as int,
    punctualCents: j['punctualCents'] as int,
    paidOn: parseDateOnly(j['paidOn']),
    paidCents: j['paidCents'] as int?,
    reportedPaid: j['reportedPaid'] as bool? ?? false,
    mode: _enum(FinanceMode.values, j['mode']),
  );

  final String id, description, status;
  final DateTime competence, dueDate;
  final int daysLate, netCents, fineCents, interestCents, updatedCents, punctualCents;
  final DateTime? paidOn;
  final int? paidCents;
  final bool reportedPaid;
  final FinanceMode mode;

  bool get isPaid => status == 'paga';

  /// Paga pelo PIX do Clutch, dentro do app.
  bool get paysInApp => mode == FinanceMode.clutch;

  /// O valor do PIX hoje: com desconto até o vencimento, com encargos depois.
  int get toPayCents => daysLate > 0 ? updatedCents : punctualCents;
}

class StudentFinance {
  const StudentFinance(this.professionalId, this.professionalName, this.pixKey, this.plan, this.charges);

  factory StudentFinance.fromJson(Json j) => StudentFinance(
    j['professionalId'] as String,
    j['professionalName'] as String,
    j['pixKey'] as String?,
    j['plan'] == null ? null : StudentFinancePlan.fromJson(j['plan'] as Json),
    jsonList(j['charges'], StudentCharge.fromJson),
  );

  final String professionalId, professionalName;
  final String? pixKey;
  final StudentFinancePlan? plan;
  final List<StudentCharge> charges;
}

// ---------- Receber pelo Clutch (PIX com split) ----------

class FinancePayout {
  const FinancePayout(this.id, this.amountCents, this.feeCents, this.status, this.receiptUrl, this.createdAt);

  factory FinancePayout.fromJson(Json j) => FinancePayout(
    j['id'] as String,
    j['amountCents'] as int,
    j['feeCents'] as int?,
    _enum(FinancePayoutStatus.values, j['status']),
    j['receiptUrl'] as String?,
    parseInstant(j['createdAt']),
  );

  final String id;
  final int amountCents;
  final int? feeCents;
  final FinancePayoutStatus status;
  final String? receiptUrl;
  final DateTime createdAt;
}

/// `available`: o Clutch aceita recebedores agora. Saldo nulo = o gateway não respondeu.
class FinanceReceiver {
  const FinanceReceiver({
    required this.available,
    this.commissionPercent,
    required this.active,
    this.name,
    this.taxIdMasked,
    this.availableCents,
    this.blockedCents,
    this.debtCents = 0,
    this.payouts = const [],
  });

  factory FinanceReceiver.fromJson(Json j) => FinanceReceiver(
    available: j['available'] as bool,
    commissionPercent: _decOrNull(j['commissionPercent']),
    active: j['active'] as bool,
    name: j['name'] as String?,
    taxIdMasked: j['taxIdMasked'] as String?,
    availableCents: j['availableCents'] as int?,
    blockedCents: j['blockedCents'] as int?,
    debtCents: j['debtCents'] as int? ?? 0,
    payouts: jsonList(j['payouts'], FinancePayout.fromJson),
  );

  final bool available, active;
  final double? commissionPercent;
  final String? name, taxIdMasked;
  final int? availableCents, blockedCents;
  final int debtCents;
  final List<FinancePayout> payouts;
}

class ActivateReceiverRequest {
  const ActivateReceiverRequest(this.name, this.taxId);
  final String name, taxId;
  Json toJson() => {'name': name, 'taxId': taxId};
}

/// PIX de uma cobrança. Status: "aberta", "paga" ou "cancelada".
class StudentPix {
  const StudentPix(this.chargeId, this.status, this.amountCents, this.brCode, this.qrBase64, this.expiresAt);

  factory StudentPix.fromJson(Json j) => StudentPix(
    j['chargeId'] as String,
    j['status'] as String,
    j['amountCents'] as int,
    j['brCode'] as String?,
    j['qrBase64'] as String?,
    parseInstantOrNull(j['expiresAt']),
  );

  final String chargeId, status;
  final int amountCents;
  final String? brCode, qrBase64;

  /// Já na hora local.
  final DateTime? expiresAt;

  bool get isPaid => status == 'paga';

  /// O gateway às vezes manda com o prefixo `data:`; aqui só interessa o base64.
  String? get qrData {
    final q = qrBase64;
    if (q == null) return null;
    final comma = q.indexOf(',');
    return q.startsWith('data:') && comma >= 0 ? q.substring(comma + 1) : q;
  }
}

class ClutchCommission {
  const ClutchCommission(this.percent);
  factory ClutchCommission.fromJson(Json j) => ClutchCommission(_decOrNull(j['percent']));
  final double? percent;
}

class ClutchProfessionalRow {
  const ClutchProfessionalRow(
    this.professionalId,
    this.name,
    this.paidCount,
    this.paidCents,
    this.commissionCents,
    this.debtCents,
  );

  factory ClutchProfessionalRow.fromJson(Json j) => ClutchProfessionalRow(
    j['professionalId'] as String,
    j['name'] as String,
    j['paidCount'] as int,
    j['paidCents'] as int,
    j['commissionCents'] as int,
    j['debtCents'] as int,
  );

  final String professionalId, name;
  final int paidCount, paidCents, commissionCents, debtCents;
}

class ClutchPayoutReview {
  const ClutchPayoutReview(this.id, this.name, this.amountCents, this.status, this.createdAt);

  factory ClutchPayoutReview.fromJson(Json j) => ClutchPayoutReview(
    j['id'] as String,
    j['name'] as String,
    j['amountCents'] as int,
    _enum(FinancePayoutStatus.values, j['status']),
    parseInstant(j['createdAt']),
  );

  final String id, name;
  final int amountCents;
  final FinancePayoutStatus status;
  final DateTime createdAt;
}

/// Painel do admin: PIX pagos pelo Clutch no período, dívidas e saques a conferir.
class ClutchOverview {
  const ClutchOverview({
    this.commissionPercent,
    required this.from,
    required this.to,
    this.paidCount = 0,
    this.paidCents = 0,
    this.commissionCents = 0,
    this.professionalCents = 0,
    this.reversedCount = 0,
    this.reversedCents = 0,
    this.activeReceivers = 0,
    this.debtCents = 0,
    this.professionals = const [],
    this.payoutsToReview = const [],
  });

  factory ClutchOverview.fromJson(Json j) => ClutchOverview(
    commissionPercent: _decOrNull(j['commissionPercent']),
    from: _date(j['from']),
    to: _date(j['to']),
    paidCount: j['paidCount'] as int,
    paidCents: j['paidCents'] as int,
    commissionCents: j['commissionCents'] as int,
    professionalCents: j['professionalCents'] as int,
    reversedCount: j['reversedCount'] as int,
    reversedCents: j['reversedCents'] as int,
    activeReceivers: j['activeReceivers'] as int,
    debtCents: j['debtCents'] as int,
    professionals: jsonList(j['professionals'], ClutchProfessionalRow.fromJson),
    payoutsToReview: jsonList(j['payoutsToReview'], ClutchPayoutReview.fromJson),
  );

  final double? commissionPercent;
  final DateTime from, to;
  final int paidCount, paidCents, commissionCents, professionalCents, reversedCount, reversedCents;
  final int activeReceivers, debtCents;
  final List<ClutchProfessionalRow> professionals;
  final List<ClutchPayoutReview> payoutsToReview;
}

/// Quantas cobranças cada chip tem (sem a busca).
class ChargeCounts {
  const ChargeCounts({this.attention = 0, this.late = 0, this.next7 = 0, this.open = 0, this.paid = 0, this.all = 0});

  factory ChargeCounts.fromJson(Json j) => ChargeCounts(
    attention: j['attention'] as int,
    late: j['late'] as int,
    next7: j['next7'] as int,
    open: j['open'] as int,
    paid: j['paid'] as int,
    all: j['all'] as int,
  );

  final int attention, late, next7, open, paid, all;

  int of(String filter) => switch (filter) {
    'atencao' => attention,
    'atrasada' => late,
    'vence7' => next7,
    'aberta' => open,
    'paga' => paid,
    _ => all,
  };
}

/// Uma página da lista de cobranças, já filtrada e ordenada pela API.
class ChargePage {
  const ChargePage(this.items, this.page, this.pageSize, this.total, this.counts);

  factory ChargePage.fromJson(Json j) => ChargePage(
    jsonList(j['items'], Charge.fromJson),
    j['page'] as int,
    j['pageSize'] as int,
    j['total'] as int,
    ChargeCounts.fromJson(j['counts'] as Json),
  );

  final List<Charge> items;
  final int page, pageSize, total;
  final ChargeCounts counts;
}

/// Aluno (ou paciente) que pode ser cobrado: vem da lista do personal ou da nutricionista.
class FinanceStudent {
  const FinanceStudent(this.id, this.name);
  final String id, name;
}

/// `FinanceText`: textos e formatos do financeiro usados em mais de uma tela (pt-BR).
abstract final class FinanceText {
  static const templates = [
    ('lembrete', 'Lembrete'),
    ('hoje', 'Vence hoje'),
    ('atraso1', 'Não identificado'),
    ('atraso3', 'Em atraso'),
    ('final', 'Aviso final'),
  ];

  static String templateName(String key) {
    if (key == 'recibo') return 'Recibo';
    for (final (k, name) in templates) {
      if (k == key) return name;
    }
    return key;
  }

  /// "1.234" com o ponto de milhar do pt-BR.
  static String _group(int v) {
    final s = v.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

  /// `"R$ " + N2` (ou N0) em pt-BR; arredonda o meio para longe do zero, como o .NET.
  static String money(int cents, {bool withCents = true}) {
    final sign = cents < 0 ? '-' : '';
    final abs = cents.abs();
    if (!withCents) return 'R\$ $sign${_group((abs + 50) ~/ 100)}';
    return 'R\$ $sign${_group(abs ~/ 100)},${(abs % 100).toString().padLeft(2, '0')}';
  }

  /// Valor de campo ("1.234,50", o N2 sem o R$).
  static String amount(int cents) => money(cents).substring(3);

  /// Lê "180", "180,5", "1.234,56" ou "R$ 180,00" em centavos. Nulo se não for número (ou ≤ 0).
  static int? parseCents(String? text) {
    final v = parseDecimalPt(text?.replaceAll('R\$', ''));
    return v != null && v > 0 ? (v * 100).round() : null;
  }

  /// `decimal.TryParse(..., NumberStyles.Number, pt-BR)`: ponto é milhar, vírgula é decimal.
  static double? parseDecimalPt(String? text) {
    final clean = (text ?? '').trim();
    if (!RegExp(r'^[+-]?(\d[\d.]*)?(,\d*)?$').hasMatch(clean) || !RegExp(r'\d').hasMatch(clean)) return null;
    return double.tryParse(clean.replaceAll('.', '').replaceAll(',', '.'));
  }

  static String day(DateTime d) => fmtDayMonth(d);

  static String monthName(int month) => kMonthsPt[month - 1];

  static const _monthShort = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  static String monthShort(int month) => _monthShort[month - 1];

  static String period(FinancePeriod p) => switch (p) {
    FinancePeriod.monthly => 'mês',
    FinancePeriod.quarterly => 'trimestre',
    FinancePeriod.semiannual => 'semestre',
    FinancePeriod.oneOff => 'avulso',
  };

  static String periodName(FinancePeriod p) => switch (p) {
    FinancePeriod.monthly => 'Mensal',
    FinancePeriod.quarterly => 'Trimestral',
    FinancePeriod.semiannual => 'Semestral',
    FinancePeriod.oneOff => 'Avulso',
  };

  static String method(FinanceMethod m) => switch (m) {
    FinanceMethod.pix => 'Pix',
    FinanceMethod.card => 'Cartão',
    FinanceMethod.cash => 'Dinheiro',
    FinanceMethod.transfer => 'Transferência',
  };

  static String howPays(FinanceMode mode, FinanceMethod m) =>
      '${mode == FinanceMode.clutch ? 'Clutch · ' : 'Por fora · '}${method(m)}';

  /// Dias entre duas datas (só o dia, sem horário de verão no meio).
  static int daysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static String statusLabel(Charge c, DateTime today) {
    switch (c.status) {
      case 'paga':
        return 'Paga ${day(c.paidOn!)}';
      case 'atrasada':
        return 'Atrasada ${c.daysLate} ${c.daysLate == 1 ? 'dia' : 'dias'}';
      case 'hoje':
        return 'Vence hoje';
    }
    final n = daysBetween(today, c.dueDate);
    return 'Vence em $n ${n == 1 ? 'dia' : 'dias'}';
  }

  /// `0.#` / `0.##` do pt-BR.
  static String decimal(double v, [int places = 1]) {
    final f = places == 1 ? 10 : 100;
    final r = (v * f).round() / f;
    if (r == r.truncateToDouble()) return r.toInt().toString();
    return r.toStringAsFixed(places).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',');
  }

  static String percent(double? value) => value == null ? '—' : '${value >= 0 ? '+' : '−'}${decimal(value.abs())}%';

  static String firstName(String? name) {
    final t = (name ?? '').trim();
    return t.isEmpty ? '' : t.split(RegExp(r'\s+')).first;
  }

  /// Busca sem diferenciar acento nem caixa.
  static bool matches(String name, String? query) => TextKey.contains(name, query);

  static String initials(String name) {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    return switch (parts.length) {
      0 => '?',
      1 => parts[0][0].toUpperCase(),
      _ => (parts.first[0] + parts.last[0]).toUpperCase(),
    };
  }

  /// `ChargeEventType` em português. WhatsApp é "aberto", nunca "enviado".
  static String describe(ChargeEvent e) {
    final who = e.byReminder ? ' · régua' : '';
    final channels = (e.channels ?? '').replaceAll('Email', 'E-mail').replaceAll(',', ' + ');
    return switch (e.type) {
      ChargeEventType.created => 'Cobrança criada$who',
      ChargeEventType.noticeSent => '${e.detail ?? 'Aviso'} · $channels$who',
      ChargeEventType.whatsAppOpened => '${e.detail ?? 'Mensagem'} · WhatsApp aberto',
      ChargeEventType.paid => 'Baixa${e.detail == null ? '' : ' · ${e.detail}'}',
      ChargeEventType.paymentUndone => 'Baixa desfeita',
      ChargeEventType.dueDateChanged => 'Vencimento alterado · ${e.detail}',
      ChargeEventType.discount => 'Desconto de R\$ ${e.detail}',
      ChargeEventType.canceled => 'Cobrança cancelada',
      ChargeEventType.studentReportedPayment => 'Aluno avisou que pagou',
      ChargeEventType.reversed => 'PIX devolvido · ${e.detail ?? 'estorno'}',
    };
  }
}

T? enumOrNull<T extends Enum>(List<T> values, Object? v) => _enumOrNull(values, v);
