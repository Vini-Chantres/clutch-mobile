import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../api/endurance_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/student_routine_card.dart';
import '../../training/training_models.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/muscle_body_map.dart';
import '../../widgets/training/training_kind_tabs.dart';
import '../home/home_widgets.dart' show HomeBlock;
import '../system_pages.dart';
import '../plan_builder/plan_manager.dart';
import '../endurance/endurance_hub.dart';
import 'students_logic.dart';

const plansPagePadding = EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4);

/// `Plans.razor` (`/treinos`, `/treinos/endurance/{seção}`): planos do usuário; o personal
/// também vê a própria semana e troca Musculação | Endurance pelas abas.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.endurance, this.enduranceTab});

  /// A rota é `/treinos/endurance...`.
  final bool endurance;
  final String? enduranceTab;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  late final _api = context.read<ApiClient>();
  List<Exercise> _catalog = const [];
  StudentDashboard? _mine;
  List<Achievement> _recent = const [];

  String? get _role => context.read<AuthState>().currentUser?.role;
  bool get _isPersonal => _role == Roles.personal;
  bool get _hasEndurance => _role == Roles.student || _role == Roles.personal;
  bool get _isEndurance => _hasEndurance && widget.endurance;

  String get _title => _hasEndurance && !_isPersonal ? (_isEndurance ? 'Endurance' : 'Musculação') : 'Meus treinos';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final training = TrainingApi(_api);
    final cat = await training.listExercises();
    if (!mounted) return;
    if (cat.isSuccess) setState(() => _catalog = cat.value!);

    // Semana, próximo treino e conquistas do próprio personal moram aqui, não no início.
    if (_isPersonal) {
      final dashboard = await DashboardApi(_api).getDashboard();
      final mine = dashboard.value?.student;
      var recent = <Achievement>[];
      if (mine != null) {
        final achievements = await training.getAchievements();
        recent = (achievements.value ?? const <Achievement>[])
            .where((a) => a.unlocked && a.unlockedAt != null)
            .toList()
          ..sort((a, b) => b.unlockedAt!.compareTo(a.unlockedAt!));
        if (recent.length > 3) recent = recent.sublist(0, 3);
      }
      if (!mounted) return;
      setState(() {
        _mine = mine;
        _recent = recent;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = _role;
    // Os botões da barra do "Novo plano": histórico e evolução têm tela própria.
    final toolbar = [
      AppButton(label: 'Histórico', onPressed: () => context.go('/historico')),
      // Estatísticas é do próprio treino; o nutricionista acompanha pela tela do paciente.
      if (role != Roles.nutritionist) AppButton(label: 'Estatísticas', onPressed: () => context.go('/estatisticas')),
      AppButton(label: 'Evolução', onPressed: () => context.go('/evolucao')),
      if (role == Roles.student) AppButton(label: 'Temporada', onPressed: () => context.go('/temporada')),
    ];
    return ListView(
      padding: plansPagePadding,
      children: [
        PageTitle(_title),
        const SizedBox(height: AppSpace.x2),
        if (_mine != null) MyTrainingSummary(student: _mine!, recent: _recent),
        // O personal chega aqui por Perfil ▸ Treino e dieta, sem submenu: fica com as abas.
        if (_isPersonal) ...[
          TrainingKindTabs(
            endurance: _isEndurance,
            enduranceChanged: (e) => context.go(e ? '/treinos/endurance' : '/treinos'),
          ),
          const SizedBox(height: AppSpace.x2),
        ],
        if (_isEndurance)
          EnduranceHub(
            tab: widget.enduranceTab,
            baseHref: '/treinos/endurance',
            heading: false,
          )
        else ...[
          if (role == Roles.student) ...[StudentRoutineList(catalog: _catalog), const SizedBox(height: AppSpace.x2)],
          PlanManager(studentId: null, catalog: _catalog, toolbarExtra: toolbar),
        ],
      ],
    );
  }
}

/// `MyTrainingSummary.razor`: treino do próprio personal — semana, próximo treino e
/// conquistas recentes.
class MyTrainingSummary extends StatelessWidget {
  const MyTrainingSummary({super.key, required this.student, this.recent = const []});

  final StudentDashboard student;
  final List<Achievement> recent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final next = student.next;
    final trained = student.trainedThisWeek;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeBlock(title: 'Minha semana', children: [
          // Semana fixa de segunda a domingo: o quadro é para bater o olho.
          Row(
            children: [
              for (final (i, day) in student.week.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: _WeekDay(day: day, today: today)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '$trained', style: mono(context, size: 13.6, color: c.textMuted)),
              TextSpan(text: ' ${trained == 1 ? 'dia treinado' : 'dias treinados'} nesta semana'),
            ]),
            style: TextStyle(color: c.textMuted, fontSize: 13.6),
          ),
        ]),
        // Sem plano ativo, a lista logo abaixo já diz isso; o bloco só aparece com sugestão.
        if (next != null)
          HomeBlock(title: 'Próximo treino', children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.x2),
              decoration: BoxDecoration(color: c.surface, border: Border.all(color: c.border)),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.x2,
                runSpacing: AppSpace.x2,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(next.routineName, style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 18.4)),
                      Text(next.planName, style: TextStyle(color: c.textMuted)),
                      if (next.isFirstEver) Text('Seu primeiro treino por aqui.', style: TextStyle(color: c.textMuted)),
                    ],
                  ),
                  AppButton(label: 'Começar', onPressed: () => context.go('/treinar/${next.routineId}')),
                ],
              ),
            ),
          ]),
        if (recent.isNotEmpty)
          HomeBlock(title: 'Conquistas recentes', children: [
            for (final a in recent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                child: Row(
                  children: [
                    AppIcon('check', size: 20, color: c.text),
                    const SizedBox(width: 6),
                    Expanded(child: Text(a.title, style: TextStyle(color: c.text, fontWeight: FontWeight.w700))),
                    if (a.unlockedAt case final at?)
                      Text(fmtShortDate(at), style: mono(context, size: 13.6, color: c.textMuted)),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(onPressed: () => context.go('/conquistas'), child: const Text('Ver todas')),
            ),
          ]),
      ],
    );
  }
}

