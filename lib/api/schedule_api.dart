import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

// `ScheduleModels.cs`: espelham os DTOs de Application.Schedule na API. O lembrete e o
// calendário externo (`ReminderPreference`, `CalendarFeed`) já estão no `UserApi`, que é
// quem usa nas Configurações.

/// Data e hora com o deslocamento local, no formato "O" do .NET: o campo de horário
/// entrega hora de parede, e carimbar o fuso aqui é o que faz "14h" chegar como 14h.
String offsetIso(DateTime local) {
  String two(int v) => v.toString().padLeft(2, '0');
  final o = local.timeZoneOffset;
  final sign = o.isNegative ? '-' : '+';
  final m = o.inMinutes.abs();
  final frac = (local.millisecond * 10000 + local.microsecond * 10).toString().padLeft(7, '0');
  return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-${two(local.day)}'
      'T${two(local.hour)}:${two(local.minute)}:${two(local.second)}.$frac$sign${two(m ~/ 60)}:${two(m % 60)}';
}

class AppointmentProposal {
  const AppointmentProposal({required this.id, required this.authorName, required this.mine, required this.startsAt,
      required this.durationMinutes});

  factory AppointmentProposal.fromJson(Map<String, dynamic> j) => AppointmentProposal(
        id: j['id'] as String? ?? '',
        authorName: j['authorName'] as String? ?? '',
        mine: j['mine'] as bool? ?? false,
        startsAt: parseInstant(j['startsAt']),
        durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 0,
      );

  final String id, authorName;
  final bool mine;

  /// Na hora local.
  final DateTime startsAt;
  final int durationMinutes;
}

/// `Appointment`. Os campos que o início não usa têm padrão: a mesma classe serve à
/// agenda e aos painéis.
class Appointment {
  const Appointment({
    this.id = '',
    this.trainerId = '',
    this.trainerName = '',
    this.studentId = '',
    required this.studentName,
    required this.status,
    required this.startsAt,
    this.durationMinutes = 60,
    this.location,
    this.notes,
    this.awaitingMyAction = false,
    this.canRespond = false,
    this.canCancel = false,
    this.closedByName,
    this.closureReason,
    this.seriesId,
    this.seriesDescription,
    this.proposals = const [],
  });

  factory Appointment.fromJson(Map<String, dynamic> j) => Appointment(
        id: j['id'] as String? ?? '',
        trainerId: j['trainerId'] as String? ?? '',
        trainerName: j['trainerName'] as String? ?? '',
        studentId: j['studentId'] as String? ?? '',
        studentName: j['studentName'] as String? ?? '',
        status: j['status'] as String,
        startsAt: parseInstant(j['startsAt']),
        durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 60,
        location: j['location'] as String?,
        notes: j['notes'] as String?,
        awaitingMyAction: j['awaitingMyAction'] as bool? ?? false,
        canRespond: j['canRespond'] as bool? ?? false,
        canCancel: j['canCancel'] as bool? ?? false,
        closedByName: j['closedByName'] as String?,
        closureReason: j['closureReason'] as String?,
        seriesId: j['seriesId'] as String?,
        seriesDescription: j['seriesDescription'] as String?,
        proposals: [
          for (final p in (j['proposals'] as List? ?? const [])) AppointmentProposal.fromJson(p as Map<String, dynamic>),
        ],
      );

  final String id, trainerId, trainerName, studentId, studentName, status;

  /// Já na hora local (`LocalStart`).
  final DateTime startsAt;
  final int durationMinutes;
  final String? location, notes, closedByName, closureReason, seriesId, seriesDescription;
  final bool awaitingMyAction, canRespond, canCancel;
  final List<AppointmentProposal> proposals;

  DateTime get day => DateTime(startsAt.year, startsAt.month, startsAt.day);
  bool get isOpen => status == 'proposed' || status == 'confirmed';
}

class TimeBlock {
  const TimeBlock({required this.id, required this.startsAt, required this.endsAt, this.reason});

  factory TimeBlock.fromJson(Map<String, dynamic> j) => TimeBlock(
        id: j['id'] as String,
        startsAt: parseInstant(j['startsAt']),
        endsAt: parseInstant(j['endsAt']),
        reason: j['reason'] as String?,
      );

  final String id;

