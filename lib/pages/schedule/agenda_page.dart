import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/dashboard_api.dart' show DashboardApi, StudentRosterItem;
import '../../api/endurance_api.dart';
import '../../api/schedule_api.dart';
import '../../api/season_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_models.dart' show EnduranceCalendar;
import '../../season/season_training_models.dart' show SeasonTrainingWeek;
import '../../layout/pending_counts.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/schedule/appointment_card.dart';
import '../../widgets/surfaces.dart';
import '../links/link_widgets.dart' show SectionTitle;
import '../system_pages.dart';

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Os 42 dias da grade: começa na segunda anterior ao dia 1 e fecha 6 semanas. Número
/// fixo evita a grade pular de altura ao trocar de mês.
List<DateTime> agendaGridDays(DateTime cursor) {
  final first = DateTime(cursor.year, cursor.month, 1);
  final back = first.weekday - 1;
  return [for (var i = 0; i < 42; i++) DateTime(first.year, first.month, 1 - back + i)];
}

/// `Cadencia()`: "1:Weeks" → (1, "Weeks"). Zero = não repete.
(int, String) agendaCadence(String repeat) {
  final parts = repeat.split(':');
  final n = parts.length == 2 ? int.tryParse(parts[0]) : null;
  return n == null ? (0, '') : (n, parts[1]);
}

/// `?quando=yyyy-MM-ddTHH:mm` (horário vazio clicado na semana do Início).
DateTime? parseAgendaWhen(String? v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$').firstMatch(v ?? '');
  if (m == null) return null;
  final p = [for (var i = 1; i <= 5; i++) int.parse(m.group(i)!)];
  final d = DateTime(p[0], p[1], p[2], p[3], p[4]);
  // Data inválida (31/02) não vira outro dia em silêncio.
  return d.month == p[1] && d.day == p[2] ? d : null;
}

/// Treino agendado no Calendário do aluno (`CalItem` do APP): endurance ou musculação da temporada.
@immutable
class CalItem {
  const CalItem(this.date, this.order, this.icon, this.title, this.description, this.href, this.done);

  final DateTime date;
  final int order;
  final String icon, title, description, href;
  final bool done;
}

int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Semanas da temporada que cruzam a janela `[from, to]` (1-based, presas a `1..weeks`).
(int, int) seasonWeeksInRange(DateTime start, int weeks, DateTime from, DateTime to) {
  final first = _daysBetween(start, from) ~/ 7 + 1;
  final last = _daysBetween(start, to) ~/ 7 + 1;
  return (first < 1 ? 1 : first, last > weeks ? weeks : last);
}

/// `LoadWorkouts` do APP: endurance vem do calendário dele (sem os pulados); a musculação da
/// temporada vem das semanas, só o que é academia e já foi liberado. Ordenar fica com quem lê.
List<CalItem> calendarWorkoutItems(
    EnduranceCalendar? endurance, List<SeasonTrainingWeek> weeks, DateTime from, DateTime to) {
  final day0 = _dateOnly(from), day1 = _dateOnly(to);
  return [
    for (final w in endurance?.workouts ?? const [])
      if (w.status != 'skipped')
        CalItem(_dateOnly(w.date), w.orderInDay, EnduranceFormat.sportIcon(w.sport), EnduranceFormat.sportName(w.sport),
            w.name, '/treinos/endurance', w.completedActivityId != null),
    for (final week in weeks)
      for (final x in week.sessions)
        if (x.gym && x.released && x.status != 'skipped' && !x.date.isBefore(day0) && !x.date.isAfter(day1))
          CalItem(_dateOnly(x.date), 100 + x.modalityIndex, 'gym', 'Musculação', x.title, '/temporada', false),
  ];
}

/// `Agenda.razor` (`/agenda`): convites pendentes, grade do mês, lista do dia e, para o
/// personal, marcar consulta (com recorrência) e bloquear horário.
class AgendaPage extends StatefulWidget {
  const AgendaPage({super.key, this.students = const [], this.kind, this.when});

  /// `?aluno=...&aluno=...`: fila vinda de Meus alunos, marcada um por vez.
  final List<String> students;

  /// `?tipo=avaliacao` já preenche a observação.
  final String? kind;

  /// `?quando=...`: o formulário já abre nesse horário.
  final String? when;

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  static const _weekdays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

