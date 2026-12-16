import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/coupon_api.dart';
import '../../api/dashboard_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/training/muscle_body_map.dart';
import '../../widgets/training/plate_art.dart';
import '../../training/active_workout_state.dart';
import '../../training/student_routine_card.dart';
import 'coupon_carousel.dart';
import 'home_widgets.dart';

/// Regras puras do `StudentHomePanel` (testadas em `test/f2_home_test.dart`).
abstract final class StudentHome {
  static const constancyWeeks = 6;
  static const barKg = 20.0;

  /// "Treino D - Full Body + Circuito" → "Treino D".
  static String shortName(String name) {
    var cut = name.length;
    for (final sep in const [' - ', ' – ', ' · ', ': ']) {
      final i = name.indexOf(sep);
      if (i >= 0 && i < cut) cut = i;
    }
    return name.substring(0, cut).trim();
  }

  /// Meta da semana: a do plano; sem plano, 1.
  static int goal(StudentDashboard s) => math.max(1, s.workoutsPerWeek);

  static String? weekLeft(StudentDashboard s) {
    if (s.next?.isFirstEver == true) return 'Libera a conquista Primeiro treino';
    final missing = goal(s) - s.trainedThisWeek;
    if (missing == 1) return 'Com este treino você fecha a semana';
    if (missing > 1) return 'Faltam $missing treinos para fechar a semana';
    return null;
  }

  /// A anilha que o treino de hoje completa, se dá para saber antes. A mais pesada.
  static Achievement? forgedToday(StudentDashboard s, List<Achievement> all) {
    final closesWeek = goal(s) - s.trainedThisWeek == 1;
    final candidates = all
        .where(
          (a) =>
              !a.unlocked &&
              a.current + 1 >= a.target &&
              (a.code.startsWith('sessions-') || (closesWeek && (a.code == 'week-goal-1' || a.code == 'streak-4'))),
        )
        .toList();
    if (candidates.isEmpty) return null;
    // OrderByDescending é estável: no empate fica o primeiro da lista.
    return candidates.reduce((best, a) => a.weightKg > best.weightKg ? a : best);
  }

  /// Dias de treino por semana (seg → dom), da mais antiga para a atual.
  static List<(DateTime, int)> countWeeks(List<DateTime> days, DateTime currentMonday, int weeks) => [
    for (var i = 0; i < weeks; i++)
      () {
        final m = DateTime(currentMonday.year, currentMonday.month, currentMonday.day - 7 * (weeks - 1 - i));
        final end = DateTime(m.year, m.month, m.day + 7);
        return (m, days.where((d) => !d.isBefore(m) && d.isBefore(end)).length);
      }(),
  ];

  /// As 3 conquistas mais perto de sair do molde.
  static List<Achievement> closest(List<Achievement> all) {
    final list = all.where((a) => !a.unlocked && a.target > 0).toList();
    // Ordenação estável, como o OrderBy/ThenBy do LINQ.
    final indexed = list.indexed.toList()
      ..sort((x, y) {
        final byRatio = (y.$2.current / y.$2.target).compareTo(x.$2.current / x.$2.target);
        if (byRatio != 0) return byRatio;
        final byTarget = x.$2.target.compareTo(y.$2.target);
        return byTarget != 0 ? byTarget : x.$1.compareTo(y.$1);
      });
    return [for (final e in indexed.take(3)) e.$2];
  }

  static double barTotal(List<Achievement> all) =>
      barKg + 2 * all.where((a) => a.unlocked).fold(0.0, (s, a) => s + a.weightKg);

  /// `PlateArt.Kg`: "0.##".
  static String kg(double v) => fmtNum(v, decimals: 2);

  /// `PlateArt.Progress`: "10/25", "1.840/10.000 kg", "0/1".
  static String progress(Achievement a) {
    if (a.target == 1) return a.unlocked ? '1/1' : '0/1';
    final unit = a.unit == 'kg' || a.unit == 'cm' ? ' ${a.unit}' : '';
    return '${fmtNum(a.current, decimals: 2, group: true)}/${fmtNum(a.target, decimals: 2, group: true)}$unit';
  }
}

