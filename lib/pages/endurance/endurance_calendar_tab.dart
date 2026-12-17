import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/endurance_api.dart';
import '../../app/format.dart';
import '../../auth/models.dart' show formatDateOnly;
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_logic.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/endurance/endurance_parts.dart';
import '../../widgets/feedback.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/perf_parts.dart';
import '../plan_builder/builder_parts.dart' show AiBadge;
import 'endurance_ui.dart';
import 'free_session_form.dart';

const _weekDays = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
String _href(String path, String? ownerId, String sep) => ownerId == null ? path : '$path${sep}aluno=$ownerId';

/// Período do calendário: a semana de [anchor] ou as semanas inteiras do mês dele.
({DateTime from, DateTime to}) calendarRange(DateTime anchor, bool month) {
  if (!month) {
    final from = mondayOf(anchor);
    return (from: from, to: from.add(const Duration(days: 6)));
  }
  final first = DateTime(anchor.year, anchor.month, 1);
  final last = DateTime(anchor.year, anchor.month + 1, 0);
  return (from: mondayOf(first), to: mondayOf(last).add(const Duration(days: 6)));
}

/// `EnduranceCalendarTab.razor`: no celular a semana é uma lista vertical (um dia por linha) e
/// o mês uma grade de 7 colunas. O treino de hoje abre o topo.
class EnduranceCalendarTab extends StatefulWidget {
  const EnduranceCalendarTab({super.key, this.ownerId, this.isPersonal = false, this.today});

  final String? ownerId;
  final bool isPersonal;

  /// Hoje fixo nos testes.
  final DateTime? today;

  @override
  State<EnduranceCalendarTab> createState() => _EnduranceCalendarTabState();
}

