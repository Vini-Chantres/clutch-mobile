import 'dart:async';
import 'dart:convert';

import 'package:clutch/endurance/endurance_format.dart';
import 'package:clutch/endurance/endurance_logic.dart';
import 'package:clutch/endurance/endurance_models.dart';
import 'package:clutch/endurance/run_tracker.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/endurance/endurance_parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

EnduranceWorkoutItem _step(String id, String kind, int seconds) => EnduranceWorkoutItem(
    id: id, kind: kind, duration: EnduranceStepDuration('time', seconds.toDouble()), target: const EnduranceStepTarget('pace', 'zone', 2, 2));

void main() {
  group('EnduranceFormat', () {
    test('duração, relógio e distância como o APP', () {
      expect(EnduranceFormat.duration(2700), (value: '45', unit: 'min'));
      expect(EnduranceFormat.duration(4320), (value: '1:12', unit: 'h'));
      expect(EnduranceFormat.duration(null), (value: '0', unit: 'min'));
      expect(EnduranceFormat.clock(200), '3:20');
      expect(EnduranceFormat.clock(3725), '1:02:05');
      expect(EnduranceFormat.distance(null), (value: '—', unit: ''));
      expect(EnduranceFormat.distance(850.4), (value: '850', unit: 'm'));
      expect(EnduranceFormat.distance(1000), (value: '1,0', unit: 'km'));
      expect(EnduranceFormat.distance(12345), (value: '12,35', unit: 'km'));
      expect(EnduranceFormat.distance(21097), (value: '21,1', unit: 'km'));
    });

    test('pace por modalidade e de volta para m/s', () {
      expect(EnduranceFormat.pace('run', 1000 / 300), (value: '5:00', unit: '/km'));
      expect(EnduranceFormat.pace('swim', 1), (value: '1:40', unit: '/100 m'));
      expect(EnduranceFormat.pace('ride', 10), (value: '36,0', unit: 'km/h'));
      expect(EnduranceFormat.pace('run', 0), (value: '—', unit: ''));
      expect(EnduranceFormat.speedFromPace('run', '4:20'), 3.846);
      expect(EnduranceFormat.speedFromPace('swim', '1:40'), 1.0);
      expect(EnduranceFormat.speedFromPace('run', 'x'), isNull);
      expect(EnduranceFormat.parseClock('1:02:05'), 3725);
      expect(EnduranceFormat.parseClock('1:2:3:4'), isNull);
      expect(EnduranceFormat.parseClock(' '), isNull);
    });

    test('faixa, alvo e duração do passo', () {
      expect([EnduranceFormat.band(null), EnduranceFormat.band(79), EnduranceFormat.band(100), EnduranceFormat.band(121)],
          ['', 'below', 'good', 'above']);
      expect(EnduranceFormat.targetText('run', null), 'livre');
      expect(EnduranceFormat.targetText('run', const EnduranceStepTarget('heartrate', 'zone', 2, 2)), 'Z2 de FC');
      expect(EnduranceFormat.targetText('ride', const EnduranceStepTarget('power', 'percentofthreshold', 90, 95)), '90–95% do FTP');
      expect(EnduranceFormat.targetText('run', EnduranceStepTarget('pace', 'absolute', 1000 / 330, 1000 / 300)), '5:00–5:30/km');
      expect(EnduranceFormat.targetText('ride', const EnduranceStepTarget('speed', 'absolute', 8, 10)), '28,8–36 km/h');
      expect(EnduranceFormat.targetText('run', const EnduranceStepTarget('rpe', 'absolute', 6.5, null)), 'RPE 6,5');
      expect(EnduranceFormat.durationText(const EnduranceStepDuration('time', 600)), '10:00');
      expect(EnduranceFormat.durationText(const EnduranceStepDuration('distance', 400)), '400 m');
      expect(EnduranceFormat.durationText(null), 'aberto');
    });
  });

  group('lógica', () {
    test('segunda-feira da semana', () {
      expect(mondayOf(DateTime(2026, 12, 8)), DateTime(2026, 12, 7)); // terça
      expect(mondayOf(DateTime(2026, 12, 13)), DateTime(2026, 12, 7)); // domingo
      expect(mondayOf(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
    });

    test('expande repetições como a API, sem a última recuperação', () {
      // aquecimento + 2× (tiro, recuperação) sem a última recuperação = 4 etapas (EnduranceWatchTests)
      final items = [
        _step('w', 'warmup', 60),
        EnduranceWorkoutItem(type: 'repeat', id: 'r', count: 2, skipLastRecovery: true, items: [_step('a', 'active', 60), _step('rc', 'recovery', 60)]),
      ];
      final steps = expandSteps(items);
      expect(steps.map((s) => s.item.id), ['w', 'a', 'rc', 'a']);
      expect(steps.map((s) => s.index), [0, 1, 2, 3]);
      items[1].skipLastRecovery = false;
      expect(expandSteps(items), hasLength(5));
      expect(flattenSteps(items).map((s) => s.id), ['w', 'a', 'rc']);
    });

    test('zona da faixa do passo', () {
      EnduranceWorkoutItem t(String mode, double low, [String kind = 'active']) =>
          EnduranceWorkoutItem(kind: kind, target: EnduranceStepTarget('pace', mode, low, low));
      expect(stepZone(t('zone', 7)), 5);
      expect([100, 95, 88, 78, 50].map((p) => stepZone(t('percentofthreshold', p.toDouble()))), [5, 4, 3, 2, 1]);
      expect(stepZone(EnduranceWorkoutItem(kind: 'warmup')), 2);
      expect(stepZone(EnduranceWorkoutItem(kind: 'rest')), 1);
    });

    test('estrutura vai e volta no JSON sem perder campos', () {
      final s = EnduranceWorkoutStructure(sport: 'swim', variant: 'pool', poolLengthMeters: 25, items: [
        EnduranceWorkoutItem(type: 'repeat', id: 'r', count: 4, items: [_step('a', 'active', 60)], skipLastRecovery: true),
      ]);
      final back = EnduranceWorkoutStructure.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
      expect(jsonEncode(back.toJson()), jsonEncode(s.toJson()));
      s.clone().items.first.items!.first.kind = 'rest';
      expect(s.items.first.items!.first.kind, 'active');
    });

    test('percurso e séries em SVG', () {
      expect(trackPath([0, 0], null), isNull);
      expect(trackPath([0, null, null], [0, 0, 0]), isNull); // um ponto só
      final track = trackPath([-23.0, -23.001, null, -23.002], [-46.0, -46.0, null, -46.001])!;
      expect(track.width, 160); // estreito: o mínimo
      expect(track.path, startsWith('M'));
      expect('M'.allMatches(track.path), hasLength(2)); // o nulo quebra a linha
      expect(seriesPath([1.0]), isNull);
      final line = seriesPath([100, null, 150])!;
      expect(line, startsWith('M0,'));
      expect(line, contains('L600,'));
      expect(seriesPath([10, 20], area: true), allOf(startsWith('M0,200 '), endsWith('L600,200 Z')));
    });

    test('haversine', () {
      expect(haversine(0, 0, 0, 1), closeTo(111195, 1));
    });
  });

  group('RunTracker', () {
    test('acumula distância, descarta ruído e marca o ponto depois da pausa', () async {
      final positions = StreamController<GpsFix>();
      var awake = false, beeps = 0;
      final start = DateTime(2026, 12, 8, 7);
      final tracker = RunTracker(
          positions: () => positions.stream, keepAwake: (on) async => awake = on, alert: () => beeps++, now: () => start);
      GpsFix at(int s, double lat, {double acc = 5}) =>
          (timestamp: start.add(Duration(seconds: s)), lat: lat, lon: 0, alt: 760.04, accuracy: acc);

      final started = tracker.start(true);
      expect(started.startedAt, start);
      expect(started.offset, start.timeZoneOffset.inMinutes);
      expect(awake, isTrue);

      tracker.onPosition(at(0, 0));
      tracker.onPosition(at(10, 0.0009)); // ~100 m
      tracker.onPosition(at(11, 0.01)); // salto de ~1 km em 1 s: ruído
      tracker.onPosition(at(12, 0.0010, acc: 80)); // impreciso
      expect(tracker.status().points, 2);
      expect(tracker.status().distance, closeTo(100, 1));
      expect(tracker.status().accuracy, 80);
      expect(tracker.status().speed, closeTo(10, 0.2));

      tracker.pause(true);
      tracker.onPosition(at(20, 0.002));
      tracker.pause(false);
      tracker.onPosition(at(30, 0.003)); // depois da pausa: entra marcado, sem somar
      final status = tracker.status();
      expect(status.points, 3);
      expect(status.distance, closeTo(100, 1));

      tracker.alert();
      expect(beeps, 1);
      final points = await tracker.stop();
      expect(points.last.resumed, isTrue);
      expect(points.first.alt, 760);
      expect(points.map((p) => p.t), [0, 10, 30]);
      expect(awake, isFalse);
      await positions.close();
    });

    test('erro do GPS vira o código do navegador', () async {
      final positions = StreamController<GpsFix>();
      final tracker = RunTracker(positions: () => positions.stream, keepAwake: (_) async {}, alert: () {});
      tracker.start(true);
      positions.addError(TimeoutException('demorou'));
      await Future<void>.delayed(Duration.zero);
      expect(tracker.status().error, 3);
      expect(RunTracker.errorCode(StateError('x')), 2);
      await tracker.stop();
      await positions.close();
    });
  });

  testWidgets('perfil e estrutura cabem em 390 px', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final items = [
      _step('w', 'warmup', 600)..notes = 'solto, conversando, sem olhar o relógio no começo do aquecimento',
      EnduranceWorkoutItem(type: 'repeat', id: 'r', count: 8, items: [_step('a', 'active', 60), _step('rc', 'recovery', 90)]),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: ListView(children: [
          const EnduranceProfile(bars: [EnduranceProfileBar(600, 0.7, 2), EnduranceProfileBar(60, 1.1, 5)], large: true),
          EnduranceSteps(sport: 'run', items: items),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('8×'), findsOneWidget);
    expect(find.text('Tiro'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
  });
}
