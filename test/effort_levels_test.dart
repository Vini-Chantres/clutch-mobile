import 'package:clutch/training/effort_levels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('escala de PSE: 11 números, sem nome repetido', () {
    expect(EffortLevels.all.map((l) => l.value), List.generate(11, (i) => i));
    expect(EffortLevels.all.map((l) => l.name).toSet().length, 11);
    expect(EffortLevels.label(6), '6 · Bem difícil');
  });

  test('aviso de realismo no 10 e no 0–1 com série feita', () {
    expect(EffortLevels.realismWarning(10, 0), isNotNull);
    expect(EffortLevels.realismWarning(1, 2), isNotNull);
    expect(EffortLevels.realismWarning(0, 0), isNull);
    expect(EffortLevels.realismWarning(5, 3), isNull);
  });
}