class _EnduranceCalendarTabState extends State<EnduranceCalendarTab> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  late final DateTime _today = _day(widget.today ?? DateTime.now());
  late DateTime _anchor = _today;
  late DateTime _from, _to;
  bool _month = false, _busy = false;
  EnduranceCalendar? _calendar;
  ScheduledWorkout? _todayDetail;
  String? _error, _note;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = calendarRange(_anchor, _month);
    setState(() {
      _from = r.from;
      _to = r.to;
      _calendar = null;
    });
    final result = await _api.getCalendar(widget.ownerId, _from, _to);
    if (!mounted) return;
    ScheduledWorkout? detail;
    // O card de hoje precisa do status do relógio, que só vem no detalhe (e só para o dono).
    final today = result.value == null ? null : _todayWorkout(result.value!);
    if (widget.ownerId == null && today != null) detail = (await _api.getScheduled(today.id)).value;
    if (!mounted) return;
    setState(() {
      _error = result.isSuccess ? null : result.error;
      _calendar = result.value;
      _todayDetail = detail;
    });
  }

  ScheduledWorkoutSummary? _todayWorkout(EnduranceCalendar cal) =>
      cal.workouts.where((w) => _same(w.date, _today) && w.status == 'planned').firstOrNull;

  List<ScheduledWorkoutSummary> _workoutsOn(DateTime d) =>
      _calendar!.workouts.where((w) => _same(w.date, d)).toList()..sort((a, b) => a.orderInDay.compareTo(b.orderInDay));
  List<EnduranceActivitySummary> _activitiesOn(DateTime d) => _calendar!.activities.where((a) => _same(a.localDate, d)).toList();

  void _shift(int step) {
    _anchor = _month ? DateTime(_anchor.year, _anchor.month + step, _anchor.day.clamp(1, 28)) : _anchor.add(Duration(days: 7 * step));
    _load();
  }

  void _openWeek(DateTime day) {
    _anchor = day;
    _month = false;
    _load();
  }

  Future<void> _openWorkout(String id) async {
    setState(() => _note = null);
    final result = await _api.getScheduled(id);
    if (!mounted) return;
    if (!result.isSuccess) return setState(() => _error = result.error);
    final w = result.value!;
    await showSideDrawer<void>(
      context,
      title: w.name,
      eyebrow: '${EnduranceFormat.sportName(w.sport)} · ${fmtDayMonth(w.date)}',
      builder: (_) => _WorkoutDrawer(api: _api, workout: w, ownerId: widget.ownerId, go: _goFromDrawer, onChanged: _load),
    );
  }

  /// Fecha a gaveta e navega (os links dentro dela).
  void _goFromDrawer(BuildContext drawer, String href) {
    Navigator.of(drawer).pop();
    context.go(href);
  }

  Future<void> _sendToWatch(String id) async {
    setState(() => _busy = true);
    final result = await _api.sendToWatch(id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _note = result.error;
      } else if (_todayDetail?.id == id) {
        _todayDetail = result.value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cal = _calendar;
    final rangeLabel = _month ? '${kMonthsPt[_anchor.month - 1]} ${_anchor.year}' : '${fmtDayMonth(_from)} – ${fmtDayMonth(_to)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              EndIconButton(icon: 'page-left', label: _month ? 'Mês anterior' : 'Semana anterior', onTap: () => _shift(-1)),
              Text(rangeLabel, style: mono(context, size: 14, weight: FontWeight.w700)),
              EndIconButton(icon: 'page-right', label: _month ? 'Próximo mês' : 'Próxima semana', onTap: () => _shift(1)),
            ]),
            PerfSegmented<bool>(
              options: const [(false, 'Semana'), (true, 'Mês')],
              value: _month,
              onChanged: (m) {
                _month = m;
                _load();
              },
            ),
          ],
        ),
        if (_error != null)
          AlertBox(_error!)
        else if (cal == null)
          const Skeleton()
        else if (_month)
          _monthView(context, c, cal)
        else
          ..._weekView(context, c, cal),
      ],
    );
  }

  Widget _monthView(BuildContext context, AppColors c, EnduranceCalendar cal) {
    final weeks = <List<DateTime>>[];
    for (var d = _from; !d.isAfter(_to); d = DateTime(d.year, d.month, d.day + 7)) {
      weeks.add([for (var i = 0; i < 7; i++) DateTime(d.year, d.month, d.day + i)]);
    }
    return EndCard(
      bodyPadding: const EdgeInsets.all(12),
      children: [
        Column(
          spacing: 4,
          children: [
            Row(spacing: 4, children: [
              for (final wd in _weekDays) Expanded(child: Text(wd, textAlign: TextAlign.center, style: TextStyle(color: c.textMuted, fontSize: 11))),
            ]),
            for (final week in weeks)
              Row(
                spacing: 4,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final day in week) Expanded(child: _monthCell(context, c, day))],
              ),
          ],
        ),
        Wrap(spacing: AppSpace.x2, children: [
          Text.rich(TextSpan(children: [TextSpan(text: '72', style: mono(context, size: 12)), const TextSpan(text: ' carga feita')]),
              style: TextStyle(color: c.textMuted, fontSize: 12)),
          Text.rich(
              TextSpan(children: [TextSpan(text: '72', style: mono(context, size: 12, color: c.textFaint)), const TextSpan(text: ' planejada')]),
              style: TextStyle(color: c.textMuted, fontSize: 12)),
        ]),
      ],
    );
  }

  Widget _monthCell(BuildContext context, AppColors c, DateTime day) {
    final items = _workoutsOn(day);
    final acts = _activitiesOn(day);
    final load = acts.fold<double>(0, (s, a) => s + (a.load ?? 0)) +
        items.where((w) => w.status != 'completed').fold<double>(0, (s, w) => s + (w.estimatedLoad ?? 0));
    final sports = [...items.map((w) => w.sport), ...acts.where((a) => a.scheduledWorkoutId == null).map((a) => a.sport)];
    final isToday = _same(day, _today);
    return Opacity(
      opacity: day.month != _anchor.month ? 0.4 : 1,
      child: Semantics(
        button: true,
        label: fmtDayMonth(day),
        child: InkWell(
          onTap: () => _openWeek(day),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text('${day.day}', style: mono(context, size: 13, weight: FontWeight.w700, color: isToday ? c.accent : c.text)),
                Wrap(spacing: 2, runSpacing: 2, children: [for (final s in sports) AppIcon(EnduranceFormat.sportIcon(s), size: 14, color: c.sand)]),
                if (load > 0) Text('${roundHalfEven(load)}', style: mono(context, size: 11, color: acts.isEmpty ? c.textFaint : c.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _weekView(BuildContext context, AppColors c, EnduranceCalendar cal) {
    final today = _todayWorkout(cal);
    final planned = cal.workouts.fold<double>(0, (s, w) => s + (w.estimatedLoad ?? 0));
    final done = cal.activities.fold<double>(0, (s, a) => s + (a.load ?? 0));
    final plannedSec = cal.workouts.fold<int>(0, (s, w) => s + (w.estimatedDurationSeconds ?? 0));
    final doneSec = cal.activities.fold<int>(0, (s, a) => s + a.movingSeconds);
    String dur(int? s) => EnduranceFormat.text(EnduranceFormat.duration(s));
    return [
      if (today != null && today.status != 'completed') _todayCard(context, c, today),
      EndCard(
        head: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            const PerfEyebrow('Carga da semana'),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${roundHalfEven(done)}'),
                TextSpan(text: ' de ${roundHalfEven(planned)}', style: mono(context, size: 14, color: c.textMuted)),
              ]),
              style: mono(context, size: 36, weight: FontWeight.w700),
            ),
            Text('${dur(doneSec)} de ${dur(plannedSec)}', style: mono(context, size: 13, color: c.textMuted)),
          ],
        ),
        children: [
          if (cal.canEdit && cal.workouts.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(label: 'Copiar ou mover a semana', icon: const AppIcon('copy', size: 20), onPressed: _openWeekActions),
            ),
          Semantics(
            label: 'Carga ${roundHalfEven(done)} de ${roundHalfEven(planned)}',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: Container(
                height: 8,
                color: c.surface2,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: planned > 0 ? (done / planned).clamp(0, 1).toDouble() : 0,
                  child: Container(color: c.accent),
                ),
              ),
            ),
          ),
          for (final sport in EnduranceFormat.sports)
            if (_sportSeconds(cal, sport) case (final p, final d) when p > 0 || d > 0)
              Row(spacing: AppSpace.x1, children: [
                AppIcon(EnduranceFormat.sportIcon(sport), size: 20, color: c.sand),
                Expanded(child: Text(EnduranceFormat.sportName(sport), style: TextStyle(color: c.text, fontSize: 14))),
                Text('${dur(d)} / ${dur(p)}', style: mono(context, size: 13)),
              ]),
        ],
      ),
      Column(
        children: [
          for (var d = _from; !d.isAfter(_to); d = DateTime(d.year, d.month, d.day + 1)) _dayRow(context, c, cal, d),
        ],
      ),
    ];
  }

  (int, int) _sportSeconds(EnduranceCalendar cal, String sport) => (
        cal.workouts.where((w) => w.sport == sport).fold<int>(0, (s, w) => s + (w.estimatedDurationSeconds ?? 0)),
        cal.activities.where((a) => a.sport == sport).fold<int>(0, (s, a) => s + a.movingSeconds),
      );

  Widget _todayCard(BuildContext context, AppColors c, ScheduledWorkoutSummary today) {
    final detail = _todayDetail;
    return EndCard(
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(spacing: 12, children: [
            sportBlock(context, today.sport),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                PerfEyebrow('Hoje · ${fmtDayMonth(_today)} · ${EnduranceFormat.sportName(today.sport)}'),
                Row(spacing: AppSpace.x1, children: [
                  Flexible(child: Text(today.name, style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w800))),
                  if (today.generatedByAi) const AiBadge(),
                ]),
              ]),
            ),
          ]),
          Align(alignment: Alignment.centerLeft, child: AppButton(label: 'Ver estrutura', onPressed: () => _openWorkout(today.id))),
        ],
      ),
      children: [
        _big3(context, today.estimatedDurationSeconds, today.estimatedDistanceMeters, today.estimatedLoad),
        EnduranceProfile(bars: today.profile, large: true),
        if (detail != null && detail.id == today.id)
          WatchActions(
            workout: detail,
            busy: _busy,
            onSend: () => _sendToWatch(detail.id),
            go: (href) => context.go(href),
            api: _api,
            onFreeSaved: (_) {
              setState(() => _note = 'Sessão registrada. Ela conta na carga da semana.');
              _load();
            },
          ),
        if (_note != null) endNote(context, _note!),
      ],
    );
  }

  Widget _dayRow(BuildContext context, AppColors c, EnduranceCalendar cal, DateTime day) {
    final items = _workoutsOn(day);
    final loose = _activitiesOn(day).where((a) => a.scheduledWorkoutId == null).toList();
    final isToday = _same(day, _today);
    String dur(int? s) => EnduranceFormat.text(EnduranceFormat.duration(s));
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.x1,
        children: [
          SizedBox(
            width: 48,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Column(spacing: 2, children: [
                Text(_weekDays[day.weekday - 1], style: mono(context, size: 12, color: c.textMuted)),
                Text(day.day.toString().padLeft(2, '0'), style: mono(context, size: 20, weight: FontWeight.w700, color: isToday ? c.accent : c.text)),
                if (isToday) Text('HOJE', style: mono(context, size: 10).copyWith(letterSpacing: 0.8)),
              ]),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                for (final w in items) _workoutCard(context, c, cal, w, isToday),
                for (final a in loose)
                  _wkShell(
                    context,
                    c,
                    isToday,
                    onTap: () => context.go('/endurance/atividades/${a.id}'),
                    children: [
                      _wkTop(context, c, a.sport, a.name, false),
                      metaRow(context, [TextSpan(text: dur(a.movingSeconds)), TextSpan(text: EnduranceFormat.text(EnduranceFormat.distance(a.distanceMeters)))],
                          size: 13, color: c.text),
                      const Wrap(children: [EndBadge(child: Text('Sem planejado'))]),
                    ],
                  ),
                if (items.isEmpty && loose.isEmpty && !cal.canEdit)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('Descanso', style: TextStyle(color: c.textFaint, fontSize: 14)),
                  ),
                if (cal.canEdit)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _openAdd(day),
                      style: TextButton.styleFrom(foregroundColor: c.textMuted, minimumSize: const Size(kMinTouch, kMinTouch)),
                      icon: AppIcon('plus', size: 20, color: c.textMuted),
                      label: const Text('Adicionar'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wkTop(BuildContext context, AppColors c, String sport, String name, bool ai) => Row(spacing: AppSpace.x1, children: [
        AppIcon(EnduranceFormat.sportIcon(sport), size: 20, color: c.sand),
        Flexible(child: Text(name, style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w700, height: 1.25))),
        if (ai) const AiBadge(),
      ]);

  /// `.end-wk`: card do treino no dia; hoje ganha a linha de 1 px.
  Widget _wkShell(BuildContext context, AppColors c, bool today, {required VoidCallback onTap, required List<Widget> children}) => Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: today ? BorderSide(color: c.border) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: children),
          ),
        ),
      );

  Widget _workoutCard(BuildContext context, AppColors c, EnduranceCalendar cal, ScheduledWorkoutSummary w, bool today) {
    final act = w.completedActivityId == null ? null : cal.activities.where((a) => a.id == w.completedActivityId).firstOrNull;
    String dur(int? s) => EnduranceFormat.text(EnduranceFormat.duration(s));
    return _wkShell(context, c, today, onTap: () => _openWorkout(w.id), children: [
      _wkTop(context, c, w.sport, w.name, w.generatedByAi),
      if (act != null)
        metaRow(context, [
          TextSpan(children: [
            TextSpan(text: dur(act.movingSeconds)),
            TextSpan(text: ' de ${dur(w.estimatedDurationSeconds)}', style: TextStyle(color: c.textMuted)),
          ]),
        ], size: 13, color: c.text)
      else
        metaRow(context, [
          TextSpan(text: dur(w.estimatedDurationSeconds)),
          if ((w.estimatedDistanceMeters ?? 0) > 0) TextSpan(text: EnduranceFormat.text(EnduranceFormat.distance(w.estimatedDistanceMeters!.toDouble()))),
          loadSpan(context, w.estimatedLoad ?? 0, 13),
        ], size: 13, color: c.text),
      Opacity(opacity: act != null ? 0.55 : 1, child: EnduranceProfile(bars: w.profile)),
      Wrap(spacing: 4, runSpacing: 4, children: [
        if (act != null) complianceBadge(context, act.durationCompliance),
        EndBadge(status: w.status, child: Text(EnduranceFormat.statusName(w.status))),
      ]),
    ]);
  }

  void _openWeekActions() {
    showSideDrawer<void>(
      context,
      title: 'Semana inteira',
      eyebrow: '${fmtDayMonth(_from)} – ${fmtDayMonth(_to)}',
      builder: (_) => _WeekDrawer(api: _api, ownerId: widget.ownerId, from: _from, to: _to, count: _calendar!.workouts.length, onChanged: _load),
    );
  }

  void _openAdd(DateTime day) {
    showSideDrawer<void>(
      context,
      title: 'Adicionar treino',
      eyebrow: 'Dia ${fmtDayMonth(day)}',
      builder: (_) => _AddDrawer(
        api: _api,
        ownerId: widget.ownerId,
        day: day,
        isPersonal: widget.isPersonal,
        go: _goFromDrawer,
        onScheduled: (error) {
          if (error != null) setState(() => _error = error);
          _load();
        },
      ),
    );
  }
}