/// `.week-day`: letra e número; dia treinado ganha o elevado (nunca terracota: vários acendem).
class _WeekDay extends StatelessWidget {
  const _WeekDay({required this.day, required this.today});

  final TrainingDay day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isToday = day.date.year == today.year && day.date.month == today.month && day.date.day == today.day;
    return Semantics(
      label: '${weekdayPt(day.date)} ${day.date.day}${day.trained ? ', treinado' : ''}${isToday ? ', hoje' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: day.trained ? c.surface2 : c.surface,
          border: Border.all(color: day.trained ? c.textMuted : c.border),
        ),
        child: Column(
          spacing: 2,
          children: [
            Text(weekdayLetter(day.date), style: TextStyle(color: c.textMuted, fontSize: 10.9, letterSpacing: 0.4)),
            Text('${day.date.day}', style: mono(context, size: 17.6, weight: FontWeight.w700, color: c.text)),
          ],
        ),
      ),
    );
  }
}

/// `StudentRoutineList.razor`: uma linha por rotina dos planos ativos do aluno, com foto,
/// título simples e "Treino A · ≈ 35 min · fez ter 10/11". Selo "hoje" na sugerida.
class StudentRoutineList extends StatefulWidget {
  const StudentRoutineList({super.key, required this.catalog});

  final List<Exercise> catalog;

  @override
  State<StudentRoutineList> createState() => _StudentRoutineListState();
}

typedef _Row = ({String routineId, String planId, RoutineCardSummary card, DateTime? lastAt, DateTime? date, String name});

const _seasonDayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

/// Rotina da temporada: o servidor grava a data da sessão na ordem (`DateOnly.DayNumber` do .NET,
/// dias desde 01/01/0001), e o nome começa pelo dia ("Ter 15/12 · …"). Ordem comum é 0, 1, 2…
DateTime? seasonRoutineDate(String planName, int sortOrder) {
  if (!planName.startsWith('Temporada · ') || sortOrder <= 700000) return null;
  final d = DateTime.utc(1, 1, 1).add(Duration(days: sortOrder));
  return DateTime(d.year, d.month, d.day);
}

/// "Ter 15/12 · Força máxima" vira "Força máxima": o dia já está na linha.
String seasonSessionTitle(String title) {
  final i = title.indexOf(' · ');
  return i >= 0 ? title.substring(i + 3) : title;
}

