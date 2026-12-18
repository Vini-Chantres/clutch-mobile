import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/active_workout_state.dart';
import '../../training/circuit_layout.dart';
import '../../training/session_circuits.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../training/workout_draft.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/exercise_instructions.dart';
import '../../widgets/training/exercise_picker.dart';
import '../../widgets/training/plate_art.dart';
import '../../widgets/training/set_method_help.dart';
import '../profile/settings_page.dart' show kRestAlertMutedKey;
import 'active_workout_bar.dart' show WorkoutObservationField;
import 'forge_dialog.dart';
import 'train_controller.dart';
import 'train_parts.dart';
import 'workout_share_sheet.dart';

/// `Train.razor` (`/treinar/:routineId`): a execução do treino. A regra mora no
/// [TrainController]; aqui só a tela, celular primeiro (cabeçalho fixo, bloco atual,
/// recado antes e lista de blocos depois).
class TrainPage extends StatefulWidget {
  const TrainPage({super.key, required this.routineId, this.api});

  final String routineId;

  /// Só para teste; na tela vem do [ApiClient] do app.
  final TrainingApi? api;

  @override
  State<TrainPage> createState() => _TrainPageState();
}

/// Modais desenhados dentro da página (o `.modal-backdrop` do APP): seguem as flags do
/// controller e fecham com o voltar do Android sem sair do treino.
enum _Modal { none, circuit, remove, finish, rest, feedback }

class _TrainPageState extends State<TrainPage> {
  late final TrainController _c;
  final _observation = TextEditingController();
  final _scroll = ScrollController();
  final _blocksKey = GlobalKey();
  final _exKeys = <String, GlobalKey>{};
  SharedPreferences? _prefs;
  String? _methodFor;
  DraftExercise? _circuitAnchor, _confirmRemove;
  bool _forgeShown = false;