  /// Opções fechadas em vez de número + unidade: ninguém pede "a cada 11 dias".
  static const _repeats = [
    ('', 'Não repete'),
    ('1:Weeks', 'Toda semana'),
    ('2:Weeks', 'A cada 2 semanas'),
    ('1:Months', 'Todo mês'),
    ('3:Days', 'A cada 3 dias'),
  ];

  late final _api = ScheduleApi(context.read<ApiClient>());

  ScheduleMonth? _month;
  List<Appointment>? _pending;
  bool _showPending = true;
  List<StudentRosterItem>? _students;
  List<CalItem> _workouts = const [];
  DateTime _cursor = _dateOnly(DateTime.now());
  DateTime _selected = _dateOnly(DateTime.now());
  bool _loading = true, _busy = false;
  String? _error, _info;

  // Contraproposta
  String? _counterFor;
  DateTime? _counterAt;
  final _counterDuration = TextEditingController(text: '60');

  // Encerramento (recusa ou cancelamento), com motivo opcional
  String? _closingFor;
  bool _closingIsDecline = false;
  final _closeReason = TextEditingController();

  // Nova consulta
  String _newStudentId = '';
  String _newRepeat = '';
  DateTime? _newAt;
  final _newDuration = TextEditingController(text: '60');
  final _newLocation = TextEditingController();
  final _newNotes = TextEditingController();
  List<String> _queue = [];

  // Bloqueio
  DateTime? _blockFrom, _blockTo;
  final _blockReason = TextEditingController();

  bool get _isTrainer => context.read<AuthState>().currentUser?.role == Roles.personal;
  bool get _isStudent => context.read<AuthState>().currentUser?.role == Roles.student;
  static DateTime get _today => _dateOnly(DateTime.now());
  bool get _inTodayMonth => _cursor.year == _today.year && _cursor.month == _today.month;

  /// `MMMM 'de' yyyy` com o `text-transform: capitalize` do `.cal-title`.
  String get _monthLabel => '${kMonthsPt[_cursor.month - 1]} de ${_cursor.year}'
      .split(' ')
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  @override
  void initState() {
    super.initState();
    final when = parseAgendaWhen(widget.when);
    if (when != null) {
      _newAt = when;
      _selected = _dateOnly(when);
      _cursor = _selected;
    }
    _init();
  }

  @override
  void dispose() {
    for (final c in [_counterDuration, _closeReason, _newDuration, _newLocation, _newNotes, _blockReason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    await _load();
    if (!mounted || !_isTrainer) return;
    final roster = await DashboardApi(context.read<ApiClient>()).studentRoster();
    if (!mounted) return;
    setState(() {
      if (roster.isSuccess) _students = roster.value;
      final students = _students;
      if (students != null && widget.students.isNotEmpty) {
        _queue = widget.students.where((id) => students.any((s) => s.studentId == id)).toSet().toList();
        if (_queue.isNotEmpty) _newStudentId = _queue.first;
        if (widget.kind == 'avaliacao') _newNotes.text = 'Avaliação física';
      }
    });
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    // A janela é a grade inteira, não o mês: a grade mostra dias do mês vizinho.
    final days = agendaGridDays(_cursor);
    final from = days.first;
    final to = DateTime(days.last.year, days.last.month, days.last.day, 23, 59, 59, 999, 999);
    final result = await _api.get(from, to);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() => _month = result.value);
    if (_isStudent) {
      final workouts = await _loadWorkouts(from, days.last);
      if (!mounted) return;
      setState(() => _workouts = workouts);
    }

    // Pendentes abrangem o futuro inteiro, não o mês visível; o contador do menu é o
    // tamanho desta mesma lista.
    final pending = await _api.listPending();
    if (!mounted || !pending.isSuccess) return;
    setState(() => _pending = pending.value);
    context.read<PendingCounts>().appointments = pending.value!.length;
  }

  /// Falha em qualquer fonte deixa só as consultas: o calendário não trava por isso.
  Future<List<CalItem>> _loadWorkouts(DateTime from, DateTime to) async {
    final client = context.read<ApiClient>();
    final endurance = await EnduranceApi(client).getCalendar(null, from, to);
    final seasonApi = SeasonApi(client);
    final weeks = <SeasonTrainingWeek>[];
    final current = await seasonApi.current(null);
    final season = current.isSuccess ? current.value!.season : null;
    if (season != null && season.appliedAt != null) {
      final (first, last) = seasonWeeksInRange(season.draft.startDate, season.plan.weeks.length, from, to);
      for (var week = first; week <= last; week++) {
        final result = await seasonApi.week(season.id, week);
        if (result.isSuccess) weeks.add(result.value!);
      }
    }
    return calendarWorkoutItems(endurance.isSuccess ? endurance.value : null, weeks, from, to);
  }

  List<CalItem> _workoutsOf(DateTime day) =>
      _workouts.where((t) => t.date == day).toList()..sort((a, b) => a.order.compareTo(b.order));

  List<Appointment> _appointmentsOf(DateTime day) =>
      (_month?.appointments.where((a) => a.day == day).toList() ?? <Appointment>[])
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  List<TimeBlock> _blocksOf(DateTime day) => _month?.blocks.where((b) => b.day == day).toList() ?? const [];

  Future<void> _moveMonth(int delta) async {
    setState(() {
      _cursor = DateTime(_cursor.year, _cursor.month + delta, 1);
      _counterFor = null;
    });
    await _load();
  }

  Future<void> _goToday() async {
    setState(() {
      _cursor = _today;
      _selected = _today;
    });
    await _load();
  }

  void _openCounter(Appointment a) => setState(() {
        _counterFor = a.id;
        _counterAt = a.startsAt;
        _counterDuration.text = '${a.durationMinutes}';
      });

  void _openClose(String id, {required bool decline}) => setState(() {
        _closingFor = id;
        _closingIsDecline = decline;
        _closeReason.clear();
        _counterFor = null;
      });

  Future<bool> _run(Future<ApiResult<Object?>> Function() action, String success) async {
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final result = await action();
    if (!mounted) return false;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return false;
    }
    setState(() => _info = success);
    await _load();
    return true;
  }

