import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/endurance_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/endurance/phone_health.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _base = Uri.parse('http://api.test/');
final _start = DateTime.utc(2026, 12, 10, 9);

HealthDataPoint _workout(String id, HealthWorkoutActivityType type, {String source = 'com.haylou.fun', int minutes = 30}) =>
    HealthDataPoint(
      uuid: id,
      value: WorkoutHealthValue(workoutActivityType: type, totalDistance: 5000, totalEnergyBurned: 320),
      type: HealthDataType.WORKOUT,
      unit: HealthDataUnit.NO_UNIT,
      dateFrom: _start,
      dateTo: _start.add(Duration(minutes: minutes)),
      sourcePlatform: HealthPlatformType.googleHealthConnect,
      sourceDeviceId: 'd',
      sourceId: source,
      sourceName: 'Haylou Fun',
    );

HealthDataPoint _bpm(int secondsFromStart, int bpm) => HealthDataPoint(
      uuid: 'hr$secondsFromStart',
      value: NumericHealthValue(numericValue: bpm),
      type: HealthDataType.HEART_RATE,
      unit: HealthDataUnit.BEATS_PER_MINUTE,
      dateFrom: _start.add(Duration(seconds: secondsFromStart)),
      dateTo: _start.add(Duration(seconds: secondsFromStart)),
      sourcePlatform: HealthPlatformType.googleHealthConnect,
      sourceDeviceId: 'd',
      sourceId: 'com.haylou.fun',
      sourceName: 'Haylou Fun',
    );

class _FakeHealth extends Health {
  _FakeHealth(this.workouts, this.heart);
  final List<HealthDataPoint> workouts, heart;
  int reads = 0;

  @override
  Future<void> configure() async {}

  @override
  Future<List<HealthDataPoint>> getHealthDataFromTypes({
    required List<HealthDataType> types,
    Map<HealthDataType, HealthDataUnit>? preferredUnits,
    required DateTime startTime,
    required DateTime endTime,
    List<RecordingMethod> recordingMethodsToFilter = const [],
    int? limit,
  }) async {
    reads++;
    return types.contains(HealthDataType.WORKOUT) ? workouts : heart;
  }
}

Future<(EnduranceApi, List<Map<String, dynamic>>)> _api() async {
  final sent = <Map<String, dynamic>>[];
  final seen = <String>{};
  final mock = MockClient((req) async {
    final body = jsonDecode(req.body) as Map<String, dynamic>;
    sent.add(body);
    final dup = !seen.add(body['externalId'] as String);
    return http.Response(jsonEncode({'data': {'activityId': 'a-${body['externalId']}', 'duplicate': dup}}), dup ? 200 : 201,
        headers: {'content-type': 'application/json'});
  });
  final authApi = AuthApi(_base, mock);
  final client = ApiClient(
    baseUrl: _base,
    auth: AuthState(MemorySessionStore(), authApi),
    authApi: authApi,
    language: ExerciseLanguage(await SharedPreferences.getInstance()),
    billing: BillingGate(),
    client: mock,
  );
  return (EnduranceApi(client), sent);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('treino do celular vira o envio com a frequência cardíaca de dentro dele', () {
    final request = PhoneHealthSync.importRequest(
      _workout('w1', HealthWorkoutActivityType.RUNNING),
      [_bpm(-30, 90), _bpm(600, 150), _bpm(60, 140), _bpm(1900, 99)],
      'healthConnect',
    )!;
    final json = request.toJson();
    expect(json['source'], 'healthConnect');
    expect(json['externalId'], 'w1');
    expect(json['sport'], 'run');
    expect(json['elapsedSeconds'], 1800);
    expect(json['distanceMeters'], 5000);
    expect(json['calories'], 320);
    expect(json['consentVersion'], '2026-11-21');
    expect(json['heartRate'], [
      {'t': 60, 'bpm': 140},
      {'t': 600, 'bpm': 150},
    ], reason: 'fora do treino não entra; em ordem de tempo');
  });

  test('só modalidades de endurance entram', () {
    expect(PhoneHealthSync.sportOf(HealthWorkoutActivityType.BIKING_STATIONARY), ('ride', 'indoor', 'Pedal indoor'));
    expect(PhoneHealthSync.sportOf(HealthWorkoutActivityType.SWIMMING_OPEN_WATER)?.$1, 'swim');
    expect(PhoneHealthSync.sportOf(HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING), isNull);
    expect(PhoneHealthSync.importRequest(_workout('y', HealthWorkoutActivityType.YOGA), const [], 'healthConnect'), isNull);
  });

  test('sincroniza, pula o Garmin quando ele já chega direto e não lê de novo antes de 30 min', () async {
    final (api, sent) = await _api();
    final health = _FakeHealth([
      _workout('w1', HealthWorkoutActivityType.RUNNING),
      _workout('w2', HealthWorkoutActivityType.RUNNING, source: PhoneHealthSync.garminApp),
      _workout('w3', HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING),
      _workout('w4', HealthWorkoutActivityType.BIKING, source: 'br.app.clutch'),
    ], [_bpm(60, 140)]);
    final phone = PhoneHealthSync(api, health: health, ios: false);
    final now = DateTime(2026, 12, 17, 12);

    expect(await phone.autoSync(skipGarmin: true, now: now), isNull, reason: 'desligado não lê');
    (await SharedPreferences.getInstance()).setBool(PhoneHealthSync.enabledKey, true);

    final first = (await phone.autoSync(skipGarmin: true, now: now))!;
    expect(first.imported, 1);
    expect(sent.map((b) => b['externalId']), ['w1']);
    expect(await phone.lastSync(), now);

    expect(await phone.autoSync(skipGarmin: true, now: now.add(const Duration(minutes: 10))), isNull);
    final later = (await phone.autoSync(skipGarmin: false, now: now.add(const Duration(minutes: 31))))!;
    expect(later.imported, 1, reason: 'w1 volta como duplicado; w2 entra sem Garmin conectado');
    expect(sent.map((b) => b['externalId']), ['w1', 'w1', 'w2']);
  });
}
