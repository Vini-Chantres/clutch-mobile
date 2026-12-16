import '../../api/dashboard_api.dart';
import '../../app/format.dart';
import '../../training/plan_editing.dart';
import '../../widgets/atendimento_picker.dart';

/// `StudentAlerts.cs` completo (Meus alunos): alertas com o tipo, atalho do momento e os
/// números que a linha mostra. O `pages/home/student_alerts.dart` (F2) tem só a parte que o
/// início usa; esta é a regra inteira.
enum RosterAlertKind { noPlan, inactive, lowAdherence, stalePlan, assessment, selfAssessment, latePayment, missingBirthDate }

/// [bad] = vermelho; senão laranja. [code] é o ícone curto da tabela de Meus alunos (PROMPT 13):
/// "14d", "0×", "7s", "AV", "∅", "↔", "⚠"; o texto vai na dica.
class RosterAlert {
  const RosterAlert(this.kind, this.text, this.bad, this.weight, [this.code = '!']);
  final RosterAlertKind kind;
  final String text;
  final bool bad;
  final int weight;
  final String code;
}

enum ShortcutKind { buildPlan, whatsapp, updatePlan, scheduleAssessment }

class RosterShortcut {
  const RosterShortcut(this.kind, this.text);
  final ShortcutKind kind;
  final String text;
}

class RosterStatus {
  const RosterStatus({
    required this.student,
    required this.alerts,
    required this.score,
    required this.shortcut,
    required this.planAgeDays,
    required this.lastWorkoutDays,
    required this.assessmentAgeDays,
    required this.weekDone,
    required this.weekTarget,
  });

  /// Soma de pesos a partir da qual o aluno entra em "Precisam de atenção".
  static const attentionScore = 3;

  final StudentRosterItem student;
  final List<RosterAlert> alerts;
  final int score;
  final RosterShortcut? shortcut;
  final int? planAgeDays, lastWorkoutDays, assessmentAgeDays;
  final int weekDone, weekTarget;

  bool get needsAttention => score >= attentionScore;
  bool has(RosterAlertKind kind) => alerts.any((a) => a.kind == kind);
}

/// Dias entre a data local de [at] e [today], nunca negativo.
int? daysSince(DateTime? at, DateTime today) {
  if (at == null) return null;
  final days = DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  return days < 0 ? 0 : days;
}

/// `StudentAlerts.Evaluate`. [latePaymentDays]: cobrança atrasada mais antiga; 0 = em dia.
RosterStatus evaluateRoster(StudentRosterItem s, ProfessionalPreferences limits, DateTime today,
    {int latePaymentDays = 0}) {
  final hasPlan = s.planId != null;
  final planAge = daysSince(s.planUpdatedAt, today);
  final last = daysSince(s.lastWorkoutAt, today);
  final assessment = daysSince(s.lastAssessmentAt, today);
  final current = s.weeks.isNotEmpty ? s.weeks.last : null;
  final alerts = <RosterAlert>[];

  if (!hasPlan) alerts.add(const RosterAlert(RosterAlertKind.noPlan, 'Sem plano', true, 5, '∅'));

  if (hasPlan && last == null && planAge != null && planAge >= limits.alertNeverTrainedDays) {
    alerts.add(const RosterAlert(RosterAlertKind.inactive, 'Nunca treinou', true, 4, '0×'));
  } else if (last != null && last >= limits.alertInactiveDays) {
    alerts.add(RosterAlert(RosterAlertKind.inactive, 'Parado há $last dias', true, 4, '${last}d'));
  }

  // Adesão olha a última semana FECHADA; quem está parado já tem o alerta mais forte.
  final closed = s.weeks.length > 1 ? s.weeks[s.weeks.length - 2] : null;
  if (hasPlan &&
      closed != null &&
      closed.target > 0 &&
      last != null &&
      last < limits.alertInactiveDays &&
      closed.done * 100 < closed.target * limits.alertLowAdherencePercent) {
    alerts.add(const RosterAlert(RosterAlertKind.lowAdherence, 'Adesão baixa', false, 2, '↓'));
  }

  if (hasPlan && planAge != null && planAge >= limits.alertPlanStaleDays) {
    final weeks = roundHalfEven(planAge / 7);
    alerts.add(RosterAlert(RosterAlertKind.stalePlan, 'Plano há $weeks semanas', false, 2, '${weeks}s'));
  }

  if (assessment == null) {
    alerts.add(const RosterAlert(RosterAlertKind.assessment, 'Sem avaliação', false, 1, 'AV'));
  } else if (assessment > limits.alertAssessmentDays) {
    alerts.add(const RosterAlert(RosterAlertKind.assessment, 'Avaliação vencida', false, 2, 'AV'));
  }

  for (final self in s.selfAssessmentAlerts) {
    alerts.add(RosterAlert(
        RosterAlertKind.selfAssessment, self.text, self.bad, switch (self.kind) { 'medico' => 5, 'dor' => 3, _ => 1 },
        self.kind == 'lados' ? '↔' : '⚠'));
  }

  if (s.missingBirthDate) alerts.add(const RosterAlert(RosterAlertKind.missingBirthDate, 'Sem data de nascimento', false, 1, 'DN'));

  if (latePaymentDays >= 3) {
    alerts.add(RosterAlert(RosterAlertKind.latePayment, 'Pagamento atrasado $latePaymentDays dias', true, 4, r'R$'));
  }

  return RosterStatus(
    student: s,
    alerts: alerts,
    score: alerts.fold(0, (sum, a) => sum + a.weight),
    shortcut: _shortcutFor(s, alerts),
    planAgeDays: planAge,
    lastWorkoutDays: last,
    assessmentAgeDays: assessment,
    weekDone: current?.done ?? 0,
    weekTarget: hasPlan ? s.workoutsPerWeek : 0,
  );
}

