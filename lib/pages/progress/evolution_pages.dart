import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/links_api.dart';
import '../../api/progress_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../models/history_period.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/progress_models.dart';
import '../../training/training_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/period_filter.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';
import 'progress_widgets.dart';

/// `ToString("0.#")` em pt-BR.
String _f1(double v) => formatDecimalPt(v, 1);

/// `Evolution.razor` (`/evolucao`): a evolução do próprio usuário, só leitura.
class EvolutionPage extends StatelessWidget {
  const EvolutionPage({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: pagePadding,
    children: [
      const BackChip('← Meus treinos', '/treinos'),
      const SizedBox(height: AppSpace.x2),
      Wrap(
        spacing: 12,
        runSpacing: AppSpace.x1,
        children: [
          AppButton(label: '+ Nova avaliação física', onPressed: () => context.go('/avaliacao')),
          AppButton(label: 'Evolução por treino', onPressed: () => context.go('/evolucao/treinos')),
        ],
      ),
      const SizedBox(height: AppSpace.x2),
      const PageTitle('Minha evolução'),
      const SizedBox(height: AppSpace.x2),
      // Só leitura: medições e check-ins são registrados na Avaliação Física.
      const ProgressDisplay(),
    ],
  );
}

/// `StudentProgress.razor` (`/alunos/:studentId/evolucao`). [embedded] = dentro da ficha
/// do aluno em Meus alunos: sem título e sem "Voltar".
class StudentProgressPage extends StatefulWidget {
  const StudentProgressPage({super.key, required this.studentId, this.embedded = false});

  final String studentId;
  final bool embedded;

  @override
  State<StudentProgressPage> createState() => _StudentProgressPageState();
}

class _StudentProgressPageState extends State<StudentProgressPage> {
  String _title = 'Evolução do aluno';
  late String _back = studentSheet(widget.studentId, 'evolucao');

  @override
  void initState() {
    super.initState();
    _resolveName();
  }

  // O nome vem do vínculo aluno↔personal; sem vínculo (gestor) o voltar vai para a gestão.
  Future<void> _resolveName() async {
    final links = await LinksApi(context.read<ApiClient>()).listTrainerStudent();
    if (!mounted || !links.isSuccess) return;
    final link = links.value!.where((l) => l.studentId == widget.studentId && l.status == 'accepted').firstOrNull;
    setState(() {
      if (link != null) {
        _title = 'Evolução de ${link.studentName}';
      } else {
        _back = '/gestao';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.studentId;
    final body = [
      if (!widget.embedded) ...[
        BackChip('← Voltar', _back),
        const SizedBox(height: AppSpace.x2),
        PageTitle(_title),
        const SizedBox(height: AppSpace.x2),
      ],
      Wrap(
        spacing: 12,
        runSpacing: AppSpace.x1,
        children: [
          AppButton(label: '+ Nova avaliação física', onPressed: () => context.go('/alunos/$id/avaliacao')),
          AppButton(label: 'Evolução por treino', onPressed: () => context.go('/alunos/$id/evolucao/treinos')),
        ],
      ),
      const SizedBox(height: AppSpace.x2),
      ProgressDisplay(key: ValueKey(id), studentId: id),
    ];
    return widget.embedded
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body)
        : ListView(padding: pagePadding, children: body);
  }
}

/// `ProgressDisplay.razor`: progressão de carga, métricas, check-ins e comparação do
/// período escolhido. [studentId] nulo = o próprio usuário.
class ProgressDisplay extends StatefulWidget {
  const ProgressDisplay({super.key, this.studentId});

  final String? studentId;

  @override
  State<ProgressDisplay> createState() => _ProgressDisplayState();
}

class _ProgressDisplayState extends State<ProgressDisplay> {
  late final _progress = ProgressApi(context.read<ApiClient>());
  late final _training = TrainingApi(context.read<ApiClient>());
  List<BodyMetric>? _metrics;
  List<Checkin>? _checkins;
  List<ExerciseProgression>? _progression;
  String? _error;
  HistoryPeriod _period = HistoryPeriod.defaultPeriod;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Só o período escolhido vem da API: o histórico inteiro de séries pesa com os anos.
  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _metrics = null;
      _checkins = null;
      _progression = null;
      _error = null;
    });
    final (from, to) = (_period.from, _period.to);
    final metricsF = _progress.listBodyMetrics(studentId: widget.studentId, from: from, to: to);
    final checkinsF = _progress.listCheckins(studentId: widget.studentId, from: from, to: to);
    final progressionF = _training.getProgression(studentId: widget.studentId, from: from, to: to);
    final metrics = await metricsF, checkins = await checkinsF, progression = await progressionF;
    // Troca rápida de período: a resposta velha não sobrescreve a nova.
    if (!mounted || generation != _generation) return;
    setState(() {
      if (metrics.isSuccess) {
        _metrics = metrics.value;
      } else {
        _error = metrics.error;
      }
      if (checkins.isSuccess) {
        _checkins = checkins.value;
      } else {
        _error = checkins.error;
      }
      if (progression.isSuccess) {
        _progression = progression.value;
      } else {
        _error = progression.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final metrics = _metrics, checkins = _checkins, progression = _progression;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PeriodFilter(
          onChange: (p) {
            _period = p;
            _load();
          },
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (metrics == null || checkins == null || progression == null)
          const Skeleton(lines: 4)
        else ...[
          LoadProgressionView(progression: progression),
          if (metrics.isEmpty && checkins.isEmpty)
            const EmptyState(
              compact: true,
              iconName: 'activity',
              description: 'Nenhuma medição ou check-in neste período. Elas são registradas na Avaliação Física; escolha um período maior para ver as mais antigas.',
            )
          else ...[
            ProgressView(metrics: metrics, checkins: checkins),
            ProgressComparison(metrics: metrics),
          ],
        ],
      ],
    );
  }
}

/// `.progress-section`: 1,5 rem acima.
class _Section extends StatelessWidget {
  const _Section({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.x3),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children),
  );
}

/// `ProgressView.razor` em modo leitura (o `CanManage` só é usado pela Avaliação, F5):
/// gráfico da medida escolhida e as tabelas de métricas e check-ins.
class ProgressView extends StatefulWidget {
  const ProgressView({super.key, required this.metrics, required this.checkins});

