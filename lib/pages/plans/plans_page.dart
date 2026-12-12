import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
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
            // Volta do Garmin (`?concluir=` / `?erro=`), como o `Plans.razor`.
            ticket: GoRouterState.of(context).uri.queryParameters['concluir'],
            callbackError: GoRouterState.of(context).uri.queryParameters['erro'],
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

typedef _Row = ({String routineId, String planId, RoutineCardSummary card, DateTime? lastAt});

class _StudentRoutineListState extends State<StudentRoutineList> {
  List<_Row> _rows = const [];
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
      _rows = [
        for (final plan in full.map((r) => r.value).whereType<WorkoutPlan>())
          for (final r in [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            (
              routineId: r.id,
              planId: plan.id,
              card: StudentRoutineCard.build(r, widget.catalog, plan.name),
              lastAt: last[r.id],
            ),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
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