// Prioridade do §4. Sem WhatsApp cadastrado o botão não teria o que abrir: passa à próxima regra.
RosterShortcut? _shortcutFor(StudentRosterItem s, List<RosterAlert> alerts) {
  bool has(RosterAlertKind k) => alerts.any((a) => a.kind == k);
  if (has(RosterAlertKind.noPlan)) return const RosterShortcut(ShortcutKind.buildPlan, 'Montar treino');
  if (has(RosterAlertKind.inactive) && (s.whatsapp ?? '').trim().isNotEmpty) {
    return const RosterShortcut(ShortcutKind.whatsapp, 'Chamar no WhatsApp');
  }
  if (has(RosterAlertKind.stalePlan)) return const RosterShortcut(ShortcutKind.updatePlan, 'Atualizar treino');
  if (has(RosterAlertKind.assessment)) return const RosterShortcut(ShortcutKind.scheduleAssessment, 'Agendar avaliação');
  return null;
}

/// WhatsApp com a mensagem do momento: primeiro treino ou volta aos treinos.
String? rosterWhatsappLink(RosterStatus s) {
  final first = s.student.name.split(' ').firstWhere((p) => p.isNotEmpty, orElse: () => s.student.name);
  return rosterWhatsappUrl(
      s.student,
      s.lastWorkoutDays == null
          ? 'Oi, $first! Seu treino já está no CLUTCH. Bora fazer o primeiro? Qualquer dúvida, me chama.'
          : 'Oi, $first! Senti sua falta nos treinos. Está tudo bem? Me conta se precisa ajustar alguma coisa.');
}

/// Link do WhatsApp com a mensagem pronta (o personal edita antes de enviar).
String? rosterWhatsappUrl(StudentRosterItem s, String text) {
  var digits = (s.whatsapp ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10) return null;
  if (digits.length <= 11) digits = '55$digits';
  return 'https://wa.me/$digits?text=${Uri.encodeComponent(text)}';
}

/// Chips de atenção, na ordem do APP (PROMPT 13: rótulos curtos e liga/desliga; desligado =
/// "todos"). "parado" usa o limite do personal no rótulo.
List<(String, String)> rosterFilters(ProfessionalPreferences prefs) => [
      ('att', 'Atenção'),
      ('semplano', 'Sem plano'),
      ('parado', 'Parado ${prefs.alertInactiveDays}+'),
      ('aval', 'Avaliação'),
      ('auto', 'Autoavaliação'),
      ('conv', 'Convites'),
    ];

/// Filtro de atendimento de Meus alunos: combina com os chips de atenção.
const rosterModes = [('todos', 'Todos'), ...atendimentoModes, ('sem', 'Sem atendimento')];

bool rosterMatchesMode(RosterStatus s, String mode) => switch (mode) {
      'todos' => true,
      'sem' => atendimentoLabel(s.student.atendimento) == null,
      _ => s.student.atendimento?.toLowerCase() == mode.toLowerCase(),
    };

bool rosterMatches(RosterStatus s, String filter) => switch (filter) {
      'att' => s.needsAttention,
      'semplano' => s.has(RosterAlertKind.noPlan),
      'parado' => s.has(RosterAlertKind.inactive),
      'aval' => s.has(RosterAlertKind.assessment),
      'auto' => s.has(RosterAlertKind.selfAssessment),
      _ => true,
    };

/// "hoje", "há 1 dia", "há N dias"; nulo = "—".
String ago(int? days) => switch (days) {
      null => '—',
      0 => 'hoje',
      1 => 'há 1 dia',
      final d => 'há $d dias',
    };

/// Duas primeiras palavras, a inicial de cada.
String rosterInitials(String name) =>
    name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

/// Como no Google: até 5 números em volta da página atual.
List<int> pageWindow(int page, int totalPages) {
  if (totalPages <= 0) return const [];
  var first = page - 2;
  if (first > totalPages - 4) first = totalPages - 4;
  if (first < 1) first = 1;
  final count = totalPages < 5 ? totalPages : 5;
  return [for (var i = 0; i < count; i++) first + i];
}

/// `ddd` do pt-BR sem o ponto ("seg", "sáb").
String weekdayShortPt(DateTime d) => const ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'][d.weekday - 1];

/// Letra do dia na semana fixa (segunda a domingo).
String weekdayLetter(DateTime d) => const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'][d.weekday - 1];
