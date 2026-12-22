import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/links_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart';
import '../../training/training_performance.dart';
import '../../training/training_volume.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/feedback.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/perf_parts.dart';
import '../../widgets/training/volume_chart.dart';
import 'progress_widgets.dart';

/// `Fmt(decimal, decimals)` do Statistics: arredonda longe do zero, vírgula, sem zero à direita.
String statFmt(double v, [int decimals = 1]) => formatDecimalPt(v, decimals);

/// Semana do gráfico semanal (`Week` do Statistics).
class PerfWeek {
  const PerfWeek(this.monday, this.sessions, this.sets, this.tonnage, this.records);
  final DateTime monday;
  final int sessions, sets, records;
  final double tonnage;
}

/// Indicadores de um plano no histórico inteiro dele (comparação de planos).
class PlanStats {
  const PlanStats(
    this.period,
    this.done,
    this.adherence,
    this.setsPerWeek,
    this.tonnagePerWeek,
    this.records,
    this.programmed,
  );
  final String period;
  final int done, records;
  final double adherence, setsPerWeek, tonnagePerWeek;
  final VolumeResult programmed;
}

/// Regras puras da tela de Estatísticas (testadas em `test/f3_progress_test.dart`).
abstract final class StatisticsRules {
  static int perWeek(WorkoutPlan? plan) => plan == null
      ? 1
      : plan.workoutsPerWeek > 0
      ? plan.workoutsPerWeek
      : math.max(1, plan.routines.length);

  static String trend(double a, double b) => a > b
      ? 'up'
      : a < b
      ? 'down'
      : 'flat';

  static String delta(double a, double b, {String unit = '', int decimals = 1}) =>
      a == b ? '—' : '${a > b ? '+' : '−'}${statFmt((a - b).abs(), decimals)}$unit';

  static String deltaTonnage(double a, double b) =>
      a == b ? '—' : '${a > b ? '+' : '−'}${TrainingPerformance.formatTonnage((a - b).abs())}';

  static double adherence(PerformanceSummary s) => s.planned == 0 ? 0 : s.done / s.planned;

  /// Histórico inteiro do plano: do 1º check-in ao último (ou até hoje, se ativo).
  static PlanStats stats(WorkoutPlan plan, List<PerformanceSession> all, List<Exercise> catalog, DateTime today) {
    final entries = TrainingPerformance.analyze(all.where((s) => s.planId == plan.id));
    final programmed = TrainingVolume.programmed(plan, catalog);
    final per = perWeek(plan);
    if (entries.isEmpty) return PlanStats('sem check-in', 0, 0, 0, 0, 0, programmed);
    final from = entries.first.date;
    final to = plan.active ? dateOnly(today) : entries.last.date;
    final weeks = math.max(1, (dayNumber(to) - dayNumber(from) + 1) / 7);
    final done = entries.map((e) => e.session.id).toSet().length;
    return PlanStats(
      '${fmtShortDate(from)} – ${fmtShortDate(to)}',
      done,
      done / (per * weeks),
      entries.fold(0, (s, e) => s + e.sets.length) / weeks,
      entries.fold(0.0, (s, e) => s + e.tonnage) / weeks,
      entries.where((e) => e.isPr).length,
      programmed,
    );
  }

  static List<PerfWeek> weeks(List<ExerciseEntry> entries, DateTime? first, DateTime today) => [
    for (final monday in TrainingPerformance.weeks(first, today))
      () {
        final end = dayNumber(monday) + 7;
        final inWeek = entries.where((e) => dayNumber(e.date) >= dayNumber(monday) && dayNumber(e.date) < end).toList();
        return PerfWeek(
          monday,
          inWeek.map((e) => e.session.id).toSet().length,
          inWeek.fold(0, (s, e) => s + e.sets.length),
          inWeek.fold(0.0, (s, e) => s + e.tonnage),
          inWeek.where((e) => e.isPr).length,
        );
      }(),
  ];

  static String unitOf(String kind) => kind == 's'
      ? 's'
      : kind == 'kg'
      ? 'kg'
      : 'reps';

  static String topText(ExerciseEntry e) {
    final top = e.top;
    if (top == null) return '—';
    return switch (e.kind) {
      'kg' => '${statFmt(top.usedWeight ?? 0)} kg × ${top.performedReps}',
      's' => '${top.executionTimeSeconds} s',
      _ => '${top.performedReps} reps',
    };
  }

  static String setsText(ExerciseEntry e) =>
      e.sets
          .map(
            (s) => switch (e.kind) {
              'kg' => '${statFmt(s.usedWeight ?? 0)}×${s.performedReps}',
              's' => '${s.executionTimeSeconds}s',
              _ => '${s.performedReps}',
            },
          )
          .join(' · ') +
      (e.kind == 'kg'
          ? ' kg×reps'
          : e.kind == 'reps'
          ? ' reps'
          : '');
}

