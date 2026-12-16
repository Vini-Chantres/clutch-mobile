import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/endurance_api.dart';
import '../../../app/format.dart' show fmtDayMonth;
import '../../../app/guid.dart';
import '../../../endurance/endurance_format.dart';
import '../../../endurance/endurance_logic.dart';
import '../../../endurance/endurance_models.dart';
import '../../../endurance/run_tracker.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/endurance/endurance_parts.dart';
import '../../home/home_widgets.dart' show unitSpan;
import 'editor_parts.dart';

enum _Phase { ready, running, finished }

/// Cor da faixa da etapa na execução: a zona do alvo; senão pelo tipo do passo.
int runZone(EnduranceWorkoutItem step) {
  final t = step.target;
  if (t != null && t.mode == 'zone' && t.low != null) return t.low!.toInt().clamp(1, 5);
  return switch (step.kind) { 'active' => 4, 'warmup' || 'cooldown' => 2, _ => 1 };
}

/// `EnduranceRun.razor` (APP `9f5055e`): treino de endurance executado no próprio app —
/// cronômetro por etapas (repetições já abertas), alerta na troca, GPS do celular para
/// distância/ritmo/percurso. No fim vira atividade ligada ao treino planejado, pelo mesmo
/// caminho do FIT (carga, comparação, aviso ao personal).
class EnduranceRunPage extends StatefulWidget {
  const EnduranceRunPage({super.key, required this.id, this.tracker, this.now});

  final String id;

  /// GPS, tela acesa e alerta; nos testes, um falso.
  final RunTracker? tracker;

  /// Relógio da tela (nos testes, um controlado).
  final DateTime Function()? now;

  @override
  State<EnduranceRunPage> createState() => _EnduranceRunPageState();
}

