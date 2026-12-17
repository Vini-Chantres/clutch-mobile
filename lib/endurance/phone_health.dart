import 'dart:io' show Platform;

import 'package:health/health.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/endurance_api.dart';
import 'endurance_models.dart';

/// Treino de relógio sem integração própria (Haylou, Samsung, Amazfit, Xiaomi, Apple Watch...):
/// o app da marca grava no Health Connect (Android) ou no Apple Saúde (iPhone) e o Clutch lê de
/// lá. Só leitura: treinos e frequência cardíaca. O servidor não duplica o mesmo registro.
class PhoneHealthSync {
  PhoneHealthSync(this._api, {Health? health, Future<SharedPreferences> Function()? prefs, bool? ios})
      : _health = health ?? Health(),
        _prefs = prefs ?? SharedPreferences.getInstance,
        ios = ios ?? Platform.isIOS;

  final EnduranceApi _api;
  final Health _health;
  final Future<SharedPreferences> Function() _prefs;
  final bool ios;

  /// No Android o plugin soma distância, calorias e passos dos registros dentro do treino: sem
  /// essas leituras a de treinos falha. No iPhone os totais vêm do próprio treino.
  List<HealthDataType> get types => ios
      ? const [HealthDataType.WORKOUT, HealthDataType.HEART_RATE]
      : const [
          HealthDataType.WORKOUT,
          HealthDataType.HEART_RATE,
          HealthDataType.DISTANCE_DELTA,
          HealthDataType.TOTAL_CALORIES_BURNED,
          HealthDataType.STEPS,
        ];
  static const enabledKey = 'phone_health_enabled';
  static const lastSyncKey = 'phone_health_last_sync';

  /// Janela lida a cada sincronização. ponytail: 30 dias é o que o Health Connect libera sem a
  /// permissão de histórico; pedir `READ_HEALTH_DATA_HISTORY` se alguém quiser trazer mais.
  static const window = Duration(days: 30);

  /// Sincronização automática ao abrir o app no máximo a cada 30 min.
  static const autoEvery = Duration(minutes: 30);

  /// Apps cujo treino já chega por integração direta (ou é do próprio Clutch): ler de novo pelo
  /// celular só traria uma cópia pior.
  static const garminApp = 'com.garmin.android.apps.connectmobile';
  static const ownApps = {'br.app.clutch', 'br.app.clutch.dev'};

  String get name => ios ? 'Apple Saúde' : 'Health Connect';
  String get source => ios ? 'appleHealth' : 'healthConnect';

  Future<bool> isEnabled() async => (await _prefs()).getBool(enabledKey) ?? false;