/// `Statistics.razor`: `/estatisticas` (o próprio) e `/alunos/:studentId/estatisticas`.
/// [embedded] = dentro da ficha do aluno em Meus alunos: sem título e sem "Voltar".
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, this.studentId, this.embedded = false});

  final String? studentId;
  final bool embedded;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  static const _periods = [
    (PerformancePeriod.week, 'Semana'),
    (PerformancePeriod.month, 'Mês'),
    (PerformancePeriod.all, 'Todo período'),
  ];
  static const _sorts = [('ton', 'Tonelagem'), ('prog', 'Progressão'), ('freq', 'Frequência')];

  late final _api = TrainingApi(context.read<ApiClient>());
  List<WorkoutPlanSummary> _plans = const [];
  WorkoutPlan? _plan, _comparePlan;
  bool _comparing = false;
  final Map<String, WorkoutPlan> _planCache = {};
  List<Exercise> _catalog = const [];
  List<PerformanceSession> _allSessions = const [];
  List<PerformanceBaseline> _baseline = const [];
  bool _fullHistory = false, _loadingHistory = false;
  List<PerformanceSession> _sessions = const [];
  List<ExerciseEntry> _entries = const [];
  List<VolumeGoal> _goals = const [];
  PerformancePeriod _period = PerformancePeriod.month;
  String _rankSort = 'ton';
  bool _rankAll = false, _loading = true, _savingGoals = false, _rulesOpen = false;
  String? _error, _studentName;
  String _exerciseMetric = '';
  final DateTime _today = dateOnly(DateTime.now());

  String? get _owner => widget.studentId;
  String get _title => _owner == null ? 'Minhas estatísticas' : _studentName ?? 'Estatísticas do aluno';
  String get _back => _owner == null ? '/treinos' : studentSheet(_owner!, 'estatisticas');
  int get _perWeek => StatisticsRules.perWeek(_plan);
  List<PerformanceBaseline> get _planBaseline =>
      _plan == null ? _baseline : _baseline.where((b) => b.planId == _plan!.id).toList();
  DateTime? get _firstSession => TrainingPerformance.firstDate(_entries, _planBaseline);

  /// Janela inicial: as 12 semanas do gráfico semanal (cobrem Semana e Mês).
  DateTime get _windowStart {
    final m = TrainingPerformance.mondayOf(_today);
    return DateTime(m.year, m.month, m.day - 77);
  }

  PeriodRange get _range => TrainingPerformance.rangeOf(_period, _today, _firstSession);
  Iterable<ExerciseEntry> get _periodPrs =>
      _entries.where((e) => e.isPr && TrainingPerformance.inRange(e.date, _range));
  String get _prTitle => switch (_period) {
    PerformancePeriod.all => 'PRs desde o início',
    PerformancePeriod.month => 'PRs nas últimas 4 semanas',
    _ => 'PRs nesta semana',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final plansF = _api.listPlans(_owner);
    final catalogF = _api.listExercises();
    final sessionsF = _api.getPerformance(_owner, _windowStart, null);
    final baselineF = _api.getPerformanceBaseline(_owner, _windowStart);
    final goalsF = _api.getVolumeGoals(_owner);
    final plans = await plansF, catalog = await catalogF, sessions = await sessionsF;
    final baseline = await baselineF, goals = await goalsF;
    if (!mounted) return;
    if (catalog.isSuccess) _catalog = catalog.value!;
    if (sessions.isSuccess) {
      _allSessions = sessions.value!;
    } else {
      _error = sessions.error;
    }
    if (baseline.isSuccess) {
      _baseline = baseline.value!;
    } else {
      _error ??= baseline.error;
    }
    if (goals.isSuccess) _goals = goals.value!;
    // Ativos primeiro; inativos ficam para trocar e comparar (plano antigo × atual).
    _plans = plans.isSuccess
        ? (plans.value!.where((p) => !p.isTemplate).toList()
            ..sort((a, b) => a.active != b.active ? (a.active ? -1 : 1) : b.startDate.compareTo(a.startDate)))
        : const [];
    if (!plans.isSuccess) _error ??= plans.error;
    if (_plans.isNotEmpty) {
      await _selectPlan(_plans.first.id, rebuild: false);
    } else {
      _applyPlan();
    }
    if (_owner case final id? when mounted) {
      final links = await LinksApi(context.read<ApiClient>()).listTrainerStudent();
      _studentName = links.isSuccess
          ? links.value!.where((l) => l.studentId == id && l.status == 'accepted').firstOrNull?.studentName
          : null;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<WorkoutPlan?> _loadPlan(String id) async {
    if (_planCache[id] case final cached?) return cached;
    final result = await _api.getPlan(id);
    if (!result.isSuccess) {
      _error = result.error;
      return null;
    }
    return _planCache[id] = result.value!;
  }

  Future<void> _selectPlan(String id, {bool rebuild = true}) async {
    _plan = await _loadPlan(id) ?? _plan;
    if (_comparePlan?.id == _plan?.id) _comparePlan = null;
    _applyPlan();
    if (rebuild && mounted) setState(() {});
  }

  // Adesão, volume realizado, recordes, ranking e check-ins contam só o plano selecionado;
  // sem plano, vale tudo o que o aluno registrou.
  void _applyPlan() {
    _sessions = _plan == null ? _allSessions : _allSessions.where((s) => s.planId == _plan!.id).toList();
    _entries = TrainingPerformance.analyze(_sessions, _planBaseline);
    _rankAll = false;
  }

  Future<void> _selectPeriod(PerformancePeriod p) async {
    if (p == PerformancePeriod.all) await _ensureFullHistory();
    if (mounted) setState(() => _period = p);
  }

  // "Todo período" e a comparação precisam de tudo; o resto vive com a janela recente.
  Future<void> _ensureFullHistory() async {
    if (_fullHistory || _loadingHistory) return;
    setState(() => _loadingHistory = true);
    final all = await _api.getPerformance(_owner, null, null);
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      if (!all.isSuccess) {
        _error = all.error;
        return;
      }
      _allSessions = all.value!;
      _baseline = const [];
      _fullHistory = true;
      _applyPlan();
    });
  }

  Future<void> _toggleCompare() async {
    if (!_comparing) await _ensureFullHistory();
    _comparing = !_comparing;
    if (_comparing && _comparePlan == null) {
      final other = _plans.where((p) => p.id != _plan?.id).firstOrNull;
      if (other != null) _comparePlan = await _loadPlan(other.id);
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveGoals(List<VolumeGoal> goals) async {
    final previous = _goals;
    setState(() {
      _goals = goals;
      _savingGoals = true;
    });
    final result = await _api.saveVolumeGoals(_owner, goals);
    if (!mounted) return;
    setState(() {
      _savingGoals = false;
      if (result.isSuccess) {
        _goals = result.value!;
      } else {
        _goals = previous;
        _error = result.error;
      }
    });
  }

  double _gain(ExerciseEntry e) {
    final first = TrainingPerformance.firstScore(_entries, _planBaseline, e.exercise.exerciseId, e.kind);
    return first > 0 ? e.score / first - 1 : 0;
  }

  List<PerfWeek> get _weeks => StatisticsRules.weeks(_entries, _firstSession, _today);

  List<RankingRow> _ranking() {
    final rows = TrainingPerformance.ranking(_entries, _range, _planBaseline);
    int cmp(num a, num b) => b.compareTo(a);
    return rows..sort(
      (a, b) => switch (_rankSort) {
        'prog' => cmp(a.progress, b.progress),
        'freq' => a.sessions != b.sessions ? cmp(a.sessions, b.sessions) : cmp(a.sets, b.sets),
        _ => a.tonnage != b.tonnage ? cmp(a.tonnage, b.tonnage) : cmp(a.sets, b.sets),
      },
    );
  }

  double _measure(RankingRow r) => switch (_rankSort) {
    'freq' => r.sets.toDouble(),
    'prog' => math.max(0, r.progress),
    _ => r.tonnage,
  };

  int _plannedSets(String routineId) =>
      _plan?.routines
          .where((r) => r.id == routineId)
          .firstOrNull
          ?.exercises
          .fold<int>(0, (s, e) => s + e.sets.where((x) => !TrainingVolume.isWarmup(x.setType)).length) ??
      0;

  Color _trendColor(BuildContext context, String trend) => switch (trend) {
    'up' => context.colors.good,
    'down' => context.colors.above,
    _ => context.colors.textMuted,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final children = <Widget>[
      if (!widget.embedded) ...[BackChip('← Voltar', _back), const SizedBox(height: AppSpace.x2)],
      if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
      if (_loading)
        const Skeleton.cards(count: 3)
      else
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: _perf(context)),
    ];
    final body = DefaultTextStyle.merge(
      style: TextStyle(color: c.text, fontSize: 15, height: 1.5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    return widget.embedded ? body : ListView(padding: pagePadding, children: [body]);
  }

  List<Widget> _perf(BuildContext context) {
    final c = context.colors;
    final plan = _plan;
    final summary = TrainingPerformance.summarize(_entries, _range, _perWeek);
    final weeks = _weeks;
    final adherence = StatisticsRules.adherence(summary);
    final lastPr = _periodPrs.lastOrNull;
    final faint = TextStyle(color: c.textMuted, fontSize: 14);

    return [
      // `.perf-who`: título, resumo do plano e a troca/comparação de planos.
      Wrap(
        spacing: 20,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.embedded)
                Semantics(
                  header: true,
                  child: Text(
                    _title,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.39, color: c.text),
                  ),
                ),
              Text.rich(
                TextSpan(
                  children: [
                    if (plan != null) ...[
                      TextSpan(text: 'Plano “${plan.name}” · '),
                      TextSpan(
                        text: '${plan.routines.length}',
                        style: mono(context, size: 14, color: c.textMuted),
                      ),
                      TextSpan(text: ' ${plan.routines.length == 1 ? 'rotina' : 'rotinas'} · '),
                      TextSpan(
                        text: '$_perWeek',
                        style: mono(context, size: 14, color: c.textMuted),
                      ),
                      const TextSpan(text: 'x por semana'),
                    ] else
                      const TextSpan(text: 'Sem plano ativo'),
                    if (_entries.isNotEmpty) ...[
                      const TextSpan(text: ' · último check-in '),
                      TextSpan(
                        text: fmtDayMonth(_entries.last.date),
                        style: mono(context, size: 14, color: c.textMuted),
                      ),
                    ],
                  ],
                ),
                style: faint,
              ),
            ],
          ),
          if (_plans.length > 1)
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  label: 'Plano',
                  container: true,
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final p in _plans)
                        PerfChip(
                          label: '${p.name}${p.active ? '' : ' · inativo'}',
                          selected: plan?.id == p.id,
                          onTap: () => _selectPlan(p.id),
                        ),
                    ],
                  ),
                ),
                PerfButton(
                  label: _comparing ? 'Fechar comparação' : 'Comparar planos',
                  expanded: _comparing,
                  onTap: _loadingHistory ? null : _toggleCompare,
                ),
              ],
            ),
        ],
      ),
      if (_comparing && plan != null) _compareCard(context, plan),
      VolumeChart(
        key: ValueKey(_owner),
        plan: plan,
        catalog: _catalog,
        sessions: _sessions,
        goals: _goals,
        canEditGoals: true,
        savingGoals: _savingGoals,
        onGoalsChanged: _saveGoals,
        onExercise: _openExercise,
        today: _today,
        onFullHistory: _ensureFullHistory,
      ),
      // `.perf-sec-head`
      Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Desempenho',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.text),
                ),
              ),
              Text(
                _loadingHistory
                    ? 'Carregando o histórico completo…'
                    : _firstSession == null
                    ? 'Os dados aparecem a partir do primeiro check-in.'
                    : 'Atualizado a cada check-in. Clique em qualquer número para ver a evolução.',
                style: TextStyle(color: c.textMuted, fontSize: 13.5),
              ),
            ],
          ),
          IgnorePointer(
            ignoring: _loadingHistory,
            child: PerfSegmented<PerformancePeriod>(
              label: 'Período',
              options: _periods,
              value: _period,
              onChanged: _selectPeriod,
            ),
          ),
        ],
      ),
      // `.perf-kpis`: duas colunas no celular.
      LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 860 ? 4 : 2;
          final w = (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final k in [
                _Kpi(
                  'Treinos',
                  '${summary.done}',
                  ' / ${summary.planned}',
                  '${statFmt(adherence * 100, 0)}% de adesão',
                  adherence >= .8 ? 'up' : 'down',
                  [for (final w in weeks) w.sessions.toDouble()],
                  'treinos',
                ),
                _Kpi(
                  'Séries feitas',
                  '${summary.sets}',
                  null,
                  _period == PerformancePeriod.week
                      ? 'nesta semana'
                      : '${statFmt(summary.sets / _range.weeks, 0)} por semana',
                  null,
                  [for (final w in weeks) w.sets.toDouble()],
                  'series',
                ),
                _Kpi('Tonelagem', TrainingPerformance.formatTonnage(summary.tonnage), null, 'carga × reps', null, [
                  for (final w in weeks) w.tonnage,
                ], 'ton'),
                _Kpi(
                  'Recordes',
                  '${summary.records}',
                  null,
                  lastPr == null ? 'nenhum no período' : 'último em ${fmtDayMonth(lastPr.date)}',
                  lastPr == null ? null : 'up',
                  [for (final w in weeks) w.records.toDouble()],
                  'prs',
                ),
              ])
                SizedBox(width: w, child: _kpi(context, k)),
            ],
          );
        },
      ),
      _prsCard(context),
      _rankingCard(context),
      _checkinsCard(context),
      _rules(context),
    ];
  }

  Widget _kpi(BuildContext context, _Kpi k) {
    final c = context.colors;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openKpi(k.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                k.label.toUpperCase(),
                style: mono(
                  context,
                  size: 11,
                  weight: FontWeight.w500,
                  color: c.textFaint,
                ).copyWith(letterSpacing: 0.88),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: k.value,
                      style: mono(context, size: 22, weight: FontWeight.w600, color: c.text),
                    ),
                    if (k.small != null)
                      TextSpan(
                        text: k.small,
                        style: mono(context, size: 13, weight: FontWeight.w500, color: c.textMuted),
                      ),
                  ],
                ),
              ),
              Text(
                k.note,
                style: TextStyle(
                  fontSize: 12.5,
                  color: k.trend == 'up'
                      ? c.good
                      : k.trend == 'down'
                      ? c.above
                      : c.textMuted,
                ),
              ),
              PerfSparkline(values: k.spark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _compareCard(BuildContext context, WorkoutPlan plan) {
    final c = context.colors;
    final other = _comparePlan;
    return PerfCard(
      eyebrow: 'Comparação de planos · histórico inteiro de cada um',
      title: Text('${plan.name} ${other == null ? '' : '× ${other.name}'}'),
      trailing: Semantics(
        label: 'Comparar com',
        container: true,
        child: Wrap(
          spacing: 6,
          children: [
            for (final p in _plans.where((p) => p.id != plan.id))
              PerfChip(
                label: '${p.name}${p.active ? '' : ' · inativo'}',
                selected: other?.id == p.id,
                onTap: () async {
                  final loaded = await _loadPlan(p.id);
                  if (mounted) setState(() => _comparePlan = loaded);
                },
              ),
          ],
        ),
      ),
      children: other == null
          ? [Text('Escolha o plano para comparar.', style: TextStyle(color: c.textMuted, fontSize: 13.5))]
          : () {
              final a = StatisticsRules.stats(plan, _allSessions, _catalog, _today);
              final b = StatisticsRules.stats(other, _allSessions, _catalog, _today);
              _PerfCell d(double x, double y, String text) =>
                  _PerfCell(text, color: _trendColor(context, StatisticsRules.trend(x, y)));
              final groups = {...a.programmed.byGroup.keys.map((k) => k)};
              for (final k in b.programmed.byGroup.keys) {
                if (!groups.any((g) => g.toLowerCase() == k.toLowerCase())) groups.add(k);
              }
              double ga(String g) => a.programmed.byGroup[g] ?? 0;
              double gb(String g) => b.programmed.byGroup[g] ?? 0;
              final ordered = groups.toList()..sort((x, y) => math.max(gb(y), ga(y)).compareTo(math.max(gb(x), ga(x))));
              return <Widget>[
                _PerfTable(
                  compare: true,
                  headers: ['Indicador', plan.name, other.name, 'Diferença'],
                  rows: [
                    [const _PerfCell('Período'), _PerfCell(a.period), _PerfCell(b.period), const _PerfCell('')],
                    [
                      const _PerfCell('Treinos feitos'),
                      _PerfCell('${a.done}'),
                      _PerfCell('${b.done}'),
                      d(
                        a.done.toDouble(),
                        b.done.toDouble(),
                        StatisticsRules.delta(a.done.toDouble(), b.done.toDouble()),
                      ),
                    ],
                    [
                      const _PerfCell('Adesão'),
                      _PerfCell('${statFmt(a.adherence * 100, 0)}%'),
                      _PerfCell('${statFmt(b.adherence * 100, 0)}%'),
                      d(
                        a.adherence,
                        b.adherence,
                        StatisticsRules.delta(a.adherence * 100, b.adherence * 100, unit: '%', decimals: 0),
                      ),
                    ],
                    [
                      const _PerfCell('Séries por semana (programado)'),
                      _PerfCell(statFmt(a.programmed.totalSets)),
                      _PerfCell(statFmt(b.programmed.totalSets)),
                      d(
                        a.programmed.totalSets,
                        b.programmed.totalSets,
                        StatisticsRules.delta(a.programmed.totalSets, b.programmed.totalSets),
                      ),
                    ],
                    [
                      const _PerfCell('Séries por semana (feito)'),
                      _PerfCell(statFmt(a.setsPerWeek)),
                      _PerfCell(statFmt(b.setsPerWeek)),
                      d(a.setsPerWeek, b.setsPerWeek, StatisticsRules.delta(a.setsPerWeek, b.setsPerWeek)),
                    ],
                    [
                      const _PerfCell('Tonelagem por semana'),
                      _PerfCell(TrainingPerformance.formatTonnage(a.tonnagePerWeek)),
                      _PerfCell(TrainingPerformance.formatTonnage(b.tonnagePerWeek)),
                      d(
                        a.tonnagePerWeek,
                        b.tonnagePerWeek,
                        StatisticsRules.deltaTonnage(a.tonnagePerWeek, b.tonnagePerWeek),
                      ),
                    ],
                    [
                      const _PerfCell('Recordes'),
                      _PerfCell('${a.records}'),
                      _PerfCell('${b.records}'),
                      d(
                        a.records.toDouble(),
                        b.records.toDouble(),
                        StatisticsRules.delta(a.records.toDouble(), b.records.toDouble()),
                      ),
                    ],
                  ],
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Volume programado por grupo  '),
                      TextSpan(
                        text: 'SÉRIES POR SEMANA',
                        style: mono(
                          context,
                          size: 11,
                          weight: FontWeight.w500,
                          color: c.textFaint,
                        ).copyWith(letterSpacing: 0.88),
                      ),
                    ],
                  ),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                ),
                _PerfTable(
                  compare: true,
                  headers: ['Grupo', plan.name, other.name, 'Diferença'],
                  rows: [
                    for (final g in ordered)
                      [
                        _PerfCell(g),
                        _PerfCell(statFmt(ga(g))),
                        _PerfCell(statFmt(gb(g))),
                        d(ga(g), gb(g), StatisticsRules.delta(ga(g), gb(g))),
                      ],
                  ],
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Diferença = '),
                      TextSpan(
                        text: plan.name,
                        style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand),
                      ),
                      const TextSpan(text: ' − '),
                      TextSpan(
                        text: other.name,
                        style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand),
                      ),
                      const TextSpan(
                        text: '. Cada plano conta só os próprios check-ins, do primeiro ao último (ou até hoje, se ativo).',
                      ),
                    ],
                  ),
                  style: TextStyle(fontSize: 13, color: c.textMuted),
                ),
              ];
            }(),
    );
  }

  Widget _prsCard(BuildContext context) {
    final c = context.colors;
    final byExercise = <String, ExerciseEntry>{};
    for (final e in _periodPrs) {
      byExercise[e.exercise.exerciseId] = e;
    }
    final prs = byExercise.values.toList()..sort((a, b) => b.session.date.compareTo(a.session.date));
    return PerfCard(
      eyebrow: 'Recordes pessoais',
      title: Text(_prTitle),
      children: [
        if (prs.isEmpty)
          Text(
            'Nenhum recorde neste período. Os PRs aparecem aqui assim que um check-in supera a melhor marca do exercício.',
            style: TextStyle(color: c.textMuted, fontSize: 13.5),
          ),
        for (final pr in prs.take(6))
          _tile(
            context,
            onTap: () => _openExercise(pr.exercise.exerciseId),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    'PR',
                    style: mono(context, size: 12, weight: FontWeight.w700, color: c.accentHover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pr.exercise.exerciseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.text),
                            ),
                          ),
                          Text(
                            StatisticsRules.topText(pr),
                            style: mono(context, size: 15, weight: FontWeight.w600, color: c.text),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: fmtDayMonth(pr.date),
                                    style: mono(context, size: 12.5, color: c.textMuted),
                                  ),
                                  TextSpan(
                                    text:
                                        ' · ${pr.kind == 'kg'
                                            ? '1RM est. ${statFmt(pr.score)} kg'
                                            : pr.kind == 's'
                                            ? 'isometria'
                                            : 'peso corporal'}',
                                  ),
                                ],
                              ),
                              style: TextStyle(fontSize: 12.5, color: c.textMuted),
                            ),
                          ),
                          Text(
                            '+${statFmt(_gain(pr) * 100, 0)}% vs início',
                            style: mono(context, size: 12, weight: FontWeight.w600, color: c.good),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _rankingCard(BuildContext context) {
    final c = context.colors;
    final ranking = _ranking();
    final shown = _rankAll ? ranking : ranking.take(8).toList();
    final maxBar = ranking.isEmpty ? 1.0 : ranking.map(_measure).reduce(math.max);
    return PerfCard(
      eyebrow: 'Ranking de exercícios',
      title: const Text('Mais treinados'),
      trailing: PerfSegmented<String>(
        label: 'Ordenar ranking',
        options: _sorts,
        value: _rankSort,
        onChanged: (v) => setState(() => _rankSort = v),
      ),
      children: [
        _PerfTable(
          headers: [
            '#',
            'Exercício',
            switch (_rankSort) {
              'freq' => 'Séries',
              'prog' => 'Progressão',
              _ => 'Tonelagem',
            },
            'Sessões',
            'vs início',
          ],
          rows: [
            if (shown.isEmpty)
              [
                const _PerfCell(''),
                _PerfCell('Sem check-ins no período', color: c.textMuted),
                const _PerfCell(''),
                const _PerfCell(''),
                const _PerfCell(''),
              ],
            for (final (i, row) in shown.indexed)
              () {
                final m = _measure(row);
                final up = row.progress > 0.001;
                return [
                  _PerfCell('${i + 1}', onTap: () => _openExercise(row.exerciseId)),
                  _PerfCell(row.exerciseName),
                  m > 0
                      ? _PerfCell(switch (_rankSort) {
                          'freq' => '${row.sets}',
                          'prog' => '+${statFmt(row.progress * 100, 0)}%',
                          _ => TrainingPerformance.formatTonnage(row.tonnage),
                        }, bar: math.max(4, m / (maxBar == 0 ? 1 : maxBar) * 60))
                      : _PerfCell(_rankSort == 'prog' ? 'sem ganho' : 'peso corporal', color: c.textMuted),
                  _PerfCell('${row.sessions}'),
                  _PerfCell('${up ? '+' : ''}${statFmt(row.progress * 100, 0)}%', color: up ? c.good : c.textMuted),
                ];
              }(),
          ],
          onRow: (i) => shown.isEmpty ? null : () => _openExercise(shown[i].exerciseId),
        ),
        if (ranking.length > 8)
          Align(
            alignment: Alignment.centerLeft,
            child: PerfButton(
              quiet: true,
              label: _rankAll ? 'Mostrar menos' : 'Ver todos (${ranking.length})',
              onTap: () => setState(() => _rankAll = !_rankAll),
            ),
          ),
      ],
    );
  }

  Widget _checkinsCard(BuildContext context) {
    final c = context.colors;
    final recent = [..._sessions]..sort((a, b) => b.date.compareTo(a.date));
    return PerfCard(
      eyebrow: 'Check-ins',
      title: const Text('Últimos treinos'),
      children: [
        if (_sessions.isEmpty)
          Text(
            'Os dados aparecem a partir do primeiro check-in.',
            style: TextStyle(color: c.textMuted, fontSize: 13.5),
          ),
        for (final s in recent.take(6))
          () {
            final entries = _entries.where((e) => e.session.id == s.id).toList();
            final done = entries.fold<int>(0, (sum, e) => sum + e.sets.length);
            final planned = _plannedSets(s.routineId);
            final prCount = entries.where((e) => e.isPr).length;
            return _tile(
              context,
              onTap: () => _openSession(s),
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fmtDayMonth(s.date),
                          style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand),
                        ),
                        Text(
                          weekdayPt(s.date).substring(0, 3).toUpperCase(),
                          style: TextStyle(fontSize: 11, color: c.textFaint, letterSpacing: 0.66),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          s.routineName,
                          style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                        ),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$done',
                                style: mono(context, size: 12.5, color: c.textMuted),
                              ),
                              TextSpan(text: '${planned > 0 ? ' de $planned' : ''} séries · '),
                              TextSpan(
                                text: TrainingPerformance.formatTonnage(entries.fold(0.0, (sum, e) => sum + e.tonnage)),
                                style: mono(context, size: 12.5, color: c.textMuted),
                              ),
                            ],
                          ),
                          style: TextStyle(fontSize: 12.5, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: prCount > 0
                        ? BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.pill))
                        : null,
                    child: Text(
                      prCount > 0 ? '$prCount PR${prCount > 1 ? 's' : ''}' : 'sem PR',
                      style: mono(
                        context,
                        size: 11,
                        weight: FontWeight.w600,
                        color: prCount > 0 ? c.accentHover : c.textFaint,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }(),
      ],
    );
  }

  Widget _rules(BuildContext context) {
    final c = context.colors;
    const items = [
      'Volume programado: séries do plano × (treinos por semana ÷ nº de rotinas).',
      'Volume realizado: séries registradas no check-in. Semana: até hoje. Mês e todo período: média por semana.',
      'Músculo principal / secundário: 1 série / ½ série. No grande grupo, cada exercício entra 1× com o maior peso entre as partes que acerta.',
      'Aquecimento não conta. Alongamento, mobilidade, liberação miofascial, cardio e yoga ficam fora do volume.',
      '1RM estimado (Epley): carga × (1 + reps ÷ 30), usando a melhor série da sessão.',
      'PR: a melhor série da sessão supera a melhor marca anterior do exercício (1RM estimado com carga, reps no peso corporal, segundos em isometria). A primeira sessão é a linha de base.',
      'Tonelagem: Σ carga × reps das séries com carga. Adesão: treinos feitos ÷ treinos programados no período.',
    ];
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _rulesOpen,
            child: InkWell(
              onTap: () => setState(() => _rulesOpen = !_rulesOpen),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch - 16),
                child: Row(
                  children: [
                    AppIcon(_rulesOpen ? 'page-down' : 'page-right', size: 16, color: c.text),
                    const SizedBox(width: 6),
                    Text(
                      'Como calculamos',
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_rulesOpen)
            Padding(
              padding: const EdgeInsets.only(top: 12, left: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [for (final t in items) Text('•  $t', style: TextStyle(color: c.textMuted, fontSize: 14))],
              ),
            ),
        ],
      ),
    );
  }

  /// `.perf-pr` / `.perf-ci` / `.perf-exr`: bloco elevado clicável, raio 12.
  Widget _tile(BuildContext context, {required VoidCallback onTap, required Widget child, double radius = 12}) =>
      Material(
        color: context.colors.surface2,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: child),
        ),
      );

  // ───────── Gaveta (SideDrawer) ─────────

  void _openKpi(String id) {
    final weeks = _weeks;
    final from = _range.from;
    double value(PerfWeek w) => switch (id) {
      'treinos' => w.sessions.toDouble(),
      'series' => w.sets.toDouble(),
      'ton' => w.tonnage,
      _ => w.records.toDouble(),
    };
    final (title, unit, subtitle) = switch (id) {
      'treinos' => ('Treinos por semana', 'treinos', 'Programado: $_perWeek por semana'),
      'series' => (
        'Séries feitas por semana',
        'séries',
        'Programado: ${statFmt(_plan == null ? 0 : TrainingVolume.programmed(_plan!, _catalog).totalSets, 0)} por semana',
      ),
      'ton' => ('Tonelagem por semana', 'kg', 'Σ carga × reps das séries com carga'),
      _ => ('Recordes por semana', 'PRs', 'Toque num recorde para ver a evolução do exercício'),
    };
    final points = [
      for (final w in weeks) PerfPoint(fmtDayMonth(w.monday), value(w), dayNumber(w.monday) + 6 >= dayNumber(from)),
    ];
    showSideDrawer<void>(
      context,
      title: title,
      subtitle: '$subtitle · semanas do período em destaque',
      builder: (drawer) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            PerfChart(points: points, bars: true, unit: unit, semanticsLabel: title),
            if (id == 'prs')
              _dsec(drawer, 'Últimos recordes', [
                for (final pr in _entries.where((e) => e.isPr).toList().reversed.take(12))
                  _exRow(
                    drawer,
                    name: pr.exercise.exerciseName,
                    badge: StatisticsRules.topText(pr),
                    detail:
                        '${fmtDayMonth(pr.date)} · ${pr.kind == 'kg' ? '1RM est. ${statFmt(pr.previousBest ?? 0)} → ${statFmt(pr.score)} kg' : '${statFmt(pr.previousBest ?? 0)} → ${statFmt(pr.score)} ${StatisticsRules.unitOf(pr.kind)}'}',
                    onTap: () => _reopenExercise(drawer, pr.exercise.exerciseId),
                  ),
              ]),
            if (id == 'treinos' && _plan != null)
              _dsec(drawer, 'Por rotina, ${_range.description}', [
                for (final r in [..._plan!.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
                  _sRow(
                    drawer,
                    r.name,
                    '',
                    '${_sessions.where((s) => s.routineId == r.id && TrainingPerformance.inRange(dateOnly(s.date), _range)).length}×',
                    dateMono: false,
                  ),
              ]),
          ],
        );
      },
    );
  }

  void _openSession(PerformanceSession s) {
    final entries = _entries.where((e) => e.session.id == s.id).toList();
    final planned = _plannedSets(s.routineId);
    final done = entries.fold<int>(0, (sum, e) => sum + e.sets.length);
    showSideDrawer<void>(
      context,
      title: '${s.routineName} · ${fmtDayMonth(s.date)}',
      subtitle:
          '${weekdayPt(s.date)} · $done${planned > 0 ? ' de $planned' : ''} séries · ${TrainingPerformance.formatTonnage(entries.fold(0.0, (sum, e) => sum + e.tonnage))}',
      builder: (drawer) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final e in entries)
            _exRow(
              drawer,
              name: e.exercise.exerciseName,
              pr: e.isPr,
              badge: '${e.sets.length}',
              detail: StatisticsRules.setsText(e),
              onTap: () => _reopenExercise(drawer, e.exercise.exerciseId),
            ),
        ],
      ),
    );
  }

  /// Da gaveta para a evolução do exercício: fecha a atual e abre a nova (a gaveta do APP
  /// troca de conteúdo no lugar).
  void _reopenExercise(BuildContext drawer, String exerciseId) {
    Navigator.of(drawer).pop();
    _openExercise(exerciseId);
  }

  void _openExercise(String exerciseId) {
    final history = _entries.where((e) => e.exercise.exerciseId == exerciseId).toList();
    final item = _catalog.where((x) => x.id == exerciseId).firstOrNull;
    final name = history.lastOrNull?.exercise.exerciseName ?? item?.name ?? 'Exercício';
    final sec = item?.secondaryMuscles ?? const [];
    final muscles = item == null
        ? ''
        : '${item.muscleGroup ?? ''}${sec.isNotEmpty ? ' · sec.: ${sec.join(', ')}' : ''} · ';
    if (history.isEmpty) {
      showSideDrawer<void>(
        context,
        title: name,
        subtitle: '${muscles}0 sessões',
        builder: (d) => Text(
          'Ainda não há check-in com este exercício.',
          style: TextStyle(color: d.colors.textMuted, fontSize: 13.5),
        ),
      );
      return;
    }
    final kind = history.last.kind;
    final options = kind == 'kg'
        ? const [('1rm', '1RM estimado'), ('load', 'Carga máx'), ('ton', 'Tonelagem')]
        : [
            ('best', kind == 's' ? 'Melhor tempo' : 'Reps máx'),
            ('total', kind == 's' ? 'Tempo total' : 'Total de reps'),
          ];
    if (options.every((o) => o.$1 != _exerciseMetric)) _exerciseMetric = options.first.$1;
    final best = history.reduce((a, b) => b.score > a.score ? b : a);
    final first = history.first.score;

    showSideDrawer<void>(
      context,
      title: name,
      subtitle: '$muscles${history.length} ${history.length == 1 ? 'sessão' : 'sessões'}',
      builder: (drawer) => StatefulBuilder(
        builder: (drawer, setDrawer) {
          final c = drawer.colors;
          final metric = _exerciseMetric;
          double value(ExerciseEntry e) => switch (metric) {
            'load' => e.sets.map((s) => s.usedWeight ?? 0).fold(0.0, math.max),
            'ton' => e.tonnage,
            'total' => e.sets.fold(
              0.0,
              (sum, s) => sum + (kind == 's' ? s.executionTimeSeconds ?? 0 : s.performedReps ?? 0),
            ),
            _ => e.score,
          };
          final unit = const ['1rm', 'load', 'ton'].contains(metric) ? 'kg' : StatisticsRules.unitOf(kind);
          final points = [
            for (final e in history)
              PerfPoint(fmtDayMonth(e.date), value(e), (metric == '1rm' || metric == 'best') && e.isPr),
          ];
          Widget stat(String label, String v, [Color? color]) => Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: mono(
                      drawer,
                      size: 10.5,
                      weight: FontWeight.w500,
                      color: c.textFaint,
                    ).copyWith(letterSpacing: 0.84),
                  ),
                  Text(
                    v,
                    style: mono(drawer, size: 18, weight: FontWeight.w600, color: color ?? c.text),
                  ),
                ],
              ),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: PerfSegmented<String>(
                  label: 'Métrica',
                  options: options,
                  value: metric,
                  onChanged: (k) => setDrawer(() => _exerciseMetric = k),
                ),
              ),
              Row(
                spacing: 10,
                children: [
                  stat('Melhor marca', StatisticsRules.topText(best)),
                  stat('vs início', first > 0 ? '+${statFmt((best.score / first - 1) * 100, 0)}%' : '—', c.good),
                  stat('PRs', '${history.where((e) => e.isPr).length}'),
                ],
              ),
              PerfChart(points: points, unit: unit, semanticsLabel: 'Evolução de $name'),
              _dsec(drawer, 'Sessões', [
                for (final e in history.reversed)
                  _sRow(
                    drawer,
                    fmtDayMonth(e.date),
                    StatisticsRules.setsText(e),
                    e.kind == 'kg' ? '${statFmt(e.score)} kg' : '${statFmt(e.score)} ${StatisticsRules.unitOf(e.kind)}',
                    pr: e.isPr,
                  ),
              ]),
            ],
          );
        },
      ),
    );
  }

  Widget _dsec(BuildContext context, String title, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(
        title,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.colors.sand),
      ),
      ...rows,
    ],
  );

  /// `.perf-srow`: data, séries e marca (com " PR" quando é recorde).
  Widget _sRow(BuildContext context, String date, String sets, String best, {bool pr = false, bool dateMono = true}) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64),
            child: Text(
              date,
              style: dateMono ? mono(context, size: 13, color: c.sand) : TextStyle(fontSize: 13, color: c.sand),
            ),
          ),
          Expanded(
            child: Text(sets, style: mono(context, size: 13, color: c.textMuted)),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: best,
                  style: mono(context, size: 13, weight: FontWeight.w600, color: c.text),
                ),
                if (pr)
                  TextSpan(
                    text: ' PR',
                    style: mono(context, size: 11, color: c.accentHover),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// `.perf-exr`: nome, número em areia e o detalhe embaixo.
  Widget _exRow(
    BuildContext context, {
    required String name,
    required String badge,
    required String detail,
    required VoidCallback onTap,
    bool pr = false,
  }) {
    final c = context.colors;
    return _tile(
      context,
      radius: 10,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: name),
                      if (pr)
                        TextSpan(
                          text: ' PR',
                          style: mono(context, size: 11, weight: FontWeight.w600, color: c.accentHover),
                        ),
                    ],
                  ),
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.text),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                badge,
                style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand),
              ),
            ],
          ),
          Text(detail, style: mono(context, size: 12.5, color: c.textMuted)),
        ],
      ),
    );
  }
}