  final List<BodyMetric> metrics;
  final List<Checkin> checkins;

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  MetricMeasure _selected = MetricMeasures.all.first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Série da medida em ordem cronológica (a API entrega do mais recente ao mais antigo).
    final points = <DatedValue>[
      for (final m in widget.metrics)
        if (_selected.selector(m) case final v?) (date: m.measuredAt, value: v),
    ]..sort((a, b) => a.date.compareTo(b.date));
    String fmt(double? v) => v == null ? '—' : _f1(v);
    String fmtInt(int? v) => v == null ? '—' : '$v';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          children: [
            const SectionHeading('Evolução'),
            AppSelect<String>(
              key: ValueKey(_selected.key),
              label: 'Medida',
              value: _selected.key,
              options: [for (final m in MetricMeasures.all) (m.key, m.label)],
              onChanged: (k) => setState(() => _selected = MetricMeasures.all.firstWhere((m) => m.key == k)),
            ),
            if (points.isEmpty)
              Text('Sem dados de ${_selected.label.toLowerCase()} ainda.', style: mutedStyle(context))
            else if (points.length == 1)
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Atual: '),
                    TextSpan(
                      text: '${_f1(points.first.value)} ${_selected.unit}',
                      style: mono(context, size: 14, weight: FontWeight.w700, color: c.text),
                    ),
                    const TextSpan(text: ' (registre mais medições para ver a evolução).'),
                  ],
                ),
                style: mutedStyle(context),
              )
            else
              ProgressLineChart(
                points: points,
                axisLabel: _f1,
                dateLabel: fmtShortDate,
                semanticsLabel: 'Gráfico de evolução de ${_selected.label}',
              ),
          ],
        ),
        _Section(
          children: [
            const SectionHeading('Métricas corporais'),
            if (widget.metrics.isEmpty)
              const EmptyState(compact: true, iconName: 'activity', description: 'Nenhuma medição registrada.')
            else
              ScrollTable(
                headers: const [
                  'Data',
                  'Peso',
                  '%Gord. fita',
                  '%Gord. dobras',
                  'Peito',
                  'Cintura',
                  'Braço',
                  'Coxa',
                  'Pant.',
                ],
                rows: [
                  for (final m in widget.metrics)
                    [
                      for (final t in [
                        fmtShortDate(m.measuredAt),
                        fmt(m.weight),
                        fmt(m.bodyFatTape),
                        fmt(m.bodyFat),
                        fmt(m.chest),
                        fmt(m.waist),
                        fmt(m.arm),
                        fmt(m.thigh),
                        fmt(m.calf),
                      ])
                        cellText(context, t),
                    ],
                ],
              ),
          ],
        ),
        _Section(
          children: [
            const SectionHeading('Check-ins'),
            if (widget.checkins.isEmpty)
              const EmptyState(compact: true, iconName: 'clipboard-check', description: 'Nenhum check-in registrado.')
            else
              ScrollTable(
                headers: const ['Data', 'Energia', 'Fadiga', 'Dor', 'Sono (h)', 'Notas'],
                rows: [
                  for (final ch in widget.checkins)
                    [
                      cellText(context, fmtShortDate(ch.createdAt)),
                      cellText(context, fmtInt(ch.energyLevel)),
                      cellText(context, fmtInt(ch.fatigueLevel)),
                      cellText(context, fmtInt(ch.sorenessLevel)),
                      cellText(context, fmt(ch.sleepHours)),
                      cellText(context, (ch.notes ?? '').trim().isEmpty ? '—' : ch.notes!, isMono: false),
                    ],
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// `ProgressComparison.razor`: variação por medida entre duas fichas (por padrão a mais
/// antiga e a mais recente). Seta mostra a direção, sem cor de bom/ruim.
class ProgressComparison extends StatefulWidget {
  const ProgressComparison({super.key, required this.metrics});

  final List<BodyMetric> metrics;

  /// "▲ +1,5 kg", "▼ -2 cm", "= 0 %". `null` quando falta um dos lados.
  static String? delta(double? from, double? to, String unit) {
    if (from == null || to == null) return null;
    final d = roundHalfAway(to - from, 1);
    final arrow = d > 0
        ? '▲'
        : d < 0
        ? '▼'
        : '=';
    return '$arrow ${d > 0 ? '+' : ''}${_f1(d)} $unit';
  }

  @override
  State<ProgressComparison> createState() => _ProgressComparisonState();
}

class _ProgressComparisonState extends State<ProgressComparison> {
  String? _fromId, _toId;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ordered = [...widget.metrics]..sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
    if (ordered.length >= 2) {
      // Mantém a escolha se ainda existe; senão, a mais antiga com a mais recente.
      if (!ordered.any((m) => m.id == _fromId)) _fromId = ordered.first.id;
      if (!ordered.any((m) => m.id == _toId)) _toId = ordered.last.id;
    }
    final from = ordered.where((m) => m.id == _fromId).firstOrNull;
    final to = ordered.where((m) => m.id == _toId).firstOrNull;
    final options = [for (final m in ordered) (m.id, '${fmtShortDate(m.measuredAt)} ${fmtTime(m.measuredAt)}')];
    String fmt(double? v, String unit) => v == null ? '—' : '${_f1(v)} $unit';

    return _Section(
      children: [
        const SectionHeading('Comparação'),
        if (ordered.length < 2)
          Text('Registre ao menos duas medições para comparar.', style: mutedStyle(context))
        else ...[
          Wrap(
            spacing: AppSpace.x2,
            runSpacing: AppSpace.x1,
            children: [
              SizedBox(
                width: 180,
                child: AppSelect<String>(
                  key: ValueKey('de$_fromId'),
                  label: 'De',
                  value: _fromId!,
                  options: options,
                  onChanged: (v) => setState(() => _fromId = v),
                ),
              ),
              SizedBox(
                width: 180,
                child: AppSelect<String>(
                  key: ValueKey('ate$_toId'),
                  label: 'Até',
                  value: _toId!,
                  options: options,
                  onChanged: (v) => setState(() => _toId = v),
                ),
              ),
            ],
          ),
          if (from != null && to != null)
            ScrollTable(
              headers: const ['Medida', 'De', 'Até', 'Variação'],
              rows: [
                for (final m in MetricMeasures.all)
                  [
                    cellText(context, m.label, isMono: false),
                    cellText(context, fmt(m.selector(from), m.unit)),
                    cellText(context, fmt(m.selector(to), m.unit)),
                    switch (ProgressComparison.delta(m.selector(from), m.selector(to), m.unit)) {
                      null => cellText(context, '—', isMono: false),
                      final d => Text(
                        d,
                        style: mono(context, size: 14, color: d.startsWith('=') ? c.textMuted : c.text),
                      ),
                    },
                  ],
              ],
            ),
        ],
      ],
    );
  }
}

/// `LoadProgressionView.razor`: progressão por exercício. A métrica depende do que o
/// exercício mede (carga/1RM/volume, repetições ou tempo).
class LoadProgressionView extends StatefulWidget {
  const LoadProgressionView({super.key, required this.progression});

  final List<ExerciseProgression> progression;

  /// Métricas que fazem sentido para o tipo do exercício (a primeira é a padrão).
  static List<(String, String)> metricsFor(String? tracking) => switch (tracking) {
    ExerciseTracking.repsOnly => const [('maxreps', 'Repetições máx'), ('volume', 'Total de repetições')],
    ExerciseTracking.duration || ExerciseTracking.durationSpeed => const [('duration', 'Tempo total')],
    ExerciseTracking.durationWeight || ExerciseTracking.durationWeightDistance => const [('maxweight', 'Peso máx (kg)'), ('duration', 'Tempo total')],
    _ => const [('onerm', '1RM estimado (kg)'), ('maxweight', 'Peso máx (kg)'), ('volume', 'Volume (kg)')],
  };

  static double valueOf(ExerciseProgressionPoint p, String metric) => switch (metric) {
    'maxweight' => p.maxWeight,
    'volume' => p.volume,
    'maxreps' => p.maxReps.toDouble(),
    'duration' => p.totalDurationSeconds.toDouble(),
    _ => p.estimatedOneRm,
  };

  static String format(double v, String metric, String? tracking) => switch (metric) {
    'duration' => TrainingFormat.duration(v.toInt()),
    'maxreps' || 'volume' when tracking == ExerciseTracking.repsOnly => '${_f1(v)} reps',
    _ => '${_f1(v)} kg',
  };

  @override
  State<LoadProgressionView> createState() => _LoadProgressionViewState();
}

class _LoadProgressionViewState extends State<LoadProgressionView> {
  String? _exerciseId;
  String _metric = 'onerm';

  ExerciseProgression? get _exercise => widget.progression.where((e) => e.exerciseId == _exerciseId).firstOrNull;

  void _fit() {
    // Mantém a seleção se ainda existir; senão, o primeiro exercício.
    if (_exerciseId == null || widget.progression.every((e) => e.exerciseId != _exerciseId)) {
      _exerciseId = widget.progression.firstOrNull?.exerciseId;
    }
    // Trocar de exercício pode invalidar a métrica: cai na primeira válida.
    final metrics = LoadProgressionView.metricsFor(_exercise?.trackingType);
    if (metrics.every((m) => m.$1 != _metric)) _metric = metrics.first.$1;
  }

  @override
  Widget build(BuildContext context) {
    _fit();
    final c = context.colors;
    final tracking = _exercise?.trackingType;
    final metrics = LoadProgressionView.metricsFor(tracking);
    final points = <DatedValue>[
      for (final p in [...?_exercise?.points]..sort((a, b) => a.sessionDate.compareTo(b.sessionDate)))
        (date: p.sessionDate, value: LoadProgressionView.valueOf(p, _metric)),
    ];
    String fmt(double v) => LoadProgressionView.format(v, _metric, tracking);
    final best = points.isEmpty ? 0.0 : points.map((p) => p.value).reduce((a, b) => a > b ? a : b);

    return _Section(
      children: [
        const SectionHeading('Progressão'),
        if (widget.progression.isNotEmpty) ...[
          AppSelect<String>(
            key: ValueKey('ex$_exerciseId'),
            label: 'Exercício',
            value: _exerciseId!,
            options: [for (final e in widget.progression) (e.exerciseId, e.exerciseName)],
            onChanged: (v) => setState(() => _exerciseId = v),
          ),
          if (metrics.length > 1)
            AppSelect<String>(
              key: ValueKey('m$_exerciseId$_metric'),
              label: 'Métrica',
              value: _metric,
              options: metrics,
              onChanged: (v) => setState(() => _metric = v),
            ),
        ],
        if (widget.progression.isEmpty)
          const EmptyState(
            compact: true,
            iconName: 'activity',
            description: 'Nenhum treino concluído ainda. Conclua sessões para acompanhar a progressão.',
          )
        else if (points.isEmpty)
          Text('Sem séries registradas para este exercício.', style: mutedStyle(context))
        else if (points.length == 1)
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Atual: '),
                TextSpan(
                  text: fmt(points.first.value),
                  style: mono(context, size: 14, weight: FontWeight.w700, color: c.text),
                ),
                const TextSpan(text: ' (conclua mais sessões para ver a evolução).'),
              ],
            ),
            style: mutedStyle(context),
          )
        else ...[
          ProgressLineChart(
            points: points,
            axisLabel: (v) => _metric == 'duration' ? TrainingFormat.duration(v.toInt()) : _f1(v),
            dateLabel: fmtShortDate,
            semanticsLabel: 'Gráfico de progressão de carga',
          ),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Melhor marca: '),
                TextSpan(
                  text: fmt(best),
                  style: mono(context, size: 14, weight: FontWeight.w700, color: c.text),
                ),
              ],
            ),
            style: mutedStyle(context),
          ),
        ],
      ],
    );
  }
}

