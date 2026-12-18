import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/effort_levels.dart';
import '../../training/training_models.dart';
import '../../training/training_performance.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart' show unitSpan;
import '../plan_builder/builder_parts.dart' show AiBadge;
import 'students_logic.dart';

/// `StudentAlertBadges.razor`: selos vermelho/laranja, ou "Em dia".
class StudentAlertBadges extends StatelessWidget {
  const StudentAlertBadges({super.key, required this.status, this.hideWhenFine = false});

  final RosterStatus status;
  final bool hideWhenFine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget badge(String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
          decoration: BoxDecoration(
            border: Border.all(color: color),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600, height: 20 / 11.5)),
        );
    if (status.alerts.isEmpty) {
      if (hideWhenFine) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(children: [badge('Em dia', c.successText)]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [for (final a in status.alerts) badge(a.text, a.bad ? c.dangerText : c.warningText)],
      ),
    );
  }
}

/// `.badge-status`: ativo (verde) ou neutro.
class BadgeStatus extends StatelessWidget {
  const BadgeStatus(this.text, {super.key, this.accepted = false, this.pending = false});

  final String text;
  final bool accepted, pending;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = accepted
        ? (c.successBg, c.successText)
        : pending
            ? (c.warningBg, c.warningText)
            : (c.surface2, c.text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      color: bg,
      child: Text(text, style: TextStyle(color: fg, fontSize: 14)),
    );
  }
}

/// `StudentPlanHistory.razor`: planos que o profissional montou para o aluno, ativos e
/// arquivados, do mais novo ao mais antigo.
class StudentPlanHistory extends StatefulWidget {
  const StudentPlanHistory({super.key, required this.studentId});

  final String studentId;

  /// Só os do próprio profissional; `createdById` nulo (API antiga) mostra todos.
  static List<WorkoutPlanSummary> visible(List<WorkoutPlanSummary> plans, String? me) =>
      plans.where((p) => !p.isTemplate && (p.createdById == null || p.createdById == me)).toList()
        ..sort((a, b) => b.startDate.compareTo(a.startDate));

  @override
  State<StudentPlanHistory> createState() => _StudentPlanHistoryState();
}