  @override
  void initState() {
    super.initState();
    _c = TrainController(
      routineId: widget.routineId,
      api: widget.api ?? TrainingApi(context.read<ApiClient>()),
      workout: context.read<ActiveWorkoutState>(),
      restNotifier: context.read<RestNotifier>(),
      haptics: context.read<HapticAlert>(),
      confirm: (title, message, {confirm = 'Confirmar', cancel = 'Cancelar'}) => mounted
          ? askConfirmation(context, title: title, message: message, confirmLabel: confirm, cancelLabel: cancel)
          : Future.value(false),
      navigate: (location) {
        if (mounted) context.go(location);
      },
      currentUserId: context.read<AuthState>().currentUser?.id,
      muted: false,
      beep: () => SystemSound.play(SystemSoundType.alert),
      onMutedChanged: (m) => _prefs?.setString(kRestAlertMutedKey, m ? 'true' : 'false'),
    )..addListener(_changed);
    // O silenciar é do aparelho, não da conta (o localStorage do APP).
    SharedPreferences.getInstance().then((p) {
      _prefs = p;
      if (mounted) {
        _c.muted = p.getString(kRestAlertMutedKey) == 'true';
        setState(() {});
      }
    });
    _c.load();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final target = _c.scrollToExercise;
    if (target != null) {
      _c.scrollToExercise = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureVisible(_exKeys[target]));
    }
    if (_c.finished && _c.newAchievements.isNotEmpty && !_forgeShown) {
      _forgeShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showForge(context, _c.newAchievements);
      });
    }
  }

  void _ensureVisible(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: AppMotion.of(context, AppMotion.base), curve: AppMotion.standard);
    }
  }

  @override
  void dispose() {
    _c
      ..removeListener(_changed)
      ..dispose();
    _observation.dispose();
    _scroll.dispose();
    super.dispose();
  }

  _Modal get _modal => _c.showFeedbackPrompt
      ? _Modal.feedback
      : _c.showRestPrompt
      ? _Modal.rest
      : _c.showFinishPrompt
      ? _Modal.finish
      : _confirmRemove != null
      ? _Modal.remove
      : _circuitAnchor != null
      ? _Modal.circuit
      : _Modal.none;

  void _closeModal() {
    if (_c.busy) return;
    _circuitAnchor = _confirmRemove = null;
    if (_c.showFinishPrompt || _c.showRestPrompt || _c.showFeedbackPrompt) {
      _c.closePrompts();
    } else {
      setState(() {});
    }
  }

  Future<void> _openPicker([DraftExercise? swap]) async {
    final current = swap == null ? null : _c.catalogOf(swap);
    final recorded = swap == null ? 0 : TrainController.recordedCount(swap);
    final chosen = await showExercisePicker(
      context,
      catalog: _c.catalog,
      current: current,
      child: swap == null ? null : _SwapNote(name: swap.exerciseName, recorded: recorded),
    );
    if (chosen != null) await _c.chooseExercise(chosen, swapTarget: swap);
  }

  Future<void> _share() async {
    await showWorkoutShareSheet(context, _shareData());
    // Fechar o compartilhar encerra o fluxo na tela inicial.
    if (mounted) context.go('/inicio');
  }

  ShareData _shareData() {
    final d = _c.draft!;
    final me = context.read<AuthState>().currentUser;
    final mine = d.ownerId == null || d.ownerId == me?.id;
    return ShareData(
      date: fmtDate(DateTime.now()),
      routine: d.routineName,
      student: mine ? me?.username ?? '' : '',
      duration: _c.clock,
      volume: '${formatN0(_c.tonnage)} kg',
      sets: '${_c.workSetCount}',
      equivalence: TrainController.equivalence(_c.tonnage),
      groups: _c.shareGroups(),
      records: [for (final r in _c.records()) (r.name, r.text)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final modal = _modal;
    final d = _c.draft;
    Widget body;
    if (_c.readOnlyBlocked) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpace.x2),
        children: [
          AppCard(
            child: EmptyState(
              title: 'Treino somente para leitura',
              description: 'Este treino pertence a um paciente e não pode ser executado por você.',
              action: ChipButton(onPressed: () => context.go('/treinos'), child: const Text('Voltar aos meus treinos')),
            ),
          ),
        ],
      );
    } else if (_c.blockedByOtherWorkout case final other?) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpace.x2),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Treino em andamento',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: c.text),
                ),
                const SizedBox(height: AppSpace.x1),
                Text.rich(
                  TextSpan(
                    style: TextStyle(color: c.textMuted),
                    children: [
                      const TextSpan(text: 'Você já está treinando '),
                      TextSpan(
                        text: other.routineName,
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                      ),
                      const TextSpan(text: '. Conclua ou descarte esse treino antes de começar outro.'),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.x2),
                AppButton.primary(
                  label: 'Voltar ao treino',
                  expand: true,
                  onPressed: () => context.go('/treinar/${other.routineId}'),
                ),
                const SizedBox(height: AppSpace.x1),
                AppButton(label: 'Meus treinos', expand: true, onPressed: () => context.go('/treinos')),
              ],
            ),
          ),
        ],
      );
    } else if (d == null) {
      body = ListView(
        padding: const EdgeInsets.all(AppSpace.x2),
        children: [if (_c.error != null) AlertBox(_c.error!), const Skeleton(lines: 4)],
      );
    } else {
      body = _workout(d);
    }

    final remaining = _c.restRemaining();
    return PopScope(
      // Voltar com um modal aberto só fecha o modal; sem modal, sai da tela e o
      // rascunho continua no aparelho (a barra de treino em andamento o traz de volta).
      canPop: modal == _Modal.none,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeModal();
      },
      child: Stack(
        children: [
          Positioned.fill(child: body),
          if (remaining != null && d != null)
            Positioned(left: AppSpace.x2, right: AppSpace.x2, bottom: AppSpace.x2, child: _restTimer(remaining)),
          if (modal != _Modal.none && d != null) Positioned.fill(child: _modalLayer(modal, d)),
        ],
      ),
    );
  }

  // ---------- Treino ----------

  Widget _workout(WorkoutDraft d) {
    final blocks = _c.blocks();
    final current = _c.currentBlock(blocks);
    final notes = _c.routineNoteLines;
    final pad = EdgeInsets.fromLTRB(
      AppSpace.x2,
      AppSpace.x2,
      AppSpace.x2,
      // Espaço para o descanso flutuante não cobrir os botões do fim.
      _c.activeRest != null ? 160 : AppSpace.x4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(d, blocks, current),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: pad,
            children: [
              if (_c.error != null && !_c.showFeedbackPrompt) ...[
                AlertBox(_c.error!),
                const SizedBox(height: AppSpace.x2),
              ],
              if (_c.finished) ...[
                _overview(),
                const SizedBox(height: AppSpace.x2),
                _doneList(),
                const SizedBox(height: AppSpace.x2),
              ],
              if (!_c.finished && notes.isNotEmpty) ...[
                _Collapsible(
                  title: 'Recado do personal',
                  initiallyOpen: d.recordedSetCount == 0,
                  card: true,
                  child: _bullets(notes),
                ),
                const SizedBox(height: AppSpace.x2),
              ],
              if (!_c.finished && current != null) ...[_block(blocks, current), const SizedBox(height: AppSpace.x2)],
              if (!_c.finished) ...[
                AppButton(label: 'Adicionar exercício', expand: true, onPressed: _c.busy ? null : () => _openPicker()),
                const SizedBox(height: AppSpace.x2),
                // "Concluir treino" fica só aqui, no fim da tela.
                if (!_c.showFinishPrompt) ...[
                  AppButton.primary(label: 'Concluir treino', expand: true, onPressed: _c.busy ? null : _c.tryComplete),
                  const SizedBox(height: AppSpace.x1),
                ],
                AppButton.danger(label: 'Descartar treino', expand: true, onPressed: _c.busy ? null : _c.discard),
                if (blocks.length > 1) ...[const SizedBox(height: AppSpace.x2), _blockList(blocks, current)],
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// `.tr-head`: treino, bloco atual, relógio e progresso; fica parado no topo.
  Widget _header(WorkoutDraft d, List<TrainBlock> blocks, TrainBlock? current) {
    final c = context.colors;
    final subtitle = _c.finished
        ? 'Treino concluído'
        : current == null
        ? ''
        : _c.blockSubtitle(current);
    final small = TextStyle(fontSize: 12, color: c.textMuted);
    return Semantics(
      container: true,
      label: 'Andamento do treino',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
        decoration: BoxDecoration(
          color: c.bg,
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          d.routineName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16.8, fontWeight: FontWeight.w800, color: c.text, height: 1.25),
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.x2),
                Semantics(
                  label: 'Duração do treino',
                  liveRegion: false,
                  child: Text(_c.clock, style: mono(context, size: 21.6, weight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.x1),
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < blocks.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(child: _Bar(value: TrainController.pct(blocks[i].recorded, blocks[i].total))),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text.rich(
                  TextSpan(
                    style: small,
                    children: [
                      const TextSpan(text: 'Séries '),
                      TextSpan(
                        text: '${d.recordedSetCount}/${_c.totalSets}',
                        style: mono(context, size: 12, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Text.rich(
                  TextSpan(
                    style: small,
                    children: [
                      const TextSpan(text: 'Volume '),
                      TextSpan(
                        text: formatDecimalPt(d.totalVolume),
                        style: mono(context, size: 12, weight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: 'kg',
                        style: mono(context, size: 12 * .4, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// `.tr-block`: o bloco atual (exercício sozinho ou circuito).
  Widget _block(List<TrainBlock> blocks, TrainBlock block) {
    final c = context.colors;
    final slot = block.slot;
    final others = blocks.any((b) => !b.done && !identical(b, block));
    final eyebrow = '${block.done ? 'Concluído' : 'Agora'}${slot == null ? '' : ' · ${_c.roundText(slot)}'}';
    final children = <Widget>[
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.start,
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrainEyebrow(eyebrow),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                child: Text(
                  _c.blockTitle(block),
                  style: TextStyle(fontSize: 19.2, fontWeight: FontWeight.w800, color: c.text),
                ),
              ),
            ],
          ),
          if (others) ChipButton(onPressed: () => _ensureVisible(_blocksKey), child: const Text('Fazer outro agora')),
        ],
      ),
      if (slot != null) ..._circuitHead(block, slot),
    ];
    for (var i = 0; i < block.items.length; i++) {
      final (ex, exSlot) = block.items[i];
      if (i > 0) children.add(Divider(height: AppSpace.x3, thickness: 1, color: c.border));
      children.add(_exercise(ex, exSlot));
    }
    return Semantics(
      container: true,
      label: _c.blockTitle(block),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.accent),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }

  List<Widget> _circuitHead(TrainBlock block, CircuitSlot slot) {
    final c = context.colors;
    final done = _c.completedRounds(slot.circuitId);
    final combination = _c.combinationOf(block);
    return [
      const SizedBox(height: AppSpace.x1),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(slot.roundsText, style: TextStyle(fontSize: 13.6, color: c.textMuted)),
          ),
          Text(
            'volta ${done + 1 > slot.rounds ? slot.rounds : done + 1}/${slot.rounds}',
            style: mono(context, size: 13.6),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.x1),
      Semantics(
        label: '$done de ${slot.rounds} voltas concluídas',
        excludeSemantics: true,
        child: Row(
          children: [
            for (var r = 1; r <= slot.rounds; r++) ...[
              if (r > 1) const SizedBox(width: 4),
              Expanded(child: _Bar(value: r <= done ? 1 : 0, height: 6)),
            ],
          ],
        ),
      ),
      if (combination != null) ...[
        const SizedBox(height: AppSpace.x1),
        _methodLine(combination.label, TrainingMethods.explain(combination.key), combination.studentText),
        const SizedBox(height: AppSpace.x1),
      ],
    ];
  }

  Widget _methodLine(String label, String? description, String text) {
    final c = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        SetMethodHelp(label: label, description: description, howTo: text, alignStart: true),
        Text(text, style: TextStyle(fontSize: 13.6, color: c.textMuted)),
      ],
    );
  }

  Widget _exercise(DraftExercise ex, CircuitSlot? slot) {
    final c = context.colors;
    final catalog = _c.catalogOf(ex);
    final isCircuitNow = slot != null && _c.isNextInCircuit(slot, ex);
    final step = _c.loadStep(ex);
    final hasWeight = ExerciseTracking.hasWeight(ex.trackingType) && step > 0;
    final hasReps = ExerciseTracking.hasReps(ex.trackingType);
    final hasDuration = ExerciseTracking.hasDuration(ex.trackingType);
    final hasSpeed = ExerciseTracking.hasSpeed(ex.trackingType);
    final hasSetMethod = ExerciseTracking.hasSetMethod(ex.trackingType);
    final firstPending = ex.sets.where((s) => !s.recorded).firstOrNull;
    final exerciseMethod = TrainingMethods.exerciseMethod(ex.exerciseMethod);
    final subtitle = _c.exerciseSubtitle(ex);

    final thumbEmpty = Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: AppIcon('activity', size: 24, color: c.textMuted),
    );
    final capa = catalog?.capa;
    final thumb = catalog != null && catalog.temInstrucoes
        ? Semantics(
            button: true,
            label: 'Ver vídeo e instruções de ${ex.exerciseName}',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => showExerciseInstructions(context, catalog),
              child: capa == null
                  ? thumbEmpty
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: Image.network(
                        capa,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => thumbEmpty,
                      ),
                    ),
            ),
          )
        : Semantics(label: 'Imagem padrão de ${ex.exerciseName}', excludeSemantics: true, child: thumbEmpty);

    final head = Row(
      children: [
        thumb,
        const SizedBox(width: AppSpace.x2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Exercício sozinho: o nome já é o título do bloco.
              if (slot != null)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${slot.label} ',
                        style: mono(context, size: 15, color: c.accent, weight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: ex.exerciseName,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.text),
                      ),
                    ],
                  ),
                ),
              if (subtitle.isNotEmpty) Text(subtitle, style: TextStyle(fontSize: 12, color: c.textMuted)),
              if (isCircuitNow || ex.isAdHoc)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Wrap(
                    spacing: 4,
                    children: [if (isCircuitNow) const _Tag('Agora'), if (ex.isAdHoc) const _Tag('Adicionado')],
                  ),
                ),
            ],
          ),
        ),
        if (!_c.finished) _menu(ex, hasSetMethod),
      ],
    );

    final children = <Widget>[
      head,
      if (_methodFor == ex.localId && !_c.finished)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.x1,
            children: [
              Text('Método do exercício', style: TextStyle(fontSize: 13.6, color: c.textMuted)),
              _PillSelect(
                label: 'Método do exercício',
                value: ex.exerciseMethod ?? 'retas',
                options: [for (final m in TrainingMethods.exerciseMethods) (m.key, m.label)],
                onChanged: (v) => _c.setExerciseMethod(ex, v),
              ),
            ],
          ),
        ),
      if (exerciseMethod != null && exerciseMethod.key != 'retas')
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: _methodLine(
            exerciseMethod.label,
            TrainingMethods.explain(exerciseMethod.key),
            exerciseMethod.studentText,
          ),
        ),
      if ((ex.notes ?? '').trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          // Aberta na 1ª série; depois fecha sozinha para devolver espaço às séries.
          child: _Collapsible(
            key: ValueKey('note-${ex.localId}-${ex.sets.any((s) => s.recorded)}'),
            title: 'Observação do personal',
            initiallyOpen: !ex.sets.any((s) => s.recorded),
            child: Text(ex.notes!, style: TextStyle(fontSize: 13.6, color: c.textMuted)),
          ),
        ),
    ];

    if (ex.skipped) {
      children.add(
        Container(
          margin: const EdgeInsets.only(top: AppSpace.x1),
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Row(
            children: [
              Expanded(
                child: Text('Pulado hoje · o personal vai ver', style: TextStyle(fontSize: 13.6, color: c.textMuted)),
              ),
              if (!_c.finished) ChipButton(onPressed: () => _c.toggleSkip(ex), child: const Text('Desfazer')),
            ],
          ),
        ),
      );
    } else {
      if (ex.original case final original?) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 12.8, color: c.textMuted),
                children: [
                  const TextSpan(text: 'Trocado hoje · no plano: '),
                  TextSpan(
                    text: original.exerciseName,
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      children.add(const SizedBox(height: AppSpace.x2));
      for (var i = 0; i < ex.sets.length; i++) {
        final set = ex.sets[i];
        if (_c.finished && !set.recorded) continue;
        children
          ..add(
            _setRow(
              ex,
              set,
              i + 1,
              isCurrent: !_c.finished && identical(set, firstPending),
              hasWeight: hasWeight,
              hasReps: hasReps,
              hasDuration: hasDuration,
              hasSpeed: hasSpeed,
              hasSetMethod: hasSetMethod,
              step: step,
            ),
          )
          ..add(const SizedBox(height: AppSpace.x1));
      }
      if (!_c.finished) {
        children.add(
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(onPressed: _c.busy ? null : () => _c.addRow(ex), child: const Text('+ Adicionar série')),
          ),
        );
        if (slot == null || slot.isLast) children.add(_restEditor(ex, slot));
      }
    }
    if (slot != null && !slot.isLast) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: Row(
            children: [
              AppIcon('arrow-down', size: 20, color: c.textMuted),
              const SizedBox(width: AppSpace.x1),
              Text('sem descanso · vá para o próximo', style: TextStyle(fontSize: 12, color: c.textMuted)),
            ],
          ),
        ),
      );
    }

    final key = _exKeys.putIfAbsent(ex.localId, GlobalKey.new);
    final content = Column(key: key, crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    // No circuito, o exercício da vez ganha a barra lateral.
    return isCircuitNow
        ? Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.accent, width: 3)),
            ),
            child: content,
          )
        : content;
  }

  /// As ações do exercício ficam num menu: dois "excluir" soltos na mesma linha seriam
  /// lidos como a mesma coisa. Aqui o rótulo diz o que apaga.
  Widget _menu(DraftExercise ex, bool hasSetMethod) {
    final c = context.colors;
    final canSkip = ex.routineExerciseId != null || ex.original != null;
    final items = <(String, String, bool)>[
      ('swap', 'Trocar exercício', false),
      if (ex.original != null) ('revert', 'Voltar para o original', false),
      if (hasSetMethod) ('method', 'Mudar método', false),
      if (canSkip) ('skip', ex.skipped ? 'Fazer hoje' : 'Pular hoje', false),
      ('circuit', ex.circuitId == null ? 'Criar circuito' : 'Adicionar exercício ao circuito', false),
      if (ex.circuitId != null) ('undo', 'Desfazer circuito', false),
      ('remove', 'Excluir exercício', true),
    ];
    return PopupMenuButton<String>(
      enabled: !_c.busy,
      tooltip: 'Ações do exercício',
      icon: AppIcon('more-vert', size: 20, color: c.text),
      color: c.modalSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: c.border),
      ),
      itemBuilder: (_) => [
        for (final (value, text, destructive) in items)
          PopupMenuItem(
            value: value,
            height: kMinTouch,
            child: Text(text, style: TextStyle(color: destructive ? c.dangerText : c.text)),
          ),
      ],
      onSelected: (value) => switch (value) {
        'swap' => _openPicker(ex),
        'revert' => _c.revertSwap(ex),
        'method' => setState(() => _methodFor = _methodFor == ex.localId ? null : ex.localId),
        'skip' => _c.toggleSkip(ex),
        'circuit' => setState(() => _circuitAnchor = ex),
        'undo' => _c.undoCircuit(ex),
        _ => setState(() => _confirmRemove = ex),
      },
    );
  }

  Widget _setRow(
    DraftExercise ex,
    DraftSet set,
    int number, {
    required bool isCurrent,
    required bool hasWeight,
    required bool hasReps,
    required bool hasDuration,
    required bool hasSpeed,
    required bool hasSetMethod,
    required double step,
  }) {
    final c = context.colors;
    final prescription = _c.plannedFor(ex, number);
    final method = hasSetMethod ? TrainingMethods.setMethod(set.setType) : null;
    final editing = !set.recorded && !_c.finished;
    final record = _c.recordSets[set];

    final headChildren = <Widget>[
      Text(
        isCurrent ? 'SÉRIE $number DE ${ex.sets.length}' : 'S$number',
        style: mono(
          context,
          size: 12,
          weight: FontWeight.w700,
          color: isCurrent ? c.accent : c.textMuted,
        ).copyWith(letterSpacing: isCurrent ? .72 : 0),
      ),
      if (isCurrent && hasSetMethod) ...[
        // O plano sugere; o aluno pode trocar o método desta série.
        _PillSelect(
          label: 'Método da série $number',
          value: set.setType,
          options: [for (final m in TrainingMethods.setMethods) (m.key, m.label)],
          onChanged: (v) => _c.setSetMethod(set, v),
        ),
        if (method != null && method.key != 'normal') SetMethodHelp(value: method.key),
      ] else if (method != null && method.key != 'normal') ...[
        _Badge(method.key == 'warmup' ? 'Aquecimento · não conta' : method.label, muted: method.key == 'warmup'),
        SetMethodHelp(value: method.key),
      ],
      if (set.recorded) ...[
        Text(TrainController.setSummary(set, hasWeight, hasReps, hasDuration), style: mono(context, size: 13.6)),
        if (record != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: c.accent),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 11.5, color: c.accent),
                children: [
                  const TextSpan(text: 'Recorde: '),
                  TextSpan(
                    text: record,
                    style: mono(context, size: 11.5, weight: FontWeight.w700, color: c.accent),
                  ),
                ],
              ),
            ),
          ),
      ],
    ];

    final rows = <Widget>[
      Row(
        children: [
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.x1,
              runSpacing: 4,
              children: headChildren,
            ),
          ),
          if (!_c.finished) ...[const SizedBox(width: AppSpace.x1), _check(ex, set, isCurrent)],
        ],
      ),
    ];

    if (editing) {
      final targetTime = hasDuration ? prescription?.targetDurationSeconds : null;
      final rir = TrainController.rirText(prescription?.rir);
      if (targetTime != null || rir != null) {
        rows.add(
          Wrap(
            spacing: AppSpace.x2,
            children: [
              if (targetTime != null)
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                    children: [
                      const TextSpan(text: 'Meta '),
                      TextSpan(
                        text: TrainingFormat.duration(targetTime),
                        style: mono(context, size: 12, weight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              if (rir != null) Text(rir, style: TextStyle(fontSize: 12, color: c.textMuted)),
            ],
          ),
        );
      }
      if (isCurrent && method != null && method.key != 'normal' && method.key != 'warmup') {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(method.studentText, style: TextStyle(fontSize: 12.8, color: c.textMuted)),
          ),
        );
      }
      rows.add(
        _fields(
          ex,
          set,
          number,
          prescription,
          isCurrent: isCurrent,
          hasWeight: hasWeight,
          hasReps: hasReps,
          hasDuration: hasDuration,
          hasSpeed: hasSpeed,
          step: step,
        ),
      );
      // "Última vez": a mesma série na última sessão; tocar copia para a série.
      final last = isCurrent ? _c.lastTime(ex, number - 1) : null;
      final lastText = last == null
          ? null
          : TrainController.mark(
              last.set.usedWeight,
              last.set.performedReps,
              last.set.executionTimeSeconds,
              hasWeight,
              hasDuration,
            );
      if (last != null && lastText != null) {
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Material(
              color: c.surface2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => _c.copyLast(set, last.set),
                child: Container(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.all(AppSpace.x1),
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 12.8, color: c.text),
                      children: [
                        const TextSpan(text: 'Última vez'),
                        if (last.at != null)
                          TextSpan(text: ' (${fmtDayMonth(last.at!.toLocal())})', style: mono(context, size: 12.8)),
                        const TextSpan(text: ': '),
                        TextSpan(
                          text: lastText,
                          style: mono(context, size: 12.8, weight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: ' · toque para repetir',
                          style: TextStyle(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      if (identical(_c.timeMissing, set)) {
        rows.add(
          Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.only(top: AppSpace.x1),
              padding: const EdgeInsets.all(AppSpace.x1),
              decoration: BoxDecoration(color: c.warningBg, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text(
                'Informe o tempo da série antes de marcar.',
                style: TextStyle(fontSize: 12.8, color: c.warningText),
              ),
            ),
          ),
        );
      }
    }

    // Etapas do método (drop set, rest-pause, cluster…).
    if (!set.recorded && set.stages.isNotEmpty) {
      if (isCurrent) {
        for (final st in set.stages) {
          rows.add(
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Row(
                children: [
                  Expanded(
                    child: Text('↳ ${st.label}', style: TextStyle(fontSize: 12.8, color: c.textMuted)),
                  ),
                  if (hasWeight)
                    SizedBox(
                      width: 72,
                      child: SetInput(
                        value: st.weight == null ? '' : formatDecimalPt(st.weight!),
                        hint: 'kg',
                        decimal: true,
                        filled: true,
                        fontSize: 15,
                        label: 'Carga da etapa ${st.label}',
                        onCommit: (v) => _c.setStageWeight(st, v),
                      ),
                    ),
                  const SizedBox(width: AppSpace.x1),
                  SizedBox(
                    width: 64,
                    child: SetInput(
                      value: st.reps?.toString() ?? '',
                      hint: 'reps',
                      filled: true,
                      fontSize: 15,
                      label: 'Repetições da etapa ${st.label}',
                      onCommit: (v) => _c.setStageReps(st, v),
                    ),
                  ),
                  if (st.pauseSeconds > 0) ...[
                    const SizedBox(width: AppSpace.x1),
                    ChipButton(
                      onPressed: () => _c.startPause(ex, set, st.pauseSeconds),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: '▶ pausa '),
                            TextSpan(text: '${st.pauseSeconds}', style: monoInherit),
                            const TextSpan(text: ' s'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
      } else {
        for (final st in set.stages) {
          final pause = st.pauseSeconds > 0 ? 'pausa ${st.pauseSeconds} s → ' : '';
          rows.add(
            Text(
              '↳ ${st.label}: $pause${TrainingMethods.loadText(st.weight)} × ${st.reps?.toString() ?? '?'}',
              style: mono(context, size: 12, color: c.textMuted),
            ),
          );
        }
      }
    }

    final bg = set.recorded
        ? c.accentSoft
        : isCurrent
        ? c.surface
        : c.surface2;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.base),
      curve: AppMotion.standard,
      padding: EdgeInsets.symmetric(horizontal: isCurrent ? 12 : AppSpace.x2, vertical: isCurrent ? 12 : AppSpace.x1),
      decoration: BoxDecoration(
        color: bg,
        border: isCurrent ? Border.all(color: c.accent) : null,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }

  /// O ✓: marcar registra (e dispara o descanso); desmarcar devolve a série à digitação.
  Widget _check(DraftExercise ex, DraftSet set, bool isCurrent) {
    final c = context.colors;
    final on = set.recorded;
    final label = on ? 'Desfazer série' : 'Marcar série como concluída';
    final strong = !on && isCurrent;
    return Semantics(
      checked: on,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: strong ? c.accent : c.border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: _c.busy ? null : () => _c.toggleRecorded(ex, set, !on),
            child: ConstrainedBox(
              // Alvo de 48 sempre (Fitts), mesmo nas próximas e no "Desfazer".
              constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    on ? 'Desfazer' : '✓',
                    style: TextStyle(
                      fontSize: on ? 12 : 16,
                      fontWeight: FontWeight.w700,
                      color: strong ? c.accent : c.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fields(
    DraftExercise ex,
    DraftSet set,
    int number,
    PlannedSet? prescription, {
    required bool isCurrent,
    required bool hasWeight,
    required bool hasReps,
    required bool hasDuration,
    required bool hasSpeed,
    required double step,
  }) {
    final c = context.colors;
    final fields = <_Field>[];
    final compact = !isCurrent;
    final inputSize = compact ? 15.2 : 18.4;
    final h = compact ? 40.0 : 48.0;

    if (_c.isBand(ex) && isCurrent) {
      fields.add(
        _Field(
          label: const Text('Elástico'),
          child: Semantics(
            label: 'Elástico',
            child: Wrap(
              spacing: AppSpace.x1,
              children: [
                for (final (value, text) in TrainController.bandLevels)
                  ChipButton(selected: set.band == value, onPressed: () => _c.setBand(set, value), child: Text(text)),
              ],
            ),
          ),
        ),
      );
    }
    if (hasWeight) {
      fields.add(
        _Field(
          flex: 3,
          label: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Carga '),
                TextSpan(
                  text: 'kg',
                  style: mono(context, size: 12 * .4, color: c.textMuted),
                ),
              ],
            ),
          ),
          child: _Stepper(
            compact: compact,
            minusLabel: 'Menos carga',
            plusLabel: 'Mais carga',
            onMinus: isCurrent ? () => _c.stepWeight(set, -step) : null,
            onPlus: isCurrent ? () => _c.stepWeight(set, step) : null,
            input: SetInput(
              value: set.weight == null ? '' : formatDecimalPt(set.weight!),
              decimal: true,
              fontSize: inputSize,
              height: h,
              label: 'Carga em quilos da série $number',
              onCommit: (v) => _c.setWeight(set, v),
            ),
          ),
        ),
      );
    }
    if (hasReps) {
      final range =
          prescription != null &&
          prescription.targetRepsMax != null &&
          prescription.targetRepsMax != prescription.targetReps;
      fields.add(
        _Field(
          flex: 2,
          label: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Reps'),
                if (range)
                  TextSpan(
                    text: ' ${prescription.repetitionLabel}',
                    style: mono(context, size: 12 * .4),
                  ),
              ],
            ),
          ),
          child: _Stepper(
            compact: compact,
            minusLabel: 'Menos repetições',
            plusLabel: 'Mais repetições',
            onMinus: isCurrent ? () => _c.stepReps(set, -1) : null,
            onPlus: isCurrent ? () => _c.stepReps(set, 1) : null,
            input: SetInput(
              value: set.reps?.toString() ?? '',
              hint: TrainController.isOpenEnded(prescription) ? 'quantas?' : '0',
              fontSize: inputSize,
              height: h,
              label: 'Repetições da série $number',
              onCommit: (v) => _c.setReps(set, v),
            ),
          ),
        ),
      );
    }
    if (hasDuration && isCurrent) fields.add(_Field(label: const Text('Tempo'), child: _time(set, prescription)));
    if (hasSpeed && isCurrent) {
      fields.add(
        _Field(
          label: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Velocidade '),
                TextSpan(
                  text: 'km/h',
                  style: mono(context, size: 12 * .4, color: c.textMuted),
                ),
              ],
            ),
          ),
          child: SetInput(
            value: set.speed == null ? '' : formatDecimalPt(set.speed!, 1),
            hint: prescription?.targetSpeed == null ? '0' : formatDecimalPt(prescription!.targetSpeed!, 1),
            decimal: true,
            filled: true,
            label: 'Velocidade em quilômetros por hora',
            onCommit: (v) => _c.setSpeed(set, v),
          ),
        ),
      );
    }
    if (ExerciseTracking.hasDistance(ex.trackingType) && isCurrent) {
      fields.add(
        _Field(
          label: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Distância '),
                TextSpan(text: 'm', style: mono(context, size: 12 * .4, color: c.textMuted)),
              ],
            ),
          ),
          child: SetInput(
            value: set.distanceMeters?.toString() ?? '',
            hint: prescription?.targetDistanceMeters?.toString() ?? '0',
            filled: true,
            label: 'Distância em metros',
            onCommit: (v) => _c.setDistance(set, v),
          ),
        ),
      );
    }

    if (compact) {
      // Próximas séries: campos sem − e +, e a lixeira da série no fim.
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            // Até 128 cada, encolhendo quando não cabe: com 128 fixos + lixeira a linha
            // estourava 6,6 px num celular de 411 px (emulador, 10/12).
            Expanded(
              child: Row(
                children: [
                  for (final f in fields) ...[
                    Flexible(
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 128), child: f),
                    ),
                    const SizedBox(width: AppSpace.x1),
                  ],
                ],
              ),
            ),
            Semantics(
              button: true,
              label: 'Excluir série',
              excludeSemantics: true,
              child: IconButton(
                tooltip: 'Excluir série',
                constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
                onPressed: _c.busy ? null : () => _c.removeRow(ex, set),
                icon: AppIcon('trash', size: 20, color: c.textMuted),
              ),
            ),
          ],
        ),
      );
    }
    // Carga + reps dividem a linha (a carga com mais espaço: "102,5" não cabe numa coluna
    // igual à das reps a 360 px); os demais campos ocupam a linha toda.
    final pair = hasWeight && hasReps;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              for (final f in fields)
                SizedBox(width: pair && f.flex > 1 ? (w - AppSpace.x1) * (f.flex == 3 ? .6 : .4) : w, child: f),
            ],
          );
        },
      ),
    );
  }

  /// Cronômetro OU digitação: correndo, o campo vira mostrador; parado, volta a ser editável.
  Widget _time(DraftSet set, PlannedSet? prescription) {
    final c = context.colors;
    final running = _c.isTiming(set);
    final prep = _c.prepRemaining(set);
    final target = prescription?.targetDurationSeconds;
    Widget display;
    if (prep > 0) {
      display = Semantics(
        liveRegion: true,
        child: Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 15.2, color: c.textMuted),
            children: [
              const TextSpan(text: 'Prepare '),
              TextSpan(
                text: '$prep',
                style: mono(context, size: 15.2, color: c.textMuted),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
      );
    } else if (running) {
      final elapsed = _c.elapsedFor(set);
      display = Text(
        TrainingFormat.duration(elapsed),
        textAlign: TextAlign.center,
        style: mono(context, size: 18.4, color: target != null && elapsed >= target ? c.successText : c.text),
      );
    } else {
      display = Row(
        children: [
          Expanded(
            child: SetInput(
              value: set.durationMinutes?.toString() ?? '',
              label: 'Minutos',
              onCommit: (v) => _c.setDuration(set, minutes: int.tryParse(v.trim()) ?? 0),
            ),
          ),
          Text(':', style: mono(context, size: 18.4)),
          Expanded(
            child: SetInput(
              value: set.durationRemainderSeconds?.toString().padLeft(2, '0') ?? '',
              hint: '00',
              label: 'Segundos',
              onCommit: (v) => _c.setDuration(set, seconds: int.tryParse(v.trim()) ?? 0),
            ),
          ),
        ],
      );
    }
    final label = running ? 'Parar o cronômetro' : 'Iniciar o cronômetro';
    return Container(
      constraints: const BoxConstraints(minHeight: kMinTouch),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        children: [
          Expanded(child: display),
          IconButton(
            tooltip: label,
            constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
            onPressed: _c.busy || (_c.timing != null && !running) ? null : () => _c.toggleStopwatch(set, target),
            icon: AssetIcon(running ? 'pause' : 'play', size: 18, color: running ? c.accent : c.text),
          ),
        ],
      ),
    );
  }

  Widget _restEditor(DraftExercise ex, CircuitSlot? slot) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          Text(slot == null ? 'Descanso' : 'Descanso ao fim da volta', style: TextStyle(fontSize: 13.6, color: c.text)),
          SizedBox(
            width: 72,
            child: SetInput(
              value: '${TrainController.restSecondsFor(ex)}',
              filled: true,
              fontSize: 15,
              label: slot == null ? 'Descanso em segundos' : 'Descanso ao fim da volta em segundos',
              onCommit: (v) => _c.changeRestSeconds(ex, v),
            ),
          ),
          Text('s', style: mono(context, size: 13.6, color: c.textMuted)),
          if (ex.restSecondsOverride != null)
            ChipButton(onPressed: () => _c.resetRestSeconds(ex), child: const Text('Usar prescrição')),
        ],
      ),
    );
  }

  Widget _blockList(List<TrainBlock> blocks, TrainBlock? current) {
    final c = context.colors;
    return Semantics(
      key: _blocksKey,
      container: true,
      label: 'Blocos do treino',
      child: AppCard(
        outlined: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Blocos do treino',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
            ),
            const SizedBox(height: AppSpace.x1),
            for (final block in blocks)
              Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _c.blockTitle(block),
                            style: TextStyle(fontWeight: FontWeight.w700, color: block.done ? c.textMuted : c.text),
                          ),
                          Text.rich(
                            TextSpan(
                              style: TextStyle(fontSize: 12, color: c.textMuted),
                              children: [
                                TextSpan(text: '${block.recorded}/${block.total}', style: monoInherit),
                                const TextSpan(text: ' séries'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.x2),
                    if (identical(block, current))
                      Text('agora', style: TextStyle(fontSize: 12, color: c.textMuted))
                    else
                      Semantics(
                        label: block.done ? 'Rever ${_c.blockTitle(block)}' : null,
                        child: ChipButton(
                          onPressed: () {
                            _c.openBlock(block);
                            _scroll.animateTo(
                              0,
                              duration: AppMotion.of(context, AppMotion.base),
                              curve: AppMotion.standard,
                            );
                          },
                          child: Text(
                            block.done
                                ? 'Rever'
                                : block.recorded > 0
                                ? 'Retomar'
                                : 'Fazer',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Descanso flutuante: +15 s, silenciar, −15 s e pular.
  Widget _restTimer(int remaining) {
    final c = context.colors;
    final muted = _c.muted;
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Descanso',
      child: Container(
        padding: const EdgeInsets.all(AppSpace.x1),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x1,
          runSpacing: 4,
          children: [
            Text('Descanso · ${_c.activeRestExerciseName}', style: TextStyle(fontSize: 13.6, color: c.textMuted)),
            Text(TrainingFormat.restSeconds(remaining), style: mono(context, size: 24, weight: FontWeight.w700)),
            Semantics(
              label: 'Mais 15 segundos de descanso',
              excludeSemantics: true,
              child: ChipButton(
                onPressed: () => _c.addRest(15),
                child: const Text('+15 s', style: monoInherit),
              ),
            ),
            IconButton(
              tooltip: muted ? 'Ativar alerta sonoro' : 'Silenciar alerta',
              isSelected: muted,
              constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
              onPressed: _c.toggleMuted,
              icon: AppIcon(muted ? 'bell-off' : 'bell', size: 20, color: c.text),
            ),
            Semantics(
              label: 'Menos 15 segundos de descanso',
              excludeSemantics: true,
              child: ChipButton(
                onPressed: () => _c.addRest(-15),
                child: const Text('−15 s', style: monoInherit),
              ),
            ),
            IconButton(
              tooltip: 'Pular descanso',
              constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
              onPressed: _c.skipRest,
              icon: AppIcon('xmark', size: 20, color: c.text),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Fim do treino ----------

  Widget _overview() {
    final c = context.colors;
    final n = _c.planOrdinal;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            (n != null ? 'Seu $nº treino no plano' : 'Treino concluído').toUpperCase(),
            style: mono(context, size: 11.2, weight: FontWeight.w700, color: c.textMuted).copyWith(letterSpacing: .67),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(
              'Treino concluído',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text),
            ),
          ),
          _highlights(),
          AppButton.primary(label: 'Compartilhar', expand: true, onPressed: _share),
          const SizedBox(height: AppSpace.x1),
          // Treino concluído termina na tela inicial, igual a fechar o compartilhar.
          AppButton(label: 'Ir para o início', expand: true, onPressed: () => context.go('/inicio')),
        ],
      ),
    );
  }

  Widget _doneList() {
    final c = context.colors;
    final names = _c.doneExerciseNames;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Exercícios feitos',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.text),
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          for (var i = 0; i < names.length; i++)
            Container(
              padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpace.x1, bottom: AppSpace.x1),
              decoration: i == 0
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: c.border)),
                    ),
              child: Text(names[i], style: TextStyle(color: c.text)),
            ),
        ],
      ),
    );
  }

  /// `EndHighlights`: duração, séries, volume (ou a comparação), equivalência, recordes,
  /// anilhas e o que o personal vai ver.
  Widget _highlights() {
    final c = context.colors;
    final tonnage = _c.tonnage;
    final equivalence = TrainController.equivalence(tonnage);
    final records = _c.records();
    final changes = _c.changesForTrainer();
    final vs = _c.volumeVsLast();
    final sets = _c.workSetCount;
    final achievements = _c.newAchievements;

    Widget stat(InlineSpan value, Widget label) => Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        children: [
          Text.rich(value, textAlign: TextAlign.center),
          const SizedBox(height: 2),
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: 11.2, color: c.textMuted),
            child: label,
          ),
        ],
      ),
    );
    Widget list(String title, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(fontSize: 13.6, fontWeight: FontWeight.w800, color: c.text),
        ),
        const SizedBox(height: AppSpace.x1),
        for (final r in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 13.6, color: c.text),
              child: r,
            ),
          ),
      ],
    );
    Widget pair(String name, InlineSpan value) =>
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: AppSpace.x1, children: [Text(name), Text.rich(value)]);
    final big = mono(context, size: 19.2, weight: FontWeight.w700);
    final stats = [
      stat(TextSpan(text: _c.clock, style: big), const Text('duração')),
      stat(TextSpan(text: '$sets', style: big), Text(sets == 1 ? 'série' : 'séries')),
      if (vs != null)
        stat(
          TextSpan(text: vs.$1, style: big),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'volume vs '),
                TextSpan(text: vs.$2, style: monoInherit),
              ],
            ),
          ),
        )
      else if (tonnage > 0)
        stat(
          TextSpan(
            children: [
              TextSpan(text: formatN0(tonnage), style: big),
              TextSpan(
                text: 'kg',
                style: mono(context, size: 19.2 * .4, color: c.textMuted),
              ),
            ],
          ),
          const Text('volume'),
        ),
    ];
    final blocks = <Widget>[
      Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.x1),
            Expanded(child: stats[i]),
          ],
        ],
      ),
      if (equivalence != null)
        Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 14.4, color: c.text),
            children: [
              const TextSpan(text: 'Você levantou o equivalente a '),
              TextSpan(
                text: equivalence,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),
      if (records.isNotEmpty)
        list(_c.hasHistory ? 'Recordes de hoje' : 'Primeiras marcas', [
          for (final m in records) pair(m.name, TextSpan(text: m.text, style: mono(context, size: 13.6))),
        ]),
      if (achievements.isNotEmpty)
        list(achievements.length == 1 ? 'Anilha forjada' : 'Anilhas forjadas', [
          for (final p in achievements)
            pair(
              p.title,
              TextSpan(
                children: [
                  TextSpan(text: PlateArt.kg(p.weightKg), style: mono(context, size: 13.6)),
                  TextSpan(
                    text: 'kg',
                    style: mono(context, size: 13.6 * .4, color: c.textMuted),
                  ),
                ],
              ),
            ),
        ]),
      if (changes.isNotEmpty) list('O personal vai ver', [for (final line in changes) Text(line)]),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1, bottom: AppSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < blocks.length; i++) ...[if (i > 0) const SizedBox(height: AppSpace.x2), blocks[i]],
        ],
      ),
    );
  }

  // ---------- Modais ----------

  Widget _modalLayer(_Modal modal, WorkoutDraft d) {
    final c = context.colors;
    final busy = _c.busy;
    final muted = TextStyle(color: c.textMuted);
    Widget card;
    switch (modal) {
      case _Modal.circuit:
        final anchor = _circuitAnchor!;
        final candidates = SessionCircuits.candidates(d.exercises, anchor);
        final isNew = anchor.circuitId == null;
        card = TrainModalBody(
          title: isNew ? 'Criar circuito' : 'Adicionar ao circuito',
          body: [
            candidates.isEmpty
                ? Text(
                    'Todos os outros exercícios já estão em circuito. Desfaça um deles para usar aqui.',
                    style: muted,
                  )
                : Text.rich(
                    TextSpan(
                      style: muted,
                      children: [
                        const TextSpan(text: 'Qual exercício entra junto com '),
                        TextSpan(
                          text: anchor.exerciseName,
                          style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                        ),
                        TextSpan(
                          text:
                              '? ${isNew ? 'Ele passa a vir logo depois' : 'Ele entra no fim do circuito'}, só neste treino.',
                        ),
                      ],
                    ),
                  ),
          ],
          actions: [
            for (final pick in candidates)
              AppButton(
                label: pick.exerciseName,
                expand: true,
                onPressed: busy
                    ? null
                    : () {
                        setState(() => _circuitAnchor = null);
                        _c.joinCircuit(anchor, pick);
                      },
              ),
            ChipButton(onPressed: busy ? null : _closeModal, child: const Text('Cancelar')),
          ],
        );
      case _Modal.remove:
        // Confirmação própria: o texto muda quando já há séries registradas.
        final pending = _confirmRemove!;
        final recorded = TrainController.recordedCount(pending);
        final name = TextSpan(
          text: pending.exerciseName,
          style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
        );
        card = TrainModalBody(
          title: 'Excluir exercício',
          body: [
            Text.rich(
              TextSpan(
                style: muted,
                children: recorded > 0
                    ? [
                        name,
                        const TextSpan(text: ' tem '),
                        TextSpan(text: '$recorded', style: monoInherit),
                        const TextSpan(
                          text: ' série(s) registrada(s). Excluir o exercício apaga essas séries desta sessão.',
                        ),
                      ]
                    : [const TextSpan(text: 'Confirma a exclusão de '), name, const TextSpan(text: ' desta sessão?')],
              ),
            ),
          ],
          actions: [
            AppButton.danger(
              label: 'Excluir exercício',
              expand: true,
              onPressed: busy
                  ? null
                  : () {
                      setState(() => _confirmRemove = null);
                      _c.removeExercise(pending);
                    },
            ),
            AppButton(label: 'Cancelar', expand: true, onPressed: busy ? null : _closeModal),
          ],
        );
      case _Modal.finish:
        card = TrainModalBody(
          title: 'Exercícios adicionados',
          body: [
            Text(
              'Você mudou o treino (exercícios, séries, cargas ou repetições). Quer levar essas mudanças para a sua rotina nas próximas vezes?',
              style: muted,
            ),
          ],
          actions: [
            AppButton.primary(
              label: 'Atualizar minha rotina',
              expand: true,
              onPressed: busy ? null : () => _c.finish(true),
            ),
            AppButton(label: 'Só nesta sessão', expand: true, onPressed: busy ? null : () => _c.finish(false)),
            ChipButton(onPressed: busy ? null : _closeModal, child: const Text('Continuar treino')),
          ],
        );
      case _Modal.rest:
        card = TrainModalBody(
          title: 'Descansos alterados',
          body: [Text('Quer usar estes novos tempos de descanso nas próximas execuções desta rotina?', style: muted)],
          actions: [
            AppButton.primary(
              label: 'Manter alterações',
              expand: true,
              onPressed: busy ? null : () => _c.finishPending(keepRestChanges: true),
            ),
            AppButton(
              label: 'Descartar alterações',
              expand: true,
              onPressed: busy ? null : () => _c.finishPending(keepRestChanges: false),
            ),
            ChipButton(onPressed: busy ? null : _closeModal, child: const Text('Continuar treino')),
          ],
        );
      case _Modal.feedback:
        final effort = _c.perceivedEffort;
        card = TrainModalBody(
          title: 'Como foi o treino?',
          body: [
            _highlights(),
            if (_c.error != null) ...[AlertBox(_c.error!), const SizedBox(height: AppSpace.x2)],
            Text('De zero a dez, qual foi sua percepção de esforço?', style: TextStyle(color: c.text)),
            const SizedBox(height: AppSpace.x1),
            EffortScale(value: effort, enabled: !busy, onChanged: _c.setEffort),
            const SizedBox(height: AppSpace.x1),
            Semantics(
              liveRegion: true,
              child: effort == null
                  ? Text('Escolha de 0 (repouso) a 10 (máximo).', style: TextStyle(fontSize: 13.6, color: c.textMuted))
                  : Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 13.6, color: c.textMuted),
                        children: [
                          TextSpan(text: '$effort', style: monoInherit),
                          TextSpan(text: ' · ${TrainController.effortZone(effort)}'),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: AppSpace.x2),
            Text(
              'Observações sobre o treino',
              style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: AppSpace.x1),
            WorkoutObservationField(
              controller: _observation,
              enabled: !busy,
              onChanged: (v) => _c.workoutObservation = v,
            ),
          ],
          actions: [
            AppButton.primary(
              label: busy ? 'Salvando...' : 'Concluir treino',
              expand: true,
              onPressed: busy || effort == null || !d.hasAnyRecordedSet ? null : _c.submitCompletion,
            ),
            ChipButton(onPressed: busy ? null : _closeModal, child: const Text('Continuar treino')),
          ],
        );
      case _Modal.none:
        return const SizedBox.shrink();
    }
    // O esforço percebido não fecha tocando fora (o APP também não).
    final dismissible = modal != _Modal.feedback;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: dismissible ? _closeModal : null,
            child: ColoredBox(color: c.bg.withValues(alpha: .85)),
          ),
        ),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.x2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                child: Container(
                  padding: const EdgeInsets.all(AppSpace.x3),
                  decoration: BoxDecoration(
                    color: c.modalSurface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Material(type: MaterialType.transparency, child: card),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bullets(List<String> lines) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: TextStyle(color: c.accent, fontSize: 14.4)),
                Expanded(
                  child: Text(line, style: TextStyle(fontSize: 14.4, color: c.text)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------- Peças pequenas ----------

class _SwapNote extends StatelessWidget {
  const _SwapNote({required this.name, required this.recorded});
  final String name;
  final int recorded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            style: TextStyle(color: c.textMuted),
            children: [
              const TextSpan(text: 'Substituindo '),
              TextSpan(
                text: name,
                style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
              ),
              const TextSpan(
                text: '. Séries, cargas, métodos e descanso continuam; só sai o que o exercício novo não registra.',
              ),
            ],
          ),
        ),
        if (recorded > 0) ...[
          const SizedBox(height: AppSpace.x1),
          AlertBox.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'As '),
                TextSpan(text: '$recorded', style: monoInherit),
                const TextSpan(
                  text: ' série(s) já marcadas voltam para "a marcar": os valores ficam, mas foram feitas no exercício que sai.',
                ),
              ],
            ),
            kind: AlertKind.info,
          ),
        ],
      ],
    );
  }
}

