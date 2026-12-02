import '../../api/dashboard_api.dart';

/// `StudentAlerts.Evaluate`: quem precisa do personal agora (pesos do §3 do prompt do
/// Aldemir). Aqui só a parte que o início usa; o atalho de cada linha é de Meus alunos (F3).
class StudentAlert {
  const StudentAlert(this.text, this.bad, this.weight);
  final String text;
  final bool bad;
  final int weight;
}

class StudentStatus {
  const StudentStatus(this.student, this.alerts, this.assessmentAgeDays);

  /// Soma de pesos a partir da qual o aluno entra em "Precisam de atenção".
  static const attentionScore = 3;

  final StudentRosterItem student;
  final List<StudentAlert> alerts;
  final int? assessmentAgeDays;

  int get score => alerts.fold(0, (s, a) => s + a.weight);
  bool get needsAttention => score >= attentionScore;
}

int? _daysSince(DateTime? at, DateTime today) {
  if (at == null) return null;
  final d = DateTime.utc(at.year, at.month, at.day);
  final t = DateTime.utc(today.year, today.month, today.day);
  final days = t.difference(d).inDays;
  return days < 0 ? 0 : days;
}

/// [at] já vem na hora local (o parse da API converte).
StudentStatus evaluateStudent(StudentRosterItem s, AlertLimits limits, DateTime today, {int latePaymentDays = 0}) {
  final hasPlan = s.planId != null;
  final planAge = _daysSince(s.planUpdatedAt, today);
  final last = _daysSince(s.lastWorkoutAt, today);
  final assessment = _daysSince(s.lastAssessmentAt, today);
  final alerts = <StudentAlert>[];

  if (!hasPlan) alerts.add(const StudentAlert('Sem plano', true, 5));

  if (hasPlan && last == null && planAge != null && planAge >= limits.neverTrainedDays) {
    alerts.add(const StudentAlert('Nunca treinou', true, 4));
  } else if (last != null && last >= limits.inactiveDays) {
    alerts.add(StudentAlert('Parado há $last dias', true, 4));
  }

  // Adesão olha a última semana FECHADA; quem está parado já tem o alerta mais forte.
  final closed = s.weeks.length > 1 ? s.weeks[s.weeks.length - 2] : null;
  if (hasPlan &&
      closed != null &&
      closed.target > 0 &&
      last != null &&
      last < limits.inactiveDays &&
      closed.done * 100 < closed.target * limits.lowAdherencePercent) {
    alerts.add(const StudentAlert('Adesão baixa', false, 2));
  }

  if (hasPlan && planAge != null && planAge >= limits.planStaleDays) {
    // Math.Round do .NET arredonda o meio para o par.
    alerts.add(StudentAlert('Plano há ${_roundHalfEven(planAge / 7)} semanas', false, 2));
  }

  if (assessment == null) {
    alerts.add(const StudentAlert('Sem avaliação', false, 1));
  } else if (assessment > limits.assessmentDays) {
    alerts.add(const StudentAlert('Avaliação vencida', false, 2));
  }

  for (final self in s.selfAssessmentAlerts) {
    alerts.add(StudentAlert(self.text, self.bad, switch (self.kind) { 'medico' => 5, 'dor' => 3, _ => 1 }));
  }

  if (s.missingBirthDate) alerts.add(const StudentAlert('Sem data de nascimento', false, 1));

  if (latePaymentDays >= 3) alerts.add(StudentAlert('Pagamento atrasado $latePaymentDays dias', true, 4));

  return StudentStatus(s, alerts, assessment);
}

int _roundHalfEven(double v) {
  final f = v.floor();
  final diff = v - f;
  if (diff > 0.5) return f + 1;
  if (diff < 0.5) return f;
  return f.isEven ? f : f + 1;
}
