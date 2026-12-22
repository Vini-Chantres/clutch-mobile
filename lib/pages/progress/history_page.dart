import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/effort_levels.dart';
import '../../training/training_models.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/exercise_instructions.dart';
import '../../widgets/training/training_kind_tabs.dart';
import '../endurance/endurance_activities_tab.dart';
import '../system_pages.dart';
import 'progress_widgets.dart';

/// `History.razor`: `/historico` (o próprio), `/alunos/:ownerId/historico` e
/// `/pacientes/:ownerId/historico`. Fora do menu; a porta é "Meus treinos".
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, this.ownerId, this.patient = false, this.endurance = false});

  final String? ownerId;

  /// Veio por `/pacientes/...` (o voltar leva à ficha do paciente).
  final bool patient;

  /// Aba Endurance (`?tipo=endurance`): na URL para o "voltar" da atividade cair nela.
  final bool endurance;

  String get _back => ownerId == null
      ? '/treinos'
      : patient
          ? '/pacientes/$ownerId/treinos'
          : studentSheet(ownerId!, 'historico');

  @override
  Widget build(BuildContext context) => ListView(
    padding: pagePadding,
    children: [
      BackChip('← Voltar', _back),
      const SizedBox(height: AppSpace.x2),
      const PageTitle('Histórico de treinos'),
      const SizedBox(height: AppSpace.x2),
      TrainingKindTabs(
        endurance: endurance,
        enduranceChanged: (v) {
          final path = GoRouterState.of(context).uri.path;
          context.go(v ? '$path?tipo=endurance' : path);
        },
      ),
      const SizedBox(height: AppSpace.x2),
      if (endurance)
        EnduranceActivitiesTab(key: ValueKey('e$ownerId'), ownerId: ownerId, allowUpload: false)
      else
        SessionHistory(key: ValueKey(ownerId), showHeading: false, ownerId: ownerId),
    ],
  );
}

/// `SessionHistory.razor`: sessões concluídas (50 por página), detalhe só ao abrir.
class SessionHistory extends StatefulWidget {
  const SessionHistory({super.key, this.showHeading = true, this.ownerId});

  final bool showHeading;

  /// Nulo = as do próprio usuário.
  final String? ownerId;

  static const pageSize = 50;

  static String formatWhen(WorkoutSessionSummary s) {
    final started = s.startedAt;
    if (started == null) return '';
    final when = '${fmtShortDate(started)} ${fmtTime(started)}';
    if (s.endedAt == null) return when;
    return '$when · ${s.endedAt!.difference(started).inMinutes} min';
  }

  static String statusLabel(String status) => switch (status) {
    'completed' => 'Concluído',
    'inprogress' => 'Em andamento',
    'canceled' => 'Cancelado',
    _ => status,
  };

  static String? statusKind(String status) => switch (status) {
    'completed' => 'accepted',
    'inprogress' => 'pending',
    'canceled' => 'rejected',
    _ => null,
  };

  /// O exercício da sessão no catálogo: pelo id, senão pelo nome (ou nome original).
  static Exercise? fromCatalog(List<Exercise> catalog, SessionExerciseView ex) {
    for (final item in catalog) {
      if (item.id == ex.exerciseId) return item;
    }
    final name = ex.exerciseName.toLowerCase();
    for (final item in catalog) {
      if (item.name.toLowerCase() == name || item.originalName?.toLowerCase() == name) return item;
    }
    return null;
  }

  @override
  State<SessionHistory> createState() => _SessionHistoryState();
}

