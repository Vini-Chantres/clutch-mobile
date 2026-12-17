import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/endurance_api.dart';
import '../../../app/format.dart' show fmtDate, roundHalfEven;
import '../../../endurance/endurance_format.dart';
import '../../../endurance/endurance_logic.dart' show flattenSteps;
import '../../../endurance/endurance_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/side_drawer.dart';
import '../../../widgets/training/perf_parts.dart';
import '../../../widgets/endurance/endurance_parts.dart';
import 'editor_parts.dart';

/// Métricas de alvo que valem na modalidade (`EnduranceEditor.Metrics`); valor absoluto ganha
/// velocidade, cadência e RPE.
List<(String, String)> enduranceMetrics(String sport, String mode) => [
      if (sport == 'run' || sport == 'swim') ('pace', 'Pace'),
      if (sport == 'swim') ('css', '% CSS'),
      if (sport == 'ride' || sport == 'run') ('power', 'Potência'),
      ('heartrate', 'Frequência cardíaca'),
      if (mode == 'absolute') ...[
        if (sport == 'ride') ('speed', 'Velocidade'),
        if (sport == 'run' || sport == 'ride') ('cadence', 'Cadência'),
        ('rpe', 'RPE (0–10)'),
      ],
    ];

/// `PreviewZone`: a cor da linha no editor (zona do alvo; senão pela intensidade estimada).
int previewZone(EnduranceWorkoutItem s) {
  final t = s.target;
  if (t != null && t.mode == 'zone' && t.low != null) return t.low!.toInt().clamp(1, 5);
  final double i;
  if (s.kind == 'rest') {
    i = 0.3;
  } else if (t != null && t.mode == 'percentofthreshold' && t.low != null) {
    i = (t.low! + (t.high ?? t.low!)) / 200;
  } else {
    i = switch (s.kind) { 'active' => 0.85, 'warmup' || 'cooldown' => 0.65, _ => 0.55 };
  }
  return i < 0.7 ? 1 : i < 0.85 ? 2 : i < 0.93 ? 3 : i < 1.02 ? 4 : 5;
}

/// `EnduranceEditor.razor`: editor de treino estruturado (passos e repetições). A prévia é a
/// estimativa da API com a mesma regra do salvar; aqui só a cor da linha.
class EnduranceEditorPage extends StatefulWidget {
  const EnduranceEditorPage({super.key, this.id, this.templateId, this.library = false, this.date, this.aluno});

  /// Treino planejado (`/endurance/treino/{id}`).
  final String? id;

  /// Treino da biblioteca (`/endurance/biblioteca/{templateId}`).
  final String? templateId;

  /// Rota da biblioteca (`/endurance/biblioteca/...`): salva como modelo.
  final bool library;

  /// `?data=` do treino novo.
  final DateTime? date;

  /// `?aluno=`: dono do treino novo quando o personal monta para o aluno.
  final String? aluno;

  @override
  State<EnduranceEditorPage> createState() => _EnduranceEditorPageState();
}

