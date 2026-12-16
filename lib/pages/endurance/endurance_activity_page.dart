import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../auth/auth_state.dart';
import '../../app/format.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_logic.dart';
import '../../endurance/endurance_models.dart' hide EnduranceActivityPage;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import 'endurance_ui.dart';

const _buckets = 120;
const _feelings = [(5, 'Ótimo'), (4, 'Bem'), (3, 'Normal'), (2, 'Cansado'), (1, 'Mal')];

/// `EnduranceActivityPage.Readout`: o que está sob o cursor do gráfico.
String activityReadout(EnduranceStreams s, String sport, int? i) {
  if (i == null) return 'Toque no gráfico para ler os valores';
  final parts = [EnduranceFormat.clock(s.t[i].toDouble())];
  if (s.hr[i] case final hr?) parts.add('FC ${hr.round()} bpm');
  final pace = EnduranceFormat.pace(sport, s.spd[i]);
  if (pace.unit.isNotEmpty) parts.add('${pace.value}${pace.unit}');
  if (s.pwr[i] case final p?) parts.add('${p.round()} W');
  if (s.alt[i] case final a?) parts.add('${a.round()} m');
  return parts.join(' · ');
}

/// `EnduranceActivityPage.razor` (`/endurance/atividades/{id}`): uma coluna no celular.
class EnduranceActivityPage extends StatefulWidget {
  const EnduranceActivityPage({super.key, required this.id});

  final String id;

  @override
  State<EnduranceActivityPage> createState() => _EnduranceActivityPageState();
}