  Future<void> _accept(String id) => _run(() => _api.accept(id), 'Consulta confirmada.');

  Future<void> _confirmClose(String id) async {
    final reason = _closeReason.text.trim().isEmpty ? null : _closeReason.text.trim();
    final ok = _closingIsDecline
        ? await _run(() => _api.decline(id, reason), 'Horário recusado.')
        : await _run(() => _api.cancel(id, reason), 'Consulta cancelada.');
    if (ok && mounted) setState(() => _closingFor = null);
  }

  int _minutes(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Future<void> _counterPropose(String id) async {
    final when = _counterAt;
    if (when == null) {
      setState(() => _error = 'Informe o novo horário.');
      return;
    }
    if (await _run(() => _api.counterPropose(id, when, _minutes(_counterDuration)), 'Novo horário proposto.') &&
        mounted) {
      setState(() => _counterFor = null);
    }
  }

  Future<void> _propose() async {
    final studentId = _newStudentId;
    if (studentId.isEmpty) {
      setState(() => _error = 'Escolha o aluno.');
      return;
    }
    final when = _newAt;
    if (when == null) {
      setState(() => _error = 'Informe o horário.');
      return;
    }
    final location = _newLocation.text.trim().isEmpty ? null : _newLocation.text;
    final notes = _newNotes.text.trim().isEmpty ? null : _newNotes.text.trim();
    final duration = _minutes(_newDuration);
    final (count, unit) = agendaCadence(_newRepeat);

    // Com repetição o endpoint é outro: cria a série E a primeira consulta.
    final ok = await _run(
        () => count > 0
            ? _api.createSeries(
                studentId: studentId,
                startsAt: when,
                durationMinutes: duration,
                location: location,
                intervalCount: count,
                intervalUnit: unit)
            : _api.propose(
                studentId: studentId, startsAt: when, durationMinutes: duration, location: location, notes: notes),
        'Convite enviado.');
    if (!ok || !mounted) return;
    setState(() {
      _queue.remove(studentId);
      if (_queue.isNotEmpty) {
        _newStudentId = _queue.first;
        _newAt = when.add(Duration(minutes: duration));
        return;
      }
      _newNotes.clear();
      _newAt = null;
      _newLocation.clear();
      // A cadência volta para "não repete": senão o convite seguinte abriria outra série calada.
      _newRepeat = '';
    });
  }

  Future<void> _endSeries(String seriesId) async {
    if (!await askConfirmation(context,
        title: 'Encerrar recorrência',
        message: 'Confirma o encerramento? Novas consultas desta série deixarão de ser geradas.')) {
      return;
    }
    // Encerrar é "não gere mais": as consultas já combinadas continuam na agenda.
    await _run(() => _api.endSeries(seriesId), 'Recorrência encerrada. As consultas já marcadas continuam.');
  }

  Future<void> _block() async {
    final from = _blockFrom, to = _blockTo;
    if (from == null || to == null) {
      setState(() => _error = 'Informe o período do bloqueio.');
      return;
    }
    final reason = _blockReason.text.trim().isEmpty ? null : _blockReason.text;
    if (await _run(() => _api.block(from, to, reason), 'Horário bloqueado.') && mounted) {
      setState(() {
        _blockFrom = null;
        _blockTo = null;
        _blockReason.clear();
      });
    }
  }

  Future<void> _unblock(String id) async {
    if (!await askConfirmation(context,
        title: 'Remover bloqueio', message: 'Confirma a remoção deste bloqueio da agenda?')) {
      return;
    }
    await _run(() => _api.unblock(id), 'Horário liberado.');
  }

  /// Formulários de encerramento e de contraproposta, dentro do cartão nos dois lugares
  /// onde ele aparece.
  Widget? _forms(Appointment a) {
    if (_closingFor != a.id && _counterFor != a.id) return null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          if (_closingFor == a.id) ...[
            AppTextField(label: 'Motivo (opcional)', controller: _closeReason, hint: 'Imprevisto, viagem...'),
            Wrap(spacing: AppSpace.x1, children: [
              ChipButton(
                  onPressed: _busy ? null : () => _confirmClose(a.id),
                  child: Text('${_closingIsDecline ? 'Recusar' : 'Cancelar'} consulta')),
              ChipButton(onPressed: _busy ? null : () => setState(() => _closingFor = null), child: const Text('Voltar')),
            ]),
          ],
          if (_counterFor == a.id) ...[
            DateTimeField(label: 'Novo horário', value: _counterAt, onChanged: (v) => setState(() => _counterAt = v)),
            AppTextField(label: 'Duração (min)', controller: _counterDuration, numeric: true),
            Wrap(spacing: AppSpace.x1, children: [
              ChipButton(onPressed: _busy ? null : () => _counterPropose(a.id), child: const Text('Enviar')),
              ChipButton(onPressed: _busy ? null : () => setState(() => _counterFor = null), child: const Text('Desistir')),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _card(Appointment a, {bool showDate = false}) => AppointmentCard(
        appointment: a,
        isTrainer: _isTrainer,
        showDate: showDate,
        busy: _busy,
        onAccept: _accept,
        onDecline: (id) => _openClose(id, decline: true),
        onCancel: (id) => _openClose(id, decline: false),
        onCounter: _openCounter,
        onEndSeries: _endSeries,
        child: _forms(a),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pending = _pending;
    final dayAppointments = _appointmentsOf(_selected);
    final dayBlocks = _blocksOf(_selected);
    final dayWorkouts = _workoutsOf(_selected);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Para o aluno a tela é o Calendário (2026-12-15): consultas e treinos no mesmo mês.
        PageTitle(_isStudent ? 'Calendário' : 'Agenda'),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],

        // Convite pendente não depende de achar o dia certo na grade: o painel mostra
        // TODOS os pendentes futuros, de qualquer mês.
        if (pending != null && pending.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  expanded: _showPending,
                  child: InkWell(
                    onTap: () => setState(() => _showPending = !_showPending),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: kMinTouch),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text.rich(TextSpan(
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                              children: [
                                TextSpan(text: '${pending.length}', style: mono(context)),
                                TextSpan(
                                    text: pending.length == 1 ? ' convite aguarda você' : ' convites aguardam você'),
                              ],
                            )),
                          ),
                          Text(_showPending ? '▾' : '▸', style: TextStyle(color: c.textMuted)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_showPending)
                  for (final a in pending) _card(a, showDate: true),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x2),
        ],

        // Grade do mês: encosta na borda do card para a célula passar dos 44 px de toque.
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  spacing: 12,
                  children: [
                    Semantics(
                        label: 'Mês anterior',
                        child: ChipButton(onPressed: () => _moveMonth(-1), child: const Text('‹'))),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(_monthLabel,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text)),
                      ),
                    ),
                    // Só aparece quando hoje some de vista.
                    if (!_inTodayMonth) ChipButton(onPressed: _goToday, child: const Text('Hoje')),
                    Semantics(
                        label: 'Próximo mês', child: ChipButton(onPressed: () => _moveMonth(1), child: const Text('›'))),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Skeleton(lines: 4))
              else
                _MonthGrid(
                  days: agendaGridDays(_cursor),
                  month: _cursor.month,
                  selected: _selected,
                  today: _today,
                  weekdays: _weekdays,
                  appointmentsOf: _appointmentsOf,
                  workoutsOf: _workoutsOf,
                  blockedOn: (d) => _blocksOf(d).isNotEmpty,
                  onSelect: (d) => setState(() => _selected = d),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.x2),

        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(fmtDate(_selected),
                    style: mono(context, size: 20, weight: FontWeight.w800, color: c.text)),
              ),
              const SizedBox(height: AppSpace.x1),
              if (dayAppointments.isEmpty && dayBlocks.isEmpty && dayWorkouts.isEmpty)
                const EmptyState(compact: true, iconName: 'clock', description: 'Nada marcado neste dia.'),
              for (final b in dayBlocks)
                Container(
                  margin: const EdgeInsets.only(bottom: AppSpace.x1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpace.x1),
                  color: c.surface2,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${fmtTime(b.startsAt)} – ${fmtTime(b.endsAt)}', style: mono(context, color: c.text)),
                      Text(b.reason ?? 'Horário bloqueado', style: TextStyle(color: c.text)),
                      if (_isTrainer)
                        ChipButton(onPressed: _busy ? null : () => _unblock(b.id), child: const Text('Liberar')),
                    ],
                  ),
                ),
              for (final t in dayWorkouts) _WorkoutCard(t),
              for (final a in dayAppointments) _card(a),
            ],
          ),
        ),

        if (_isTrainer) ...[
          const SizedBox(height: AppSpace.x2),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const SectionTitle('Marcar consulta'),
                if (_queue.isNotEmpty)
                  Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
                    const TextSpan(text: 'Vindo de Meus alunos: '),
                    TextSpan(text: '${_queue.length}', style: mono(context)),
                    TextSpan(
                        text: '${_queue.length == 1 ? ' aluno falta' : ' alunos faltam'} marcar. Depois de cada '
                            'convite, o próximo já vem escolhido, logo após o horário anterior.'),
                  ])),
                if (_students == null)
                  const Skeleton(lines: 2)
                else if (_students!.isEmpty)
                  const EmptyState(compact: true, iconName: 'group', description: 'Você ainda não tem alunos vinculados.')
                else ...[
                  AppSelect<String>(
                    key: ValueKey('aluno-$_newStudentId'),
                    label: 'Aluno',
                    value: _newStudentId,
                    options: [('', 'Escolha...'), for (final s in _students!) (s.studentId, s.name)],
                    onChanged: (v) => setState(() => _newStudentId = v),
                  ),
                  DateTimeField(label: 'Início', value: _newAt, onChanged: (v) => setState(() => _newAt = v)),
                  AppTextField(label: 'Duração (min)', controller: _newDuration, numeric: true),
                  AppTextField(label: 'Local', controller: _newLocation, hint: 'Academia, sala...'),
                  AppTextField(
                      label: 'Observação',
                      controller: _newNotes,
                      maxLength: 500,
                      hint: 'Avaliação física, retorno...'),
                  // Repetir é opção do convite: marcar a primeira e definir a cadência são o mesmo gesto.
                  AppSelect<String>(
                    key: ValueKey('repetir-$_newRepeat'),
                    label: 'Repetir',
                    value: _newRepeat,
                    options: _repeats,
                    onChanged: (v) => setState(() => _newRepeat = v),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton(label: 'Convidar', onPressed: _busy ? null : _propose),
                  ),
                ],
                const SizedBox(height: AppSpace.x1),
                const SectionTitle('Bloquear horário'),
                DateTimeField(label: 'De', value: _blockFrom, onChanged: (v) => setState(() => _blockFrom = v)),
                DateTimeField(label: 'Até', value: _blockTo, onChanged: (v) => setState(() => _blockTo = v)),
                AppTextField(label: 'Motivo', controller: _blockReason, hint: 'Almoço, férias...'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ChipButton(onPressed: _busy ? null : _block, child: const Text('Bloquear')),
                ),
              ],
            ),
          ),
        ],
      ],
      ),
    );
  }
}