class _EnduranceEditorPageState extends State<EnduranceEditorPage> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  final _name = TextEditingController();
  final _description = TextEditingController();

  EnduranceWorkoutStructure _structure = EnduranceWorkoutStructure();
  DateTime _date = DateTime.now();
  int _version = 1;
  String? _ownerId;
  EnduranceStructurePreview? _preview;
  String? _previewError, _previewJson;
  Timer? _previewTimer;
  int _previewTicket = 0;
  bool _loading = true, _busy = false, _readOnly = false;
  String? _error;
  int _seq = 0;

  bool get _isNew => widget.id == null && widget.templateId == null;
  String get _backHref => widget.library
      ? '/biblioteca-treinos/endurance'
      : '/endurance/calendario${widget.aluno != null ? '?aluno=${widget.aluno}' : ''}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.id case final id?) {
      final w = await _api.getScheduled(id);
      if (!mounted) return;
      if (!w.isSuccess) {
        return setState(() {
          _error = w.error;
          _loading = false;
        });
      }
      final v = w.value!;
      _name.text = v.name;
      _description.text = v.description ?? '';
      _date = v.date;
      _version = v.version;
      _ownerId = v.ownerId;
      _readOnly = !v.canEdit || v.activity != null;
      _structure = v.structure?.clone() ?? EnduranceWorkoutStructure(sport: v.sport, variant: v.variant);
    } else if (widget.templateId case final templateId?) {
      final t = await _api.getTemplate(templateId);
      if (!mounted) return;
      if (!t.isSuccess) {
        return setState(() {
          _error = t.error;
          _loading = false;
        });
      }
      _name.text = t.value!.name;
      _version = t.value!.version;
      _readOnly = t.value!.isGlobal;
      _structure = t.value!.structure.clone();
    } else {
      _date = widget.date ?? _date;
      _ownerId = widget.aluno;
      _name.text = 'Rodagem';
      _structure = EnduranceWorkoutStructure(sport: 'run', variant: 'road');
      _structure.items = [_step('warmup', 600, 2), _step('active', 1800, 2), _step('cooldown', 300, 1)];
    }
    _seq = 100;
    if (mounted) setState(() => _loading = false);
  }

  EnduranceWorkoutItem _step(String kind, int seconds, int zone) => EnduranceWorkoutItem(
        id: _newId(),
        kind: kind,
        duration: EnduranceStepDuration('time', seconds.toDouble()),
        target: EnduranceStepTarget(_structure.sport == 'ride' ? 'power' : 'pace', 'zone', zone.toDouble(), zone.toDouble()),
      );

  String _newId() => 's${++_seq}';

  List<(String, String)> _metrics(String mode) => enduranceMetrics(_structure.sport, mode);

  void _setSport(String sport) => setState(() {
        _structure.sport = sport;
        _structure.variant = EnduranceFormat.variants(sport).first.value;
        _structure.poolLengthMeters = sport == 'swim' ? 25 : null;
        // Alvos que não valem na nova modalidade viram zona de FC, que vale para todas.
        for (final step in flattenSteps(_structure.items).where((s) => s.target != null)) {
          if (!_metrics(step.target!.mode).any((m) => m.$1 == step.target!.metric)) {
            step.target = step.target!.copyWith(metric: 'heartrate');
          }
        }
      });

  void _setVariant(String variant) => setState(() {
        _structure.variant = variant;
        _structure.poolLengthMeters = variant == 'pool' ? _structure.poolLengthMeters ?? 25 : null;
      });

  void _addStep(List<EnduranceWorkoutItem> list) {
    final outer = identical(list, _structure.items);
    final step = _step(outer ? 'active' : 'recovery', outer ? 600 : 60, outer ? 3 : 1);
    // No nível de fora, o passo novo entra antes do desaquecimento.
    final at = outer && list.isNotEmpty && list.last.kind == 'cooldown' ? list.length - 1 : list.length;
    setState(() => list.insert(at, step));
    _edit(step);
  }

  void _addRepeat() => setState(() {
        final repeat = EnduranceWorkoutItem(
            type: 'repeat', id: _newId(), count: 4, items: [_step('active', 60, 5), _step('recovery', 60, 1)]);
        final items = _structure.items;
        final at = items.isNotEmpty && items.last.kind == 'cooldown' ? items.length - 1 : items.length;
        items.insert(at, repeat);
      });

  void _swap(List<EnduranceWorkoutItem> list, int a, int b) {
    if (b < 0 || b >= list.length) return;
    setState(() {
      final x = list[a];
      list[a] = list[b];
      list[b] = x;
    });
  }

  void _duplicate(List<EnduranceWorkoutItem> list, int index) {
    final copy = list[index].clone();
    void reid(EnduranceWorkoutItem item) {
      item.id = _newId();
      for (final inner in item.items ?? const <EnduranceWorkoutItem>[]) {
        reid(inner);
      }
    }

    reid(copy);
    setState(() => list.insert(index + 1, copy));
  }

  void _remove(List<EnduranceWorkoutItem> list, int index) => setState(() {
        list.removeAt(index);
        // Repetição que ficou vazia sai junto.
        _structure.items.removeWhere((i) => i.isRepeat && (i.items?.isEmpty ?? false));
      });

  void _edit(EnduranceWorkoutItem step) => showSideDrawer<void>(
        context,
        title: 'Editar passo',
        eyebrow: EnduranceFormat.kindName(step.kind),
        builder: (_) => _StepEditor(step: step, sport: _structure.sport, onChanged: () => setState(() {})),
      );

  // ── prévia: toda mudança passa por um build; comparar o JSON pega todas ──

  void _maybePreview() {
    if (!mounted || _loading || _structure.items.isEmpty) return;
    final json = jsonEncode(_structure.toJson());
    if (json == _previewJson) return;
    _previewJson = json;
    _previewTimer?.cancel();
    final ticket = ++_previewTicket;
    _previewTimer = Timer(const Duration(milliseconds: 350), () async {
      final result = await _api.previewStructure(
          widget.library ? null : _ownerId, widget.library ? null : _date, _structure.clone());
      if (!mounted || ticket != _previewTicket) return;
      setState(() {
        if (result.isSuccess) _preview = result.value;
        _previewError = result.isSuccess ? null : result.error;
      });
    });
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Informe o nome do treino.');
    if (_structure.items.isEmpty) return setState(() => _error = 'O treino precisa de ao menos um passo.');
    setState(() => _busy = true);
    if (widget.library) {
      final request = SaveEnduranceTemplateRequest(
          name: _name.text, structure: _structure, expectedVersion: _isNew ? null : _version);
      final t = widget.templateId;
      final result = t != null ? await _api.updateTemplate(t, request) : await _api.createTemplate(request);
      if (!mounted) return;
      setState(() => _busy = false);
      if (!result.isSuccess) return setState(() => _error = result.error);
      context.go('/biblioteca-treinos/endurance');
      return;
    }
    final id = widget.id;
    final saved = id != null
        ? await _api.updateScheduled(id,
            UpdateScheduledWorkoutRequest(
                expectedVersion: _version, name: _name.text, description: _description.text, structure: _structure))
        : await _api.createScheduled(CreateScheduledWorkoutRequest(
            ownerId: widget.aluno, date: _date, name: _name.text, description: _description.text, structure: _structure));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved.isSuccess) return setState(() => _error = saved.error);
    context.go(_backHref);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePreview());
    final title = _isNew ? 'Novo treino' : 'Editar treino';
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x1, AppSpace.x2, AppSpace.x3),
            children: [
              EndHead(
                backLabel: widget.library ? 'Biblioteca' : 'Calendário',
                backHref: _backHref,
                eyebrow: widget.library ? 'Biblioteca de endurance' : 'Agendado para ${fmtDate(_date)}',
                title: title,
              ),
              const SizedBox(height: AppSpace.x2),
              if (_loading)
                const Skeleton()
              else ...[
                _formCard(context),
                const SizedBox(height: AppSpace.x2),
                _previewCard(context),
                const SizedBox(height: AppSpace.x2),
                _blocksCard(context),
                if (_error != null) ...[const SizedBox(height: AppSpace.x2), endAlert(context, _error!)],
              ],
            ],
          ),
        ),
        if (!_loading && !_readOnly)
          EndBottomBar(children: [
            AppButton.primary(label: _busy ? 'Salvando…' : 'Salvar treino', onPressed: _busy ? null : _save, expand: true),
          ]),
      ],
    );
  }

  Widget _field(String label, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [FieldLabel(label), const SizedBox(height: 6), child],
      );

  Widget _formCard(BuildContext context) {
    final s = _structure;
    final edit = !_readOnly;
    return EndCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [
          AppTextField(label: 'Nome', controller: _name, maxLength: 120, enabled: edit),
          _field(
            'Modalidade',
            Wrap(spacing: AppSpace.x1, children: [
              for (final sport in EnduranceFormat.sports)
                ChipButton(
                  selected: s.sport == sport,
                  onPressed: edit ? () => _setSport(sport) : null,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    AppIcon(EnduranceFormat.sportIcon(sport), size: 20,
                        color: s.sport == sport ? context.colors.onAccent : context.colors.textMuted),
                    Text(EnduranceFormat.sportName(sport)),
                  ]),
                ),
            ]),
          ),
          _field(
            'Onde',
            Wrap(spacing: AppSpace.x1, children: [
              for (final v in EnduranceFormat.variants(s.sport))
                ChipButton(
                    selected: s.variant == v.value,
                    onPressed: edit ? () => _setVariant(v.value) : null,
                    child: Text(v.label)),
            ]),
          ),
          if (s.variant == 'pool')
            _field(
              'Piscina',
              Wrap(spacing: AppSpace.x1, children: [
                for (final len in const [25.0, 50.0])
                  ChipButton(
                    selected: s.poolLengthMeters == len,
                    onPressed: edit ? () => setState(() => s.poolLengthMeters = len) : null,
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '${len.toInt()}', style: mono(context, size: 14)),
                      const TextSpan(text: ' m'),
                    ])),
                  ),
              ]),
            ),
          if (!widget.library)
            AppTextField(
                label: 'Descrição (opcional)', controller: _description, maxLines: 2, minLines: 2, maxLength: 2000, enabled: edit),
        ],
      ),
    );
  }

  Widget _previewCard(BuildContext context) {
    final p = _preview;
    final d = EnduranceFormat.duration(p?.estimatedDurationSeconds);
    final km = EnduranceFormat.distance(p?.estimatedDistanceMeters.toDouble());
    return EndCard(
      title: 'Prévia',
      note: const Text('altura = intensidade · cor = zona'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          EnduranceProfile(bars: p?.profile ?? const [], large: true),
          big3([
            Big3Tile(label: 'Duração', value: d.value, unit: d.unit),
            Big3Tile(label: 'Distância', value: km.value, unit: km.unit),
            Big3Tile(label: 'Carga', value: p == null ? '—' : '${roundHalfEven(p.estimatedLoad)}', highlight: true),
          ]),
          if (_previewError != null) endAlert(context, _previewError!),
          faint(
            context,
            (widget.library
                    ? 'Com valores de referência. No calendário, a conta usa os limiares do aluno.'
                    : 'Calculado com os limiares do aluno na data do treino.') +
                (p?.isPartial == true ? ' Passos sem fim definido contam 5 min.' : ''),
          ),
        ],
      ),
    );
  }

  Widget _blocksCard(BuildContext context) {
    final c = context.colors;
    final items = _structure.items;
    return EndCard(
      title: 'Blocos',
      note: Text.rich(TextSpan(children: [
        TextSpan(text: '${_preview?.steps ?? 0}', style: mono(context, size: 13, color: c.textMuted)),
        const TextSpan(text: ' passos · toque para editar'),
      ])),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          for (var i = 0; i < items.length; i++)
            if (items[i].isRepeat) _repeat(context, items, i) else _stepRow(items, i),
          if (!_readOnly)
            Row(spacing: AppSpace.x1, children: [
              Expanded(
                child: AppButton(
                    label: 'Passo', icon: const AppIcon('plus', size: 20), expand: true, onPressed: () => _addStep(items)),
              ),
              Expanded(
                child: AppButton(label: 'Repetição', icon: const AppIcon('plus', size: 20), expand: true, onPressed: _addRepeat),
              ),
            ]),
        ],
      ),
    );
  }

  Widget _repeat(BuildContext context, List<EnduranceWorkoutItem> list, int index) {
    final c = context.colors;
    final item = list[index];
    final inner = item.items!;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Row(children: [
            _iconButton(context, label: 'Uma repetição a menos', text: '−',
                onTap: _readOnly ? null : () => setState(() => item.count = math.max(2, (item.count ?? 2) - 1))),
            SizedBox(
              width: 48,
              child: Text('${item.count}×',
                  textAlign: TextAlign.center, style: mono(context, size: 20, weight: FontWeight.w700, color: c.sand)),
            ),
            _iconButton(context, label: 'Uma repetição a mais', text: '+',
                onTap: _readOnly ? null : () => setState(() => item.count = math.min(50, (item.count ?? 2) + 1))),
            const Spacer(),
            ?_rowActions(list, index),
          ]),
          for (var j = 0; j < inner.length; j++) _stepRow(inner, j),
          if (!_readOnly) _AddInside(onTap: () => _addStep(inner)),
        ],
      ),
    );
  }

  Widget _stepRow(List<EnduranceWorkoutItem> list, int index) {
    final step = list[index];
    return EnduranceStepRow(
      sport: _structure.sport,
      step: step,
      zone: previewZone(step),
      onTap: _readOnly ? null : () => _edit(step),
      trailing: _rowActions(list, index),
    );
  }

  Widget? _rowActions(List<EnduranceWorkoutItem> list, int index) {
    if (_readOnly) return null;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _iconButton(context, label: 'Subir', icon: 'arrow-up', onTap: index == 0 ? null : () => _swap(list, index, index - 1)),
      _iconButton(context, label: 'Duplicar', icon: 'copy', onTap: () => _duplicate(list, index)),
      _iconButton(context, label: 'Apagar', icon: 'trash', onTap: () => _remove(list, index)),
    ]);
  }

  Widget _iconButton(BuildContext context, {required String label, String? icon, String? text, VoidCallback? onTap}) {
    final c = context.colors;
    final color = onTap == null ? c.textFaint : c.text;
    return Semantics(
      button: true,
      label: label,
      enabled: onTap != null,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: kMinTouch,
          height: kMinTouch,
          child: Center(
            child: icon != null
                ? AppIcon(icon, size: 20, color: color)
                : Text(text!, style: mono(context, size: 18, weight: FontWeight.w700, color: color)),
          ),
        ),
      ),
    );
  }
}