Widget _big3(BuildContext context, int? seconds, int? meters, double? load) => EndStats([
      ('Duração', bigValue(context, EnduranceFormat.duration(seconds))),
      ('Distância', bigValue(context, EnduranceFormat.distance(meters?.toDouble()))),
      ('Carga', bigValue(context, (value: '${roundHalfEven(load ?? 0)}', unit: ''), color: context.colors.accent)),
    ]);

/// `WatchActions`: dono de um treino planejado — executar no app e levar ao relógio. Sem relógio
/// conectado, o caminho é conectar (o download do FIT saiu da tela em 03/12/2026).
class WatchActions extends StatelessWidget {
  const WatchActions({super.key, required this.workout, required this.busy, required this.onSend, required this.go, this.api, this.onFreeSaved});

  final ScheduledWorkout workout;
  final bool busy;
  final VoidCallback onSend;
  final ValueChanged<String> go;

  /// Sessão livre (CA4.1): treino "Outro" de hoje ou de antes é registrado com minutos + esforço.
  final EnduranceApi? api;
  final ValueChanged<String>? onFreeSaved;

  static String text(ScheduledWorkout w, EnduranceWatch watch, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    if (!watch.sendEnabled) return 'Envio de treinos desligado na aba Relógios.';
    if (!watch.inWindow && w.date.isAfter(today)) {
      return 'Vai para o relógio sozinho a partir de ${fmtDayMonth(w.date.subtract(const Duration(days: 14)))}.';
    }
    return switch (watch.status) {
      'sent' => 'No relógio. Sincronize o Garmin Connect se ainda não aparecer.',
      'pending' => 'Na fila: chega ao relógio na próxima sincronização.',
      'failed' => 'Não foi para o relógio: ${watch.error ?? 'erro no envio'}',
      _ => 'Ainda não está no relógio.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final watch = workout.watch;
    if (watch == null || workout.status != 'planned' || workout.structure == null) return const SizedBox.shrink();
    final c = context.colors;
    final color = switch (watch.status) { 'sent' => c.successText, 'failed' => c.dangerText, _ => c.textMuted };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x1,
      children: [
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton.primary(label: 'Iniciar no app', icon: const AppIcon('play', size: 20), onPressed: () => go('/endurance/executar/${workout.id}')),
          if (!watch.connected)
            AppButton(label: 'Conectar relógio', icon: const AppIcon('watch', size: 20), onPressed: () => go('/configuracoes/relogios'))
          else if (watch.sendEnabled && watch.inWindow && (watch.status == null || watch.status == 'failed'))
            AppButton(
              label: watch.status == 'failed' ? 'Tentar enviar de novo' : 'Enviar para o relógio',
              icon: const AppIcon('watch', size: 20),
              onPressed: busy ? null : onSend,
            ),
        ]),
        if (watch.connected)
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
              AppIcon('watch', size: 16, color: color),
              Expanded(child: Text(text(workout, watch), style: TextStyle(color: color, fontSize: 13))),
            ]),
          ),
        if (api != null && onFreeSaved != null && workout.sport == 'other' && !workout.date.isAfter(DateTime.now()))
          FreeSessionForm(api: api!, workout: workout, onSaved: onFreeSaved!),
      ],
    );
  }
}