/// `StudentHomePanel` (v2, celular): Hoje com a semana, Dieta de hoje, Comece por aqui,
/// Sua evolução, Corpo, Personal e Cupons. Card sem dado não aparece.
class StudentPanel extends StatefulWidget {
  const StudentPanel({
    super.key,
    required this.student,
    this.playlist,
    this.achievements = const [],
    this.coupons = const [],
  });

  final StudentDashboard student;
  final Playlist? playlist;
  final List<Achievement> achievements;
  final List<Coupon> coupons;

  @override
  State<StudentPanel> createState() => _StudentPanelState();
}

enum _Tab { constancy, achievements }

typedef _Step = ({String title, String detail, String href, bool done});
typedef _Body = ({List<double> weight, List<String> weightLabels, List<double> fat, List<String> fatLabels});

class _StudentPanelState extends State<StudentPanel> {
  final DateTime _today = dayOf(DateTime.now());
  _Tab _tab = _Tab.constancy;
  late final List<(DateTime, int)> _weeks = StudentHome.countWeeks(
    widget.student.recentDays,
    mondayOf(_today),
    StudentHome.constancyWeeks,
  );
  late final List<Achievement> _closest = StudentHome.closest(widget.achievements);
  List<_Step> _steps = const [];
  bool _selfDraft = false;
  DietToday? _diet;
  double _eatenKcal = 0, _eatenProtein = 0, _eatenCarbs = 0, _eatenFat = 0;
  int _mealsLogged = 0;
  Appointment? _appointment;
  _Body? _body;
  MyTrainer? _trainer;
  RoutineCardSummary? _card;

  StudentDashboard get _s => widget.student;
  int get _goal => StudentHome.goal(_s);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = DashboardApi(context.read<ApiClient>());
    final training = TrainingApi(context.read<ApiClient>());
    final workout = context.read<ActiveWorkoutState>();
    final now = DateTime.now();
    // Tudo em paralelo; cada card se vira sozinho se a sua chamada falhar.
    final metricsF = api.bodyMetrics();
    final assessmentsF = api.assessmentCount();
    final dietF = api.currentDiet();
    final logsF = api.mealLogs(_today);
    final scheduleF = api.schedule(now, now.add(const Duration(days: 180)));
    final trainerF = api.myTrainer();
    final selfDraftF = api.hasSelfDraft();
    final plansF = training.listPlans();
    final catalogF = training.listExercises();
    await workout.ensureLoaded();

    final metrics = (await metricsF).value;
    final trainer = (await trainerF).value;
    final selfDraft = (await selfDraftF).value == true;
    final hasAssessment = ((await assessmentsF).value ?? 0) > 0;
    final diet = (await dietF).value;
    final logs = diet == null ? const <MealLogLite>[] : ((await logsF).value ?? const <MealLogLite>[]);
    final upcoming =
        ((await scheduleF).value ?? const <Appointment>[])
            .where((a) => a.isOpen && a.startsAt.isAfter(DateTime.now()))
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final appointment = upcoming.firstOrNull;

    // O plano do próximo treino (ou o ativo mais recente) decide o card de hoje.
    RoutineCardSummary? card;
    final active = ((await plansF).value ?? const []).where((p) => p.active).toList();
    final nextPlan =
        active.where((p) => p.name == _s.next?.planName).firstOrNull ??
        (active..sort((a, b) => b.startDate.compareTo(a.startDate))).firstOrNull;
    final catalog = (await catalogF).value;
    if (nextPlan != null && catalog != null) {
      final plan = (await training.getPlan(nextPlan.id)).value;
      final routine = plan?.routines.where((r) => r.id == _s.next?.routineId).firstOrNull;
      if (routine != null) card = StudentRoutineCard.build(routine, catalog, plan!.name);
    }