/// `.cal-grid`: 7 colunas, linha de 1 px entre as células.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.days,
    required this.month,
    required this.selected,
    required this.today,
    required this.weekdays,
    required this.appointmentsOf,
    required this.workoutsOf,
    required this.blockedOn,
    required this.onSelect,
  });

  final List<DateTime> days;
  final int month;
  final DateTime selected, today;
  final List<String> weekdays;
  final List<Appointment> Function(DateTime) appointmentsOf;
  final List<CalItem> Function(DateTime) workoutsOf;
  final bool Function(DateTime) blockedOn;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    Widget day(DateTime d) {
      final appts = appointmentsOf(d);
      final workouts = workoutsOf(d);
      final isSelected = d == selected, isToday = d == today, other = d.month != month;
      final blocked = blockedOn(d);
      return Semantics(
        button: true,
        selected: isSelected,
        label: '${fmtDate(d)}${isToday ? ', hoje' : ''}${appts.isEmpty ? '' : ', ${appts.length} consulta(s)'}'
            '${workouts.isEmpty ? '' : ', ${workouts.length} treino(s)'}'
            '${blocked ? ', bloqueado' : ''}',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(d),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            color: isSelected ? c.surface2 : c.surface,
            child: Stack(
              // Número no centro mesmo sem marcador, como o `align-items: center` do site.
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
                  child: Column(
                    spacing: 3,
                    children: [
                      Opacity(
                        opacity: other ? 0.6 : 1,
                        child: Text('${d.day}',
                            style: mono(context,
                                size: 13.6,
                                color: other ? c.textMuted : c.text,
                                weight: isToday ? FontWeight.w800 : null)),
                      ),
                      // Marcador em bloco neutro, não terracota (regra 2).
                      if (appts.isNotEmpty)
                        Wrap(
                          spacing: 2,
                          runSpacing: 2,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final a in appts.take(3))
                              Container(
                                  width: 5, height: 5, color: a.status == 'confirmed' ? c.text : c.textMuted),
                          ],
                        ),
                      // Até 2 ícones de treino por dia (`.cal-icons`), em tom apagado.
                      if (workouts.isNotEmpty)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 2,
                          children: [for (final t in workouts.take(2)) AssetIcon(t.icon, size: 16, color: c.textMuted)],
                        ),
                    ],
                  ),
                ),
                // Dia bloqueado: régua sólida no rodapé (listra seria gradiente).
                if (blocked) Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 3, color: c.textMuted)),
              ],
            ),
          ),
        ),
      );
    }

    Widget row(List<Widget> cells) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 1,
            children: [for (final cell in cells) Expanded(child: cell)],
          ),
        );

    return Container(
      decoration: BoxDecoration(color: c.border, border: Border.symmetric(horizontal: BorderSide(color: c.border))),
      child: Column(
        spacing: 1,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row([
            for (final w in weekdays)
              Container(
                color: c.surface,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
                child: Text(w.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted, fontSize: 11.2, letterSpacing: 0.67)),
              ),
          ]),
          for (var w = 0; w < 6; w++) row([for (final d in days.skip(w * 7).take(7)) day(d)]),
        ],
      ),
    );
  }
}

