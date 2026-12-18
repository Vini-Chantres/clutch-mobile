import 'package:clutch/training/training_models.dart';
import 'package:clutch/training/workout_draft.dart';
import 'package:flutter_test/flutter_test.dart';

// Tipo "tempo, carga e distância" (trenó, farmer walk): carga + tempo + metros, sem repetições.
void main() {
  test('o tipo novo mostra carga, tempo e metros, sem repetições', () {
    const t = ExerciseTracking.durationWeightDistance;
    expect(ExerciseTracking.hasWeight(t), isTrue);
    expect(ExerciseTracking.hasDuration(t), isTrue);
    expect(ExerciseTracking.hasDistance(t), isTrue);
    expect(ExerciseTracking.hasReps(t), isFalse);
    expect(ExerciseTracking.hasDistance(ExerciseTracking.durationWeight), isFalse);
    expect(ExerciseTracking.label(t), 'Tempo, carga e distância');
  });

  test('a distância vai e volta da API e do rascunho', () {
    final planned = PlannedSet.fromJson({'id': 'p1', 'setNumber': 1, 'targetDistanceMeters': 20});
    expect(planned.targetDistanceMeters, 20);

    expect(const CompletedSetInput(setNumber: 1, distanceMeters: 40).toJson()['distanceMeters'], 40);
    expect(PerformedSet.fromJson({'id': 'x', 'setNumber': 1, 'distanceMeters': 40}).distanceMeters, 40);

    final draft = DraftSet(weight: 80, durationSeconds: 30, distanceMeters: 20);
    expect(DraftSet.fromJson(draft.toJson()).distanceMeters, 20);
  });
}