    if (!mounted) return;
    final user = context.read<AuthState>().currentUser;
    final next = _s.next;
    setState(() {
      _body = metrics == null ? null : _buildBody(metrics);
      _trainer = trainer;
      _card = card;
      _selfDraft = selfDraft;
      _diet = diet;
      for (final l in logs) {
        _eatenKcal += l.calories;
        _eatenProtein += l.protein;
        _eatenCarbs += l.carbohydrates;
        _eatenFat += l.fat;
      }
      _mealsLogged = {for (final l in logs) l.mealSortOrder}.length;
      _appointment = appointment;
      _steps = [
        (
          title: 'Fazer o primeiro treino',
          detail: next != null ? '${next.routineName}, aqui em cima' : 'Assim que o plano estiver pronto',
          href: next != null ? '/treinar/${next.routineId}' : '/treinos',
          done: _s.lastWorkoutAt != null,
        ),
        (
          title: 'Fazer autoavaliação agora',
          detail: 'Balança e fita, uns 7 minutos: peso e medidas entram na evolução',
          href: '/autoavaliacao',
          done: hasAssessment || appointment != null,
        ),
        (
          title: 'Completar o perfil',
          detail: 'Data de nascimento e gênero, usados na avaliação',
          href: '/perfil',
          done: user?.dateOfBirth != null && (user?.biologicalSex ?? '').trim().isNotEmpty,
        ),
      ];
    });
  }

  static _Body? _buildBody(List<BodyMetricLite> metrics) {
    final ordered = [...metrics]..sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
    List<BodyMetricLite> last8(Iterable<BodyMetricLite> xs) {
      final l = xs.toList();
      return l.sublist(math.max(0, l.length - 8));
    }

    final weight = last8(ordered.where((m) => (m.weight ?? 0) > 0));
    // Gordura pela fita: misturar com a das dobras criaria subidas e quedas que não aconteceram.
    final fat = last8(ordered.where((m) => (m.bodyFatTape ?? 0) > 0));
    if (weight.isEmpty && fat.isEmpty) return null;
    return (
      weight: [for (final m in weight) m.weight!],
      weightLabels: [for (final m in weight) fmtShortDate(m.measuredAt)],
      fat: [for (final m in fat) m.bodyFatTape!],
      fatLabels: [for (final m in fat) fmtShortDate(m.measuredAt)],
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: AppSpace.x2);
    final doneSteps = _steps.where((s) => s.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _todayCard(context),
        if (_diet != null) ...[gap, _dietCard(context, _diet!)],
        if (_selfDraft) ...[
          gap,
          HomeCard(
            title: 'Autoavaliação pela metade',
            titleSize: 16,
            children: [
              Text('Seu progresso ficou salvo. Termine para entrar no histórico.', style: muted(context)),
              const SizedBox(height: AppSpace.x2),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.primary(
                  label: 'Continuar autoavaliação',
                  onPressed: () => context.go('/autoavaliacao'),
                ),
              ),
            ],
          ),
        ],
        if (doneSteps < _steps.length) ...[gap, _stepsCard(context, doneSteps)],
        gap,
        _evolutionCard(context),
        if (_body != null) ...[gap, _bodyCard(context, _body!)],
        if (_trainer != null) ...[gap, _trainerCard(context, _trainer!)],
        if (widget.coupons.isNotEmpty) CouponCarousel(coupons: widget.coupons, compact: true),
      ],
    );
  }

  Widget _eyebrow(BuildContext context, String text) => Text(
    text.toUpperCase(),
    style: mono(
      context,
      size: 11.2,
      weight: FontWeight.w700,
      color: context.colors.textMuted,
    ).copyWith(letterSpacing: 0.7),
  );

  /// Card do aluno (`.sh-hero`): foto (ou o mapa muscular), título simples, tempo, onde e o
  /// que levar; o nome técnico do personal fica pequeno embaixo.
  List<Widget> _richCard(BuildContext context, RoutineCardSummary card, String eyebrow, String technical) {
    final c = context.colors;
    final cover = card.cover?.imageUrl;
    final meta = TextStyle(fontSize: 13.6, color: c.textMuted);
    return [
      ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: cover != null
            ? Image.network(
                cover,
                height: 168,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(height: 168, color: c.surface2),
              )
            : Container(
                height: 168,
                padding: const EdgeInsets.all(AppSpace.x1),
                color: c.surface2,
                child: MuscleBodyMap(muscleGroups: card.groups, ariaLabel: 'Onde o treino de hoje trabalha'),
              ),
      ),
      const SizedBox(height: AppSpace.x1),
      _eyebrow(context, eyebrow),
      const SizedBox(height: 4),
      Semantics(
        header: true,
        child: Text(
          card.title,
          style: TextStyle(fontSize: 21.6, height: 1.2, fontWeight: FontWeight.w800, color: c.text),
        ),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: AppSpace.x1,
        children: [
          if (card.minutes != null) ...[
            Text('≈ ${card.minutes} min', style: mono(context, size: 13.6, color: c.textMuted)),
            ExcludeSemantics(child: Text('·', style: meta)),
          ],
          Text.rich(
            TextSpan(
              children: [
                monoSpan(context, '${card.exerciseCount}', size: 13.6),
                TextSpan(text: card.exerciseCount == 1 ? ' exercício' : ' exercícios'),
              ],
            ),
            style: meta,
          ),
          ExcludeSemantics(child: Text('·', style: meta)),
          Text(card.place, style: meta),
        ],
      ),
      const SizedBox(height: 4),
      Text(technical, style: muted(context, 12)),
      if (card.preview.isNotEmpty) ...[
        const SizedBox(height: AppSpace.x2),
        Text(
          'VOCÊ VAI FAZER',
          style: mono(context, size: 11.2, weight: FontWeight.w700, color: c.textMuted).copyWith(letterSpacing: 0.67),
        ),
        const SizedBox(height: AppSpace.x1),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.x1,
          children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: i >= card.preview.length
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Image.network(
                                card.preview[i].imageUrl ?? '',
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(color: c.surface2),
                              ),
                            ),
                          ),
                          Text(
                            card.preview[i].name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: c.textMuted),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ],
      if (card.needs.isNotEmpty || card.intensity != null) ...[
        const SizedBox(height: AppSpace.x2),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            if (card.needs.isNotEmpty)
              _tag(context, 'Precisa de: ${card.needs.join(' · ')}${card.moreNeeds > 0 ? ' +${card.moreNeeds}' : ''}'),
            if (card.intensity != null) _tag(context, 'Intensidade: ${card.intensity}'),
          ],
        ),
      ],
    ];
  }

  /// `.sh-tag`: pílula elevada com texto areia.
  Widget _tag(BuildContext context, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(color: context.colors.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
    child: Text(text, style: TextStyle(fontSize: 12, color: context.colors.sand)),
  );

  Widget _todayCard(BuildContext context) {
    final c = context.colors;
    final next = _s.next;
    final draft = context.watch<ActiveWorkoutState>().draft;
    final children = <Widget>[];

    if (draft != null) {
      children.addAll([
        _eyebrow(context, 'Em andamento'),
        const SizedBox(height: AppSpace.x1),
        Semantics(
          header: true,
          child: Text(
            draft.routineName,
            style: TextStyle(fontSize: 21.6, height: 1.2, fontWeight: FontWeight.w800, color: c.text),
          ),
        ),
        Text('Seu treino continua de onde parou.', style: muted(context)),
        const SizedBox(height: AppSpace.x2),
        AppButton.primary(
          label: 'Continuar treino',
          expand: true,
          onPressed: () => context.go('/treinar/${draft.routineId}'),
        ),
      ]);
    } else if (next == null) {
      children.addAll([
        Semantics(
          header: true,
          child: Text(
            'Hoje',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
          ),
        ),
        const EmptyState(
          compact: true,
          iconName: 'task-square',
          description: 'Nenhum plano ativo ainda. Seu personal monta o plano, ou crie um em Meus treinos.',
        ),
      ]);
    } else {
      final eyebrow =
          '${next.isFirstEver ? 'Seu primeiro treino' : 'Hoje'} · ${StudentHome.shortName(next.routineName)}';
      final forged = StudentHome.forgedToday(_s, widget.achievements);
      final left = StudentHome.weekLeft(_s);
      children.addAll([
        if (_card case final card?)
          ..._richCard(context, card, eyebrow, next.routineName)
        else ...[
          _eyebrow(context, eyebrow),
          const SizedBox(height: AppSpace.x1),
          Semantics(
            header: true,
            child: Text(
              next.routineName,
              style: TextStyle(fontSize: 21.6, height: 1.2, fontWeight: FontWeight.w800, color: c.text),
            ),
          ),
          Text(next.planName, style: muted(context)),
        ],
        if (forged != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Semantics(
                link: true,
                child: GestureDetector(
                  onTap: () => context.go('/conquistas'),
                  // `.ach-hint`: a anilha que sai do molde se concluir o treino de hoje.
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                    decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Plate(
                          code: forged.code,
                          kg: forged.weightKg,
                          progress: forged.progress,
                          earned: false,
                          size: 30,
                        ),
                        const SizedBox(width: AppSpace.x1),
                        Flexible(
                          child: Text(
                            next.isFirstEver
                                ? 'Hoje sai sua 1ª anilha: ${forged.title}'
                                : 'Hoje sai a anilha de ${StudentHome.kg(forged.weightKg)} kg: ${forged.title}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpace.x2),
        AppButton.primary(
          label: 'Começar treino',
          expand: true,
          onPressed: () => context.go('/treinar/${next.routineId}'),
        ),
        if (left != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(top: AppSpace.x2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Text(left, style: TextStyle(fontSize: 12, color: c.text)),
            ),
          ),
      ]);
    }

    final playlistUrl = widget.playlist == null ? null : safeHttpLink(widget.playlist!.url);
    children.addAll([
      Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
        child: Container(height: 1, color: c.border),
      ),
      // Semana fixa de segunda a domingo, com o dia de hoje sempre destacado.
      Semantics(
        label: 'Dias da semana',
        child: Row(
          children: [
            for (final (i, day) in _s.week.indexed) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: _dayCell(context, day)),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpace.x1),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: AppSpace.x1,
        runSpacing: 4,
        children: [
          Text.rich(
            TextSpan(
              children: [
                monoSpan(context, '${_s.trainedThisWeek}', size: 18.4, weight: FontWeight.w700),
                TextSpan(text: ' de ', style: muted(context, 13.6)),
                monoSpan(context, '$_goal', size: 13.6, weight: FontWeight.w700),
                TextSpan(text: _goal == 1 ? ' treino na semana' : ' treinos na semana', style: muted(context, 13.6)),
              ],
            ),
          ),
          Text(
            _s.weeksOnTarget > 0
                ? '${_s.weeksOnTarget} ${_s.weeksOnTarget == 1 ? 'semana' : 'semanas'} na meta'
                : 'meta: $_goal por semana',
            style: mono(context, size: 12, color: c.textMuted),
          ),
        ],
      ),
      if (playlistUrl != null)
        Semantics(
          link: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openExternal(playlistUrl),
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              margin: const EdgeInsets.only(top: AppSpace.x1),
              child: Row(
                children: [
                  AssetIcon('play', size: 20, color: c.text),
                  const SizedBox(width: AppSpace.x1),
                  Expanded(
                    child: Text('Playlist do treino', style: TextStyle(color: c.text)),
                  ),
                  Text('Spotify ›', style: muted(context)),
                ],
              ),
            ),
          ),
        ),
    ]);

    return HomeCard(children: children);
  }

  Widget _dayCell(BuildContext context, TrainingDay day) {
    final c = context.colors;
    final isToday = day.date == _today;
    final past = day.date.isBefore(_today), future = day.date.isAfter(_today);
    final numberColor = day.trained
        ? c.onAccent
        : past || future
        ? c.textFaint
        : c.text;
    const letters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    return Semantics(
      label: '${fmtDayMonth(day.date)}${day.trained ? ', treinou' : ''}${isToday ? ', hoje' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        decoration: BoxDecoration(
          color: day.trained ? c.accent : c.surface2,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: isToday ? Border.all(color: c.accent, width: 2, strokeAlign: BorderSide.strokeAlignOutside) : null,
        ),
        child: Column(
          children: [
            Text(
              letters[day.date.weekday - 1],
              style: mono(context, size: 10.4, weight: FontWeight.w600, color: day.trained ? c.onAccent : c.textFaint),
            ),
            const SizedBox(height: 2),
            Text(
              '${day.date.day}',
              style: mono(context, size: 14.4, weight: FontWeight.w700, color: numberColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardHead(BuildContext context, String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.x2),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.colors.text),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  /// `.sh-more`: "Ver tudo ›", "Registrar ›".
  Widget _more(BuildContext context, String label, String href, {bool accent = false}) => Semantics(
    link: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.go(href),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouch),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent ? context.colors.accent : context.colors.textMuted,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _dietCard(BuildContext context, DietToday diet) {
    final rows = [
      ('Proteína', _eatenProtein, diet.protein),
      ('Carboidrato', _eatenCarbs, diet.carbohydrates),
      ('Gordura', _eatenFat, diet.fat),
    ];
    return HomeCard(
      children: [
        _cardHead(context, 'Dieta de hoje', trailing: _more(context, 'Registrar ›', '/dieta')),
        Text.rich(
          TextSpan(
            children: [
              monoSpan(context, fmtInt(_eatenKcal), size: 18.4, weight: FontWeight.w700),
              TextSpan(text: ' de ', style: muted(context)),
              monoSpan(context, fmtInt(diet.calories)),
              unitSpan(context, 'kcal', 14),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.x1),
        for (final (i, (name, eaten, target)) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.x1),
          Semantics(
            label: '$name: ${fmtInt(eaten)} de ${fmtInt(target)} g',
            excludeSemantics: true,
            child: Row(
              children: [
                SizedBox(width: 96, child: Text(name, style: const TextStyle(fontSize: 12.8))),
                const SizedBox(width: AppSpace.x1),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      height: 12,
                      color: context.colors.surface2,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: frac(math.min(eaten, target), target),
                        child: Container(color: context.colors.sand),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.x1),
                SizedBox(
                  width: 56,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: fmtInt(eaten)),
                        unitSpan(context, '/${fmtInt(target)}g', 12),
                      ],
                    ),
                    textAlign: TextAlign.right,
                    style: mono(context, size: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpace.x2),
        Text.rich(
          TextSpan(
            children: [
              monoSpan(context, '$_mealsLogged', color: context.colors.textMuted),
              const TextSpan(text: ' de '),
              monoSpan(context, '${diet.mealCount}', color: context.colors.textMuted),
              const TextSpan(text: ' refeições registradas'),
            ],
          ),
          style: muted(context, 12.8),
        ),
      ],
    );
  }

  Widget _stepsCard(BuildContext context, int doneSteps) {
    final c = context.colors;
    return HomeCard(
      children: [
        _cardHead(
          context,
          'Comece por aqui',
          trailing: Text('$doneSteps/${_steps.length}', style: mono(context, color: c.textMuted)),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            height: 6,
            color: c.surface2,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: frac(doneSteps, _steps.length),
              child: Container(color: c.accent),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.x1),
        for (final (i, step) in _steps.indexed)
          Semantics(
            link: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.go(step.href),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(top: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: step.done ? c.good : null,
                        border: Border.all(color: step.done ? c.good : c.border, width: 2),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: step.done ? Text('✓', style: TextStyle(fontSize: 12, color: c.onAccent)) : null,
                    ),
                    const SizedBox(width: AppSpace.x2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            step.title,
                            style: step.done
                                ? TextStyle(
                                    color: c.textMuted,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : TextStyle(color: c.text, fontWeight: FontWeight.w700),
                          ),
                          Text(step.detail, style: muted(context, 12)),
                        ],
                      ),
                    ),
                    if (!step.done) ...[
                      const SizedBox(width: AppSpace.x2),
                      Text('›', style: TextStyle(color: c.textMuted, fontSize: 19.2)),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _evolutionCard(BuildContext context) {
    final c = context.colors;
    final href = switch (_tab) {
      _Tab.constancy => '/historico',
      _Tab.achievements => '/conquistas',
    };
    return HomeCard(
      children: [
        _cardHead(context, 'Sua evolução', trailing: _more(context, 'Ver tudo ›', href)),
        Semantics(
          label: 'Sua evolução',
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: Row(
              children: [
                for (final (i, (tab, label)) in const [
                  (_Tab.constancy, 'Constância'),
                  (_Tab.achievements, 'Conquistas'),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    child: Semantics(
                      selected: _tab == tab,
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _tab = tab),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _tab == tab ? c.accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 12.8,
                              fontWeight: FontWeight.w600,
                              color: _tab == tab ? c.onAccent : c.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        if (_tab == _Tab.constancy) ..._constancy(context) else ..._achievementsTab(context),
      ],
    );
  }

  List<Widget> _constancy(BuildContext context) {
    final c = context.colors;
    final total = _weeks.fold(0, (s, w) => s + w.$2);
    if (total == 0) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, AppSpace.x3, 0, AppSpace.x1),
          child: Column(
            children: [
              Text(
                'Ainda sem treinos',
                style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Aqui aparecem seus treinos por semana a partir do primeiro.',
                textAlign: TextAlign.center,
                style: muted(context),
              ),
            ],
          ),
        ),
      ];
    }
    final top = math.max(_goal, _weeks.map((w) => w.$2).reduce(math.max)) + 1;
    final currentMonday = mondayOf(_today);
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x1),
        child: Text.rich(
          TextSpan(
            children: [
              monoSpan(context, '$total', size: 30.4, weight: FontWeight.w700),
              TextSpan(text: '  dias de treino nas últimas ${_weeks.length} semanas', style: muted(context)),
            ],
          ),
        ),
      ),
      Semantics(
        label: _weeks.map((w) => 'semana de ${fmtDayMonth(w.$1)}: ${w.$2}').join(', '),
        excludeSemantics: true,
        child: SizedBox(
          height: 160,
          child: LayoutBuilder(
            builder: (context, box) {
              const labelH = 20.0;
              final areaH = box.maxHeight - labelH;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpace.x2),
                    child: Row(
                      children: [
                        for (final (i, (monday, count)) in _weeks.indexed) ...[
                          if (i > 0) const SizedBox(width: AppSpace.x1),
                          Expanded(child: _weekBar(context, monday, count, top, areaH, monday == currentMonday)),
                        ],
                      ],
                    ),
                  ),
                  // `.sh-goal`: a linha da meta sobre a área das barras.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: labelH + areaH * frac(_goal, top),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        DashedLine(color: c.textFaint),
                        Positioned(
                          left: 0,
                          top: -14,
                          child: Text('$_goal', style: mono(context, size: 10.4, color: c.textFaint)),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: AppSpace.x2),
        child: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Linha tracejada = meta de '),
              monoSpan(context, '$_goal', color: c.textMuted),
              const TextSpan(text: ' por semana.'),
            ],
          ),
          style: muted(context, 12.8),
        ),
      ),
    ];
  }

  Widget _weekBar(BuildContext context, DateTime monday, int count, int top, double areaH, bool current) {
    final c = context.colors;
    final h = math.max(2.0, areaH * frac(count, top));
    final hit = count >= _goal;
    return Column(
      children: [
        Container(
          height: areaH,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            widthFactor: 0.6,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('$count', style: mono(context, size: 12)),
                const SizedBox(height: 2),
                CustomPaint(
                  painter: current ? DashedBorderPainter(color: c.accent, bottom: false) : null,
                  child: Container(
                    height: math.min(h, areaH - 18),
                    decoration: current
                        ? null
                        : BoxDecoration(
                            color: hit ? c.accent : c.sand,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 20,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(current ? 'esta' : fmtDayMonth(monday), style: mono(context, size: 10.4, color: c.textFaint)),
          ),
        ),
      ],
    );
  }

  List<Widget> _achievementsTab(BuildContext context) {
    final c = context.colors;
    final all = widget.achievements;
    return [
      BarCard(achievements: all, small: true),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, AppSpace.x2, 0, 4),
        child: Text(
          'NO MOLDE',
          style: mono(context, size: 11, weight: FontWeight.w700, color: c.textMuted).copyWith(letterSpacing: 0.9),
        ),
      ),
      for (final a in _closest)
        Semantics(
          link: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.go('/conquistas'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              // `.ach-near`: anilha de 52 à esquerda, título, progresso, descrição e o medidor.
              child: Row(
                children: [
                  Plate(code: a.code, kg: a.weightKg, progress: a.progress, earned: false, size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: '${a.title} · '),
                                    monoSpan(context, StudentHome.kg(a.weightKg), weight: FontWeight.w700, size: 14),
                                    const TextSpan(text: ' kg'),
                                  ],
                                ),
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                              ),
                            ),
                            Text(StudentHome.progress(a), style: mono(context, size: 12, color: c.textMuted)),
                          ],
                        ),
                        Text(a.description, style: muted(context, 12)),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Container(
                            height: 6,
                            color: c.raise,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: frac(a.current, a.target),
                              child: Container(color: c.accent),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _bodyCard(BuildContext context, _Body body) {
    Widget? delta(List<double> series) {
      if (series.length < 2) return null;
      final d = series.last - series.first;
      if (d == 0) return null;
      return Text(
        '${d > 0 ? '+' : '−'}${fmtNum(d.abs())}',
        style: mono(context, size: 12.8, color: context.colors.textMuted),
      );
    }

    Widget metric(String label, List<double> values, List<String> labels, String unit, String aria) {
      final dl = delta(values);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: muted(context)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      monoSpan(context, fmtNum(values.last), size: 18.4, weight: FontWeight.w700),
                      unitSpan(context, unit, 18.4),
                    ],
                  ),
                ),
                if (dl != null) ...[const SizedBox(width: 4), dl],
              ],
            ),
          ),
          if (values.length > 1)
            Sparkline(values: values, labels: labels, unit: unit == 'kg' ? ' kg' : '%', semantics: aria),
        ],
      );
    }

    return HomeCard(
      children: [
        _cardHead(context, 'Corpo', trailing: _more(context, 'Ver tudo ›', '/evolucao')),
        AutoGrid(
          minWidth: 160,
          gap: AppSpace.x2,
          children: [
            if (body.weight.isNotEmpty) metric('Peso', body.weight, body.weightLabels, 'kg', 'Peso nas medições'),
            if (body.fat.isNotEmpty)
              metric('Gordura · fita', body.fat, body.fatLabels, '%', 'Percentual de gordura nas medições'),
          ],
        ),
      ],
    );
  }

  Widget _trainerCard(BuildContext context, MyTrainer trainer) {
    final c = context.colors;
    final appointment = _appointment;
    final avatarFallback = Text(
      initials(trainer.name),
      style: TextStyle(fontWeight: FontWeight.w800, color: c.sand),
    );
    return HomeCard(
      children: [
        Row(
          children: [
            ClipOval(
              child: Container(
                width: 48,
                height: 48,
                color: c.surface2,
                alignment: Alignment.center,
                child: trainer.avatarUrl != null
                    ? Image.network(
                        trainer.avatarUrl!,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => avatarFallback,
                      )
                    : ExcludeSemantics(child: avatarFallback),
              ),
            ),
            const SizedBox(width: AppSpace.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      trainer.name,
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'seu personal desde '),
                        monoSpan(context, fmtDayMonth(trainer.linkedSince), size: 12.8, color: c.textMuted),
                      ],
                    ),
                    style: muted(context, 12.8),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        Semantics(
          link: appointment != null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: appointment == null ? null : () => context.go('/calendario'),
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Row(
                children: [
                  Expanded(
                    child: appointment != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (appointment.notes ?? '').trim().isEmpty ? 'Próxima consulta' : appointment.notes!,
                                style: muted(context, 13.6),
                              ),
                              Text(
                                '${kWeekdayAbbrPt[appointment.startsAt.weekday - 1]} ${fmtDayMonth(appointment.startsAt)} · ${fmtTime(appointment.startsAt)}',
                                style: mono(context, size: 13.6, weight: FontWeight.w700),
                              ),
                            ],
                          )
                        : Text('Nenhuma consulta marcada', style: muted(context, 13.6)),
                  ),
                  if (appointment != null)
                    Text('›', style: TextStyle(color: c.textMuted, fontSize: 19.2))
                  else
                    _more(context, 'Agendar avaliação', '/agenda?tipo=avaliacao', accent: true),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.x1),
        Row(
          children: [
            if (trainer.whatsappUrl != null) ...[
              Expanded(
                child: AppButton(label: 'WhatsApp', expand: true, onPressed: () => openExternal(trainer.whatsappUrl)),
              ),
              const SizedBox(width: AppSpace.x1),
            ],
            Expanded(
              child: AppButton(label: 'Calendário', expand: true, onPressed: () => context.go('/calendario')),
            ),
          ],
        ),
      ],
    );
  }
}