/// `RoutineProgress.razor`: `/evolucao/treinos`, `/alunos/:studentId/evolucao/treinos` e
/// `/pacientes/:studentId/evolucao/treinos`. Cada treino é um bloco: o agachamento do
/// Push A conta só as sessões do Push A.
class RoutineProgressPage extends StatefulWidget {
  const RoutineProgressPage({super.key, this.studentId});

  /// Nulo = o próprio usuário.
  final String? studentId;

  /// Recorde pelo que o exercício mede: carga, repetições ou tempo.
  static ({String value, String unit, String caption}) personalRecord(ExerciseProgression ex) {
    if (ex.points.isEmpty) return (value: '—', unit: '', caption: 'sem registro');
    int maxInt(int Function(ExerciseProgressionPoint) f) => ex.points.map(f).reduce((a, b) => a > b ? a : b);
    return switch (ex.trackingType) {
      ExerciseTracking.repsOnly => (value: '${maxInt((p) => p.maxReps)}', unit: 'reps', caption: 'melhor série'),
      ExerciseTracking.duration || ExerciseTracking.durationSpeed => (
        value: TrainingFormat.duration(maxInt((p) => p.totalDurationSeconds)),
        unit: '',
        caption: 'maior tempo',
      ),
      _ => (
        value: formatDecimalPt(ex.points.map((p) => p.maxWeight).reduce((a, b) => a > b ? a : b)),
        unit: 'kg',
        caption: 'carga máxima',
      ),
    };
  }