class _Kpi {
  const _Kpi(this.label, this.value, this.small, this.note, this.trend, this.spark, this.id);
  final String label, value, note, id;
  final String? small, trend;
  final List<double> spark;
}

class _PerfCell {
  const _PerfCell(this.text, {this.color, this.bar, this.onTap});
  final String text;
  final Color? color;

  /// Largura da `.perf-minibar` antes do número.
  final double? bar;
  final VoidCallback? onTap;
}

/// Tabela do `.perf` (ranking e comparação): cabeçalho mono em caixa alta, números mono à
/// direita, nome à esquerda em Inter. [compare] = `table.perf-compare` (1ª coluna Inter).
class _PerfTable extends StatelessWidget {
  const _PerfTable({required this.headers, required this.rows, this.compare = false, this.onRow});
  final List<String> headers;
  final List<List<_PerfCell>> rows;
  final bool compare;
  final VoidCallback? Function(int row)? onRow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final line = BorderSide(color: c.border);
    bool leftAligned(int i) => i == 0 || (i == 1 && !compare);
    Widget pad(Widget w, int i) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Align(alignment: leftAligned(i) ? Alignment.centerLeft : Alignment.centerRight, child: w),
    );
    TextStyle cellStyle(int i, Color? color) {
      final inter = (i == 1 && !compare) || (i == 0 && compare);
      final base = color ?? (i == 0 && !compare ? c.textFaint : c.text);
      return inter ? TextStyle(fontSize: 13.5, color: base) : mono(context, size: 13.5, color: base);
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(context).width - 2 * AppSpace.x3 - 28),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          columnWidths: {if (!compare) 1: const FlexColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              decoration: BoxDecoration(border: Border(bottom: line)),
              children: [
                for (final (i, h) in headers.indexed)
                  pad(
                    Text(
                      h.toUpperCase(),
                      style: mono(
                        context,
                        size: 11,
                        weight: FontWeight.w500,
                        color: c.textFaint,
                      ).copyWith(letterSpacing: 0.88),
                    ),
                    i,
                  ),
              ],
            ),
            for (final (r, row) in rows.indexed)
              TableRow(
                decoration: BoxDecoration(border: Border(bottom: line)),
                children: [
                  for (final (i, cell) in row.indexed)
                    TableRowInkWell(
                      onTap: onRow?.call(r),
                      child: pad(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (cell.bar != null) ...[
                              Container(
                                width: cell.bar,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: c.accent.withValues(alpha: .85),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(child: Text(cell.text, style: cellStyle(i, cell.color))),
                          ],
                        ),
                        i,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