/// Gaveta do treino: números, perfil, estrutura e as ações de quem pode editar.
class _WorkoutDrawer extends StatefulWidget {
  const _WorkoutDrawer({required this.api, required this.workout, required this.ownerId, required this.go, required this.onChanged});

  final EnduranceApi api;
  final ScheduledWorkout workout;
  final String? ownerId;
  final void Function(BuildContext drawer, String href) go;
  final Future<void> Function() onChanged;

  @override
  State<_WorkoutDrawer> createState() => _WorkoutDrawerState();
}

class _WorkoutDrawerState extends State<_WorkoutDrawer> {
  late ScheduledWorkout _w = widget.workout;
  late DateTime _target = _w.date.add(const Duration(days: 1));
  bool _busy = false, _confirmDelete = false;
  String? _note;

  Future<void> _act(Future<ApiResult<ScheduledWorkout>> Function() action, String done) async {
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _note = result.error;
        return;
      }
      _w = result.value!;
      _note = done;
    });
    if (result.isSuccess) await widget.onChanged();
  }

  Future<void> _copy() async {
    setState(() => _busy = true);
    final result = await widget.api.copyScheduled(_w.id, [_target]);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = result.isSuccess ? 'Copiado para ${fmtDayMonth(_target)}.' : result.error;
    });
    if (result.isSuccess) await widget.onChanged();
  }

  Future<void> _delete() async {
    if (!_confirmDelete) return setState(() => _confirmDelete = true);
    setState(() => _busy = true);
    final result = await widget.api.deleteScheduled(_w.id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _note = result.error;
      });
      return;
    }
    Navigator.of(context).pop();
    await widget.onChanged();
  }

  /// A gaveta passa a mostrar a atividade ligada.
  Future<void> _freeSaved(String _) async {
    final fresh = await widget.api.getScheduled(_w.id);
    if (!mounted) return;
    setState(() {
      if (fresh.isSuccess) _w = fresh.value!;
      _note = 'Sessão registrada. Ela conta na carga da semana.';
    });
    await widget.onChanged();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final result = await widget.api.sendToWatch(_w.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _w = result.value!;
      } else {
        _note = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = _w, act = w.activity, s = w.structure;
    void go(String href) => widget.go(context, href);
    Widget sheetButton(String label, VoidCallback? onTap, {String? icon, bool danger = false}) => TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: danger ? c.dangerText : c.text,
            alignment: Alignment.centerLeft,
            minimumSize: const Size.fromHeight(kMinTouch),
          ),
          child: Row(spacing: AppSpace.x1, children: [
            if (icon != null) AppIcon(icon, size: 20, color: danger ? c.dangerText : c.textMuted),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        _big3(context, w.estimatedDurationSeconds, w.estimatedDistanceMeters, w.estimatedLoad),
        EnduranceProfile(bars: w.profile, large: true),
        if (s != null) EnduranceSteps(sport: s.sport, items: s.items),
        if ((w.description ?? '').trim().isNotEmpty) Text(w.description!, style: TextStyle(color: c.textMuted, fontSize: 14)),
        if (act != null)
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              label: 'Ver atividade (${act.durationCompliance}%)',
              icon: const AppIcon('activity', size: 20),
              onPressed: () => go('/endurance/atividades/${act.id}'),
            ),
          )
        else
          WatchActions(workout: w, busy: _busy, onSend: _send, go: go, api: widget.api, onFreeSaved: _freeSaved),
        if (_note != null) endNote(context, _note!),
        if (w.canEdit)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                if (act == null) sheetButton('Editar treino', () => go('/endurance/treino/${w.id}'), icon: 'edit-pencil'),
                Wrap(
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DateButton(label: 'Data', value: _target, onChanged: (d) => setState(() => _target = d)),
                    if (act == null)
                      AppButton(label: 'Mover', onPressed: _busy ? null : () => _act(() => widget.api.moveScheduled(w.id, _target), 'Treino movido.')),
                    AppButton(label: 'Copiar', icon: const AppIcon('copy', size: 20), onPressed: _busy ? null : _copy),
                  ],
                ),
                if (w.status == 'skipped')
                  sheetButton('Desfazer "pulado"', _busy ? null : () => _act(() => widget.api.unskipScheduled(w.id), 'Voltou a ser planejado.'))
                else if (act == null)
                  sheetButton('Marcar como pulado', _busy ? null : () => _act(() => widget.api.skipScheduled(w.id, null), 'Marcado como pulado.')),
                if (act == null)
                  sheetButton(_confirmDelete ? 'Toque de novo para apagar' : 'Apagar treino', _busy ? null : _delete, icon: 'trash', danger: true),
              ],
            ),
          ),
      ],
    );
  }
}