  @override
  State<RoutineProgressPage> createState() => _RoutineProgressPageState();
}

class _RoutineProgressPageState extends State<RoutineProgressPage> {
  List<RoutineProgression>? _routines;
  final Set<String> _expanded = {};
  String? _studentName, _error;
  String _back = '/evolucao';
  bool _loading = false;
  int _generation = 0;
  HistoryPeriod _period = HistoryPeriod.defaultPeriod;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final api = context.read<ApiClient>();
    final nutritionist = context.read<AuthState>().currentUser?.role == Roles.nutritionist;
    final id = widget.studentId;
    setState(() {
      _loading = true;
      _routines = null;
      _expanded.clear();
      _studentName = null;
      _back = '/evolucao';
      _error = null;
    });
    if (id != null) {
      _back = nutritionist ? '/pacientes/$id/treinos' : '/alunos/$id/evolucao';
      final links = LinksApi(api);
      String? name;
      if (nutritionist) {
        final patients = await links.listPatients();
        if (patients.isSuccess) name = patients.value!.where((p) => p.patientId == id).firstOrNull?.name;
      } else {
        final result = await links.listTrainerStudent();
        if (result.isSuccess) {
          name = result.value!.where((l) => l.studentId == id && l.status == 'accepted').firstOrNull?.studentName;
        }
      }
      if (!mounted || generation != _generation) return;
      _studentName = name;
    }

