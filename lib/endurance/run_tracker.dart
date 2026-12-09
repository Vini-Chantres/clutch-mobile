import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'endurance_logic.dart' show haversine;
import 'endurance_models.dart';

/// Uma leitura do GPS.
typedef GpsFix = ({DateTime timestamp, double lat, double lon, double? alt, double accuracy});

/// O resumo que a tela consulta a cada segundo (`enduranceRun.status`). [error]: 1 = sem
/// permissão, 2 = sem sinal/GPS desligado, 3 = demorou.
typedef GpsStatus = ({int distance, int points, int? accuracy, int? error, double? speed});

/// `endurance-run.js` no app nativo: GPS em primeiro plano, tela acesa e alerta na troca de
/// etapa. Os pontos ficam aqui até o fim; a distância é só para a tela — a que vale a API
/// recalcula a partir dos pontos. Com a tela apagada o GPS segue (`NativeRunTracker` do APP): no
/// Android pelo serviço em primeiro plano do geolocator (notificação "Treino em andamento"), no
/// iOS pelo modo de localização em segundo plano. Os dois só pedem a localização "durante o uso".
class RunTracker {
  RunTracker({
    Stream<GpsFix> Function()? positions,
    Future<void> Function(bool on)? keepAwake,
    void Function()? alert,
    DateTime Function()? now,
  })  : _positions = positions ?? _devicePositions,
        _keepAwake = keepAwake ?? _wakelock,
        _alert = alert ?? _beep,
        _now = now ?? DateTime.now;

  static const maxAccuracy = 50.0; // leitura com erro maior que isso (m) é descartada
  static const maxSpeed = 30.0; // salto acima disso (m/s) é ruído do GPS
  static const maxPoints = 50000;

  /// `IRunTracker.WorksWithScreenOff`: no app nativo o GPS segue com a tela bloqueada.
  static const worksWithScreenOff = true;

  final Stream<GpsFix> Function() _positions;
  final Future<void> Function(bool on) _keepAwake;
  final void Function() _alert;
  final DateTime Function() _now;

  StreamSubscription<GpsFix>? _sub;
  DateTime? _start;
  bool _paused = false, _resumed = false;
  final List<TrackPoint> _points = [];
  double _distance = 0;
  TrackPoint? _last;
  double? _lastAcc;
  int? _error;

  /// Começa a gravar. Devolve o início e o fuso do aparelho em minutos (o mesmo sinal que a
  /// API guarda).
  ({DateTime startedAt, int offset}) start(bool useGps) {
    final start = _start = _now();
    _paused = false;
    _resumed = false;
    _points.clear();
    _distance = 0;
    _last = null;
    _lastAcc = null;
    _error = null;
    _keepAwake(true).catchError((_) {}); // sem wake lock a tela pode apagar e o GPS para junto
    if (useGps) {
      _sub = _positions().listen(onPosition, onError: (Object e) => _error = errorCode(e));
    }
    return (startedAt: start, offset: start.timeZoneOffset.inMinutes);
  }

  /// Pausado, o GPS continua ligado (para não perder o sinal), mas os pontos não entram.
  void pause(bool value) {
    _paused = value;
    if (!value) _resumed = true;
  }

  /// Uma leitura nova (público para os testes alimentarem sem GPS).
  void onPosition(GpsFix fix) {
    _lastAcc = fix.accuracy;
    _error = null;
    final start = _start;
    if (start == null || _paused || _points.length >= maxPoints) return;
    final t = (fix.timestamp.difference(start).inMilliseconds / 1000).round();
    final acc = fix.accuracy.round().toDouble();
    if (t < 0 || acc > maxAccuracy) return;
    final alt = fix.alt == null ? null : (fix.alt! * 10).round() / 10;
    var resumed = false;
    if (_resumed && _points.isNotEmpty) {
      resumed = true; // a API também não conta o trecho da pausa
    } else if (_last case final last?) {
      final dt = t - last.t;
      if (dt <= 0) return;
      final d = haversine(last.lat, last.lon, fix.lat, fix.lon);
      if (d / dt > maxSpeed) return;
      _distance += d;
    }
    _resumed = false;
    final p = TrackPoint(t, fix.lat, fix.lon, alt, acc, resumed);
    _points.add(p);
    _last = p;
  }

  GpsStatus status() {
    double? speed;
    if (_points.length > 1) {
      final end = _points.last;
      var i = _points.length - 1;
      while (i > 0 && end.t - _points[i - 1].t <= 15) {
        i--;
      }
      final span = end.t - _points[i].t;
      var d = 0.0;
      for (var k = i + 1; k < _points.length; k++) {
        d += haversine(_points[k - 1].lat, _points[k - 1].lon, _points[k].lat, _points[k].lon);
      }
      if (span > 0) speed = d / span;
    }
    return (
      distance: _distance.round(),
      points: _points.length,
      accuracy: _lastAcc?.round(),
      error: _error,
      speed: speed,
    );
  }

  /// Para o GPS, solta a tela e devolve os pontos.
  Future<List<TrackPoint>> stop() async {
    await _sub?.cancel();
    _sub = null;
    _start = null;
    await _keepAwake(false).catchError((_) {});
    return List.of(_points);
  }

  /// Troca de etapa: o mesmo bipe/vibração do fim do descanso da musculação.
  void alert() => _alert();

  static int errorCode(Object e) => switch (e) {
        PermissionDeniedException() => 1,
        TimeoutException() => 3,
        _ => 2,
      };

  static Future<void> _wakelock(bool on) => on ? WakelockPlus.enable() : WakelockPlus.disable();

  static void _beep() {
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.vibrate();
  }

  /// Permissão "durante o uso" e leituras de alta precisão sem filtro de distância
  /// (`enableHighAccuracy`, `maximumAge: 0`).
  static Stream<GpsFix> _devicePositions() async* {
    if (!await Geolocator.isLocationServiceEnabled()) throw const LocationServiceDisabledException();
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const PermissionDeniedException('Sem permissão de localização.');
    }
    // Android 13+: sem esta, o serviço roda igual, só a notificação não aparece.
    await FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission()
        .catchError((_) => null);
    yield* Geolocator.getPositionStream(locationSettings: _settings()).map((p) => (
          timestamp: p.timestamp,
          lat: p.latitude,
          lon: p.longitude,
          // O Android manda 0 quando não tem altitude.
          alt: p.altitude == 0 && p.altitudeAccuracy == 0 ? null : p.altitude,
          accuracy: p.accuracy,
        ));
  }

  /// Toda leitura, sem filtro de distância (a filtragem é a de [onPosition]), e o GPS seguindo com
  /// a tela bloqueada.
  static LocationSettings _settings() => switch (defaultTargetPlatform) {
        TargetPlatform.android => AndroidSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 1),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Treino em andamento',
              notificationText: 'O GPS segue registrando o percurso.',
              notificationChannelName: 'Treino em andamento',
              notificationIcon: AndroidResource(name: 'ic_stat_clutch', defType: 'drawable'),
              setOngoing: true,
            ),
          ),
        TargetPlatform.iOS => AppleSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 0,
            activityType: ActivityType.fitness,
            pauseLocationUpdatesAutomatically: false,
            allowBackgroundLocationUpdates: true,
            showBackgroundLocationIndicator: true,
          ),
        _ => const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0),
      };
}