/// Gaveta "Semana inteira": copiar, mover ou limpar os treinos da semana.
class _WeekDrawer extends StatefulWidget {
  const _WeekDrawer({required this.api, required this.ownerId, required this.from, required this.to, required this.count, required this.onChanged});

  final EnduranceApi api;
  final String? ownerId;
  final DateTime from, to;
  final int count;
  final Future<void> Function() onChanged;

  @override
  State<_WeekDrawer> createState() => _WeekDrawerState();
}

class _WeekDrawerState extends State<_WeekDrawer> {
  late DateTime _target = widget.from.add(const Duration(days: 7));
  bool _busy = false, _confirmClear = false;
  String? _note;

  Future<void> _bulk(String op) async {
    if (op == 'delete' && !_confirmClear) return setState(() => _confirmClear = true);
    final target = mondayOf(_target);
    setState(() => _busy = true);
    final result = await widget.api.bulk(widget.ownerId, op, widget.from, widget.to, op == 'delete' ? null : target);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _note = result.error;
        return;
      }
      final r = result.value!;
      final kept = r.skipped > 0 && op != 'copy' ? ' ${r.skipped} com atividade ficaram.' : '';
      _note = switch (op) {
        'copy' => '${r.affected} treino(s) copiados para a semana de ${fmtDayMonth(target)}.',
        'move' => '${r.affected} treino(s) movidos para a semana de ${fmtDayMonth(target)}.$kept',
        _ => '${r.affected} treino(s) apagados.$kept',
      };
      _confirmClear = false;
    });
    if (result.isSuccess) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Leva os '),
          TextSpan(text: '${widget.count}', style: mono(context, size: 14, color: c.textMuted)),
          const TextSpan(text: ' treinos desta semana para a semana que começa em:'),
        ]), style: TextStyle(color: c.textMuted, fontSize: 14)),
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Text('Segunda de destino', style: TextStyle(color: c.textMuted, fontSize: 14, fontWeight: FontWeight.w600)),
          DateButton(label: 'Segunda de destino', value: _target, onChanged: (d) => setState(() => _target = d)),
        ]),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton.primary(label: 'Copiar', icon: const AppIcon('copy', size: 20), onPressed: _busy ? null : () => _bulk('copy')),
          AppButton(label: 'Mover', onPressed: _busy ? null : () => _bulk('move')),
        ]),
        Text('Mover deixa no lugar os treinos que já têm atividade.', style: TextStyle(color: c.textFaint, fontSize: 13)),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _bulk('delete'),
              style: TextButton.styleFrom(foregroundColor: c.dangerText, minimumSize: const Size(kMinTouch, kMinTouch)),
              icon: AppIcon('trash', size: 20, color: c.dangerText),
              label: Text(_confirmClear ? 'Toque de novo para limpar' : 'Limpar a semana'),
            ),
          ),
        ),
        if (_note != null) endNote(context, _note!),
      ],
    );
  }
}