class _SessionHistoryState extends State<SessionHistory> {
  late final _api = TrainingApi(context.read<ApiClient>());
  List<WorkoutSessionSummary>? _sessions;
  String? _openId;
  WorkoutSession? _detail;
  List<Exercise> _catalog = const [];
  String? _error;
  bool _loading = false, _loadingMore = false, _hasMore = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _sessions = null;
      _openId = null;
      _detail = null;
      _error = null;
      _page = 1;
      _hasMore = false;
    });
    final result = await _api.listSessions(widget.ownerId, page: 1, pageSize: SessionHistory.pageSize);
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _sessions = result.value;
      } else {
        _error = result.error;
      }
      _hasMore = result.isSuccess && result.value!.length == SessionHistory.pageSize;
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _loadingMore) return;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    final next = _page + 1;
    final result = await _api.listSessions(widget.ownerId, page: next, pageSize: SessionHistory.pageSize);
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _sessions = [...?_sessions, ...result.value!];
        _page = next;
        _hasMore = result.value!.length == SessionHistory.pageSize;
      } else {
        _error = result.error;
      }
      _loadingMore = false;
    });
  }

  // O detalhe só é buscado ao abrir: carregar as séries de todas seria trabalho jogado fora.
  Future<void> _toggle(String id) async {
    if (_openId == id) {
      setState(() {
        _openId = null;
        _detail = null;
      });
      return;
    }
    setState(() {
      _openId = id;
      _detail = null;
    });
    final detailF = _api.getSession(id);
    final catalogF = _catalog.isEmpty ? _api.listExercises() : null;
    final result = await detailF;
    final catalog = catalogF == null ? null : await catalogF;
    if (!mounted || _openId != id) return;
    setState(() {
      if (result.isSuccess) {
        _detail = result.value;
      } else {
        _error = result.error;
      }
      if (catalog?.isSuccess == true) _catalog = catalog!.value!;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessions = _sessions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeading) ...[const SectionHeading('Histórico'), const SizedBox(height: 12)],
        if (_error != null) ...[
          AlertBox.rich(TextSpan(text: _error)),
          if (sessions == null)
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(onPressed: _load, child: const Text('Tentar novamente')),
            ),
          const SizedBox(height: AppSpace.x1),
        ],
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (sessions != null && sessions.isEmpty)
          const EmptyState(compact: true, iconName: 'activity', description: 'Nenhuma sessão concluída ainda.')
        else if (sessions != null) ...[
          for (final s in sessions) ...[_row(context, s), if (_openId == s.id) _detailBox(context)],
          if (_hasMore)
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Carregando...' : 'Carregar mais'),
              ),
            ),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, WorkoutSessionSummary s) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.x2,
        runSpacing: 4,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                s.routineName,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
              ),
              StatusPill(SessionHistory.statusLabel(s.status), kind: SessionHistory.statusKind(s.status)),
              Text(SessionHistory.formatWhen(s), style: mono(context, size: 14, color: c.textMuted)),
              if (s.recordedByName != null) Text('registrado por ${s.recordedByName}', style: mutedStyle(context)),
            ],
          ),
          ChipButton(onPressed: () => _toggle(s.id), child: Text(_openId == s.id ? 'Fechar' : 'Detalhes')),
        ],
      ),
    );
  }

  Widget _detailBox(BuildContext context) {
    final c = context.colors;
    final d = _detail;
    return Container(
      color: c.surface2,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
      child: d == null
          ? const Skeleton(lines: 2)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (d.perceivedEffort != null || (d.observation ?? '').trim().isNotEmpty) _feedback(context, d),
                for (final ex in d.exercises) _exercise(context, ex),
              ],
            ),
    );
  }

  /// `.workout-feedback-summary`.
  Widget _feedback(BuildContext context, WorkoutSession d) {
    final c = context.colors;
    final bold = TextStyle(color: c.text, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.x1,
        children: [
          if (d.perceivedEffort != null)
            Wrap(
              spacing: AppSpace.x2,
              children: [
                Text('Percepção de esforço', style: bold),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${d.perceivedEffort}',
                        style: mono(context, color: c.text),
                      ),
                      TextSpan(
                        text: '/10',
                        style: mono(context, size: 6.4, color: c.textMuted),
                      ),
                      TextSpan(text: ' · ${EffortLevels.name(d.perceivedEffort!)}', style: TextStyle(color: c.text)),
                    ],
                  ),
                ),
              ],
            ),
          if ((d.observation ?? '').trim().isNotEmpty) ...[
            Text('Observações', style: bold),
            Text(d.observation!, style: TextStyle(color: c.text)),
          ],
        ],
      ),
    );
  }

  Widget _exercise(BuildContext context, SessionExerciseView ex) {
    final c = context.colors;
    final item = SessionHistory.fromCatalog(_catalog, ex);
    final hasWeight = ExerciseTracking.hasWeight(ex.trackingType);
    final hasReps = ExerciseTracking.hasReps(ex.trackingType);
    final hasDuration = ExerciseTracking.hasDuration(ex.trackingType);
    final hasSpeed = ExerciseTracking.hasSpeed(ex.trackingType);
    final hasDistance = ExerciseTracking.hasDistance(ex.trackingType);
    String fmt(double? v) => v == null ? '—' : formatDecimalPt(v, 1);

    final empty = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Center(child: AppIcon('activity', size: 24, color: c.textMuted)),
    );
    final Widget media = item != null && item.temInstrucoes
        ? Semantics(
            button: true,
            label: 'Ver vídeo e instruções de ${ex.exerciseName}',
            child: GestureDetector(
              onTap: () => showExerciseInstructions(context, item),
              child: item.capa == null
                  ? empty
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Image.network(
                        item.capa!,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => empty,
                      ),
                    ),
            ),
          )
        : Semantics(image: true, label: 'Imagem padrão de ${ex.exerciseName}', child: empty);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              media,
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ex.exerciseName,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (ex.performedSets.isEmpty)
            Text('Sem séries registradas', style: mutedStyle(context))
          else
            ScrollTable(
              headers: [
                'Série',
                if (hasWeight) 'Carga',
                if (hasReps) 'Reps',
                if (hasDuration) 'Tempo',
                if (hasSpeed) 'Velocidade',
                if (hasDistance) 'Distância',
                'RPE',
                'Falha',
                'OK',
              ],
              rows: [
                for (final ps in ex.performedSets)
                  [
                    cellText(context, '${ps.setNumber}'),
                    if (hasWeight) cellText(context, fmt(ps.usedWeight)),
                    if (hasReps) cellText(context, ps.performedReps?.toString() ?? '—'),
                    if (hasDuration)
                      cellText(
                        context,
                        ps.executionTimeSeconds == null ? '—' : TrainingFormat.duration(ps.executionTimeSeconds!),
                      ),
                    if (hasSpeed) cellText(context, ps.speed == null ? '—' : '${formatDecimalPt(ps.speed!, 1)} km/h'),
                    if (hasDistance) cellText(context, ps.distanceMeters == null ? '—' : '${ps.distanceMeters} m'),
                    cellText(context, fmt(ps.rpe)),
                    cellText(context, ps.wentToFailure ? 'sim' : '—', isMono: false),
                    ps.completed
                        ? Semantics(
                            label: 'Concluída',
                            child: AppIcon('check', size: 20, color: c.text),
                          )
                        : cellText(context, '—', isMono: false),
                  ],
              ],
            ),
        ],
      ),
    );
  }
}