class _StudentRoutineListState extends State<StudentRoutineList> {
  List<_Row> _rows = const [];
  // Temporada (15/12/2026): cada sessão liberada vira uma rotina datada; uma semana por vez, como no Endurance.
  List<_Row> _season = const [];
  List<ScheduledWorkoutSummary> _endurance = const [];
  late DateTime _monday = _mondayOf(DateTime.now());
  String? _nextId;
  int _perWeek = 0;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudentRoutineList old) {
    super.didUpdateWidget(old);
    _load();
  }

  Future<void> _load() async {
    if (widget.catalog.isEmpty || _started) return;
    _started = true;
    final api = context.read<ApiClient>();
    final training = TrainingApi(api);
    final results = await Future.wait([training.listPlans(), training.listMySessions(), DashboardApi(api).getDashboard()]);
    final plans = results[0].value as List<WorkoutPlanSummary>?;
    final sessions = results[1].value as List<WorkoutSessionSummary>?;
    final dashboard = results[2].value as Dashboard?;
    final active = (plans ?? const <WorkoutPlanSummary>[]).where((p) => p.active && !p.isTemplate).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    final last = <String, DateTime>{};
    for (final s in sessions ?? const <WorkoutSessionSummary>[]) {
      final ended = s.endedAt;
      if (s.status != 'completed' || ended == null) continue;
      final prev = last[s.routineId];
      if (prev == null || ended.isAfter(prev)) last[s.routineId] = ended;
    }
    final perWeek = active.fold(0, (sum, p) => sum + p.workoutsPerWeek);

    // ponytail: uma chamada por plano ativo (o aluno costuma ter 1 ou 2), igual ao APP.
    final full = await Future.wait(active.map((p) => training.getPlan(p.id)));
    if (!mounted) return;
    setState(() {
      _nextId = dashboard?.student?.next?.routineId;
      _perWeek = perWeek > 7 ? 7 : perWeek;
      final all = <_Row>[
        for (final plan in full.map((r) => r.value).whereType<WorkoutPlan>())
          for (final r in [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            (
              routineId: r.id,
              planId: plan.id,
              card: StudentRoutineCard.build(r, widget.catalog, plan.name),
              lastAt: last[r.id],
              date: seasonRoutineDate(plan.name, r.sortOrder),
              name: r.name,
            ),
      ];
      _season = all.where((r) => r.date != null).toList();
      _rows = all.where((r) => r.date == null).toList();
    });
    await _loadEndurance();
  }

  /// Treinos de endurance agendados da semana na tela (o endurance da temporada vira treino agendado).
  Future<void> _loadEndurance() async {
    final monday = _monday;
    final result = await EnduranceApi(context.read<ApiClient>()).getCalendar(null, monday, monday.add(const Duration(days: 6)));
    if (!mounted || monday != _monday) return;
    setState(() => _endurance = result.value?.workouts.where((w) => w.status != 'skipped').toList() ?? const []);
  }

  void _changeWeek(int days) {
    setState(() => _monday = DateTime(_monday.year, _monday.month, _monday.day + days));
    _loadEndurance();
  }

  static DateTime _mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty && _season.isEmpty && _endurance.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        if (_season.isNotEmpty || _endurance.isNotEmpty) _seasonWeek(context),
        if (_rows.isNotEmpty) _list(context),
      ],
    );
  }

  Widget _seasonWeek(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final week = [for (var i = 0; i < 7; i++) DateTime(_monday.year, _monday.month, _monday.day + i)];
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Temporada', style: TextStyle(color: c.text, fontSize: 18.4, fontWeight: FontWeight.w800)),
                ),
              ),
              TextButton(onPressed: () => context.go('/temporada'), child: const Text('Ver temporada ›')),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Semana anterior',
                onPressed: () => _changeWeek(-7),
                icon: const AppIcon('page-left', size: 20),
              ),
              Text('${fmtDayMonth(week.first)} – ${fmtDayMonth(week.last)}', style: mono(context, size: 13.6, color: c.text)),
              IconButton(
                tooltip: 'Próxima semana',
                onPressed: () => _changeWeek(7),
                icon: const AppIcon('page-right', size: 20),
              ),
            ],
          ),
          // Faixa da semana (18/12/2026): um símbolo por treino, musculação e endurance juntos;
          // tocar abre aquele treino.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, day) in week.indexed)
                Expanded(
                  child: _SeasonDay(
                    day: day,
                    label: _seasonDayNames[i],
                    today: day == today,
                    past: day.isBefore(today),
                    items: _season.where((r) => r.date == day).toList(),
                    endurance: (_endurance.where((w) => w.date == day).toList()..sort((x, y) => x.orderInDay.compareTo(y.orderInDay))),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.colors;
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Meus treinos', style: TextStyle(color: c.text, fontSize: 18.4, fontWeight: FontWeight.w800)),
                ),
              ),
              if (_perWeek > 0) Text('$_perWeek× por semana', style: mono(context, size: 13.6, color: c.textMuted)),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          for (final (i, row) in _rows.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: c.border),
            _RoutineRow(row: row, today: row.routineId == _nextId),
          ],
        ],
      ),
    );
  }
}

