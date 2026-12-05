import 'package:clutch/pages/progress/achievements_page.dart';
import 'package:clutch/pages/progress/evolution_pages.dart';
import 'package:clutch/pages/progress/history_page.dart';
import 'package:clutch/pages/progress/statistics_page.dart';
import 'package:clutch/training/achievement_models.dart';
import 'package:clutch/training/training_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionHistory', () {
    test('formatWhen junta data, hora e duração', () {
      final start = DateTime(2026, 11, 3, 7, 30);
      final s = WorkoutSessionSummary(
        id: 's1',
        routineId: 'r1',
        routineName: 'A',
        status: 'completed',
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 45)),
      );
      expect(SessionHistory.formatWhen(s), endsWith('07:30 · 45 min'));
      const sem = WorkoutSessionSummary(id: 's2', routineId: 'r1', routineName: 'A', status: 'inprogress');
      expect(SessionHistory.formatWhen(sem), '');
    });

    test('status vira rótulo e cor do selo', () {
      expect(SessionHistory.statusLabel('completed'), 'Concluído');
      expect(SessionHistory.statusLabel('inprogress'), 'Em andamento');
      expect(SessionHistory.statusLabel('xpto'), 'xpto');
      expect(SessionHistory.statusKind('canceled'), 'rejected');
      expect(SessionHistory.statusKind('xpto'), isNull);
    });
  });

  group('Evolução', () {
    test('delta da comparação mostra seta e sinal', () {
      expect(ProgressComparison.delta(80, 81.5, 'kg'), '▲ +1,5 kg');
      expect(ProgressComparison.delta(90, 88, 'cm'), '▼ -2 cm');
      expect(ProgressComparison.delta(20, 20, '%'), '= 0 %');
      expect(ProgressComparison.delta(null, 20, '%'), isNull);
    });

    test('métricas por tipo de exercício', () {
      expect(LoadProgressionView.metricsFor(null).first.$1, 'onerm');
      expect(LoadProgressionView.metricsFor(ExerciseTracking.repsOnly).first.$1, 'maxreps');
      expect(LoadProgressionView.format(90, 'duration', null), '1:30');
      expect(LoadProgressionView.format(12, 'maxreps', ExerciseTracking.repsOnly), '12 reps');
      expect(LoadProgressionView.format(62.5, 'onerm', null), '62,5 kg');
    });

    test('recorde pessoal segue o que o exercício mede', () {
      final d = DateTime(2026, 11, 1);
      final pts = [ExerciseProgressionPoint(d, 40, 50, 800, 10, 0), ExerciseProgressionPoint(d, 42.5, 52, 850, 12, 0)];
      expect(RoutineProgressPage.personalRecord(ExerciseProgression('e', 'Supino', ExerciseTracking.weightReps, pts)),
          (value: '42,5', unit: 'kg', caption: 'carga máxima'));
      expect(RoutineProgressPage.personalRecord(ExerciseProgression('e', 'Barra', ExerciseTracking.repsOnly, pts)).value, '12');
      expect(RoutineProgressPage.personalRecord(const ExerciseProgression('e', 'X', ExerciseTracking.weightReps, [])).value, '—');
    });
  });

  group('Estatísticas', () {
    test('trend e delta usam o sinal de menos tipográfico', () {
      expect(StatisticsRules.trend(2, 1), 'up');
      expect(StatisticsRules.trend(1, 2), 'down');
      expect(StatisticsRules.trend(1, 1), 'flat');
      expect(StatisticsRules.delta(1, 1), '—');
      expect(StatisticsRules.delta(3, 1.5, unit: ' kg'), '+1,5 kg');
      expect(StatisticsRules.delta(1, 3), '−2');
    });
  });

  group('Conquistas', () {
    Achievement a(String code, double current, {bool unlocked = false}) => Achievement(
          code: code,
          family: 'f',
          title: code,
          description: '',
          current: current,
          target: 10,
          unit: 'treinos',
          unlocked: unlocked,
        );

    test('next pega a mais adiantada entre as que faltam', () {
      expect(AchievementsPage.next([a('x', 9, unlocked: true), a('y', 3), a('z', 7)])?.code, 'z');
      expect(AchievementsPage.next([a('x', 10, unlocked: true)]), isNull);
    });
  });
}