class _EnduranceRunPageState extends State<EnduranceRunPage> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  late final RunTracker _tracker = widget.tracker ?? RunTracker(now: widget.now);
  late final DateTime Function() _now = widget.now ?? DateTime.now;
  final _km = TextEditingController();

  ScheduledWorkout? _w;
  List<RunStep> _steps = const [];
  _Phase _phase = _Phase.ready;
  String? _error;
  bool _useGps = false, _paused = false, _busy = false, _confirmFinish = false, _confirmDiscard = false, _saved = false;
  final _clientId = newGuid();
  late DateTime _startedAt, _startUtc;
  int _offset = 0;
  DateTime? _resumedAt;
  double _movingBefore = 0, _stepStartElapsed = 0, _stepStartMoving = 0, _stepStartDistance = 0;
  int _stepIndex = 0, _elapsed = 0, _moving = 0;
  GpsStatus? _gps;
  final _laps = <RecordedLap>[];
  List<TrackPoint> _points = const [];
  int? _rpe;
  Timer? _timer;

  bool get _unsaved => _phase != _Phase.ready && !_saved;
  RunStep? get _current => _stepIndex < _steps.length ? _steps[_stepIndex] : null;
  double _secondsSince(DateTime t) => _now().difference(t).inMicroseconds / 1e6;
  double get _elapsedNow => _secondsSince(_startUtc);
  double get _movingNow => _movingBefore + (_resumedAt == null ? 0 : _secondsSince(_resumedAt!));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_phase == _Phase.running) _tracker.stop();
    _km.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.getScheduled(widget.id);
    if (!mounted) return;
    if (!result.isSuccess) return setState(() => _error = result.error);
    final w = result.value!;
    // O mesmo filtro dos botões do calendário: só o dono executa um treino planejado com passos.
    if (w.watch == null || w.status != 'planned' || w.structure == null) {
      return setState(
          () => _error = w.status == 'completed' ? 'Esse treino já foi feito.' : 'Este treino não pode ser executado aqui.');
    }
    setState(() {
      _w = w;
      _steps = expandSteps(w.structure!.items);
      _useGps = (w.sport == 'run' || w.sport == 'ride') && w.variant != 'treadmill' && w.variant != 'indoor';
    });
  }

  void _start() {
    final started = _tracker.start(_useGps);
    setState(() {
      _startedAt = started.startedAt;
      _offset = started.offset;
      _startUtc = _now();
      _resumedAt = _startUtc;
      _phase = _Phase.running;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _phase != _Phase.running) return _timer?.cancel();
    if (_useGps) _gps = _tracker.status();
    final step = _current;
    if (!_paused && step != null && _done(step)) _advance(alert: true);
    setState(() {});
  }

  bool _done(RunStep step) {
    final d = step.item.duration;
    return switch (d?.type) {
      'time' when d!.value != null => _movingNow - _stepStartMoving >= d.value!,
      'distance' when d!.value != null && _gps != null => _gps!.distance - _stepStartDistance >= d.value!,
      _ => false,
    };
  }

  String _remaining(RunStep step) {
    final d = step.item.duration;
    final v = d?.value;
    return switch (d?.type) {
      'time' when v != null => EnduranceFormat.clock(math.max(0, v - (_movingNow - _stepStartMoving))),
      'distance' when v != null && _gps != null =>
        EnduranceFormat.text(EnduranceFormat.distance(math.max(0, v - (_gps!.distance - _stepStartDistance)).toDouble())),
      'distance' when v != null => EnduranceFormat.text(EnduranceFormat.distance(v)),
      _ => EnduranceFormat.clock(_movingNow - _stepStartMoving),
    };
  }

  int? _progress(RunStep step) {
    final d = step.item.duration;
    final v = d?.value;
    if (v == null || v <= 0) return null;
    return switch (d!.type) {
      'time' => _pct((_movingNow - _stepStartMoving) / v),
      'distance' when _gps != null => _pct((_gps!.distance - _stepStartDistance) / v),
      _ => null,
    };
  }

  static int _pct(double ratio) => (ratio * 100).round().clamp(0, 100);

  void _advance({required bool alert}) {
    final step = _current;
    if (step == null) return;
    _closeLap(step);
    _stepIndex++;
    _stepStartElapsed = _elapsedNow;
    _stepStartMoving = _movingNow;
    _stepStartDistance = (_gps?.distance ?? 0).toDouble();
    if (alert) _tracker.alert();
  }

  void _closeLap(RunStep step) => _laps.add(RecordedLap(_stepStartElapsed.toInt(),
      math.max(0, (_elapsedNow - _stepStartElapsed).toInt()), step.index, step.item.kind == 'recovery' || step.item.kind == 'rest'));

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _movingBefore = _movingNow;
        _resumedAt = null;
      } else {
        _resumedAt = _now();
      }
    });
    _tracker.pause(_paused);
  }

  Future<void> _finish() async {
    if (!_confirmFinish) return setState(() => _confirmFinish = true);
    if (_current case final step? when _movingNow - _stepStartMoving >= 1) _closeLap(step);
    _timer?.cancel();
    setState(() {
      _moving = _movingNow.toInt();
      _elapsed = math.max(1, _elapsedNow.ceil());
      _phase = _Phase.finished;
    });
    final points = await _tracker.stop();
    if (!mounted) return;
    setState(() => _points = points.where((p) => p.t <= _elapsed).toList());
  }

  double? get _typedKm => parseKm(_km.text);

  Future<void> _save() async {
    final w = _w!;
    setState(() {
      _busy = true;
      _error = null;
    });
    final km = _typedKm;
    final request = RecordEnduranceActivityRequest(
      clientId: _clientId,
      scheduledWorkoutId: w.id,
      sport: w.sport,
      variant: w.variant,
      startedAt: _startedAt,
      timeZoneOffsetMinutes: _offset,
      elapsedSeconds: _elapsed,
      movingSeconds: math.min(_moving, _elapsed),
      distanceMeters: _points.length > 1 || km == null ? null : km * 1000,
      rpe: _rpe,
      laps: _laps.where((l) => l.startOffsetSeconds + l.elapsedSeconds <= _elapsed).toList(),
      points: _points,
    );
    // O mesmo clientId em nova tentativa: se a primeira chegou, a API devolve a mesma atividade.
    final result = await _api.recordActivity(request);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = '${result.error} Seus dados continuam aqui: tente de novo.');
    _saved = true;
    context.go('/endurance/atividades/${result.value!.activityId}');
  }

  void _discard() {
    if (!_confirmDiscard) return setState(() => _confirmDiscard = true);
    _saved = true;
    context.go('/endurance/calendario');
  }

  /// `NavigationLock`: o voltar do sistema pergunta antes de descartar o treino.
  Future<void> _confirmLeave() async {
    final leave = await askConfirmation(context,
        title: 'Sair do treino', message: 'Sair agora descarta este treino. Sair mesmo assim?', confirmLabel: 'Sair');
    if (!leave || !mounted) return;
    _saved = true;
    context.go('/endurance/calendario');
  }

  String get _gpsText {
    final g = _gps;
    if (g == null) return 'Ligando o GPS…';
    if (g.error == 1) {
      return RunTracker.worksWithScreenOff
          ? 'Sem permissão de localização: libere nas configurações do celular. O cronômetro segue.'
          : 'Sem permissão de localização: libere nas configurações do navegador. O cronômetro segue.';
    }
    if (g.error != null && g.points == 0) return 'Procurando sinal de GPS…';
    if (g.accuracy != null) return 'GPS ±${g.accuracy} m · ${g.points} pontos';
    return 'Procurando sinal de GPS…';
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    final Widget body;
    final List<Widget> bar;
    if (w == null) {
      body = _error != null ? endAlert(context, _error!) : const Skeleton();
      bar = const [];
    } else if (_phase == _Phase.ready) {
      body = _ready(context, w);
      bar = [AppButton.primary(label: 'Começar', icon: const AppIcon('play', size: 20), expand: true, onPressed: _start)];
    } else if (_phase == _Phase.running) {
      body = _running(context, w);
      bar = _runningBar();
    } else {
      body = _finished(context, w);
      bar = [
        AppButton.primary(label: _busy ? 'Salvando…' : 'Salvar atividade', expand: true, onPressed: _busy ? null : _save),
        AppButton(
            label: _confirmDiscard ? 'Toque de novo para descartar' : 'Descartar',
            expand: true,
            onPressed: _busy ? null : _discard),
      ];
    }
    return PopScope(
      canPop: !_unsaved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x1, AppSpace.x2, AppSpace.x3),
              children: [body],
            ),
          ),
          if (bar.isNotEmpty) EndBottomBar(children: bar),
        ],
      ),
    );
  }

  Widget _ready(BuildContext context, ScheduledWorkout w) {
    final c = context.colors;
    final d = EnduranceFormat.duration(w.estimatedDurationSeconds);
    final km = EnduranceFormat.distance(w.estimatedDistanceMeters?.toDouble());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        EndHead(
          backLabel: 'Calendário',
          backHref: '/endurance/calendario',
          eyebrow: '${fmtDayMonth(w.date)} · ${EnduranceFormat.sportName(w.sport)}',
          title: w.name,
        ),
        EndCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.x2,
            children: [
              big3([
                Big3Tile(label: 'Duração', value: d.value, unit: d.unit),
                Big3Tile(label: 'Distância', value: km.value, unit: km.unit),
                Big3Tile(label: 'Etapas', value: '${_steps.length}'),
              ]),
              EnduranceSteps(sport: w.sport, items: w.structure!.items),
            ],
          ),
        ),
        // `.end-check`: bloco elevado com a caixa e a explicação.
        Semantics(
          checked: _useGps,
          child: InkWell(
            onTap: () => setState(() => _useGps = !_useGps),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: Checkbox(
                      value: _useGps,
                      onChanged: (v) => setState(() => _useGps = v ?? false),
                      activeColor: c.accent,
                      checkColor: c.onAccent,
                      side: BorderSide(color: c.border),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text('Usar o GPS do celular', style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                        Text('Distância, ritmo e percurso. Sem GPS (esteira, rolo, piscina), só o cronômetro.',
                            style: TextStyle(color: c.textFaint, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        faint(
            context,
            RunTracker.worksWithScreenOff
                ? 'Pode bloquear a tela: o GPS segue e uma notificação mostra que o treino está em andamento.'
                : 'Deixe o app aberto e a tela desbloqueada: no navegador, o GPS para quando a tela apaga.'),
      ],
    );
  }

  Widget _running(BuildContext context, ScheduledWorkout w) {
    final c = context.colors;
    final step = _current;
    final distance = EnduranceFormat.distance(_gps?.distance.toDouble());
    final pace = EnduranceFormat.pace(w.sport, _gps?.speed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        Semantics(
          label: 'Tempo',
          child: Text(EnduranceFormat.clock(_movingNow),
              textAlign: TextAlign.center, style: mono(context, size: 56, weight: FontWeight.w800, color: c.text)),
        ),
        big3([
          Big3Tile(label: 'Distância', value: distance.value, unit: distance.unit),
          Big3Tile(label: w.sport == 'ride' ? 'Velocidade' : 'Ritmo', value: pace.value, unit: pace.unit),
          Big3Tile(label: 'Total', value: EnduranceFormat.clock(_elapsedNow)),
        ]),
        if (step != null) _stepCard(context, w, step) else _note(context, 'Etapas concluídas. Finalize quando quiser.'),
        if (_useGps)
          Row(spacing: AppSpace.x1, children: [
            AppIcon('activity', size: 16, color: c.textFaint),
            Expanded(child: faint(context, _gpsText)),
          ]),
        if (_paused) _note(context, 'Pausado'),
      ],
    );
  }

  Widget _note(BuildContext context, String text) =>
      Semantics(liveRegion: true, child: Text(text, style: TextStyle(color: context.colors.textMuted, fontSize: 14)));

  Widget _stepCard(BuildContext context, ScheduledWorkout w, RunStep step) {
    final c = context.colors;
    final notes = step.item.notes;
    final progress = _progress(step);
    final next = _stepIndex + 1 < _steps.length ? _steps[_stepIndex + 1].item : null;
    return Semantics(
      liveRegion: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 8, color: zoneColor(context, runZone(step.item))),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.x1,
                    children: [
                      Text(
                        'ETAPA ${_stepIndex + 1} DE ${_steps.length} · ${EnduranceFormat.kindName(step.item.kind).toUpperCase()}',
                        style: mono(context, size: 11, weight: FontWeight.w500, color: c.textFaint).copyWith(letterSpacing: 1.32),
                      ),
                      Text(_remaining(step), style: mono(context, size: 48, weight: FontWeight.w700, color: c.accent)),
                      Text(
                        '${EnduranceFormat.targetText(w.sport, step.item.target)}'
                        '${notes == null || notes.trim().isEmpty ? '' : ' · $notes'}',
                        style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      if (progress != null)
                        Semantics(
                          value: '$progress%',
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: SizedBox(
                              height: 8,
                              child: Stack(children: [
                                Positioned.fill(child: ColoredBox(color: c.surface2)),
                                FractionallySizedBox(
                                  widthFactor: progress / 100,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                        color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      if (next != null)
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(text: 'Depois: ${EnduranceFormat.kindName(next.kind)} · '),
                            TextSpan(text: EnduranceFormat.durationText(next.duration), style: mono(context, size: 12)),
                          ]),
                          style: TextStyle(color: c.textFaint, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _runningBar() => [
        AppButton.primary(
          label: _paused ? 'Retomar' : 'Pausar',
          icon: AppIcon(_paused ? 'play' : 'pause', size: 20),
          expand: true,
          onPressed: _togglePause,
        ),
        if (_current != null)
          AppButton(
            label: 'Próxima etapa',
            icon: const AppIcon('page-right', size: 20),
            expand: true,
            onPressed: () => setState(() => _advance(alert: false)),
          ),
        AppButton(
            label: _confirmFinish ? 'Toque de novo para finalizar' : 'Finalizar', expand: true, onPressed: _finish),
      ];

  Widget _finished(BuildContext context, ScheduledWorkout w) {
    final c = context.colors;
    final distance = _points.length > 1
        ? EnduranceFormat.distance(_gps?.distance.toDouble())
        : EnduranceFormat.distance(_typedKm == null ? null : _typedKm! * 1000);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        EndHead(eyebrow: 'Treino finalizado · ${EnduranceFormat.sportName(w.sport)}', title: w.name),
        big3([
          Big3Tile(label: 'Tempo', value: EnduranceFormat.clock(_moving.toDouble())),
          Big3Tile(label: 'Distância', value: distance.value, unit: distance.unit),
          Big3Tile(label: 'Etapas', value: '${_laps.length}', unit: 'de ${_steps.length}'),
        ]),
        if (_points.length < 2)
          AppTextField(
            label: 'Distância (km), se souber',
            controller: _km,
            hint: '0,0',
            decimal: true,
            monoText: true,
            onChanged: (_) => setState(() {}),
          ),
        if (_points.length < 2 && _km.text.trim().isNotEmpty && _typedKm == null)
          faint(context, 'Use só números, por exemplo 5,3.'),
        EndCard(
          title: 'Esforço percebido',
          note: Text.rich(TextSpan(children: [
            TextSpan(text: _rpe?.toString() ?? '—', style: mono(context, size: 13, color: c.textMuted)),
            unitSpan(context, '/10', 13),
          ])),
          child: Wrap(spacing: AppSpace.x1, children: [
            for (var i = 0; i <= 10; i++)
              ChipButton(
                selected: _rpe == i,
                onPressed: () => setState(() => _rpe = i),
                child: Text('$i', style: mono(context, size: 14)),
              ),
          ]),
        ),
        if (_error != null) endAlert(context, _error!),
      ],
    );
  }
}