  /// Na hora local.
  final DateTime startsAt, endsAt;
  final String? reason;

  DateTime get day => DateTime(startsAt.year, startsAt.month, startsAt.day);
}

class ScheduleMonth {
  const ScheduleMonth(this.appointments, this.blocks);

  factory ScheduleMonth.fromJson(Map<String, dynamic> j) => ScheduleMonth(
        [for (final a in (j['appointments'] as List? ?? const [])) Appointment.fromJson(a as Map<String, dynamic>)],
        [for (final b in (j['blocks'] as List? ?? const [])) TimeBlock.fromJson(b as Map<String, dynamic>)],
      );

  final List<Appointment> appointments;
  final List<TimeBlock> blocks;
}

/// `ScheduleApi.cs`: agenda de consultas.
class ScheduleApi {
  const ScheduleApi(this._api);
  final ApiClient _api;

  static Appointment _appt(dynamic d) => Appointment.fromJson(d as Map<String, dynamic>);

  /// Consultas e bloqueios do intervalo (a grade visível).
  Future<ApiResult<ScheduleMonth>> get(DateTime from, DateTime to) => _api.call('GET',
      'api/agenda?from=${Uri.encodeQueryComponent(offsetIso(from))}&to=${Uri.encodeQueryComponent(offsetIso(to))}',
      parse: (d) => ScheduleMonth.fromJson(d as Map<String, dynamic>));

  /// Consultas futuras esperando uma palavra minha: o contador do menu é o tamanho desta lista.
  Future<ApiResult<List<Appointment>>> listPending() =>
      _api.call('GET', 'api/agenda/pendentes', parse: (d) => [for (final a in d as List) _appt(a)]);

  Future<ApiResult<Appointment>> propose({
    required String studentId,
    required DateTime startsAt,
    required int durationMinutes,
    String? location,
    String? notes,
  }) =>
      _api.call('POST', 'api/agenda',
          body: {
            'studentId': studentId,
            'startsAt': offsetIso(startsAt),
            'durationMinutes': durationMinutes,
            'location': location,
            'notes': notes,
          },
          parse: _appt);

  /// Contraproposta — também é o "pedir remarcação" de uma confirmada.
  Future<ApiResult<Appointment>> counterPropose(String id, DateTime startsAt, int durationMinutes) =>
      _api.call('POST', 'api/agenda/$id/propor',
          body: {'startsAt': offsetIso(startsAt), 'durationMinutes': durationMinutes}, parse: _appt);

  Future<ApiResult<Appointment>> accept(String id) => _api.call('POST', 'api/agenda/$id/aceitar', parse: _appt);

  Future<ApiResult<Appointment>> decline(String id, String? reason) =>
      _api.call('POST', 'api/agenda/$id/recusar', body: {'reason': reason}, parse: _appt);

  Future<ApiResult<Appointment>> cancel(String id, String? reason) =>
      _api.call('POST', 'api/agenda/$id/cancelar', body: {'reason': reason}, parse: _appt);

  /// Cria a recorrência e já marca a primeira consulta.
  Future<ApiResult<Appointment>> createSeries({
    required String studentId,
    required DateTime startsAt,
    required int durationMinutes,
    String? location,
    required int intervalCount,
    required String intervalUnit,
  }) =>
      _api.call('POST', 'api/agenda/series',
          body: {
            'studentId': studentId,
            'startsAt': offsetIso(startsAt),
            'durationMinutes': durationMinutes,
            'location': location,
            'intervalCount': intervalCount,
            'intervalUnit': intervalUnit,
          },
          parse: _appt);

  /// Encerra a recorrência; as consultas já marcadas ficam. 204 sem corpo.
  Future<ApiResult<bool>> endSeries(String id) =>
      _api.call('DELETE', 'api/agenda/series/$id', parse: (_) => true, allowNull: true);

  Future<ApiResult<TimeBlock>> block(DateTime startsAt, DateTime endsAt, String? reason) =>
      _api.call('POST', 'api/agenda/bloqueios',
          body: {'startsAt': offsetIso(startsAt), 'endsAt': offsetIso(endsAt), 'reason': reason},
          parse: (d) => TimeBlock.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<bool>> unblock(String id) =>
      _api.call('DELETE', 'api/agenda/bloqueios/$id', parse: (_) => true, allowNull: true);
}