/// `.cal-item`: ícone, modalidade e descrição curta; leva à tela do treino. Feito = "feito" em verde.
class _WorkoutCard extends StatelessWidget {
  const _WorkoutCard(this.item);

  final CalItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.x1),
      child: Semantics(
        button: true,
        label: '${item.title}, ${item.description}${item.done ? ', feito' : ''}',
        excludeSemantics: true,
        child: Material(
          color: c.surface2,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => context.go(item.href),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
                child: Row(
                  spacing: AppSpace.x2,
                  children: [
                    AssetIcon(item.icon, size: 20, color: c.text),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(item.title,
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, color: item.done ? c.textMuted : c.text)),
                          Text(item.description,
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.textMuted)),
                        ],
                      ),
                    ),
                    if (item.done) Text('feito', style: mono(context, size: 12, color: c.good)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `<input type="datetime-local">`: o campo abre o seletor de data e, em seguida, o de
/// hora do sistema. A hora é de parede; o fuso é carimbado no envio (`offsetIso`).
class DateTimeField extends StatelessWidget {
  const DateTimeField({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final initial = value ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return;
    onChanged(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: '$label${v == null ? '' : ', ${fmtDateTime(v)}'}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _pick(context),
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: c.fieldBg,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(v == null ? 'dd/mm/aaaa --:--' : fmtDateTime(v),
                  style: mono(context, size: 16, color: v == null ? c.textMuted : c.text)),
            ),
          ),
        ),
      ],
    );
  }
}