/// Uma coluna da faixa da temporada: dia em mono e um símbolo tocável por treino.
class _SeasonDay extends StatelessWidget {
  const _SeasonDay({
    required this.day,
    required this.label,
    required this.today,
    required this.past,
    required this.items,
    required this.endurance,
  });

  final DateTime day;
  final String label;
  final bool today;
  final bool past;
  final List<_Row> items;
  final List<ScheduledWorkoutSummary> endurance;

  String _status(bool done) => done ? 'feito' : past ? 'não feito' : 'a fazer';

  Widget _symbol(BuildContext context, String icon, String name, bool done, String href) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        link: true,
        label: '$name · ${_status(done)}',
        excludeSemantics: true,
        child: Tooltip(
          message: name,
          child: InkWell(
            onTap: () => context.go(href),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              constraints: const BoxConstraints(maxWidth: kMinTouch),
              height: kMinTouch,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: today ? c.raise : c.surface2,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: AppIcon(icon, size: 20, color: done ? c.good : c.text),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: today ? BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)) : null,
      child: Column(
        children: [
          Text(label, style: mono(context, size: 11.2, color: c.textMuted)),
          Text(day.day.toString().padLeft(2, '0'),
              style: mono(context, size: 15.2, weight: FontWeight.w700, color: today ? c.accent : c.text)),
          for (final row in items)
            _symbol(context, 'gym', seasonSessionTitle(row.name), row.lastAt != null, '/treinar/${row.routineId}'),
          for (final w in endurance)
            _symbol(context, EnduranceFormat.sportIcon(w.sport), w.name, w.completedActivityId != null, '/endurance/executar/${w.id}'),
          if (items.isEmpty && endurance.isEmpty)
            Semantics(
              label: 'Descanso',
              excludeSemantics: true,
              child: SizedBox(height: kMinTouch + 4, child: Center(child: Text('–', style: TextStyle(color: c.textMuted)))),
            ),
        ],
      ),
    );
  }
}

class _RoutineRow extends StatelessWidget {
  const _RoutineRow({required this.row, required this.today});

  final _Row row;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final card = row.card;
    final cover = card.cover?.capa;
    final lastAt = row.lastAt;
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => context.go('/treinos/${row.planId}'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 80),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: c.surface2,
                    child: cover != null
                        ? Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
                        : MuscleBodyMap(muscleGroups: card.groups, ariaLabel: 'Onde o treino trabalha'),
                  ),
                ),
                const SizedBox(width: AppSpace.x2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(card.title, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: card.technicalName),
                          if (card.minutes case final minutes?) ...[
                            const TextSpan(text: ' · '),
                            TextSpan(text: '≈ $minutes min', style: mono(context, size: 12, color: c.textMuted)),
                          ],
                          TextSpan(
                              text: ' · ${lastAt == null ? 'nunca fez' : 'fez ${weekdayShortPt(lastAt)} ${fmtDayMonth(lastAt)}'}'),
                        ]),
                        style: TextStyle(color: c.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (today) ...[
                  const SizedBox(width: AppSpace.x2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
                    decoration: BoxDecoration(
                      border: Border.all(color: c.accent),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text('hoje', style: mono(context, size: 11.2, weight: FontWeight.w700, color: c.accent)),
                  ),
                ],
                const SizedBox(width: AppSpace.x2),
                ExcludeSemantics(child: Text('›', style: TextStyle(color: c.textMuted, fontSize: 20))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
