import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../api/api_result.dart';
import '../../api/season_api.dart';
import '../../season/season_models.dart';
import '../../season/season_training_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/training/perf_parts.dart';
import 'season_ui.dart';

/// `SeasonTrainings.razor`: aba Treinos (fase 2). Semanas, dias e sessões com estado; o personal
/// aprova a semana ou abre a sessão na gaveta para editar.
class SeasonTrainings extends StatefulWidget {
  const SeasonTrainings({super.key, required this.api, required this.season, required this.catalog});

  final SeasonApi api;
  final SeasonInfo season;
  final SeasonCatalog catalog;

  @override
  State<SeasonTrainings> createState() => _SeasonTrainingsState();
}

class _SeasonTrainingsState extends State<SeasonTrainings> {
  SeasonTrainingOverview? _overview;
  SeasonTrainingWeek? _week;
  String? _error;
  bool _busy = false;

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
    await _open(overview.value!.currentWeek);
  }

  Future<void> _open(int week) async {
    final result = await _api.week(_id, week);
    if (!mounted) return;
    setState(() {
      _error = result.isSuccess ? null : result.error;
      if (result.isSuccess) _week = result.value;
    });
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
      builder: (_) => SeasonSessionEditor(api: _api, seasonId: _id, session: s, weekStart: w.start, modalityName: _modality(s.modalityId)),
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
                    AppButton(label: 'Gerar a semana de novo', onPressed: _busy ? null : () => _run(() => _api.regenerateWeek(_id, w.week))),
                    AppButton.primary(
                      label: w.pending > 0 ? 'Aprovar ${w.pending} ${w.pending == 1 ? 'sessão' : 'sessões'}' : 'Semana aprovada',
                      onPressed: _busy || w.pending == 0 ? null : () => _run(() => _api.approveWeek(_id, w.week)),
                    ),
                  ],
                ),
              for (var d = 0; d < 7; d++) _day(context, w, d, o.canManage),
              Text(
                'Todas as semanas saem prontas como rascunho. Você aprova a 1ª agora; cada semana seguinte entra '
                'na sua fila na sexta anterior. Abra a sessão para trocar exercício, mudar séries, blocos e zonas, '
                'mover de dia ou adiar. O aluno só vê o que você aprovou'
                '${o.approvalMode == 'auto' ? ' ou o que liberou sozinho' : ''}. O liberado vai para o aluno: '
                'musculação no treino de hoje, endurance no calendário e no relógio. Na 1ª musculação liberada, '
                'o plano de treino atual dele é arquivado (fica no histórico).',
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
        onTap: () => _open(s.week),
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

/// `SeasonSessionDrawer.razor`: dia, adiar, trocar exercício (só do mesmo padrão), séries, RIR,
/// blocos e zona, recado, pular, voltar ao gerado, salvar rascunho ou aprovar. Fecha devolvendo a semana.
class SeasonSessionEditor extends StatefulWidget {
  const SeasonSessionEditor({
    super.key,
    required this.api,
    required this.seasonId,
    required this.session,
    required this.weekStart,
    required this.modalityName,
  });

  final SeasonApi api;
  final String seasonId;
  final SeasonTrainingSession session;

  /// Segunda da semana aberta na tela (a sessão adiada da anterior aparece nela).
  final DateTime weekStart;
  final String modalityName;

  @override
  State<SeasonSessionEditor> createState() => _SeasonSessionEditorState();
}

class _SeasonSessionEditorState extends State<SeasonSessionEditor> {
  late final SeasonTrainingSession _s = widget.session;
  late final List<SeasonTrainingExercise> _exercises = [...?_s.exercises];
  late final List<SeasonBlock> _blocks = [...?_s.blocks];
  late final int _offset = _s.fromWeek == null ? 0 : 7;
  late int _day = _s.day + _offset;
  late final TextEditingController _note = TextEditingController(text: _s.note);
  final Map<String, String> _swaps = {};
  List<SeasonExerciseOption>? _options;
  int? _swapAt;
  bool _swapNext = true, _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _toggleSwap(int i) async {
    setState(() {
      _swapAt = _swapAt == i ? null : i;
      _options = null;
    });
    if (_swapAt == null) return;
    final result = await widget.api.exerciseOptions(_exercises[i].pattern);
    if (mounted) setState(() => _options = result.isSuccess ? result.value : const []);
  }

  void _swap(int i, SeasonExerciseOption o) {
    final current = _exercises[i];
    // Trocar de novo (A→B→C) grava A→C: a troca parte sempre do exercício que estava na sessão.
    if (current.exerciseId case final id?) {
      final original = _swaps.entries.where((e) => e.value == id).firstOrNull?.key ?? id;
      _swaps[original] = o.id;
    }
    setState(() {
      _exercises[i] = current.copyWith(exerciseId: o.id, name: o.name, clearKg: true);
      _swapAt = null;
    });
  }

  Future<void> _add(String pattern, String name) async {
    if (_exercises.length >= 15) return;
    final options = await widget.api.exerciseOptions(pattern);
    final first = options.isSuccess ? options.value!.firstOrNull : null;
    if (!mounted) return;
    setState(() => _exercises.add(SeasonTrainingExercise(
      exerciseId: first?.id,
      name: first?.name ?? name,
      pattern: pattern,
      patternName: name,
      sets: 3,
      reps: '8–12',
      rir: 2,
    )));
  }

  void _duration(int i, int delta) {
    final b = _blocks[i];
    final step = b.unit == 'm'
        ? (b.duration >= 200 ? 100.0 : 25.0)
        : b.duration < 1
        ? .25
        : b.duration < 10
        ? 1.0
        : 5.0;
    setState(() => _blocks[i] = b.copyWith(duration: math.max(step, b.duration + step * delta)));
  }

  void _addBlock(bool interval) {
    if (_blocks.length >= 20) return;
    final unit = _blocks.firstOrNull?.unit ?? 'min';
    final block = interval
        ? SeasonBlock(title: 'Intervalado', count: 4, duration: unit == 'm' ? 100 : 2, zone: 'Z4', rest: '1 min', unit: unit)
        : SeasonBlock(title: 'Contínuo', duration: unit == 'm' ? 400 : 10, zone: 'Z2', unit: unit);
    setState(() => _blocks.insert(math.max(0, _blocks.length - 1), block));
  }

  Future<void> _save(String action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.saveSession(widget.seasonId, {
      'key': _s.key,
      'action': action,
      'day': _day,
      'content': _s.gym
          ? {'exercises': [for (final e in _exercises) e.toRequest()], 'blocks': null}
          : {'exercises': null, 'blocks': [for (final b in _blocks) b.toJson()]},
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'applySwapsToNextWeeks': _swapNext && _swaps.isNotEmpty,
      'swaps': [for (final e in _swaps.entries) {'fromExerciseId': e.key, 'toExerciseId': e.value}],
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
          for (final (i, e) in _exercises.indexed) _exercise(context, i, e, label),
          Wrap(spacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('+ exercício:', style: label),
            for (final (id, name) in seasonPatterns) PerfChip(label: name, selected: false, onTap: () => _add(id, name)),
          ]),
          if (_swaps.isNotEmpty)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _swapNext,
              onChanged: (v) => setState(() => _swapNext = v ?? false),
              title: Text('Usar as trocas também nas próximas semanas de ${widget.modalityName}', style: TextStyle(color: c.textMuted, fontSize: 13)),
            ),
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
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton(label: 'Pular', onPressed: _busy ? null : () => _save('skip')),
          AppButton(label: 'Voltar ao gerado', onPressed: _busy ? null : _reset),
          AppButton(label: 'Salvar rascunho', onPressed: _busy ? null : () => _save('save')),
          AppButton.primary(label: 'Aprovar', onPressed: _busy ? null : () => _save('approve')),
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

  Widget _exercise(BuildContext context, int i, SeasonTrainingExercise e, TextStyle label) {
    final c = context.colors;
    return _box(context, [
      Row(children: [
        Expanded(child: Text(e.name, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600))),
        PerfButton(label: 'Trocar', quiet: true, expanded: _swapAt == i, onTap: () => _toggleSwap(i)),
      ]),
      if (_swapAt == i)
        Wrap(spacing: AppSpace.x1, children: [
          if (_options == null)
            Text('Carregando…', style: label)
          else if (!_options!.any((o) => o.id != e.exerciseId))
            Text('Sem outro do mesmo padrão no catálogo', style: label)
          else
            for (final o in _options!.where((o) => o.id != e.exerciseId)) PerfChip(label: o.name, selected: false, onTap: () => _swap(i, o)),
        ]),
      Wrap(spacing: AppSpace.x2, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _kv('Séries', label, SeasonStepper(
          value: '${e.sets}',
          label: 'séries',
          onMinus: () => setState(() => _exercises[i] = e.copyWith(sets: (e.sets - 1).clamp(1, 8))),
          onPlus: () => setState(() => _exercises[i] = e.copyWith(sets: (e.sets + 1).clamp(1, 8))),
        )),
        _kv('Reps', label, Text(e.reps, style: mono(context, size: 13, weight: FontWeight.w600, color: c.text))),
        _kv('RIR', label, SeasonStepper(
          value: '${e.rir}',
          label: 'RIR',
          onMinus: () => setState(() => _exercises[i] = e.copyWith(rir: (e.rir - 1).clamp(0, 5))),
          onPlus: () => setState(() => _exercises[i] = e.copyWith(rir: (e.rir + 1).clamp(0, 5))),
        )),
        if (e.percent1Rm != null && e.targetKg != null)
          Text.rich(TextSpan(children: [
            TextSpan(text: '${e.percent1Rm} % 1RM · ${seasonNumber(e.targetKg!, 1)}'),
            TextSpan(text: ' kg', style: TextStyle(fontSize: 13 * .4 + 3, color: c.textMuted)),
          ]), style: mono(context, size: 13, color: c.text)),
        _remove('Remover ${e.name}', () => setState(() => _exercises.removeAt(i))),
      ]),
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
            onMinus: () => setState(() => _blocks[i] = b.copyWith(count: (b.count! - 1).clamp(1, 60))),
            onPlus: () => setState(() => _blocks[i] = b.copyWith(count: (b.count! + 1).clamp(1, 60))),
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
          onChanged: (z) => setState(() => _blocks[i] = b.copyWith(zone: z)),
        )),
        if (b.rest != null) Text.rich(TextSpan(children: [const TextSpan(text: 'pausa '), TextSpan(text: b.rest, style: monoInherit)]), style: label),
        _remove('Remover bloco', () => setState(() => _blocks.removeAt(i))),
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
