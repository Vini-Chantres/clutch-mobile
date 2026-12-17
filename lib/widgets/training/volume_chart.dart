import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart';
import '../../training/training_performance.dart';
import '../../training/training_volume.dart';
import 'perf_parts.dart';

/// Linha do gráfico: grupo (ou parte), valor e o programado de referência.
typedef VolumeRow = ({String key, double value, double? programmed});

/// `VolumeChart.razor`: séries semanais por grupo muscular, em colunas. Programado vem do
/// plano; com check-ins ([sessions]) Semana / Mês / Todo período mostram o feito e o
/// programado tracejado. Tocar no grupo detalha as partes e de onde vêm as séries.
class VolumeChart extends StatefulWidget {
  const VolumeChart({
    super.key,
    this.plan,
    required this.catalog,
    this.sessions,
    this.goals = const [],
    this.canEditGoals = false,
    this.savingGoals = false,
    this.onGoalsChanged,
    this.onExercise,
    this.today,
    this.onFullHistory,
  });

  final WorkoutPlan? plan;
  final List<Exercise> catalog;

  /// Check-ins do aluno; nulo esconde Semana / Mês / Todo período.
  final List<PerformanceSession>? sessions;
  final List<VolumeGoal> goals;
  final bool canEditGoals, savingGoals;
  final ValueChanged<List<VolumeGoal>>? onGoalsChanged;

  /// Abre a evolução do exercício (detalhamento "De onde vêm as séries").
  final ValueChanged<String>? onExercise;
  final DateTime? today;

  /// Pedido do histórico inteiro ao escolher "Todo período".
  final VoidCallback? onFullHistory;

  static const sources = [('prog', 'Programado'), ('week', 'Semana'), ('month', 'Mês'), ('all', 'Todo período')];

  /// `NiceTop`: passo de 2, 5 ou 10 e o topo com 8% de folga (no mínimo 2 passos).
  static (double step, double top) niceTop(double max) {
    final step = max <= 8 ? 2.0 : max <= 25 ? 5.0 : 10.0;
    return (step, math.max(step * 2, (max * 1.08 / step).ceil() * step));
  }

  /// "below" / "above" / "in" / nulo (sem meta).
  static String? status(VolumeGoal? goal, double value) {
    if (goal == null) return null;
    if (goal.min != null && value < goal.min!) return 'below';
    if (goal.max != null && value > goal.max!) return 'above';
    return 'in';
  }

  static String statusLabel(String status) => switch (status) { 'below' => 'abaixo', 'above' => 'acima', _ => 'na meta' };

  /// `Fmt`: arredonda para longe do zero, "0.#" em pt-BR.
  static String fmt(double value, [int decimals = 1]) => formatDecimalPt(value, decimals);

  static String _goalNumber(double? v) => v == null ? '–' : formatDecimalPt(v, 1);

  @override
  State<VolumeChart> createState() => _VolumeChartState();
}

class _VolumeChartState extends State<VolumeChart> {
  String _source = 'prog';
  String? _routineId, _group;
  bool _showGoals = false;

  bool get _isReal => _source != 'prog' && widget.sessions != null;

  DateTime get _today => dateOnly(widget.today ?? DateTime.now());

  PeriodRange get _range {
    final sessions = widget.sessions;
    final first = sessions == null || sessions.isEmpty
        ? null
        : sessions.map((s) => dateOnly(s.date)).reduce((a, b) => a.isBefore(b) ? a : b);
    final period = switch (_source) {
      'week' => PerformancePeriod.week,
      'month' => PerformancePeriod.month,
      _ => PerformancePeriod.all,
    };
    return TrainingPerformance.rangeOf(period, _today, first);
  }

  VolumeResult _programmed([String? routineId]) =>
      widget.plan == null ? VolumeResult.empty : TrainingVolume.programmed(widget.plan!, widget.catalog, routineId);