/// Barrinha de progresso (`.tr-progress span`): trilho `surface-2`, preenchimento terracota.
class _Bar extends StatelessWidget {
  const _Bar({required this.value, this.height = 4});
  final double value, height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: c.surface2)),
            AnimatedFractionallySizedBox(
              duration: AppMotion.of(context, AppMotion.base),
              curve: AppMotion.standard,
              widthFactor: value.clamp(0, 1),
              heightFactor: 1,
              child: ColoredBox(color: c.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => _Badge(text);
}

/// `.tr-badge`: pílula terracota clara; `muted` para o aquecimento.
class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.muted = false});
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      decoration: BoxDecoration(
        color: muted ? c.surface2 : c.accentSoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: muted ? c.textMuted : c.accent),
      ),
    );
  }
}

/// `<details>` do APP: título tocável que abre e fecha o conteúdo.
class _Collapsible extends StatefulWidget {
  const _Collapsible({
    super.key,
    required this.title,
    required this.child,
    this.initiallyOpen = true,
    this.card = false,
  });
  final String title;
  final Widget child;
  final bool initiallyOpen, card;

  @override
  State<_Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<_Collapsible> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              child: Row(
                children: [
                  AppIcon(_open ? 'page-down' : 'page-right', size: 16, color: c.textMuted),
                  const SizedBox(width: AppSpace.x1),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(fontWeight: widget.card ? FontWeight.w800 : FontWeight.w700, color: c.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.base),
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: _open ? widget.child : const SizedBox(width: double.infinity),
        ),
      ],
    );
    return widget.card ? AppCard(outlined: true, child: content) : content;
  }
}