    final result = await TrainingApi(api).getProgressionByRoutine(studentId: id, from: _period.from, to: _period.to);
    if (!mounted || generation != _generation) return;
    setState(() {
      if (result.isSuccess) {
        _routines = result.value;
        // O treino mais recente já abre: é o que quem entra aqui quer ver.
        if (_routines!.isNotEmpty) _expanded.add(_routines!.first.routineId);
      } else {
        _error = result.error;
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final routines = _routines;
    return ListView(
      padding: pagePadding,
      children: [
        BackChip('← Voltar', _back),
        const SizedBox(height: AppSpace.x2),
        PageTitle('Evolução por treino${_studentName == null ? '' : ' — $_studentName'}'),
        const SizedBox(height: AppSpace.x2),
        PeriodFilter(
          onChange: (p) {
            _period = p;
            _load();
          },
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[
          AlertBox(_error!),
          if (routines == null)
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(onPressed: _load, child: const Text('Tentar novamente')),
            ),
          const SizedBox(height: AppSpace.x2),
        ],
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (routines != null && routines.isEmpty)
          const EmptyState(
            iconName: 'activity',
            title: 'Nenhum treino concluído neste período',
            description: 'A evolução por treino aparece depois da primeira sessão concluída. Escolha um período maior para ver as mais antigas.',
          )
        else if (routines != null)
          for (final r in routines) ...[_routine(context, r), const SizedBox(height: AppSpace.x2)],
      ],
    );
  }

  Widget _routine(BuildContext context, RoutineProgression r) {
    final c = context.colors;
    final open = _expanded.contains(r.routineId);
    return AppCard(
      outlined: true,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // O cabeçalho inteiro é o botão de abrir.
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: () => setState(() => open ? _expanded.remove(r.routineId) : _expanded.add(r.routineId)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: AppSpace.x2,
                    runSpacing: 4,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            r.routineName,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16.8),
                          ),
                          if (r.planName.trim().isNotEmpty) Text(r.planName, style: mutedStyle(context, 14.4)),
                        ],
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${r.sessionCount}',
                              style: mono(context, size: 14.4, color: c.textMuted),
                            ),
                            TextSpan(text: r.sessionCount == 1 ? ' sessão' : ' sessões'),
                            if (r.lastSessionAt != null) ...[
                              const TextSpan(text: '  · '),
                              TextSpan(
                                text: fmtShortDate(r.lastSessionAt!),
                                style: mono(context, size: 14.4, color: c.textMuted),
                              ),
                            ],
                          ],
                        ),
                        style: mutedStyle(context, 14.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open)
            if (r.exercises.isEmpty)
              const EmptyState(
                compact: true,
                iconName: 'activity',
                description: 'Nenhuma série registrada neste treino.',
              )
            else ...[
              // Recordes primeiro: a resposta curta de "estou melhorando?".
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final cols = (box.maxWidth / 172).floor().clamp(1, 6);
                    final w = (box.maxWidth - (cols - 1) * 12) / cols;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [for (final ex in r.exercises) SizedBox(width: w, child: _prTile(context, ex))],
                    );
                  },
                ),
              ),
              LoadProgressionView(progression: r.exercises),
              const SizedBox(height: AppSpace.x2),
            ],
        ],
      ),
    );
  }

  Widget _prTile(BuildContext context, ExerciseProgression ex) {
    final c = context.colors;
    final pr = RoutineProgressPage.personalRecord(ex);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(ex.exerciseName, style: mutedStyle(context, 14.4)),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: pr.value,
                  style: mono(context, size: 24, weight: FontWeight.w700, color: c.text).copyWith(height: 1),
                ),
                if (pr.unit.isNotEmpty)
                  TextSpan(
                    text: pr.unit,
                    style: mono(context, size: 9.6, color: c.textMuted),
                  ),
              ],
            ),
          ),
          Text(pr.caption.toUpperCase(), style: mutedStyle(context, 14).copyWith(letterSpacing: 0.84)),
        ],
      ),
    );
  }
}