/// `.end-add`: "Passo dentro da repetição", contorno tracejado.
class _AddInside extends StatelessWidget {
  const _AddInside({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: CustomPaint(
          painter: DashedBoxPainter(color: c.border, radius: AppRadius.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                AppIcon('plus', size: 20, color: c.textMuted),
                Flexible(
                  child: Text('Passo dentro da repetição',
                      style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A gaveta "Editar passo": muda o passo no lugar e avisa a página para refazer a prévia.
class _StepEditor extends StatefulWidget {
  const _StepEditor({required this.step, required this.sport, required this.onChanged});

  final EnduranceWorkoutItem step;
  final String sport;
  final VoidCallback onChanged;

  @override
  State<_StepEditor> createState() => _StepEditorState();
}

class _StepEditorState extends State<_StepEditor> {
  late final _time = TextEditingController();
  late final _distance = TextEditingController();
  late final _low = TextEditingController();
  late final _high = TextEditingController();
  late final _notes = TextEditingController(text: widget.step.notes ?? '');

  EnduranceWorkoutItem get _s => widget.step;

  @override
  void initState() {
    super.initState();
    _syncDuration();
    _syncTarget();
  }

  @override
  void dispose() {
    for (final c in [_time, _distance, _low, _high, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncDuration() {
    _time.text = EnduranceFormat.clock(_s.duration?.value ?? 0);
    _distance.text = _num(_s.duration?.value);
  }

  void _syncTarget() {
    final t = _s.target;
    final pace = t != null && t.mode == 'absolute' && (t.metric == 'pace' || t.metric == 'css');
    _low.text = pace ? _paceText(t.low) : _num(t?.low);
    _high.text = pace ? _paceText(t.high) : _num(t?.high);
  }

  static String _num(double? v) => v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  String _paceText(double? speed) =>
      speed != null && speed > 0 ? EnduranceFormat.pace(widget.sport, speed).value : '';

  void _changed(VoidCallback f) {
    setState(f);
    widget.onChanged();
  }

  List<(String, String)> _metrics(String mode) => enduranceMetrics(widget.sport, mode);

  void _setDurationType(String type) => _changed(() {
        _s.duration = EnduranceStepDuration(type, switch (type) {
          'time' => 300,
          'distance' => widget.sport == 'swim' ? 100 : 1000,
          _ => null,
        });
        _syncDuration();
      });

  void _setMode(String mode) => _changed(() {
        if (mode == '') {
          _s.target = null;
        } else {
          final metrics = _metrics(mode).map((m) => m.$1).toList();
          final metric = metrics.contains(_s.target?.metric) ? _s.target!.metric : metrics.first;
          _s.target = switch (mode) {
            'zone' => EnduranceStepTarget(metric, mode, 2, 2),
            'percentofthreshold' => EnduranceStepTarget(metric, mode, 90, 95),
            _ => EnduranceStepTarget(metric, mode, null, null),
          };
        }
        _syncTarget();
      });

  void _setTarget({String? metric, double? low, double? high, bool setLow = false, bool setHigh = false}) {
    final t = _s.target!;
    _changed(() {
      _s.target = EnduranceStepTarget(metric ?? t.metric, t.mode, setLow ? low : t.low, setHigh ? high : t.high);
      if (metric != null) _syncTarget();
    });
  }

  static double? _parse(String v) => double.tryParse(v.replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _s;
    final type = s.duration?.type;
    final t = s.target;
    Widget label(String text) => Padding(padding: const EdgeInsets.only(bottom: 6), child: FieldLabel(text));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelect<String>(
          label: 'Tipo',
          value: s.kind ?? 'active',
          options: [for (final k in EnduranceFormat.kinds) (k, EnduranceFormat.kindName(k))],
          onChanged: (k) => _changed(() => s.kind = k),
        ),
        const SizedBox(height: AppSpace.x2),
        label('Duração'),
        PerfSegmented<String?>(
          label: 'Duração',
          options: const [('time', 'Tempo'), ('distance', 'Distância'), ('open', 'Aberto')],
          value: type,
          onChanged: (v) => _setDurationType(v!),
        ),
        const SizedBox(height: AppSpace.x1),
        if (type == 'time')
          AppTextField(
            controller: _time,
            hint: 'mm:ss',
            monoText: true,
            keyboardType: TextInputType.datetime,
            onChanged: (v) => _changed(() => s.duration = EnduranceStepDuration('time', EnduranceFormat.parseClock(v)?.toDouble())),
          )
        else if (type == 'distance')
          AppTextField(
            controller: _distance,
            decimal: true,
            suffix: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Align(widthFactor: 1, child: Text('m', style: mono(context, size: 12, color: c.textMuted))),
            ),
            onChanged: (v) => _changed(() => s.duration = EnduranceStepDuration('distance', _parse(v))),
          )
        else
          faint(context, 'Termina quando o aluno apertar "volta" no relógio.'),
        const SizedBox(height: AppSpace.x2),
        label('Alvo'),
        PerfSegmented<String>(
          label: 'Alvo',
          options: const [('', 'Livre'), ('zone', 'Zona'), ('percentofthreshold', '% do limiar'), ('absolute', 'Valor')],
          value: t?.mode ?? '',
          onChanged: _setMode,
        ),
        if (t != null) ...[
          const SizedBox(height: AppSpace.x1),
          AppSelect<String>(
            key: ValueKey('metric-${t.mode}-${t.metric}'),
            value: t.metric,
            options: _metrics(t.mode),
            onChanged: (m) => _setTarget(metric: m),
          ),
          const SizedBox(height: AppSpace.x1),
          if (t.mode == 'zone')
            Wrap(spacing: AppSpace.x1, children: [
              for (var z = 1; z <= 5; z++)
                ChipButton(
                  selected: t.low == z,
                  onPressed: () => _changed(() => s.target = EnduranceStepTarget(t.metric, t.mode, z.toDouble(), z.toDouble())),
                  child: Text('Z$z', style: mono(context, size: 14)),
                ),
            ])
          else
            Row(
              spacing: AppSpace.x1,
              children: [
                for (final (i, text) in t.mode == 'absolute' && (t.metric == 'pace' || t.metric == 'css')
                    ? const [(0, 'Mais lento'), (1, 'Mais rápido')]
                    : const [(0, 'De'), (1, 'Até')])
                  Expanded(
                    child: AppTextField(
                      label: text,
                      controller: i == 0 ? _low : _high,
                      hint: t.mode == 'absolute' && (t.metric == 'pace' || t.metric == 'css') ? (i == 0 ? '5:00' : '4:40') : null,
                      monoText: true,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) {
                        final pace = t.mode == 'absolute' && (t.metric == 'pace' || t.metric == 'css');
                        final value = pace ? EnduranceFormat.speedFromPace(widget.sport, v) : _parse(v);
                        i == 0 ? _setTarget(low: value, setLow: true) : _setTarget(high: value, setHigh: true);
                      },
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpace.x1),
          faint(context, EnduranceFormat.targetText(widget.sport, s.target)),
        ],
        const SizedBox(height: AppSpace.x2),
        AppTextField(
          label: 'Observação',
          controller: _notes,
          maxLength: 200,
          hint: widget.sport == 'swim' ? 'ex.: pull buoy, palmar' : 'ex.: subida, trote livre',
          onChanged: (v) => _changed(() => s.notes = v),
        ),
        const SizedBox(height: AppSpace.x2),
        AppButton.primary(label: 'Pronto', expand: true, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
