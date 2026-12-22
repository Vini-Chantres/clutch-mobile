import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/season_api.dart';
import '../../api/training_api.dart';
import '../../season/season_models.dart';
import '../../season/season_session_routine.dart';
import '../../season/season_training_models.dart';
import '../../training/training_models.dart' show Exercise, RoutineInput, WorkoutPlan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/training/perf_parts.dart';
import '../plan_builder/plan_builder.dart';
import 'season_ui.dart';

/// `SeasonTrainings.razor`: aba Treinos (fase 2). Semanas, dias e sessões com estado; o personal
/// aprova a semana ou abre a sessão na gaveta para editar.
class SeasonTrainings extends StatefulWidget {
  const SeasonTrainings({super.key, required this.api, required this.season, required this.catalog, this.week, this.onWeek});

  final SeasonApi api;
  final SeasonInfo season;
  final SeasonCatalog catalog;

  /// Semana aberta, guardada no endereço pela página.
  final int? week;
  final ValueChanged<int>? onWeek;

  @override
  State<SeasonTrainings> createState() => _SeasonTrainingsState();
}

class _SeasonTrainingsState extends State<SeasonTrainings> {
  SeasonTrainingOverview? _overview;
  SeasonTrainingWeek? _week;
  String? _error;
  bool _busy = false, _copying = false;
  final _copyTo = <int>{};

