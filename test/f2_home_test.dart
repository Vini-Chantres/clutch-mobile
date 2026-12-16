import 'package:flutter_test/flutter_test.dart';
import 'package:clutch/api/dashboard_api.dart';
import 'package:clutch/pages/home/home_page.dart';
import 'package:clutch/pages/home/home_widgets.dart';
import 'package:clutch/pages/home/nutritionist_panel.dart';
import 'package:clutch/pages/plans/students_logic.dart';
import 'package:clutch/training/plan_editing.dart';
import 'package:clutch/pages/home/student_panel.dart';
import 'package:clutch/pages/home/trainer_panel.dart';

Achievement ach(String code, double current, double target, {double kg = 1, bool unlocked = false}) => Achievement(family: '', 
    code: code, title: code, description: '', current: current, target: target, unit: '', unlocked: unlocked, weightKg: kg);

StudentDashboard student({int trained = 0, int perWeek = 3, bool firstEver = false}) => StudentDashboard(
      week: const [],
      trainedThisWeek: trained,
      workoutsPerWeek: perWeek,
      next: NextRoutine(routineId: 'r', routineName: 'Treino A', planName: 'P', isFirstEver: firstEver),
    );

void main() {
  test('números em pt-BR como o ToString do APP', () {
    expect(fmtNum(72.0), '72');
    expect(fmtNum(72.45), '72,5');
    expect(fmtNum(1840, decimals: 0, group: true), '1.840');
    expect(fmtNum(-0.04), '0');
    expect(fmtNum(1.5, decimals: 1, minDecimals: 1), '1,5');
    expect(fmtNum(2, decimals: 1, minDecimals: 1), '2,0');
    expect(fmtInt(12345.6), '12.346');
  });

  test('nome curto do treino e primeiro nome', () {
    expect(StudentHome.shortName('Treino D - Full Body + Circuito'), 'Treino D');
    expect(StudentHome.shortName('Treino B: costas · bíceps'), 'Treino B');
    expect(StudentHome.shortName('Treino C'), 'Treino C');
    expect(HomePage.firstName('Maria  Clara Souza'), 'Maria');
  });

  test('o que falta para fechar a semana', () {
    expect(StudentHome.weekLeft(student(firstEver: true)), 'Libera a conquista Primeiro treino');
    expect(StudentHome.weekLeft(student(trained: 2)), 'Com este treino você fecha a semana');
    expect(StudentHome.weekLeft(student(trained: 0)), 'Faltam 3 treinos para fechar a semana');
    expect(StudentHome.weekLeft(student(trained: 3)), isNull);
    expect(StudentHome.goal(student(perWeek: 0)), 1);
  });

  test('anilha que o treino de hoje completa', () {
    final all = [ach('sessions-10', 9, 10, kg: 5), ach('week-goal-1', 2, 3, kg: 10), ach('pr-1', 0, 1, kg: 20)];
    expect(StudentHome.forgedToday(student(trained: 2), all)!.code, 'week-goal-1');
    expect(StudentHome.forgedToday(student(trained: 0), all)!.code, 'sessions-10');
    expect(StudentHome.barTotal([ach('a', 1, 1, kg: 2.5, unlocked: true), ach('b', 0, 1, kg: 5)]), 25);
    expect(StudentHome.progress(ach('v', 1840, 10000)), '1.840/10.000');
  });

  test('constância conta dias por semana, da mais antiga para a atual', () {
    final monday = DateTime(2026, 11, 30);
    final weeks = StudentHome.countWeeks(
        [DateTime(2026, 11, 30), DateTime(2026, 12, 6), DateTime(2026, 11, 29), DateTime(2026, 10, 1)], monday, 6);
    expect(weeks.length, 6);
    expect(weeks.last, (monday, 2));
    expect(weeks[4].$2, 1);
    expect(weeks.first.$1, DateTime(2026, 10, 26));
  });

  test('alertas do aluno: pesos e atenção', () {
    final today = DateTime(2026, 12, 2);
    const limits = ProfessionalPreferences();
    final noPlan = evaluateRoster(const StudentRosterItem(studentId: '1', name: 'A'), limits, today);
    expect(noPlan.alerts.map((a) => a.text), ['Sem plano', 'Sem avaliação']);
    expect(noPlan.needsAttention, isTrue);

    final fine = evaluateRoster(
      StudentRosterItem(
        studentId: '2',
        name: 'B',
        planId: 'p',
        planUpdatedAt: DateTime(2026, 11, 20),
        lastWorkoutAt: DateTime(2026, 12, 1, 20),
        lastAssessmentAt: DateTime(2026, 9, 10),
        weeks: const [WeeklyAdherence(1, 3), WeeklyAdherence(1, 3)],
      ),
      limits,
      today,
    );
    expect(fine.alerts.map((a) => a.text), ['Adesão baixa']);
    expect(fine.needsAttention, isFalse);
    expect(fine.assessmentAgeDays, 83);

    final stale = evaluateRoster(
        StudentRosterItem(studentId: '3', name: 'C', planId: 'p', planUpdatedAt: DateTime(2026, 10, 12)), limits, today);
    expect(stale.alerts.map((a) => a.text), ['Nunca treinou', 'Plano há 7 semanas', 'Sem avaliação']);
  });

  test('motivos do nutricionista e tempo das atividades', () {
    expect(NutritionistPanel.describe(const PatientAlert('p', 'X', 'nolog', 1)),
        ('Sem registrar refeição há 1 dia', true, 'Ver dieta'));
    expect(NutritionistPanel.describe(const PatientAlert('p', 'X', 'nolog', null)).$1,
        'Sem registrar refeição nos últimos 30 dias');
    final now = DateTime(2026, 12, 2, 12);
    expect(TrainerPanel.ago(now.subtract(const Duration(seconds: 10)), now), 'há 1 min');
    expect(TrainerPanel.ago(now.subtract(const Duration(hours: 3)), now), 'há 3 h');
    expect(TrainerPanel.ago(now.subtract(const Duration(hours: 30)), now), 'ontem');
  });

  test('o painel do aluno só aparece para quem não é personal', () {
    expect(HomePage.showsStudentPanel(Dashboard(role: 'student', student: student())), isTrue);
    expect(
        HomePage.showsStudentPanel(Dashboard(
            role: 'personal', student: student(), trainer: const TrainerDashboard(activeStudents: 0, sessionsThisWeek: 0))),
        isFalse);
  });
}