/// Gaveta "Adicionar treino": montar um novo ou (personal) agendar um da biblioteca.
class _AddDrawer extends StatefulWidget {
  const _AddDrawer({
    required this.api,
    required this.ownerId,
    required this.day,
    required this.isPersonal,
    required this.go,
    required this.onScheduled,
  });

  final EnduranceApi api;
  final String? ownerId;
  final DateTime day;
  final bool isPersonal;
  final void Function(BuildContext drawer, String href) go;

  /// Nulo = agendou; texto = erro.
  final void Function(String? error) onScheduled;

  @override
  State<_AddDrawer> createState() => _AddDrawerState();
}

class _AddDrawerState extends State<_AddDrawer> {
  List<EnduranceTemplateSummary>? _library;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.isPersonal) _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    final result = await widget.api.listTemplates(null, null);
    if (mounted) setState(() => _library = result.isSuccess ? result.value!.items : const []);
  }

  Future<void> _schedule(String templateId) async {
    setState(() => _busy = true);
    final result = await widget.api.createScheduled(CreateScheduledWorkoutRequest(ownerId: widget.ownerId, date: widget.day, templateId: templateId));
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isSuccess) Navigator.of(context).pop();
    widget.onScheduled(result.isSuccess ? null : result.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final library = _library;
    final newHref = _href('/endurance/treino/novo?data=${formatDateOnly(widget.day)}', widget.ownerId, '&');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        AppButton.primary(label: 'Montar treino novo', icon: const AppIcon('plus', size: 20), onPressed: () => widget.go(context, newHref)),
        if (widget.isPersonal) ...[
          const PerfEyebrow('Da biblioteca'),
          if (library == null)
            const Skeleton()
          else if (library.isEmpty)
            Text('Sua biblioteca está vazia. Monte um treino na aba Biblioteca.', style: TextStyle(color: c.textFaint, fontSize: 14))
          else
            Column(children: [
              for (final (i, t) in library.indexed)
                EndListRow(
                  first: i == 0,
                  lead: AppIcon(EnduranceFormat.sportIcon(t.sport), size: 20, color: c.sand),
                  title: Text(t.name),
                  meta: Text.rich(TextSpan(children: [
                    TextSpan(text: '${EnduranceFormat.text(EnduranceFormat.duration(t.estimatedDurationSeconds))} · '),
                    loadSpan(context, t.estimatedLoad, 12),
                  ])),
                  trailing: AppIcon('plus', size: 20, color: c.textMuted),
                  onTap: _busy ? null : () => _schedule(t.id),
                ),
            ]),
        ],
      ],
    );
  }
}