  SeasonApi get _api => widget.api;
  String get _id => widget.season.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final overview = await _api.trainings(_id);
    if (!mounted) return;
    if (!overview.isSuccess) return setState(() => _error = overview.error);
    setState(() => _overview = overview.value);
    final wanted = widget.week;
    await _open(overview.value!.weeks.any((w) => w.week == wanted) ? wanted! : overview.value!.currentWeek);
  }

  Future<void> _open(int week) async {
    final result = await _api.week(_id, week);
    if (!mounted) return;
    setState(() {
      _error = result.isSuccess ? null : result.error;
      _copying = false;
      _copyTo.clear();
      if (result.isSuccess) _week = result.value;
    });
  }

  Future<void> _goWeek(int week) async {
    await _open(week);
    if (mounted && _week?.week == week) widget.onWeek?.call(week);
  }

  Future<void> _copy(String scope) async {
    final weeks = scope == 'weeks' ? (_copyTo.toList()..sort()) : null;
    await _run(() => _api.copyWeek(_id, _week!.week, scope, weeks));
    if (mounted && _error == null) setState(() => _copying = false);
  }

  /// O plano que o aluno já tinha só é arquivado com o sim do personal.
  Future<void> _decidePrevious(bool archive) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _api.decidePreviousPlan(_id, archive);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = result.error);
    setState(() => _overview = result.value);
    await _open(_week!.week);
  }

  String _modality(String id) => widget.catalog.find(id)?.name ?? id;

  Future<void> _setMode(String mode) async {
    if (_overview?.approvalMode == mode) return;
    setState(() => _busy = true);
    final result = await _api.approvalMode(_id, mode);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = result.error);
    setState(() => _overview = result.value);
    await _open(_week!.week);
  }

  Future<void> _run(Future<ApiResult<SeasonTrainingWeek>> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = result.error);
    await _saved(result.value!);
  }

  /// A gaveta e as ações devolvem a semana da sessão; recarrega a aberta e o resumo das semanas.
  Future<void> _saved(SeasonTrainingWeek saved) async {
    if (saved.week == _week?.week) {
      setState(() => _week = saved);
    } else {
      await _open(_week!.week);
    }
    final overview = await _api.trainings(_id);
    if (mounted && overview.isSuccess) setState(() => _overview = overview.value);
  }

  Future<void> _edit(SeasonTrainingSession s) async {
    final w = _week!;
    final saved = await showSideDrawer<SeasonTrainingWeek>(
      context,
      eyebrow: 'Semana ${s.week}',
      title: s.title,
      subtitle: '${_modality(s.modalityId)} · ${s.phase}',
      builder: (_) => SeasonSessionEditor(api: _api, seasonId: _id, session: s, weekStart: w.start, modalityName: _modality(s.modalityId),
          keepsModel: w.keepsModel, lastWeek: s.week >= w.weeks),
    );
    if (saved != null && mounted) await _saved(saved);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final o = _overview, w = _week;
    final muted = TextStyle(color: c.textMuted, fontSize: 13.5);
    return PerfCard(
      eyebrow: 'Treinos da temporada · gerados como rascunho',
      title: w == null
          ? const Text('Treinos')
          : Text.rich(TextSpan(children: [
              const TextSpan(text: 'Semana '),
              TextSpan(text: '${w.week} · ${seasonDay(w.start)} a ${seasonDay(w.end)}', style: monoInherit),
              TextSpan(text: ' · ${w.phaseName}'),
            ])),
      trailing: o?.canManage == true
          ? PerfSegmented<String>(
              label: 'Como aprovar',
              options: const [('week', 'Aprovo cada semana'), ('auto', 'Libera sozinho na sexta')],
              value: o!.approvalMode,
              onChanged: (v) => _busy ? null : _setMode(v),
            )
          : null,
      children: [
            if (_error != null) SeasonWarn(_error!),
            if (o?.canManage == true && w?.previousPlan != null)
              SeasonAsk(
                title: TextSpan(text: 'Arquivar o plano atual “${w!.previousPlan}”?'),
                text: 'A temporada passa a ser o treino do aluno. Arquivado, o plano fica no histórico e pode ser clonado.',
                children: [
                  AppButton.primary(label: 'Sim, arquivar', onPressed: _busy ? null : () => _decidePrevious(true)),
                  AppButton(label: 'Manter os dois', onPressed: _busy ? null : () => _decidePrevious(false)),
                ],
              ),
            for (final n in w?.notices ?? const <String>[]) seasonCallout(context, n),
            if (o == null || w == null)
              Text('Carregando os treinos…', style: muted)
            else ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: AppSpace.x1,
                  children: [for (final s in o.weeks) _weekChip(context, s, s.week == w.week, o.currentWeek)],
                ),
              ),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${w.sessions.length}', style: monoInherit.copyWith(color: c.text, fontWeight: FontWeight.w700)),
                  TextSpan(text: ' sessões · '),
                  TextSpan(text: '${w.approved}', style: monoInherit),
                  const TextSpan(text: ' aprovadas'),
                  if (o.canManage) ...[
                    const TextSpan(text: ' · '),
                    TextSpan(text: '${w.pending}', style: monoInherit),
                    const TextSpan(text: ' aguardando você'),
                    if (w.pending > 0) ...[
                      const TextSpan(text: ' · prazo '),
                      TextSpan(text: seasonDay(w.due), style: monoInherit.copyWith(color: c.text, fontWeight: FontWeight.w700)),
                    ],
                  ],
                  const TextSpan(text: ' · carga planejada '),
                  TextSpan(text: seasonNumber(w.plannedLoad.toDouble()), style: monoInherit.copyWith(color: c.text, fontWeight: FontWeight.w700)),
                  TextSpan(text: ' UA', style: monoInherit.copyWith(fontSize: 13.5 * .4 + 3)),
                ]),
                style: muted,
              ),
              if (o.canManage)
                Wrap(
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  children: [
                    if (w.keepsModel && w.week < w.weeks)
                      AppButton(
                        label: 'Copiar esta semana para…',
                        onPressed: _busy ? null : () => setState(() {
                          _copying = !_copying;
                          _copyTo.clear();
                        }),
                      ),
                    AppButton(label: 'Gerar a semana de novo', onPressed: _busy ? null : () => _run(() => _api.regenerateWeek(_id, w.week))),
                    AppButton.primary(
                      label: w.pending > 0 ? 'Aprovar ${w.pending} ${w.pending == 1 ? 'sessão' : 'sessões'}' : 'Semana aprovada',
                      onPressed: _busy || w.pending == 0 ? null : () => _run(() => _api.approveWeek(_id, w.week)),
                    ),
                  ],
                ),
              if (_copying)
                SeasonAsk(
                  title: TextSpan(children: [
                    const TextSpan(text: 'Copiar a semana '),
                    TextSpan(text: '${w.week}', style: monoInherit),
                    const TextSpan(text: ' para…'),
                  ]),
                  text: 'Cópia igual, sem progressão. Semanas aprovadas ou editadas não mudam.',
                  children: [
                    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                      AppButton(label: 'A próxima', onPressed: _busy ? null : () => _copy('next')),
                      AppButton(label: 'Até o fim da fase', onPressed: _busy ? null : () => _copy('phase')),
                    ]),
                    Text('Ou escolha as semanas:', style: TextStyle(color: c.textMuted, fontSize: 12.5)),
                    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                      for (final s in o.weeks)
                        if (s.week != w.week)
                          PerfChip(
                            label: 'S${s.week}',
                            selected: _copyTo.contains(s.week),
                            onTap: () => setState(() => _copyTo.remove(s.week) ? null : _copyTo.add(s.week)),
                          ),
                    ]),
                    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                      AppButton.primary(
                          label: 'Copiar para as escolhidas', onPressed: _busy || _copyTo.isEmpty ? null : () => _copy('weeks')),
                      AppButton(label: 'Cancelar', onPressed: () => setState(() => _copying = false)),
                    ]),
                  ],
                ),
              for (var d = 0; d < 7; d++) _day(context, w, d, o.canManage),
              Text(
                'Todas as semanas saem prontas como rascunho. Você aprova a 1ª agora; cada semana seguinte entra '
                'na sua fila na sexta anterior. Abra a sessão para trocar exercício, mudar séries, blocos e zonas, '
                'mover de dia ou adiar. O aluno só vê o que você aprovou'
                '${o.approvalMode == 'auto' ? ' ou o que liberou sozinho' : ''}. O liberado vai para o aluno: '
                'musculação no treino de hoje, endurance no calendário e no relógio. '
                '${w.keepsModel ? 'Ao editar uma sessão, você escolhe se as próximas semanas seguem a mudança. Na 1ª musculação liberada, você decide se o plano atual do aluno é arquivado.' : 'Na 1ª musculação liberada, o plano de treino atual dele é arquivado (fica no histórico).'}',
                style: TextStyle(color: c.textMuted, fontSize: 12.5),
              ),
            ],
      ],
    );
  }

  Widget _weekChip(BuildContext context, SeasonTrainingWeekSummary s, bool selected, int current) {
    final c = context.colors;
    final dot = s.total > 0 && s.pending == 0
        ? c.good
        : s.week <= current + 1 && s.pending > 0
        ? c.above
        : c.textFaint;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () => _goWeek(s.week),
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.surface2,
            border: Border.all(color: selected ? c.accent : c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(spacing: 4, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                Text('S${s.week}', style: mono(context, size: 12, weight: FontWeight.w600, color: c.text)),
              ]),
              Text(seasonDay(s.start), style: mono(context, size: 10.5, color: c.textMuted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _day(BuildContext context, SeasonTrainingWeek w, int d, bool canManage) {
    final c = context.colors;
    final sessions = w.sessions.where((s) => s.day == d).toList();
    return Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: w.raceDays.contains(d) ? Border.all(color: c.accent) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Row(children: [
            Expanded(child: Text(seasonWeekDays[d], style: mono(context, size: 12, weight: FontWeight.w600, color: c.textMuted))),
            Text(seasonDay(w.start.add(Duration(days: d))), style: mono(context, size: 12, weight: FontWeight.w600, color: c.textMuted)),
          ]),
          if (sessions.isEmpty) Text('descanso', style: TextStyle(color: c.textMuted, fontSize: 12)),
          for (final s in sessions) _session(context, s, canManage),
        ],
      ),
    );
  }

  Widget _session(BuildContext context, SeasonTrainingSession s, bool canManage) {
    final c = context.colors;
    final (fg, bg) = switch (s.status) {
      'approved' => (c.good, c.raise),
      'skipped' => (c.textMuted, c.raise),
      'auto' => (c.textMuted, c.raise),
      _ => s.moved ? (c.accentHover, c.accentSoft) : (c.above, c.raise),
    };
    return Opacity(
      opacity: s.status == 'skipped' ? .5 : 1,
      child: Semantics(
        button: canManage,
        child: GestureDetector(
          onTap: canManage ? () => _edit(s) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            padding: const EdgeInsets.all(AppSpace.x1),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Row(spacing: 6, children: [
                  swatch(modalityColor(c, s.modalityIndex), size: 8),
                  Expanded(
                    child: Text(s.title,
                        style: TextStyle(color: s.quality ? c.accentHover : c.text, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ]),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${_modality(s.modalityId)} · '),
                    TextSpan(text: seasonSummary(s.exercises, s.blocks), style: monoInherit),
                    if (s.fromWeek != null) TextSpan(text: ' · adiado da semana ${s.fromWeek}'),
                  ]),
                  style: TextStyle(color: c.textMuted, fontSize: 11.5),
                ),
                if (s.exercises?.any((e) => e.alert != null) == true)
                  Text('Exercício com aviso', style: TextStyle(color: c.above, fontSize: 11.5, fontWeight: FontWeight.w600)),
                if (s.gym && (s.exercises ?? const []).isEmpty && canManage)
                  Text('Sem exercícios: monte o treino', style: TextStyle(color: c.textMuted, fontSize: 11.5)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 1),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
                  child: Text(seasonStatusText(s), style: mono(context, size: 10, weight: FontWeight.w600, color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `SeasonSessionDrawer.razor`: dia, adiar, treino de musculação no montador da Biblioteca,
/// blocos e zona, recado, pular, voltar ao gerado, salvar rascunho ou aprovar. Fecha devolvendo a semana.
class SeasonSessionEditor extends StatefulWidget {
  const SeasonSessionEditor({
    super.key,
    required this.api,
    required this.seasonId,
    required this.session,
    required this.weekStart,
    required this.modalityName,
    this.keepsModel = false,
    this.lastWeek = false,
  });

  final SeasonApi api;
  final String seasonId;
  final SeasonTrainingSession session;

  /// Segunda da semana aberta na tela (a sessão adiada da anterior aparece nela).
  final DateTime weekStart;
  final String modalityName;

  /// A edição pode valer para as próximas semanas (temporadas das regras novas).
  final bool keepsModel;

  /// Última semana da temporada: não há próximas para aplicar.
  final bool lastWeek;

  @override
  State<SeasonSessionEditor> createState() => _SeasonSessionEditorState();
}

class _SeasonSessionEditorState extends State<SeasonSessionEditor> {
  late final SeasonTrainingSession _s = widget.session;
  late List<SeasonTrainingExercise> _exercises = [...?_s.exercises];
  late final List<SeasonBlock> _blocks = [...?_s.blocks];
  bool _blocksChanged = false;

  /// Ação à espera de "Aplicar nas próximas semanas?" (SES-10).
  String? _ask;
  int? _swapping;
  List<SeasonExerciseOption>? _options;
  late final int _offset = _s.fromWeek == null ? 0 : 7;
  late int _day = _s.day + _offset;
  late final TextEditingController _note = TextEditingController(text: _s.note);
  late RoutineInput? _routine = _s.routine;
  List<Exercise>? _catalog;
  bool _routineChanged = false, _swapNext = true, _busy = false, _loadingCatalog = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// O mesmo montador da Biblioteca, em tela cheia; volta com o rascunho ou nulo.
  Future<void> _openBuilder() async {
    setState(() => _error = null);
    if (_catalog == null) {
      setState(() => _loadingCatalog = true);
      final result = await TrainingApi(context.read<ApiClient>()).listExercises();
      if (!mounted) return;
      setState(() => _loadingCatalog = false);
      if (!result.isSuccess) return setState(() => _error = result.error);
      _catalog = result.value!;
    }
    final catalog = _catalog!;
    final plan = SeasonSessionRoutine.toPlan(_s.title, _routine, _exercises, catalog);
    final draft = await Navigator.of(context).push<PlanDraft>(MaterialPageRoute(
      builder: (_) => _SessionBuilderPage(title: _s.title, catalog: catalog, plan: plan, guide: _s.guide),
    ));
    if (draft == null || !mounted) return;
    final r = draft.toCreateRoutines().first;
    setState(() {
      _routine = RoutineInput(
        name: _s.title,
        notes: r.notes,
        studentTitle: r.studentTitle,
        coverExerciseId: r.coverExerciseId,
        exercises: r.exercises,
      );
      _exercises = SeasonSessionRoutine.summary(_routine!, catalog);
      _routineChanged = true;
    });
    // Salvou no editor: já oferece gravar, para a sessão aparecer editada na fila.
    if (widget.keepsModel) await _save(_s.status == 'approved' ? 'approve' : 'save');
  }

  bool get _quickEdit => widget.keepsModel && _routine != null && _routine!.exercises.length == _exercises.length;
  bool get _contentChanged => _s.gym ? _routineChanged : _blocksChanged;

  void _edit(RoutineInput routine, void Function() summary) => setState(() {
    _routine = routine;
    _routineChanged = true;
    summary();
  });

  void _changeSets(int i, int delta) {
    final before = _routine!.exercises[i].sets.length;
    final next = SeasonSessionRoutine.changeSets(_routine!, i, delta);
    _edit(next, () => _exercises[i] = _exercises[i].copyWith(sets: _exercises[i].sets + next.exercises[i].sets.length - before));
  }

  void _changeRir(int i, int delta) {
    final rir = (_exercises[i].rir + delta).clamp(0, 5);
    _edit(SeasonSessionRoutine.changeRir(_routine!, i, rir), () => _exercises[i] = _exercises[i].copyWith(rir: rir));
  }

  void _removeExercise(int i) => _edit(SeasonSessionRoutine.remove(_routine!, i), () {
    _exercises.removeAt(i);
    _swapping = null;
  });

  Future<void> _openSwap(int i) async {
    if (_swapping == i) return setState(() => _swapping = null);
    setState(() {
      _swapping = i;
      _options = null;
      _error = null;
    });
    final e = _exercises[i];
    final result = await widget.api.exerciseOptions(e.pattern, e.exerciseId);
    if (!mounted || _swapping != i) return;
    setState(() {
      if (result.isSuccess) {
        _options = result.value!.where((o) => o.id != e.exerciseId).toList();
      } else {
        _swapping = null;
        _error = result.error;
      }
    });
  }

  // O aviso era do exercício antigo; a API confere o novo ao salvar.
  void _swap(int i, SeasonExerciseOption option) => _edit(SeasonSessionRoutine.swap(_routine!, i, option.id), () {
    _exercises[i] = _exercises[i].copyWith(exerciseId: option.id, name: option.name, swapped: true);
    _swapping = null;
  });

  void _setBlocks(void Function() change) => setState(() {
    change();
    _blocksChanged = true;
  });

  void _duration(int i, int delta) {
    final b = _blocks[i];
    final step = b.unit == 'm'
        ? (b.duration >= 200 ? 100.0 : 25.0)
        : b.duration < 1
        ? .25
        : b.duration < 10
        ? 1.0
        : 5.0;
    _setBlocks(() => _blocks[i] = b.copyWith(duration: math.max(step, b.duration + step * delta)));
  }

  void _addBlock(bool interval) {
    if (_blocks.length >= 20) return;
    final unit = _blocks.firstOrNull?.unit ?? 'min';
    final block = interval
        ? SeasonBlock(title: 'Intervalado', count: 4, duration: unit == 'm' ? 100 : 2, zone: 'Z4', rest: '1 min', unit: unit)
        : SeasonBlock(title: 'Contínuo', duration: unit == 'm' ? 400 : 10, zone: 'Z2', unit: unit);
    _setBlocks(() => _blocks.insert(math.max(0, _blocks.length - 1), block));
  }

  Future<void> _save(String action) async {
    if (!widget.keepsModel) return _send(action, _routineChanged && _swapNext);
    if (action == 'skip' || !_contentChanged || widget.lastWeek) return _send(action, false);
    setState(() => _ask = action);
  }

  Future<void> _send(String action, bool forward) async {
    setState(() {
      _ask = null;
      _busy = true;
      _error = null;
    });
    final result = await widget.api.saveSession(widget.seasonId, {
      'key': _s.key,
      'action': action,
      'day': _day,
      // Sem treino montado, a lista segue como foi gerada (ou ajustada antes): a API não perde a edição.
      // Nas regras novas só vai o que mudou: a sessão intocada é gravada como está.
      'content': widget.keepsModel && (action == 'skip' || !_contentChanged)
          ? null
          : !_s.gym
          ? {'exercises': null, 'blocks': [for (final b in _blocks) b.toJson()]}
          : _routine != null
          ? {'exercises': null, 'blocks': null, 'routine': _routine!.toJson()}
          : {'exercises': [for (final e in _exercises) e.toRequest()], 'blocks': null},
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'applySwapsToNextWeeks': forward,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = result.error);
    Navigator.of(context).pop(result.value);
  }

  Future<void> _reset() async {
    setState(() => _busy = true);
    final result = await widget.api.resetSession(widget.seasonId, _s.key);
    if (!mounted) return;
    setState(() => _busy = false);
    // Sessão sem mudança gravada: já está como foi gerada.
    if (!result.isSuccess && (result.error ?? '').toLowerCase().contains('não encontrada')) return Navigator.of(context).pop();
    if (!result.isSuccess) return setState(() => _error = result.error);
    Navigator.of(context).pop(result.value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h4 = TextStyle(color: c.sand, fontSize: 13, fontWeight: FontWeight.w600);
    final label = TextStyle(color: c.textMuted, fontSize: 12);
    final rel = _day - _offset;
    // A gaveta já rola e já tem margem.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Dia', style: h4),
        Wrap(spacing: AppSpace.x1, children: [
          for (var d = 0; d < 7; d++)
            PerfChip(
              label: '${seasonWeekDays[d]} ${seasonDay(widget.weekStart.add(Duration(days: d)))}',
              selected: _day == d + _offset,
              onTap: () => setState(() => _day = d + _offset),
            ),
        ]),
        Wrap(spacing: AppSpace.x1, children: [
          for (final (n, text) in const [(1, 'Adiar 1 dia'), (2, 'Adiar 2 dias'), (7, 'Para a próxima semana')])
            PerfChip(label: text, selected: false, onTap: () => setState(() => _day = math.min(13, _day + n))),
        ]),
        if (rel >= 7)
          Text('Vai para ${seasonWeekDays[rel % 7]} ${seasonDay(widget.weekStart.add(Duration(days: rel)))}, na semana seguinte.', style: label),
        const SizedBox(height: AppSpace.x2),
        if (_s.gym) ...[
          Text('Exercícios', style: h4),
          const SizedBox(height: AppSpace.x1),
          if (_s.guide != null) Padding(padding: const EdgeInsets.only(bottom: AppSpace.x1), child: Text(_s.guide!, style: label)),
          if (_exercises.isEmpty) seasonCallout(context, 'Sessão sem exercícios. Monte o treino para poder aprovar.'),
          for (final (i, e) in _exercises.indexed) _exercise(context, i, e, label),
          Align(
            alignment: Alignment.centerLeft,
            child: PerfButton(
                label: _routine == null || _exercises.isEmpty
                    ? 'Montar treino'
                    : widget.keepsModel
                    ? 'Abrir no editor completo'
                    : 'Editar treino',
                 onTap: _busy || _loadingCatalog ? null : _openBuilder),
          ),
          if (_loadingCatalog) Text('Carregando o catálogo…', style: label),
          if (_routineChanged && !widget.keepsModel) ...[
            Text('Treino montado. Salve o rascunho ou aprove para gravar.', style: TextStyle(color: c.text, fontSize: 13)),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _swapNext,
              onChanged: (v) => setState(() => _swapNext = v ?? false),
              title: Text(
                'Usar as trocas de exercício (no mesmo padrão de movimento) também nas próximas semanas de ${widget.modalityName}',
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
            ),
          ],
        ] else ...[
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Blocos · total '),
            TextSpan(text: seasonSummary(null, _blocks), style: monoInherit),
          ]), style: h4),
          const SizedBox(height: AppSpace.x1),
          for (final (i, b) in _blocks.indexed) _block(context, i, b, label),
          Wrap(spacing: AppSpace.x1, children: [
            PerfChip(label: '+ Contínuo', selected: false, onTap: () => _addBlock(false)),
            PerfChip(label: '+ Intervalado', selected: false, onTap: () => _addBlock(true)),
          ]),
          Text('Zonas por esforço (RPE) até o primeiro teste da temporada; depois o app troca por ritmo ou FC.', style: label),
        ],
        const SizedBox(height: AppSpace.x2),
        AppTextField(label: 'Recado para o aluno', controller: _note, hint: 'Ex.: foco na técnica da virada hoje', maxLength: 500, maxLines: 3),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: AppSpace.x1), child: SeasonWarn(_error!)),
        const SizedBox(height: AppSpace.x2),
        if (_ask case final asked?)
          SeasonAsk(
            title: const TextSpan(text: 'Aplicar estas mudanças nas próximas semanas?'),
            text: 'As próximas seguem esta sessão, só com a progressão da fase. As que você já aprovou ou editou não mudam.',
            children: [
              AppButton.primary(label: 'Sim, a partir da próxima', onPressed: _busy ? null : () => _send(asked, true)),
              AppButton(label: 'Só nesta semana', onPressed: _busy ? null : () => _send(asked, false)),
              AppButton(label: 'Cancelar', onPressed: _busy ? null : () => setState(() => _ask = null)),
            ],
          )
        else
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton(label: 'Pular', onPressed: _busy ? null : () => _save('skip')),
          AppButton(label: 'Voltar ao gerado', onPressed: _busy ? null : _reset),
          AppButton(label: 'Salvar rascunho', onPressed: _busy ? null : () => _save('save')),
          AppButton.primary(label: 'Aprovar', onPressed: _busy || (_s.gym && _exercises.isEmpty) ? null : () => _save('approve')),
        ]),
      ],
    );
  }

  Widget _box(BuildContext context, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: AppSpace.x1),
    padding: const EdgeInsets.fromLTRB(12, AppSpace.x1, AppSpace.x1, AppSpace.x1),
    decoration: BoxDecoration(color: context.colors.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: children),
  );

  Widget _kv(String text, TextStyle style, Widget child) =>
      Row(mainAxisSize: MainAxisSize.min, spacing: AppSpace.x1, children: [Text(text, style: style), child]);

  Widget _remove(String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: SizedBox.square(
      dimension: kMinTouch,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Center(child: ExcludeSemantics(child: Text('×', style: TextStyle(color: context.colors.sand, fontSize: 18)))),
      ),
    ),
  );

  /// Resumo do exercício, com os ajustes rápidos das regras novas; o resto se edita no montador.
  Widget _exercise(BuildContext context, int i, SeasonTrainingExercise e, TextStyle label) {
    final c = context.colors;
    final kg = e.targetKg == null ? '' : ' · ${seasonNumber(e.targetKg!, 1)} kg';
    return _box(context, [
      Text(e.name, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600)),
      Text('${e.sets} × ${e.reps} · RIR ${e.rir}$kg', style: mono(context, size: 12, color: c.textMuted)),
      if (e.alert != null) SeasonWarn(e.alert!),
      if (_quickEdit) ...[
        Wrap(spacing: AppSpace.x2, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _kv('Séries', label, SeasonStepper(
            value: '${e.sets}',
            label: 'séries de ${e.name}',
            onMinus: () => _changeSets(i, -1),
            onPlus: () => _changeSets(i, 1),
          )),
          _kv('RIR', label, SeasonStepper(
            value: '${e.rir}',
            label: 'RIR em ${e.name}',
            onMinus: () => _changeRir(i, -1),
            onPlus: () => _changeRir(i, 1),
          )),
          PerfButton(label: 'Trocar', expanded: _swapping == i, onTap: () => _openSwap(i)),
          _remove('Remover ${e.name}', () => _removeExercise(i)),
        ]),
        if (_swapping == i)
          if (_options == null)
            Text('Carregando…', style: label)
          else if (_options!.isEmpty)
            Text('Sem outro exercício do mesmo padrão. Use o editor completo.', style: label)
          else
            AppSelect<SeasonExerciseOption?>(
              value: null,
              options: [(null, 'Trocar por…'), for (final o in _options!) (o, o.name)],
              onChanged: (o) => o == null ? null : _swap(i, o),
            ),
      ],
    ]);
  }

  Widget _block(BuildContext context, int i, SeasonBlock b, TextStyle label) {
    final c = context.colors;
    return _box(context, [
      Row(children: [
        Expanded(child: Text(b.title, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600))),
        Text(b.count != null ? '${b.count} × ${seasonNumber(b.duration, 2)} ${b.unit}' : '${seasonNumber(b.duration)} ${b.unit}',
            style: mono(context, size: 12, color: c.textMuted)),
      ]),
      Wrap(spacing: AppSpace.x2, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (b.count != null)
          _kv('Repetições', label, SeasonStepper(
            value: '${b.count}',
            label: 'repetições',
            onMinus: () => _setBlocks(() => _blocks[i] = b.copyWith(count: (b.count! - 1).clamp(1, 60))),
            onPlus: () => _setBlocks(() => _blocks[i] = b.copyWith(count: (b.count! + 1).clamp(1, 60))),
          )),
        _kv(b.count == null ? 'Duração' : 'Cada', label, SeasonStepper(
          value: seasonNumber(b.duration, 2),
          label: 'duração',
          onMinus: () => _duration(i, -1),
          onPlus: () => _duration(i, 1),
        )),
        _kv('Zona', label, DropdownButton<String>(
          value: seasonZones.contains(b.zone) ? b.zone : null,
          isDense: true,
          underline: const SizedBox.shrink(),
          style: mono(context, size: 13, color: c.text),
          dropdownColor: c.surface2,
          items: [for (final z in seasonZones) DropdownMenuItem(value: z, child: Text(z))],
          onChanged: (z) => _setBlocks(() => _blocks[i] = b.copyWith(zone: z)),
        )),
        if (b.rest != null) Text.rich(TextSpan(children: [const TextSpan(text: 'pausa '), TextSpan(text: b.rest, style: monoInherit)]), style: label),
        _remove('Remover bloco', () => _setBlocks(() => _blocks.removeAt(i))),
      ]),
    ]);
  }
}