  VolumeResult get _current {
    if (!_isReal) return _programmed(_routineId);
    final range = _range;
    return TrainingVolume.performed(
        widget.sessions!.where((s) => TrainingPerformance.inRange(dateOnly(s.date), range)), widget.catalog, range.weeks);
  }

  VolumeResult? get _reference => _isReal ? _programmed() : null;

  Map<String, VolumeGoal> get _goalsByGroup {
    final map = caseInsensitiveMap<VolumeGoal>();
    for (final g in widget.goals) {
      if ((g.min != null || g.max != null) && !map.containsKey(g.group)) map[g.group] = g;
    }
    return map;
  }

  int get _perWeek {
    final plan = widget.plan;
    if (plan == null) return 0;
    return plan.workoutsPerWeek > 0 ? plan.workoutsPerWeek : plan.routines.length;
  }

  String get _eyebrow => _group != null
      ? 'Detalhamento do grupo'
      : _isReal
          ? 'Realizado · ${_range.description}'
          : 'Volume programado';

  String get _scope {
    if (_isReal) return 'realizado, ${_range.description}${_source == 'week' ? '' : ', média por semana'}';
    final routine = widget.plan?.routines.where((r) => r.id == _routineId).firstOrNull?.name;
    return 'programado, ${_routineId == null ? 'plano completo' : 'rotina “$routine”'}, ${_perWeek}x/semana';
  }