class _StudentPlanHistoryState extends State<StudentPlanHistory> {
  List<WorkoutPlanSummary>? _plans;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudentPlanHistory old) {
    super.didUpdateWidget(old);
    if (old.studentId != widget.studentId) _load();
  }

  Future<void> _load() async {
    final result = await TrainingApi(context.read<ApiClient>()).listPlans(widget.studentId);
    if (!mounted) return;
    final me = context.read<AuthState>().currentUser?.id;
    setState(() {
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _plans = StudentPlanHistory.visible(result.value!, me);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_error != null) return AlertBox(_error!);
    final plans = _plans;
    if (plans == null) return const Skeleton(lines: 3);
    if (plans.isEmpty) return const EmptyState(compact: true, description: 'Você ainda não montou treinos para este aluno.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in plans)
          Opacity(
            opacity: p.active ? 1 : 0.75,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.x1,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(p.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                      if (p.generatedByAi) const AiBadge(),
                    ],
                  ),
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Criado em '),
                      TextSpan(text: fmtShortDate(p.startDate), style: mono(context, size: 14, color: c.textMuted)),
                      if (p.endDate case final end?) ...[
                        const TextSpan(text: ' · arquivado em '),
                        TextSpan(text: fmtShortDate(end), style: mono(context, size: 14, color: c.textMuted)),
                      ],
                    ]),
                    style: TextStyle(color: c.textMuted),
                  ),
                  // No celular: selo à esquerda e "Abrir" à direita.
                  Row(
                    children: [
                      BadgeStatus(p.active ? 'Ativo' : 'Arquivado', accepted: p.active),
                      const Spacer(),
                      ChipButton(onPressed: () => context.go('/treinos/${p.id}'), child: const Text('Abrir')),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// `StudentWorkoutHistory.razor`: treinos finalizados do aluno, 20 por página, com PSE,
/// duração, séries e carga. As médias são de todos os treinos.
class StudentWorkoutHistory extends StatefulWidget {
  const StudentWorkoutHistory({super.key, required this.studentId});

  static const pageSize = 20;

  final String studentId;

  /// "dd/MM/yy · HH:mm" do fim (ou do início); sem nenhum, "—".
  static String when(WorkoutHistoryItem item) {
    final at = item.endedAt ?? item.startedAt;
    return at == null ? '—' : '${fmtShortDate(at)} · ${fmtTime(at)}';
  }

  /// Minutos entre início e fim, arredondados; nulo sem os dois ou com fim antes do início.
  static int? minutes(WorkoutHistoryItem item) {
    final start = item.startedAt, end = item.endedAt;
    if (start == null || end == null || !end.isAfter(start)) return null;
    return (end.difference(start).inMilliseconds / 60000).round();
  }

  @override
  State<StudentWorkoutHistory> createState() => _StudentWorkoutHistoryState();
}

class _StudentWorkoutHistoryState extends State<StudentWorkoutHistory> {
  WorkoutHistoryPage? _page;
  String? _error;
  bool _loading = false;

  int get _totalPages =>
      _page == null ? 0 : (_page!.total + StudentWorkoutHistory.pageSize - 1) ~/ StudentWorkoutHistory.pageSize;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void didUpdateWidget(StudentWorkoutHistory old) {
    super.didUpdateWidget(old);
    if (old.studentId != widget.studentId) _load(1);
  }

  Future<void> _load(int page) async {
    setState(() => _loading = true);
    final result = await TrainingApi(context.read<ApiClient>())
        .getWorkoutHistory(widget.studentId, page, StudentWorkoutHistory.pageSize);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _error = null;
      _page = result.value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_error != null) return AlertBox(_error!);
    final page = _page;
    if (page == null) return const Skeleton(lines: 4);
    if (page.total == 0) return const EmptyState(compact: true, description: 'O aluno ainda não finalizou nenhum treino.');
    InlineSpan stat(String label, InlineSpan value) => TextSpan(children: [
          TextSpan(text: '$label '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Text.rich(value, style: mono(context, size: 16, color: c.text)),
          ),
        ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KpiRow(items: [
          ('Treinos', TextSpan(text: '${page.total}')),
          ('PSE média', TextSpan(text: page.averageEffort == null ? '—' : formatDecimalPt(page.averageEffort!, 1))),
          (
            'Duração média',
            page.averageMinutes == null
                ? const TextSpan(text: '—')
                : TextSpan(children: [TextSpan(text: '${page.averageMinutes}'), unitSpan(context, ' min', 18.4)]),
          ),
        ]),
        const SizedBox(height: AppSpace.x1),
        Semantics(
          container: true,
          liveRegion: _loading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.x1,
            children: [
              for (final item in page.items)
                Container(
                  padding: const EdgeInsets.all(AppSpace.x2),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpace.x1,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: AppSpace.x1,
                        children: [
                          Text(item.routineName.trim().isEmpty ? 'Treino' : item.routineName,
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                          Text(StudentWorkoutHistory.when(item), style: mono(context, size: 14, color: c.textMuted)),
                        ],
                      ),
                      Wrap(
                        spacing: AppSpace.x3,
                        runSpacing: AppSpace.x1,
                        children: [
                          Text.rich(stat('PSE', TextSpan(text: item.perceivedEffort == null ? '—' : EffortLevels.label(item.perceivedEffort!))),
                              style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                          Text.rich(
                            stat(
                              'Tempo',
                              switch (StudentWorkoutHistory.minutes(item)) {
                                final m? => TextSpan(children: [TextSpan(text: '$m'), unitSpan(context, ' min', 16)]),
                                null => const TextSpan(text: '—'),
                              },
                            ),
                            style: TextStyle(color: c.textMuted, fontSize: 12.8),
                          ),
                          Text.rich(stat('Séries', TextSpan(text: '${item.sets}')),
                              style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                          if (item.tonnage > 0)
                            Text.rich(stat('Carga', TextSpan(text: TrainingPerformance.formatTonnage(item.tonnage))),
                                style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                        ],
                      ),
                      if (item.recordedByName case final by?)
                        Text('Registrado por $by', style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (_totalPages > 1)
          NumberPager(
            label: 'Páginas dos treinos finalizados',
            page: page.page,
            pages: pageWindow(page.page, _totalPages),
            totalPages: _totalPages,
            disabled: _loading,
            onPage: _load,
          ),
      ],
    );
  }
}

/// `.mya-kpis`: três blocos com rótulo em caixa alta e o número em mono.
class KpiRow extends StatelessWidget {
  const KpiRow({super.key, required this.items});

  final List<(String, InlineSpan)> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        for (final (i, (label, value)) in items.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpace.x1),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(label.toUpperCase(),
                      style: TextStyle(color: c.textMuted, fontSize: 11.5, letterSpacing: 0.5), maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text.rich(value, style: mono(context, size: 16, weight: FontWeight.w700, color: c.text)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// `.catalog-pager`: ← números →, alvo de 44 px.
class NumberPager extends StatelessWidget {
  const NumberPager({
    super.key,
    required this.label,
    required this.page,
    required this.pages,
    required this.totalPages,
    required this.onPage,
    this.disabled = false,
  });

  final String label;
  final int page, totalPages;
  final List<int> pages;
  final ValueChanged<int> onPage;
  final bool disabled;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        label: label,
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              Semantics(
                label: 'Página anterior',
                excludeSemantics: true,
                child: ChipButton(onPressed: disabled || page <= 1 ? null : () => onPage(page - 1), child: const Text('←')),
              ),
              for (final n in pages)
                ChipButton(
                  selected: n == page,
                  onPressed: disabled ? null : () => onPage(n),
                  child: Text('$n', style: const TextStyle(fontFamily: AppFonts.mono)),
                ),
              Semantics(
                label: 'Próxima página',
                excludeSemantics: true,
                child: ChipButton(
                    onPressed: disabled || page >= totalPages ? null : () => onPage(page + 1), child: const Text('→')),
              ),
            ],
          ),
        ),
      );
}