/// `.ssn-stp`: − valor +, cada botão com alvo de toque cheio.
class SeasonStepper extends StatelessWidget {
  const SeasonStepper({super.key, required this.value, required this.label, required this.onMinus, required this.onPlus});

  final String value, label;
  final VoidCallback onMinus, onPlus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget btn(String text, String semantics, VoidCallback onTap) => Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox.square(
          dimension: kMinTouch - 8,
          child: Center(child: Text(text, style: mono(context, size: 16, weight: FontWeight.w600, color: c.text))),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn('−', 'Menos $label', onMinus),
        SizedBox(width: 40, child: Text(value, textAlign: TextAlign.center, style: mono(context, size: 13, weight: FontWeight.w600, color: c.text))),
        btn('+', 'Mais $label', onPlus),
      ]),
    );
  }
}

/// O montador da Biblioteca em tela cheia para a sessão (uma rotina só).
class _SessionBuilderPage extends StatelessWidget {
  const _SessionBuilderPage({required this.title, required this.catalog, required this.plan, this.guide});

  final String title;
  final List<Exercise> catalog;
  final WorkoutPlan plan;

  /// Faixas da fase (séries, repetições, RIR).
  final String? guide;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpace.x2),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: PerfButton(label: '‹ Voltar à sessão', onTap: () => Navigator.of(context).pop()),
          ),
          const SizedBox(height: AppSpace.x2),
          if (guide != null) ...[seasonCallout(context, guide!), const SizedBox(height: AppSpace.x2)],
          PlanBuilder(
            catalog: catalog,
            singleRoutine: true,
            editPlan: plan,
            title: 'Treino: $title',
            onSave: (draft) => Navigator.of(context).pop(draft),
          ),
        ],
      ),
    ),
  );
}