  List<VolumeRow> _rows(VolumeResult now, VolumeResult? reference) {
    double get(Map<String, double> m, String k) => m[k] ?? 0;
    final List<String> keys;
    if (_group == null) {
      keys = [for (final g in TrainingVolume.groups) g.group];
      if (now.byGroup.containsKey(TrainingVolume.otherGroup) ||
          (reference?.byGroup.containsKey(TrainingVolume.otherGroup) ?? false)) {
        keys.add(TrainingVolume.otherGroup);
      }
    } else {
      keys = TrainingVolume.partsOf(_group!, {...now.byPart.keys, ...?reference?.byPart.keys});
    }
    final rows = <VolumeRow>[
      for (final k in keys)
        (
          key: k,
          value: get(_group == null ? now.byGroup : now.byPart, k),
          programmed: reference == null ? null : get(_group == null ? reference.byGroup : reference.byPart, k),
        ),
    ].where((r) => r.value > 0 || (r.programmed ?? 0) > 0).toList();
    // OrderByDescending é estável: empate mantém a ordem dos grupos.
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final r = (b.$2.programmed ?? b.$2.value).compareTo(a.$2.programmed ?? a.$2.value);
        return r != 0 ? r : a.$1.compareTo(b.$1);
      });
    return [for (final (_, r) in indexed) r];
  }

  double _max(List<VolumeRow> rows) {
    final goals = _goalsByGroup;
    if (rows.isEmpty) return 1;
    return rows.map((r) {
      final g = _group == null ? goals[r.key] : null;
      return math.max(math.max(r.value, r.programmed ?? 0), g == null ? 0.0 : g.max ?? g.min ?? 0);
    }).reduce(math.max);
  }

  List<VolumeContribution> _contributions(VolumeResult now, String part) {
    final grouped = <(String, double), VolumeContribution>{};
    for (final c in now.contributionsByPart[part] ?? const <VolumeContribution>[]) {
      final key = (c.exerciseId, c.weight);
      final prev = grouped[key];
      grouped[key] = VolumeContribution(c.exerciseId, prev?.exerciseName ?? c.exerciseName, (prev?.sets ?? 0) + c.sets, c.weight);
    }
    return grouped.values.toList()
      ..sort((a, b) {
        final r = b.weight.compareTo(a.weight);
        return r != 0 ? r : b.sets.compareTo(a.sets);
      });
  }

  List<MapEntry<String, double>> get _goalGroups => _programmed()
      .byGroup
      .entries
      .where((g) => g.value > 0 && g.key != TrainingVolume.otherGroup)
      .toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  void _selectSource(String value) {
    if (value == 'all') widget.onFullHistory?.call();
    setState(() => _source = value);
  }

  void _setGoal(String group, String text, bool isMin) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    final current = _goalsByGroup[group] ?? VolumeGoal(group, null, null);
    final updated = isMin ? VolumeGoal(current.group, value, current.max) : VolumeGoal(current.group, current.min, value);
    final goals = widget.goals.where((g) => g.group.toLowerCase() != group.toLowerCase()).toList();
    if (updated.min != null || updated.max != null) goals.add(updated);
    widget.onGoalsChanged?.call(goals);
  }

  /// Só grupos sem meta e com séries; o resto fica como está.
  void _suggest() {
    final goals = widget.goals.toList();
    final byGroup = _goalsByGroup;
    for (final g in _goalGroups.where((g) => !byGroup.containsKey(g.key))) {
      goals.add(VolumeGoal(g.key, 10, 20));
    }
    widget.onGoalsChanged?.call(goals);
  }

  String _tip(VolumeRow row, VolumeGoal? goal, String? status) =>
      '${row.key}: ${VolumeChart.fmt(row.value)} séries${_isReal ? ' (programado ${VolumeChart.fmt(row.programmed ?? 0)})' : ' por semana'}'
      '${goal == null ? '' : ' · meta ${VolumeChart._goalNumber(goal.min)}–${VolumeChart._goalNumber(goal.max)} (${VolumeChart.statusLabel(status!)})'}';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = _current;
    final reference = _reference;
    final data = _rows(now, reference);
    final (step, top) = VolumeChart.niceTop(_max(data));
    final goals = _goalsByGroup;

    final title = _group != null
        ? Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () => setState(() => _group = null),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 32),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Text('← Todos os grupos',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.sand)),
                  ),
                ),
              ),
              Text(_group!),
            ],
          )
        : Text(_isReal && _source == 'week' ? 'Séries feitas nesta semana' : 'Séries semanais por grupo');

    return PerfCard(
      eyebrow: _eyebrow,
      title: title,
      trailing: widget.sessions == null
          ? null
          : PerfSegmented<String>(
              label: 'Fonte do volume', options: VolumeChart.sources, value: _source, onChanged: _selectSource),
      children: [
        if ((!_isReal && (widget.plan?.routines.length ?? 0) > 1) || widget.canEditGoals)
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!_isReal && (widget.plan?.routines.length ?? 0) > 1) ...[
                PerfChip(label: 'Plano inteiro', selected: _routineId == null, onTap: () => setState(() => _routineId = null)),
                for (final r in [...widget.plan!.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
                  PerfChip(label: r.name, selected: _routineId == r.id, onTap: () => setState(() => _routineId = r.id)),
              ],
              if (widget.canEditGoals)
                PerfButton(
                    label: 'Metas por grupo', expanded: _showGoals, onTap: () => setState(() => _showGoals = !_showGoals)),
            ],
          ),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (_isReal) ...[
              PerfLegendItem(label: _source == 'week' ? 'Feito até hoje' : 'Média semanal feita', color: c.accent),
              PerfLegendItem(label: 'Programado', dashed: c.sand),
            ] else
              PerfLegendItem(label: 'Programado por semana', color: c.accent),
            if (_group == null && goals.isNotEmpty) ...[
              PerfLegendItem(label: 'Abaixo da meta', color: c.below),
              PerfLegendItem(label: 'Acima da meta', color: c.above),
              PerfLegendItem(label: 'Meta', dashed: c.bandLine, fill: c.band),
            ],
          ],
        ),
        if (data.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
                _isReal ? 'Nenhuma série registrada neste período.' : 'Adicione exercícios ao plano para ver o volume.',
                style: TextStyle(color: c.textMuted, fontSize: 13.5)),
          )
        else
          _chart(context, data, step, top, goals),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Fig. 1', style: mono(context, weight: FontWeight.w600, color: c.sand)),
            TextSpan(
                text: ' · ${_group == null ? 'Séries por grupo muscular' : 'Séries por parte de $_group'} ($_scope). n = '),
            TextSpan(text: VolumeChart.fmt(now.totalSets), style: mono(context, size: 13, color: c.textMuted)),
            TextSpan(
                text: ' séries${_isReal ? ' de ${VolumeChart.fmt(reference?.totalSets ?? 0)} programadas' : ''}. '
                    'Secundário com peso ½${_group == null ? '; cada exercício conta 1× por grupo' : ''}.'
                    '${_group == null && goals.isNotEmpty ? ' Área sombreada: meta.' : ''}'),
          ]),
          style: TextStyle(fontSize: 13, color: c.textMuted),
        ),
        if (_group != null) _breakdown(context, now, data),
        if (_showGoals && widget.canEditGoals) _goalsEditor(context, goals),
      ],
    );
  }

  static const _h = 270.0, _ax = 56.0, _colMin = 70.0;

  Widget _chart(BuildContext context, List<VolumeRow> data, double step, double top, Map<String, VolumeGoal> goals) {
    final c = context.colors;
    double pct(double v) => (v / top).clamp(0, 1).toDouble();
    final ticks = [for (var v = 0.0; v <= top; v += step) v];

    return LayoutBuilder(builder: (context, box) {
      final colW = math.max(_colMin, (box.maxWidth - _ax) / data.length);
      final width = _ax + colW * data.length;
      final chart = SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                // Eixo, grade e o título vertical do eixo Y.
                Positioned(
                  left: 0,
                  top: 24,
                  width: width,
                  height: _h,
                  child: CustomPaint(painter: _GridPainter(ticks: ticks, top: top, axis: _ax, c: c)),
                ),
                Positioned(
                  left: 0,
                  top: 24,
                  width: _ax,
                  height: _h,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: -_h / 2 + 9,
                        top: _h / 2 - 8,
                        width: _h,
                        child: Transform.rotate(
                          angle: -math.pi / 2,
                          child: Text('SÉRIES POR SEMANA',
                              textAlign: TextAlign.center,
                              style: mono(context, size: 11, weight: FontWeight.w500, color: c.textFaint)
                                  .copyWith(letterSpacing: 0.66)),
                        ),
                      ),
                      for (final v in ticks)
                        Positioned(
                          right: 11,
                          bottom: pct(v) * _h - 8,
                          child: Text(VolumeChart.fmt(v, 0), style: mono(context, size: 12, color: c.textMuted)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: _ax),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final row in data)
                        SizedBox(width: colW, child: _column(context, row, goals, top, pct)),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1, left: _ax),
              child: Text((_group == null ? 'Grupo muscular' : 'Partes de $_group').toUpperCase(),
                  textAlign: TextAlign.center,
                  style: mono(context, size: 11, weight: FontWeight.w500, color: c.textFaint).copyWith(letterSpacing: 0.66)),
            ),
          ],
        ),
      );
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: chart);
    });
  }

  Widget _column(
      BuildContext context, VolumeRow row, Map<String, VolumeGoal> goals, double top, double Function(double) pct) {
    final c = context.colors;
    final goal = _group == null ? goals[row.key] : null;
    final status = VolumeChart.status(goal, row.value);
    final barColor = switch (status) { 'below' => c.below, 'above' => c.above, _ => c.accent };
    final duration = AppMotion.of(context, const Duration(milliseconds: 550));
    const curve = AppMotion.drawerCurve;
    final tip = _tip(row, goal, status);

    return LayoutBuilder(builder: (context, box) {
      final barW = math.min(box.maxWidth * 0.46, 42.0);
      final bandW = math.min(box.maxWidth * 0.70, 62.0);
      return Column(
        children: [
          SizedBox(
            height: 24,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(VolumeChart.fmt(row.value), style: mono(context, size: 12.5, weight: FontWeight.w600, color: c.text)),
              ),
            ),
          ),
          Semantics(
            button: _group == null,
            label: tip,
            excludeSemantics: true,
            child: Tooltip(
              message: tip,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _select(row.key),
                child: SizedBox(
                  height: _h,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      if (goal != null)
                        Positioned(
                          bottom: pct(goal.min ?? 0) * _h,
                          height: (pct(math.min(goal.max ?? top, top)) - pct(goal.min ?? 0)) * _h,
                          width: bandW,
                          child: CustomPaint(
                              painter: DashedBoxPainter(color: c.bandLine, fill: c.band, left: false, right: false)),
                        ),
                      AnimatedContainer(
                        duration: duration,
                        curve: curve,
                        width: barW,
                        height: pct(row.value) * _h,
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      if (_isReal)
                        AnimatedContainer(
                          duration: duration,
                          curve: curve,
                          width: barW,
                          height: pct(row.programmed ?? 0) * _h,
                          child: Opacity(
                            opacity: 0.6,
                            child: CustomPaint(painter: DashedBoxPainter(color: c.sand, bottom: false, radius: 4)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _group == null
                ? GestureDetector(
                    onTap: () => _select(row.key),
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: row.key),
                        TextSpan(text: ' ›', style: TextStyle(color: c.accent)),
                      ]),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3, color: c.text),
                    ),
                  )
                : Text(row.key,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, height: 1.3, color: c.textMuted)),
          ),
        ],
      );
    });
  }

  void _select(String key) {
    if (_group == null) setState(() => _group = key);
  }

  Widget _breakdown(BuildContext context, VolumeResult now, List<VolumeRow> data) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text('De onde vêm as séries', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text)),
          for (final part in data.where((d) => d.value > 0))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Row(children: [
                    Expanded(child: Text(part.key, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.text))),
                    Text(VolumeChart.fmt(part.value),
                        style: mono(context, size: 14, weight: FontWeight.w700, color: c.text)),
                  ]),
                  for (final contribution in _contributions(now, part.key))
                    InkWell(
                      onTap: widget.onExercise == null ? null : () => widget.onExercise!(contribution.exerciseId),
                      borderRadius: BorderRadius.circular(5),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: widget.onExercise == null ? 0 : 36),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(children: [
                                    if (contribution.weight < 1) TextSpan(text: 'sec · ', style: TextStyle(color: c.textFaint)),
                                    TextSpan(text: contribution.exerciseName),
                                  ]),
                                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                  '${VolumeChart.fmt(contribution.sets)} ${contribution.weight == 1 ? '× 1' : '× ½'}',
                                  style: mono(context, size: 12.5, color: c.sand)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _goalsEditor(BuildContext context, Map<String, VolumeGoal> goals) {
    final c = context.colors;
    final saving = widget.savingGoals;
    return Container(
      padding: const EdgeInsets.only(top: AppSpace.x2),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text('Metas de séries semanais', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.text)),
          Text(
              'Opcional. Defina só os grupos que importam para o objetivo. Grupos sem meta ficam sem faixa e sem cor de alerta.',
              style: TextStyle(fontSize: 13, color: c.textMuted)),
          Wrap(spacing: AppSpace.x1, children: [
            PerfButton(label: 'Preencher com sugestão 10–20', onTap: saving ? null : _suggest),
            PerfButton(label: 'Limpar metas', quiet: true, onTap: saving ? null : () => widget.onGoalsChanged?.call(const [])),
          ]),
          for (final group in _goalGroups) _goalRow(context, group.key, group.value, goals[group.key], saving),
        ],
      ),
    );
  }

  Widget _goalRow(BuildContext context, String name, double value, VolumeGoal? goal, bool saving) {
    final c = context.colors;
    final status = VolumeChart.status(goal, value);
    final (bg, fg) = switch (status) {
      'below' => (c.below.withValues(alpha: 0.35), c.sand),
      'in' => (c.accentSoft, c.accentHover),
      'above' => (c.above.withValues(alpha: 0.18), c.above),
      _ => (Colors.transparent, c.textFaint),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(children: [
            Expanded(child: Text(name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.text))),
            Text('${VolumeChart.fmt(value)} séries/sem', style: mono(context, size: 12, color: c.textMuted)),
          ]),
          Row(
            spacing: 6,
            children: [
              _GoalInput(
                key: ValueKey('$name-min-${goal?.min}'),
                hint: 'mín',
                label: 'Mínimo de séries para $name',
                value: goal?.min,
                enabled: !saving,
                onCommit: (t) => _setGoal(name, t, true),
              ),
              Text('a', style: TextStyle(fontSize: 12, color: c.textFaint)),
              _GoalInput(
                key: ValueKey('$name-max-${goal?.max}'),
                hint: 'máx',
                label: 'Máximo de séries para $name',
                value: goal?.max,
                enabled: !saving,
                onCommit: (t) => _setGoal(name, t, false),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
                child: Text(status == null ? 'sem meta' : VolumeChart.statusLabel(status),
                    style: mono(context, size: 11, weight: FontWeight.w600, color: fg)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Campo de meta: grava ao sair do campo ou ao confirmar (o `@onchange` do APP).
class _GoalInput extends StatefulWidget {
  const _GoalInput({super.key, required this.hint, required this.label, this.value, required this.enabled, required this.onCommit});
  final String hint, label;
  final double? value;
  final bool enabled;
  final ValueChanged<String> onCommit;

  @override
  State<_GoalInput> createState() => _GoalInputState();
}

class _GoalInputState extends State<_GoalInput> {
  late final _text = TextEditingController(text: widget.value == null ? '' : formatDecimalPt(widget.value!, 1));
  final _focus = FocusNode();
  late String _committed = _text.text;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  void _commit() {
    if (_text.text == _committed) return;
    _committed = _text.text;
    widget.onCommit(_text.text);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 56,
      height: kMinTouch,
      child: Semantics(
        label: widget.label,
        textField: true,
        child: TextField(
          controller: _text,
          focusNode: _focus,
          enabled: widget.enabled,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onSubmitted: (_) => _commit(),
          style: mono(context, size: 13, weight: FontWeight.w500, color: c.text),
          decoration: InputDecoration(
            hintText: widget.hint,
            isDense: true,
            filled: true,
            fillColor: c.bg,
            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: c.border), borderRadius: BorderRadius.circular(AppRadius.sm)),
            focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: c.sand), borderRadius: BorderRadius.circular(AppRadius.sm)),
            disabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: c.border), borderRadius: BorderRadius.circular(AppRadius.sm)),
          ),
        ),
      ),
    );
  }
}

/// Eixo Y (linha e marcas), grade tracejada e a base sólida.
class _GridPainter extends CustomPainter {
  _GridPainter({required this.ticks, required this.top, required this.axis, required this.c});
  final List<double> ticks;
  final double top, axis;
  final AppColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final muted = Paint()
      ..color = c.textMuted
      ..strokeWidth = 1;
    final grid = Paint()
      ..color = c.grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(axis + 0.5, 0), Offset(axis + 0.5, size.height), muted);
    for (final v in ticks) {
      final y = size.height - (v / top).clamp(0, 1) * size.height;
      canvas.drawLine(Offset(axis - 5, y), Offset(axis, y), muted);
      if (v == 0) {
        canvas.drawLine(Offset(axis, y - 0.5), Offset(size.width, y - 0.5), muted);
      } else {
        DashedBoxPainter.dashLine(canvas, Offset(axis, y + 0.5), Offset(size.width, y + 0.5), grid);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.top != top || old.ticks.length != ticks.length || old.c != c;
}