  Future<DateTime?> lastSync() async {
    final ms = (await _prefs()).getInt(lastSyncKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// No Android, o Health Connect pode faltar (Android 13 ou menos sem o app instalado).
  Future<bool> isAvailable() async {
    if (ios) return true;
    await _health.configure();
    return _health.isHealthConnectAvailable();
  }

  Future<void> install() => _health.installHealthConnect();

  /// Pede a leitura de treinos e frequência cardíaca. Devolve se a pessoa autorizou.
  Future<bool> connect() async {
    await _health.configure();
    final ok = await _health.requestAuthorization(types, permissions: types.map((_) => HealthDataAccess.READ).toList());
    if (ok) await (await _prefs()).setBool(enabledKey, true);
    return ok;
  }

  Future<void> disconnect() async {
    final p = await _prefs();
    await p.remove(enabledKey);
    await p.remove(lastSyncKey);
    if (!ios) {
      try {
        await _health.revokePermissions();
      } catch (_) {/* sem permissão para revogar: só deixa de ler */}
    }
  }

  /// Ao abrir o app: só se estiver ligado e a última leitura tiver mais de [autoEvery].
  Future<PhoneHealthResult?> autoSync({required bool skipGarmin, DateTime? now}) async {
    if (!await isEnabled()) return null;
    final last = await lastSync();
    if (last != null && (now ?? DateTime.now()).difference(last) < autoEvery) return null;
    return sync(skipGarmin: skipGarmin, now: now);
  }

  Future<PhoneHealthResult> sync({required bool skipGarmin, DateTime? now}) async {
    final end = now ?? DateTime.now();
    final start = end.subtract(window);
    await _health.configure();
    final List<HealthDataPoint> workouts, heart;
    try {
      workouts = await _health.getHealthDataFromTypes(types: const [HealthDataType.WORKOUT], startTime: start, endTime: end);
      heart = await _health.getHealthDataFromTypes(types: const [HealthDataType.HEART_RATE], startTime: start, endTime: end);
    } catch (e) {
      return PhoneHealthResult(0, 0, 'Não foi possível ler o $name. Confira as permissões do Clutch nele.');
    }
    var imported = 0, failed = 0;
    String? error;
    for (final w in workouts) {
      if (ownApps.contains(w.sourceId) || (skipGarmin && w.sourceId == garminApp)) continue;
      final request = importRequest(w, heart, source, ios: ios);
      if (request == null) continue;
      final result = await _api.importActivity(request);
      if (!result.isSuccess) {
        failed++;
        error ??= result.error;
      } else if (!result.value!.duplicate) {
        imported++;
      }
    }
    if (failed == 0) await (await _prefs()).setInt(lastSyncKey, end.millisecondsSinceEpoch);
    return PhoneHealthResult(imported, failed, error);
  }

  /// Modalidade do Clutch para o tipo de treino do celular; nulo = não é endurance (musculação,
  /// ioga...) e não entra.
  static (String sport, String? variant, String name)? sportOf(HealthWorkoutActivityType t) => switch (t) {
        HealthWorkoutActivityType.RUNNING => ('run', null, 'Corrida'),
        HealthWorkoutActivityType.RUNNING_TREADMILL => ('run', 'treadmill', 'Corrida na esteira'),
        HealthWorkoutActivityType.BIKING => ('ride', 'outdoor', 'Pedal'),
        HealthWorkoutActivityType.BIKING_STATIONARY => ('ride', 'indoor', 'Pedal indoor'),
        HealthWorkoutActivityType.SWIMMING || HealthWorkoutActivityType.SWIMMING_POOL => ('swim', 'pool', 'Natação'),
        HealthWorkoutActivityType.SWIMMING_OPEN_WATER => ('swim', 'openwater', 'Natação em águas abertas'),
        HealthWorkoutActivityType.WALKING => ('other', null, 'Caminhada'),
        HealthWorkoutActivityType.HIKING => ('other', null, 'Trilha'),
        HealthWorkoutActivityType.ROWING => ('other', null, 'Remo'),
        _ => null,
      };

  /// Monta o envio de um treino com a frequência cardíaca lida dentro dele (função pura).
  static ImportEnduranceActivityRequest? importRequest(HealthDataPoint w, List<HealthDataPoint> heart, String source, {bool ios = false}) {
    final value = w.value;
    if (value is! WorkoutHealthValue) return null;
    final sport = sportOf(value.workoutActivityType);
    if (sport == null) return null;
    final elapsed = w.dateTo.difference(w.dateFrom).inSeconds;
    if (elapsed <= 0) return null;
    final samples = <HeartRateSample>[];
    for (final h in heart) {
      final bpm = h.value is NumericHealthValue ? (h.value as NumericHealthValue).numericValue.round() : null;
      final t = h.dateFrom.difference(w.dateFrom).inSeconds;
      if (bpm == null || t < 0 || t > elapsed) continue;
      samples.add(HeartRateSample(t, bpm));
    }
    samples.sort((a, b) => a.t.compareTo(b.t));
    final distance = value.totalDistance;
    return ImportEnduranceActivityRequest(
      source: source,
      externalId: w.uuid,
      sport: sport.$1,
      variant: sport.$2,
      name: sport.$3,
      startedAt: w.dateFrom,
      timeZoneOffsetMinutes: w.dateFrom.toLocal().timeZoneOffset.inMinutes,
      elapsedSeconds: elapsed,
      distanceMeters: distance == null || distance <= 0 ? null : distance.toDouble(),
      calories: value.totalEnergyBurned,
      // No Android o `sourceName` é o pacote (com.xxx); só o modelo do aparelho serve de nome.
      deviceName: w.deviceModel ?? (ios && w.sourceName.isNotEmpty ? w.sourceName : null),
      heartRate: samples,
    );
  }
}

class PhoneHealthResult {
  const PhoneHealthResult(this.imported, this.failed, this.error);
  final int imported, failed;
  final String? error;
}