class _EnduranceActivityPageState extends State<EnduranceActivityPage> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  final _notes = TextEditingController();
  EnduranceActivityDetail? _a;
  EnduranceStreams? _streams;
  final _on = {'hr', 'spd', 'alt'};
  int? _cursor, _rpe, _feel;
  String? _error, _note, _streamsError;
  bool _busy = false, _confirmDelete = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.getActivity(widget.id);
    if (!mounted) return;
    if (!result.isSuccess) return setState(() => _error = result.error);
    setState(() => _apply(result.value!));
    final streams = await _api.getStreams(widget.id);
    if (!mounted) return;
    setState(() {
      _streams = streams.isSuccess && streams.value!.t.length > 1 ? streams.value : null;
      _streamsError = streams.isSuccess ? 'Esta atividade não tem séries para o gráfico.' : streams.error;
    });
  }

  void _apply(EnduranceActivityDetail a) {
    _a = a;
    _rpe = a.rpe;
    _feel = a.feel;
    _notes.text = a.notes ?? '';
  }

  List<(String, String)> get _series => [
        ('hr', 'FC'),
        ('spd', _a!.summary.sport == 'ride' ? 'Velocidade' : 'Ritmo'),
        if (_streams?.pwr.any((p) => (p ?? 0) > 0) ?? false) ('pwr', 'Potência'),
        if (_streams?.alt.any((p) => p != null) ?? false) ('alt', 'Altitude'),
      ];

  Future<void> _saveFeel() async {
    setState(() => _busy = true);
    final notes = _notes.text.trim();
    final result = await _api.updateActivity(widget.id, UpdateEnduranceActivityRequest(rpe: _rpe, feel: _feel, notes: notes.isEmpty ? null : notes));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _note = result.error;
        return;
      }
      _apply(result.value!);
      _note = 'Salvo.';
    });
  }

  Future<void> _openRaw() async {
    final url = await _api.getRawFileUrl(widget.id);
    if (!mounted) return;
    if (url.isSuccess) {
      await openExternal(url.value);
    } else {
      setState(() => _note = url.error);
    }
  }

  Future<void> _openLink() async {
    final a = _a!;
    final from = mondayOf(a.summary.localDate);
    final calendar = await _api.getCalendar(a.summary.ownerId, from, from.add(const Duration(days: 6)));
    if (!mounted) return;
    final options = calendar.isSuccess
        ? calendar.value!.workouts.where((w) => w.sport == a.summary.sport && w.completedActivityId == null).toList()
        : <ScheduledWorkoutSummary>[];
    final c = context.colors;
    await showSideDrawer<void>(
      context,
      title: 'Vincular atividade',
      eyebrow: 'Treinos planejados da semana',
      builder: (drawer) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [
          if (options.isEmpty) Text('Nenhum treino planejado desta modalidade na semana.', style: TextStyle(color: c.textMuted, fontSize: 14)),
          Column(children: [
            for (final (i, w) in options.indexed)
              EndListRow(
                first: i == 0,
                date: w.date,
                title: Text(w.name),
                meta: Text(EnduranceFormat.text(EnduranceFormat.duration(w.estimatedDurationSeconds))),
                trailing: AppIcon('link', size: 20, color: c.textMuted),
                onTap: () {
                  Navigator.of(drawer).pop();
                  _link(w.id);
                },
              ),
          ]),
        ],
      ),
    );
  }

  Future<void> _link(String scheduledId) async {
    setState(() => _busy = true);
    final result = await _api.linkActivity(scheduledId, widget.id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _note = result.error;
      });
      return;
    }
    final fresh = await _api.getActivity(widget.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (fresh.isSuccess) _apply(fresh.value!);
      _note = 'Atividade vinculada.';
    });
  }

  Future<void> _delete() async {
    if (!_confirmDelete) return setState(() => _confirmDelete = true);
    setState(() => _busy = true);
    final result = await _api.deleteActivity(widget.id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _note = result.error;
      });
      return;
    }
    context.go('/endurance/atividades');
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        if (_error != null && a == null)
          AlertBox(_error!)
        else if (a == null)
          const Skeleton()
        else
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: _body(context, a)),
      ],
    );
  }

  List<Widget> _body(BuildContext context, EnduranceActivityDetail a) {
    final c = context.colors, s = a.summary;
    final track = trackPath(_streams?.lat, _streams?.lng);
    final zones = a.timeInZones;
    return [
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        TextButton.icon(
          onPressed: () => context.go(backHref(a, context.read<AuthState>().currentUser?.role)),
          style: TextButton.styleFrom(foregroundColor: c.textMuted, padding: EdgeInsets.zero, minimumSize: const Size(kMinTouch, kMinTouch)),
          icon: AppIcon('page-left', size: 20, color: c.textMuted),
          label: Text(a.isOwner ? 'Atividades' : 'Histórico do aluno'),
        ),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '${fmtDayMonth(s.startedAt)} · ${fmtTime(s.startedAt)}', style: mono(context, size: 12, color: c.textMuted)),
            TextSpan(text: ' · ${EnduranceFormat.sportName(s.sport)}${a.deviceName == null ? '' : ' · ${a.deviceName}'}'),
          ]),
          style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8),
        ),
        Text(s.name, style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800, height: 1.2)),
      ]),
      EndStats([
        ('Duração', bigValue(context, EnduranceFormat.duration(s.movingSeconds))),
        ('Distância', bigValue(context, EnduranceFormat.distance(s.distanceMeters))),
        (s.sport == 'ride' ? 'Vel. média' : 'Pace médio', bigValue(context, EnduranceFormat.pace(s.sport, s.avgSpeed))),
        ('FC média', bigValue(context, (value: s.avgHeartRate?.toString() ?? '—', unit: s.avgHeartRate == null ? '' : 'bpm'))),
        ('Potência NP', bigValue(context, (value: a.normalizedPower?.toString() ?? '—', unit: a.normalizedPower == null ? '' : 'W'))),
        ('Carga', bigValue(context, (value: s.load == null ? '—' : '${roundHalfEven(s.load!)}', unit: ''), color: c.accent)),
      ]),
      if (a.steps != null && a.steps!.isNotEmpty && a.planned != null) _stepsCard(context, c, a),
      _chartCard(context, c, s.sport),
      if (track != null)
        EndCard(head: cardHead(context, 'Percurso'), children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: AspectRatio(
              aspectRatio: track.width / 300,
              child: Semantics(
                label: 'Desenho do percurso',
                child: CustomPaint(
                  painter: SvgLayersPainter([(path: parseSvgPath(track.path), color: c.accent, stroke: 3)], vw: track.width.toDouble(), vh: 300, uniform: true),
                ),
              ),
            ),
          ),
          Text('Início e fim ficam fora do desenho, para não mostrar onde você mora.', style: TextStyle(color: c.textFaint, fontSize: 13)),
        ]),
      // Houve GPS, mas tudo caiu nos 200 m das pontas: sem o aviso, parecia que o mapa falhou.
      if (track == null && _streams?.lat != null)
        EndCard(head: cardHead(context, 'Percurso'), children: [
          Text('Percurso curto: o mapa fica oculto para proteger o início e o fim do trajeto.',
              style: TextStyle(color: c.textMuted, fontSize: 13)),
        ]),
      _lapsCard(context, c, a),
      _plannedCard(context, c, a),
      if (zones != null && zones.length == 5 && zones.fold<int>(0, (x, y) => x + y) > 0) _zonesCard(context, c, a, zones),
      _feelCard(context, c, a),
      if (_note != null) endNote(context, _note!),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (a.hasRawFile && a.isOwner) _sheetButton(c, 'Baixar FIT original', 'download', _openRaw),
        if (a.isOwner)
          _sheetButton(c, _confirmDelete ? 'Toque de novo para apagar' : 'Apagar atividade', 'trash', _busy ? null : _delete, danger: true),
      ]),
    ];
  }

  /// Etapa por etapa, como os exercícios da musculação: o planejado e o que foi feito nele.
  Widget _stepsCard(BuildContext context, AppColors c, EnduranceActivityDetail a) {
    final steps = a.steps!, sport = a.planned!.sport;
    Widget value(Measure m) => bigValue(context, m, size: 15);
    return EndCard(
      head: cardHead(
        context,
        'O que foi feito',
        eyebrow: 'Etapa por etapa',
        trailing: a.stepsMatched
            ? Text('${math.min(a.laps.length, steps.length)} de ${steps.length} etapas', style: TextStyle(color: c.textMuted, fontSize: 13))
            : null,
      ),
      children: [
        if (!a.stepsMatched)
          Text('As voltas desta atividade não seguem as etapas (volta automática ou manual). O planejado fica abaixo e o feito está em Voltas.',
              style: TextStyle(color: c.textMuted, fontSize: 13)),
        for (final r in steps)
          Builder(builder: (context) {
            final lap = r.lapIndex == null ? null : a.laps.where((l) => l.index == r.lapIndex).firstOrNull;
            final missed = lap == null && a.stepsMatched;
            return Container(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              decoration: BoxDecoration(border: r.index == 0 ? null : Border(top: BorderSide(color: c.border))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
                Row(spacing: AppSpace.x1, children: [
                  Text('${r.index + 1}', style: mono(context, size: 14, color: c.textFaint)),
                  Text(EnduranceFormat.kindName(r.step.kind), style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Plan.: '),
                    TextSpan(text: EnduranceFormat.durationText(r.step.duration), style: mono(context, size: 13, color: c.textMuted)),
                    TextSpan(text: ' · ${EnduranceFormat.targetText(sport, r.step.target)}'),
                  ]),
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
                if (lap != null)
                  DefaultTextStyle.merge(
                    style: mono(context, size: 15, weight: FontWeight.w600, color: c.text),
                    child: Wrap(spacing: AppSpace.x2, runSpacing: AppSpace.x1, children: [
                      Text(EnduranceFormat.clock((lap.movingSeconds > 0 ? lap.movingSeconds : lap.elapsedSeconds).toDouble())),
                      if ((lap.distanceMeters ?? 0) > 0) value(EnduranceFormat.distance(lap.distanceMeters)),
                      if ((lap.avgSpeed ?? 0) > 0) value(EnduranceFormat.pace(a.summary.sport, lap.avgSpeed)),
                      if (lap.avgHeartRate != null) value((value: '${lap.avgHeartRate}', unit: 'bpm')),
                      if (lap.avgPower != null) value((value: '${lap.avgPower}', unit: 'W')),
                    ]),
                  )
                else if (missed)
                  Text('Não feita', style: TextStyle(color: c.textFaint, fontSize: 15)),
              ]),
            );
          }),
      ],
    );
  }

  Widget _sheetButton(AppColors c, String label, String icon, VoidCallback? onTap, {bool danger = false}) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: danger ? c.dangerText : c.text,
          alignment: Alignment.centerLeft,
          minimumSize: const Size.fromHeight(kMinTouch),
        ),
        child: Row(spacing: AppSpace.x1, children: [
          AppIcon(icon, size: 20, color: danger ? c.dangerText : c.textMuted),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _chartCard(BuildContext context, AppColors c, String sport) {
    final st = _streams;
    void pick(double dx, double width) {
      final bucket = (dx / width * _buckets).floor().clamp(0, _buckets - 1);
      setState(() => _cursor = bucket * (st!.t.length - 1) ~/ (_buckets - 1));
    }

    return EndCard(
      head: cardHead(
        context,
        'Gráfico',
        trailing: Wrap(spacing: 4, runSpacing: 4, children: [
          for (final (key, label) in _series)
            ChipButton(
              selected: _on.contains(key),
              onPressed: () => setState(() => _on.contains(key) ? _on.remove(key) : _on.add(key)),
              child: Text(label),
            ),
        ]),
      ),
      children: [
        if (st == null)
          Text(_streamsError ?? 'Carregando o gráfico…', style: TextStyle(color: c.textFaint, fontSize: 13))
        else ...[
          Semantics(liveRegion: true, child: Text(activityReadout(st, sport, _cursor), style: mono(context, size: 13))),
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              onTapDown: (d) => pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) => pick(d.localPosition.dx, box.maxWidth),
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: Semantics(
                  label: 'FC, ritmo, potência e altitude ao longo da atividade',
                  child: CustomPaint(
                    painter: SvgLayersPainter(
                      [
                        ?_layer(st.alt, 'alt', c.bandLine, null, area: true),
                        ?_layer(st.pwr, 'pwr', c.good, 1),
                        ?_layer(st.spd, 'spd', c.text, 1.5),
                        ?_layer(st.hr, 'hr', c.above, 1.5),
                      ],
                      vw: 600,
                      vh: 200,
                      cursorX: _cursor == null ? null : _cursor! * 600 / math.max(1, st.t.length - 1),
                      cursorColor: c.textFaint,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final t in [0.0, st.t.last / 2, st.t.last.toDouble()]) Text(EnduranceFormat.clock(t), style: mono(context, size: 11, color: c.textFaint)),
          ]),
          Text('${sport == 'ride' ? 'Velocidade' : 'Ritmo'} com eixo invertido: mais rápido fica mais alto.',
              style: TextStyle(color: c.textFaint, fontSize: 13)),
        ],
      ],
    );
  }

  SvgLayer? _layer(List<double?> values, String key, Color color, double? stroke, {bool area = false}) {
    final d = _on.contains(key) ? seriesPath(values, area: area) : null;
    return d == null ? null : (path: parseSvgPath(d), color: color, stroke: stroke);
  }

  Widget _lapsCard(BuildContext context, AppColors c, EnduranceActivityDetail a) {
    final sport = a.summary.sport;
    Widget cell(String text, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: AppSpace.x1),
          child: Text(text, style: head ? TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700) : mono(context, size: 13)),
        );
    return EndCard(
      head: cardHead(
        context,
        'Voltas',
        trailing: Text.rich(TextSpan(children: [TextSpan(text: '${a.laps.length}', style: mono(context, size: 13)), const TextSpan(text: ' voltas')]),
            style: TextStyle(color: c.textMuted, fontSize: 13)),
      ),
      bodyPadding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            children: [
              TableRow(
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                children: [
                  for (final h in ['Nº', 'Tempo', 'Distância', sport == 'ride' ? 'Vel.' : 'Pace', 'FC méd', 'FC máx', 'Potência', 'Cadência'])
                    cell(h, head: true),
                ],
              ),
              for (final lap in a.laps)
                TableRow(
                  decoration: lap.isRest ? BoxDecoration(color: c.surface2) : null,
                  children: [
                    cell('${lap.index + 1}'),
                    cell(EnduranceFormat.clock((lap.movingSeconds > 0 ? lap.movingSeconds : lap.elapsedSeconds).toDouble())),
                    cell(EnduranceFormat.text(EnduranceFormat.distance(lap.distanceMeters))),
                    cell(() {
                      final p = EnduranceFormat.pace(sport, lap.avgSpeed);
                      return '${p.value}${p.unit}';
                    }()),
                    cell(lap.avgHeartRate?.toString() ?? '—'),
                    cell(lap.maxHeartRate?.toString() ?? '—'),
                    cell(lap.avgPower == null ? '—' : '${lap.avgPower} W'),
                    cell(lap.avgCadence?.toString() ?? '—'),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _plannedCard(BuildContext context, AppColors c, EnduranceActivityDetail a) {
    final p = a.planned, cmp = a.compliance, s = a.summary;
    String txt(Measure m) => EnduranceFormat.text(m);
    TableRow row(String label, String plan, String done, int? pc) => TableRow(children: [
          Padding(padding: const EdgeInsets.symmetric(vertical: AppSpace.x1), child: Text(label, style: TextStyle(color: c.text, fontSize: 14))),
          for (final v in [plan, done])
            Padding(padding: const EdgeInsets.symmetric(vertical: AppSpace.x1), child: Text(v, style: mono(context, size: 13))),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Text(pc == null ? '—' : '$pc%', style: mono(context, size: 13)),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  height: 4,
                  color: c.surface2,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: math.min(pc ?? 0, 150) / 150,
                    child: Container(color: bandColor(context, EnduranceFormat.band(pc))),
                  ),
                ),
              ),
            ]),
          ),
        ]);
    Widget head(String t) => Text(t, style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700));
    return EndCard(
      head: cardHead(
        context,
        p?.name ?? 'Sem treino planejado',
        eyebrow: 'Planejado × realizado',
        trailing: cmp?.duration == null ? null : complianceBadge(context, cmp!.duration),
      ),
      children: [
        if (p != null && cmp != null) ...[
          Table(
            columnWidths: const {0: FlexColumnWidth(1.2), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [const SizedBox.shrink(), head('Plan.'), head('Feito'), head('%')]),
              row('Duração', txt(EnduranceFormat.duration(p.estimatedDurationSeconds)), txt(EnduranceFormat.duration(s.movingSeconds)), cmp.duration),
              row('Distância', txt(EnduranceFormat.distance(p.estimatedDistanceMeters?.toDouble())), txt(EnduranceFormat.distance(s.distanceMeters)),
                  cmp.distance),
              row('Carga', '${roundHalfEven(p.estimatedLoad ?? 0)}', '${roundHalfEven(s.load ?? 0)}', cmp.load),
            ],
          ),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Abaixo < '),
              TextSpan(text: '80%', style: mono(context, size: 13, color: c.textFaint)),
              const TextSpan(text: ' · dentro '),
              TextSpan(text: '80–120%', style: mono(context, size: 13, color: c.textFaint)),
              const TextSpan(text: ' · acima > '),
              TextSpan(text: '120%', style: mono(context, size: 13, color: c.textFaint)),
            ]),
            style: TextStyle(color: c.textFaint, fontSize: 13),
          ),
        ] else
          Text('Esta atividade não está ligada a um treino do calendário.', style: TextStyle(color: c.textMuted, fontSize: 14)),
        if (a.canEdit)
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              label: p == null ? 'Vincular a um planejado' : 'Vincular a outro planejado',
              icon: const AppIcon('link', size: 20),
              onPressed: _busy ? null : _openLink,
            ),
          ),
      ],
    );
  }

  Widget _zonesCard(BuildContext context, AppColors c, EnduranceActivityDetail a, List<int> zones) {
    final total = zones.fold<int>(0, (x, y) => x + y);
    final method = switch (a.loadMethod) {
      'power' => 'potência',
      'pace' => 'ritmo',
      'swim' => 'ritmo (CSS)',
      'heart' => 'frequência cardíaca',
      'rpe' => 'RPE',
      _ => '—',
    };
    return EndCard(
      head: cardHead(context, 'Tempo em zona', trailing: Text('carga por $method', style: TextStyle(color: c.textMuted, fontSize: 13))),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: SizedBox(
            height: 8,
            child: Row(children: [
              for (var z = 0; z < 5; z++)
                if (zones[z] > 0) Expanded(flex: zones[z], child: ColoredBox(color: c.effort[z])),
            ]),
          ),
        ),
        for (var z = 0; z < 5; z++)
          Row(spacing: AppSpace.x1, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: c.effort[z], borderRadius: BorderRadius.circular(AppRadius.pill))),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: 'Z${z + 1}', style: mono(context, size: 13)),
                TextSpan(text: ' ${EnduranceFormat.zoneNames[z]}'),
              ]), style: TextStyle(color: c.text, fontSize: 14)),
            ),
            Text(EnduranceFormat.clock(zones[z].toDouble()), style: mono(context, size: 13)),
            SizedBox(
              width: 40,
              child: Text('${roundHalfEven(zones[z] * 100 / total)}%', textAlign: TextAlign.right, style: mono(context, size: 13, color: c.textMuted)),
            ),
          ]),
      ],
    );
  }

  Widget _feelCard(BuildContext context, AppColors c, EnduranceActivityDetail a) {
    final owner = a.isOwner;
    Widget label(String t) => Text(t, style: TextStyle(color: c.textMuted, fontSize: 14, fontWeight: FontWeight.w600));
    return EndCard(
      head: cardHead(context, 'Como foi',
          trailing: Text(owner ? 'você e seu personal veem' : 'informado pelo aluno', style: TextStyle(color: c.textMuted, fontSize: 13))),
      children: [
        label('Esforço percebido (RPE)'),
        for (final row in [
          [1, 2, 3, 4, 5],
          [6, 7, 8, 9, 10],
        ])
          Row(spacing: 4, children: [
            for (final v in row)
              Expanded(
                child: ChipButton(
                  selected: _rpe == v,
                  onPressed: owner ? () => setState(() => _rpe = v) : null,
                  child: Text('$v', style: mono(context, size: 14, color: _rpe == v ? c.onAccent : c.text)),
                ),
              ),
          ]),
        label('Sensação'),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final (value, text) in _feelings)
            ChipButton(selected: _feel == value, onPressed: owner ? () => setState(() => _feel = value) : null, child: Text(text)),
        ]),
        AppTextField(
          label: 'Notas',
          controller: _notes,
          hint: 'Como se sentiu, dores, clima…',
          readOnly: !owner,
          maxLength: 500,
          maxLines: 3,
          minLines: 3,
        ),
        if (owner) Align(alignment: Alignment.centerLeft, child: AppButton(label: 'Salvar', onPressed: _busy ? null : _saveFeel)),
      ],
    );
  }
}

/// Dono volta às atividades dele; o profissional, ao histórico do aluno (aba Endurance) — o
/// personal em alunos/, a nutricionista em pacientes/. O gestor não tem histórico: início.
String backHref(EnduranceActivityDetail a, String? role) {
  if (a.isOwner) return '/endurance/atividades';
  final owner = a.summary.ownerId;
  return switch (role) {
    Roles.personal => '/alunos/$owner/historico?tipo=endurance',
    Roles.nutritionist => '/pacientes/$owner/historico?tipo=endurance',
    _ => '/inicio',
  };
}
