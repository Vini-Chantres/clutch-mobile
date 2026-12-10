import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import 'active_workout_state.dart';

/// `MauiRestNotifier`: notificação do sistema no fim do descanso, para o app em segundo
/// plano ou com a tela bloqueada. Com o app aberto quem avisa é o bipe + vibração da
/// página; por isso só há aviso agendado enquanto o app está fora da tela, e ele é
/// cancelado na volta — nunca os dois avisos juntos.
///
/// No Android o horário exato depende da permissão "Alarmes e lembretes"
/// (SCHEDULE_EXACT_ALARM); sem ela cai no alarme inexato, que pode atrasar.
class NativeRestNotifier with WidgetsBindingObserver implements RestNotifier {
  NativeRestNotifier([FlutterLocalNotificationsPlugin? plugin]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const channelId = 'fim-do-descanso';
  static const _notificationId = 4101;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;
  DateTime? _endAt;
  String _exercise = '';
  DateTime? _scheduledAt;
  bool _background = false;
  bool _permissionAsked = false;

  /// Prepara o plugin e passa a ouvir o ciclo de vida do app. Falha aqui só deixa sem aviso.
  Future<void> init() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          // Res/drawable/ic_stat_clutch.xml: silhueta de uma cor, como no MAUI.
          android: AndroidInitializationSettings('ic_stat_clutch'),
          // A permissão é pedida no primeiro descanso, não ao abrir o app.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void setRestEnd(DateTime? endAt, String exerciseName) {
    _endAt = endAt;
    _exercise = exerciseName;
    // Pedido no primeiro descanso, quando o usuário entende para que serve.
    if (endAt != null && !_permissionAsked) {
      _permissionAsked = true;
      _askPermission();
    }
    if (_background) _reschedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        if (!_background) {
          _background = true;
          _reschedule();
        }
      case AppLifecycleState.resumed:
        _background = false;
        _scheduledAt = null;
        // De volta ao app, a página avisa sozinha; tira também o aviso já entregue.
        if (_ready) _plugin.cancel(id: _notificationId).catchError((_) {});
      default:
        break;
    }
  }

  Future<void> _reschedule() async {
    if (!_ready) return;
    final now = DateTime.now().toUtc();
    // Só cancela aviso que ainda não tocou: o descanso vencido em segundo plano informa
    // "sem descanso" no mesmo instante em que o aviso aparece, e cancelar o apagaria.
    final pending = _scheduledAt;
    try {
      if (pending != null && pending.isAfter(now)) await _plugin.cancel(id: _notificationId);
      _scheduledAt = null;
      final at = _endAt;
      if (at == null || !at.isAfter(now)) return;
      _scheduledAt = at;

      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final exact = await android?.canScheduleExactNotifications() ?? false;
      await _plugin.zonedSchedule(
        id: _notificationId,
        title: 'Descanso encerrado',
        body: 'Hora da próxima série de $_exercise.',
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(channelId, 'Fim do descanso',
              importance: Importance.high, priority: Priority.high, icon: 'ic_stat_clutch'),
          iOS: DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
        ),
      );
    } catch (_) {
      // Aviso é conforto: sem ele o treino segue com o bipe da página.
    }
  }

  Future<void> _askPermission() async {
    if (!_ready) return;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        // Recusou a notificação: não há aviso para ser exato, então não abre "Alarmes e
        // lembretes" (a tela do sistema aparecia logo depois do "Não permitir").
        final allowed = await android.requestNotificationsPermission();
        if (allowed == true && await android.canScheduleExactNotifications() != true) {
          await android.requestExactAlarmsPermission();
        }
      }
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    } catch (_) {
      // Sem permissão o treino segue com o bipe da página.
    }
  }
}

/// `MauiHapticAlert`: dois toques curtos separados por uma pausa, o mesmo padrão do web.
class DeviceHapticAlert implements HapticAlert {
  const DeviceHapticAlert();

  @override
  Future<void> vibrate() async {
    try {
      await HapticFeedback.vibrate();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await HapticFeedback.vibrate();
    } catch (_) {
      // Aparelho sem motor de vibração: o alerta segue só com o som.
    }
  }
}

/// Testes e cabeças sem motor: não vibra.
class SilentHapticAlert implements HapticAlert {
  const SilentHapticAlert();
  @override
  Future<void> vibrate() async {}
}