/// `.tr-method-select`: escolha em pílula.
class _PillSelect extends StatelessWidget {
  const _PillSelect({required this.label, required this.value, required this.options, required this.onChanged});
  final String label, value;
  final List<(String, String)> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final has = options.any((o) => o.$1 == value);
    return Semantics(
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: kMinTouch, maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: has ? value : null,
            isDense: true,
            // O rótulo mais longo dos métodos não cabe a 360 px: o escolhido encurta com reticências.
            isExpanded: true,
            selectedItemBuilder: (_) => [
              for (final (_, t) in options)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(t, overflow: TextOverflow.ellipsis),
                ),
            ],
            dropdownColor: c.surface2,
            borderRadius: BorderRadius.circular(AppRadius.md),
            style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700, color: c.text, fontFamily: AppFonts.sans),
            iconEnabledColor: c.text,
            items: [for (final (v, t) in options) DropdownMenuItem(value: v, child: Text(t))],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

/// Um campo da série com o rótulo em cima (`.tr-field`).
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.flex = 1});
  final Widget label, child;
  final int flex;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DefaultTextStyle.merge(
          style: TextStyle(fontSize: 12, color: c.textMuted),
          child: label,
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

/// `.tr-stepper`: − campo + num bloco elevado; nas próximas séries, só o campo.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.input,
    required this.compact,
    required this.minusLabel,
    required this.plusLabel,
    this.onMinus,
    this.onPlus,
  });
  final Widget input;
  final bool compact;
  final String minusLabel, plusLabel;
  final VoidCallback? onMinus, onPlus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget btn(String text, String label, VoidCallback? onTap) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: SizedBox(
          width: kMinTouch,
          height: kMinTouch,
          child: Center(
            child: Text(
              text,
              style: TextStyle(fontSize: 20.8, fontWeight: FontWeight.w700, color: c.text),
            ),
          ),
        ),
      ),
    );
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 40 : kMinTouch),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        children: [
          if (onMinus != null) btn('−', minusLabel, onMinus),
          Expanded(child: input),
          if (onPlus != null) btn('+', plusLabel, onPlus),
        ],
      ),
    );
  }
}
