import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/circuit_layout.dart';
import '../../training/plan_editing.dart';
import '../../training/set_types.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/exercise_picker.dart';
import '../../widgets/training/muscle_body_map.dart';
import '../../widgets/training/set_method_help.dart';
import '../../widgets/training/training_modal.dart';
import 'builder_parts.dart';
import 'plan_builder_model.dart';

export 'plan_builder_model.dart' show PlanDraft;

/// `PlanBuilder.razor`: montador de plano compartilhado. Cria (sem [editPlan]) ou edita
/// (com [editPlan], mantendo os Ids do grafo). Só coleta e valida; quem grava é o pai,
/// via [onSave]. As regras ficam no [PlanBuilderModel].
class PlanBuilder extends StatefulWidget {
  const PlanBuilder({
    super.key,
    required this.catalog,
    this.saving = false,
    this.singleRoutine = false,
    this.title = 'Novo plano',
    this.baselineMuscleSummary = const [],
    this.editPlan,
    required this.onSave,
    this.myDefault,
    this.onSaveMyDefault,
    this.loadIncrements,
    this.customMethods = const [],
    this.createMethod,
  });

  final List<Exercise> catalog;
  final bool saving;

  /// Uma rotina só (sessão da temporada): sem nome do plano, frequência, nem adicionar ou remover rotina.
  final bool singleRoutine;
  final String title;
  final List<MuscleSetSummary> baselineMuscleSummary;

  /// Plano a editar; quando informado, o montador carrega o grafo com os Ids.
  final WorkoutPlan? editPlan;

  /// Disparado com o rascunho já validado; o pai decide criar (planId nulo) ou editar.
  final ValueChanged<PlanDraft> onSave;

  /// Meu padrão do profissional. Nulo = exercício novo entra com uma série vazia.
  final MyDefault? myDefault;
  final Future<void> Function(MyDefault)? onSaveMyDefault;

  /// Passo de carga por equipamento (preferências). Nulo = o padrão do Clutch.
  final Increments? loadIncrements;

  /// Métodos "· meu" do personal e como criar um novo (nulo = sem "Criar método").
  final List<TrainingMethodView> customMethods;
  final Future<TrainingMethodView?> Function(SaveTrainingMethodInput)? createMethod;

  @override
  State<PlanBuilder> createState() => _PlanBuilderState();
}

class _PlanBuilderState extends State<PlanBuilder> {
  late final m = PlanBuilderModel(
    catalog: widget.catalog,
    myDefault: widget.myDefault,
    loadIncrements: widget.loadIncrements,
    customMethods: widget.customMethods,
    baselineMuscleSummary: widget.baselineMuscleSummary,
  )..load(widget.editPlan);

  @override
  void initState() {
    super.initState();
    // Com uma rotina só (sessão da temporada) ela já abre expandida.
    if (widget.singleRoutine) m.collapsedRoutines.clear();
  }

  @override
  void didUpdateWidget(PlanBuilder old) {
    super.didUpdateWidget(old);
    m
      ..catalog = widget.catalog
      ..myDefault = widget.myDefault
      ..increments = widget.loadIncrements ?? TrainingMethods.defaultIncrements
      ..baselineMuscleSummary = widget.baselineMuscleSummary;
    if (!identical(old.customMethods, widget.customMethods)) m.customMethods = widget.customMethods;
    m.load(widget.editPlan);
  }

  void _do(VoidCallback action) => setState(action);

  // ---------- ações com confirmação ----------

  Future<void> _removeRoutine(BuilderRoutine routine) async {
    if (await askConfirmation(context,
        title: 'Remover rotina', message: 'Confirma a remoção desta rotina e de todos os seus exercícios?')) {
      _do(() => m.removeRoutine(routine));
    }
  }

  Future<void> _removeExercise(BuilderRoutine routine, PlanExerciseDraft ex) async {
    if (await askConfirmation(context, title: 'Remover exercício', message: 'Confirma a remoção deste exercício do plano?')) {
      _do(() => m.removeExercise(routine, ex));
    }
  }

  Future<void> _removeSet(PlanExerciseDraft ex, PlanSetDraft set) async {
    if (await askConfirmation(context, title: 'Remover série', message: 'Confirma a remoção desta série do exercício?')) {
      _do(() => m.removeSet(ex, set));
    }
  }

  Future<void> _openFullCatalog(BuilderRoutine routine, PlanExerciseDraft ex) async {
    setState(() => m.similarFor = null);
    final current = m.exerciseById(ex.exerciseId);
    final chosen = await showExercisePicker(
      context,
      catalog: m.swapCatalog(routine, ex),
      current: current,
      child: Text.rich(TextSpan(style: TextStyle(color: context.colors.textMuted), children: [
        const TextSpan(text: 'Substituindo '),
        TextSpan(text: current?.name ?? 'exercício', style: const TextStyle(fontWeight: FontWeight.w700)),
        const TextSpan(
            text: '. Séries, métodos e observação continuam; se o equipamento mudar, as cargas ficam em branco. '
                'Os treinos já feitos com o exercício que sai continuam no histórico.'),
      ])),
    );
    if (chosen != null && mounted) _do(() => m.swapExercise(ex, chosen));
  }

  Future<void> _save() async {
    PlanDraft? draft;
    _do(() => draft = m.save());
    if (draft != null) widget.onSave(draft!);
  }

  Future<void> _saveDefault() async {
    final value = m.defaultFromStrip();
    await widget.onSaveMyDefault?.call(value);
    if (mounted) _do(() => m.editingDefault = false);
  }

  // ---------- tela ----------

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(widget.title, style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
          ),
          if (!widget.singleRoutine) ...[
            const SizedBox(height: AppSpace.x2),
            BoundText(label: 'Nome do plano', value: m.name, onChanged: (v) => m.name = v),
            const SizedBox(height: AppSpace.x2),
            BoundText(
              label: 'Treinos por semana',
              value: m.workoutsPerWeek?.toString() ?? '',
              hint: '${m.routines.length.clamp(1, 7)}',
              numeric: true,
              onChanged: (v) => m.workoutsPerWeek = parseIntOrNull(v),
            ),
          ],
          const SizedBox(height: AppSpace.x3),
          if (m.myDefault != null) _myDefault(m.myDefault!),
          for (final routine in m.routines) _routine(routine),
          const SizedBox(height: AppSpace.x2),
          _library(),
          const SizedBox(height: 12),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!widget.singleRoutine) BuilderIconAction(icon: 'plus', text: 'Adicionar rotina', onPressed: () => _do(m.addRoutine)),
              AppButton(
                label: widget.saving
                    ? 'Salvando...'
                    : widget.singleRoutine
                        ? 'Usar este treino'
                        : widget.editPlan == null
                            ? 'Salvar plano'
                            : 'Salvar alterações',
                onPressed: widget.saving ? null : _save,
              ),
            ],
          ),
          if (m.validationError != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(m.validationError!)],
        ],
      ),
    );
  }

  Widget _myDefault(MyDefault d) {
    final c = context.colors;
    final text = TextStyle(color: c.text, fontSize: 14.4);
    final children = m.editingDefault
        ? <Widget>[
            Text('Exercício novo entra com', style: text),
            MiniField(label: 'Séries do padrão', value: '${m.defaultSets}', width: 64, onChanged: (v) => m.defaultSets = parseIntOrNull(v) ?? 0),
            Text('séries de', style: text),
            MiniField(label: 'Repetições mínimas do padrão', value: '${m.defaultMin}', width: 64, onChanged: (v) => m.defaultMin = parseIntOrNull(v) ?? 0),
            Text('–', style: text),
            MiniField(label: 'Repetições máximas do padrão', value: '${m.defaultMax}', width: 64, onChanged: (v) => m.defaultMax = parseIntOrNull(v) ?? 0),
            Text('reps,', style: text),
            MiniField(label: 'Descanso do padrão em segundos', value: '${m.defaultRest}', width: 72, onChanged: (v) => m.defaultRest = parseIntOrNull(v) ?? 0),
            Text('s de descanso e RIR', style: text),
            MiniField(label: 'RIR do padrão', value: m.defaultRir ?? '', width: 64, numeric: false, maxLength: 10, onChanged: (v) => m.defaultRir = v),
            ChipButton(onPressed: _saveDefault, child: const Text('Salvar padrão')),
            ChipButton(onPressed: () => _do(() => m.editingDefault = false), child: const Text('Cancelar')),
          ]
        : <Widget>[
            Text.rich(TextSpan(style: text, children: [
              const TextSpan(text: 'Meu padrão: ', style: TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: 'exercício novo entra com '),
              TextSpan(text: '${d.sets}', style: mono(context, size: 14.4)),
              const TextSpan(text: ' séries de '),
              TextSpan(text: PlanBuilderModel.rangeText(d.repsMin, d.repsMax), style: mono(context, size: 14.4)),
              const TextSpan(text: ' reps, '),
              TextSpan(text: '${d.restSeconds}', style: mono(context, size: 14.4)),
              const TextSpan(text: ' s de descanso'),
              if ((d.rir ?? '').trim().isNotEmpty) ...[
                const TextSpan(text: ' e RIR '),
                TextSpan(text: d.rir, style: mono(context, size: 14.4)),
              ],
            ])),
            ChipButton(onPressed: () => _do(m.startEditDefault), child: const Text('Alterar')),
          ];
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.x1, bottom: AppSpace.x2),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: children),
    );
  }

  Widget _routine(BuilderRoutine routine) {
    final c = context.colors;
    final isActive = identical(routine, m.activeRoutine);
    final collapsed = m.collapsedRoutines.contains(routine);
    final quick = m.quickReorder.contains(routine);
    final name = PlanBuilderModel.routineName(routine);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: isActive ? null : () => _do(() => m.activateRoutine(routine)),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpace.x2),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
        decoration: BoxDecoration(
          color: isActive ? c.surface2 : c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cabeçalho: no celular o nome e as ações empilham (`flex-direction: column`).
            if (collapsed)
              Text(name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.text))
            else
              BoundText(
                label: 'Rotina',
                value: routine.name,
                hint: 'Ex.: Treino A',
                onTap: () => _do(() => m.activateRoutine(routine)),
                onChanged: (v) => routine.name = v,
              ),
            Wrap(
              spacing: AppSpace.x2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ExpandChip(expanded: !collapsed, name: name, onPressed: () => _do(() => m.toggleRoutine(routine))),
                if (!collapsed) ...[
                  if (routine.exercises.length >= 2)
                    ChipButton(
                      selected: quick,
                      onPressed: () => _do(() => m.toggleQuickReorder(routine)),
                      child: const Text('↕ Reordenar rápido'),
                    ),
                  Muted(isActive ? 'Rotina ativa' : 'Clique para editar', size: 14.8),
                  if (!widget.singleRoutine)
                    BuilderIconBtn(icon: 'trash', label: 'Remover rotina', onPressed: () => _removeRoutine(routine)),
                ],
              ],
            ),
            if (!collapsed) ..._routineBody(routine, isActive, quick),
          ],
        ),
      ),
    );
  }

  List<Widget> _routineBody(BuilderRoutine routine, bool isActive, bool quick) {
    final covers = m.covers(routine);
    final units = PlanBuilderModel.exerciseUnits(routine);
    final selectedCount = m.circuitSelectionCount(routine);
    final s = m.suggestion;
    return [
      const SizedBox(height: AppSpace.x1),
      _counted(
        BoundText(
          label: 'Observação da rotina',
          value: routine.notes ?? '',
          hint: 'Orientações gerais para esta rotina',
          maxLength: 500,
          maxLines: 2,
          onTap: () => _do(() => m.activateRoutine(routine)),
          onChanged: (v) => setState(() => routine.notes = v),
        ),
        routine.notes?.length ?? 0,
      ),
      // Como o aluno vê o treino: título simples e capa. Vazio = automático.
      if (routine.exercises.isNotEmpty) ...[
        const SizedBox(height: AppSpace.x2),
        BoundText(
          label: 'Título para o aluno',
          value: routine.studentTitle ?? '',
          hint: m.autoStudentTitle(routine),
          maxLength: 80,
          onTap: () => _do(() => m.activateRoutine(routine)),
          onChanged: (v) => routine.studentTitle = v.isEmpty ? null : v,
        ),
        if (covers.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          AppSelect<String>(
            label: 'Capa',
            value: routine.coverExerciseId ?? '',
            options: [('', 'Automática'), for (final c in covers) (c.id, c.name)],
            onChanged: (v) => _do(() => routine.coverExerciseId = v.isEmpty ? null : v),
          ),
        ],
      ],
      if (routine.exercises.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: AppSpace.x2), child: Muted('Escolha um exercício no catálogo ao lado.'))
      else if (isActive && routine.exercises.length >= 2 && !quick)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
          child: Wrap(spacing: AppSpace.x2, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Muted('Selecione dois ou mais exercícios para combiná-los.', size: 14.8),
            if (selectedCount >= 2)
              InlineSelect<String>(
                label: 'Tipo da combinação',
                value: '',
                options: [
                  ('', 'Combinar ($selectedCount)…'),
                  for (final cb in TrainingMethods.combinations)
                    if (cb.min <= selectedCount && selectedCount <= cb.max) (cb.key, cb.label),
                ],
                onChanged: (v) => _do(() => m.startCombine(routine, v)),
              ),
          ]),
        ),
      if (s != null && s.scope == 'combo' && identical(s.routine, routine)) _suggestionPanel(s),
      if (quick)
        // Reordenar rápido: uma linha por item (combinado se move junto).
        for (final (i, unit) in units.indexed)
          Container(
            margin: const EdgeInsets.only(top: AppSpace.x1),
            padding: const EdgeInsets.all(AppSpace.x1),
            decoration: BoxDecoration(color: context.colors.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: AppSpace.x1, children: [
              _orderControls(routine, i, units.length),
              Text(unit.map(m.exerciseName).join(' + '), style: TextStyle(color: context.colors.text)),
            ]),
          )
      else ...() {
        final slots = CircuitLayout.forItems(routine.exercises, (x) => x.circuitId, (x) => x.sets.length);
        return [
          for (final (i, ex) in routine.exercises.indexed) _exercise(routine, ex, slots[i], units, i),
        ];
      }(),
    ];
  }

  /// Campo com o contador `n/500` embaixo, à direita.
  Widget _counted(Widget field, int count) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        field,
        Align(
          alignment: Alignment.centerRight,
          child: Text('$count/500', style: mono(context, size: 12.8, color: context.colors.textMuted)),
        ),
      ]);

  Widget _orderControls(BuilderRoutine routine, int index, int count) => Semantics(
        container: true,
        label: 'Ordem',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          BuilderArrowBtn(
            text: '↑',
            label: 'Subir',
            onPressed: index == 0 ? null : () => _do(() => PlanBuilderModel.moveUnit(routine, index, index - 1)),
          ),
          BuilderArrowBtn(
            text: '↓',
            label: 'Descer',
            onPressed: index == count - 1 ? null : () => _do(() => PlanBuilderModel.moveUnit(routine, index, index + 1)),
          ),
          InlineSelect<int>(
            label: 'Mover para a posição',
            value: index,
            options: [for (var k = 0; k < count; k++) (k, PlanBuilderModel.positionLabel(k, count))],
            onChanged: (v) => _do(() => PlanBuilderModel.moveUnit(routine, index, v ?? index)),
          ),
        ]),
      );

  Widget _exercise(BuilderRoutine routine, PlanExerciseDraft ex, CircuitSlot? slot, List<List<PlanExerciseDraft>> units, int i) {
    final c = context.colors;
    final catalogEx = m.exerciseById(ex.exerciseId);
    final name = catalogEx?.name ?? 'exercício';
    final selected = m.circuitSelection.contains(ex);
    final unitIndex = units.indexWhere((u) => u.contains(ex));
    final firstOfUnit = identical(units[unitIndex].first, ex);
    final tracking = catalogEx?.trackingType;
    final matrix = TrainingMethods.matrix(ex);
    final s = m.suggestion;
    final similar = m.similarFor;
    final copy = m.copy;
    final combination = slot != null && slot.isFirst
        ? TrainingMethods.combination(ex.combinationType ?? TrainingMethods.defaultCombination(slot.count))
        : null;
    final instruction = m.methodInstruction(ex.exerciseMethod, exercise: true);

    final inCircuit = slot != null;
    final radius = Radius.circular(AppRadius.md);
    return Container(
      margin: EdgeInsets.only(top: !inCircuit || slot.isFirst ? AppSpace.x1 : 0),
      padding: EdgeInsets.fromLTRB(inCircuit ? AppSpace.x3 : AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x2),
      decoration: BoxDecoration(
        color: selected ? c.surface2 : c.bg,
        border: Border.all(color: selected ? c.accent : Colors.transparent),
        borderRadius: BorderRadius.only(
          topLeft: !inCircuit || slot.isFirst ? radius : Radius.zero,
          topRight: !inCircuit || slot.isFirst ? radius : Radius.zero,
          bottomLeft: !inCircuit || slot.isLast ? radius : Radius.zero,
          bottomRight: !inCircuit || slot.isLast ? radius : Radius.zero,
        ),
      ),
      foregroundDecoration: inCircuit ? BoxDecoration(border: Border(left: BorderSide(color: c.accent, width: 3))) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (inCircuit && slot.isFirst) ...[
            Row(children: [
              Expanded(
                child: Text.rich(TextSpan(style: TextStyle(fontSize: 14.8, fontWeight: FontWeight.w800, color: c.text), children: [
                  TextSpan(text: '${combination?.label ?? slot.title} ${slot.letter} · '),
                  TextSpan(text: slot.roundsText, style: mono(context, size: 14.8, weight: FontWeight.w800)),
                ])),
              ),
              BuilderIconBtn(
                icon: 'xmark',
                label: 'Desfazer circuito',
                onPressed: () => _do(() => PlanBuilderModel.ungroupCircuit(routine, slot.circuitId)),
              ),
            ]),
            Muted(combination?.studentText ?? 'Um exercício atrás do outro, sem pausa. O descanso é o do último, ao fim de cada volta.',
                size: 13),
            const SizedBox(height: AppSpace.x2),
          ],
          Wrap(
            spacing: AppSpace.x2,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Com um item só não há o que ordenar.
              if (firstOfUnit && units.length > 1) _orderControls(routine, unitIndex, units.length),
              BuilderIconBtn(
                icon: selected ? 'check' : 'group',
                label: selected ? 'Remover $name da seleção do circuito' : 'Selecionar $name para circuito',
                on: selected,
                onPressed: () => _do(() => m.toggleCircuitSelection(routine, ex)),
              ),
              if (selected)
                Text('Selecionado', style: TextStyle(color: c.accent, fontSize: 14, fontWeight: FontWeight.w800)),
              ExerciseThumb(exercise: catalogEx, name: catalogEx?.name ?? 'exercício'),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 128),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    if (slot != null)
                      TextSpan(text: '${slot.label}  ', style: mono(context, weight: FontWeight.w800, color: c.accent)),
                    TextSpan(
                        text: catalogEx?.name ?? 'Exercício indisponível',
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  ])),
                  if ((catalogEx?.muscleGroup ?? '').trim().isNotEmpty) Muted(catalogEx!.muscleGroup!, size: 14.8),
                ]),
              ),
              Semantics(
                label: 'Trocar $name',
                button: true,
                excludeSemantics: true,
                child: ChipButton(onPressed: () => _do(() => m.startSimilar(routine, ex)), child: const Text('Trocar')),
              ),
              BuilderIconBtn(icon: 'trash', label: 'Remover exercício', onPressed: () => _removeExercise(routine, ex)),
            ],
          ),
          if (similar != null && identical(similar.$2, ex) && catalogEx != null) _similarPanel(routine, ex, catalogEx),
          const SizedBox(height: AppSpace.x2),
          _counted(
            BoundText(
              label: 'Observação do exercício',
              value: ex.notes ?? '',
              hint: 'Execução, ajustes ou cuidados',
              maxLength: 500,
              maxLines: 2,
              onChanged: (v) => setState(() => ex.notes = v),
            ),
            ex.notes?.length ?? 0,
          ),
          // Prescrição segue o tipo do exercício: carga não faz sentido em peso corporal,
          // nem repetição em exercício cronometrado.
          if (ExerciseTracking.hasSetMethod(tracking))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Método do exercício', style: TextStyle(fontSize: 12.8, color: c.textMuted)),
                InlineSelect<String>(
                  label: 'Método do exercício',
                  value: ex.exerciseMethod ?? 'retas',
                  options: [
                    for (final method in TrainingMethods.exerciseMethods) (method.key, method.label),
                    for (final custom in m.customMethods.where((x) => x.scope == 'exercicio')) (custom.key, '${custom.name} · meu'),
                    if (widget.createMethod != null) ('__new', '＋ Criar método…'),
                  ],
                  onChanged: (v) {
                    var open = false;
                    _do(() => open = m.chooseExerciseMethod(routine, ex, v));
                    if (open) _openMethodModal();
                  },
                ),
                if (instruction != null) Muted(instruction),
              ]),
            ),
          if (s != null && s.scope == 'exercicio' && identical(s.exercise, ex)) _suggestionPanel(s),
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x2, left: AppSpace.x1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final set in ex.sets) ...[
                  _setRow(routine, ex, set, identical(set, matrix), tracking, catalogEx?.equipment),
                  for (final stage in set.stages) _stageRow(set, stage, tracking, catalogEx?.equipment),
                  if (s != null && s.scope == 'serie' && identical(s.set, set)) _suggestionPanel(s),
                ],
                Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  BuilderIconAction(icon: 'plus', text: 'Adicionar série', onPressed: () => _do(() => m.addSet(ex))),
                  if (routine.exercises.length >= 2)
                    ChipButton(onPressed: () => _do(() => m.startCopy(ex)), child: const Text('Copiar séries para…')),
                  if (m.myDefault != null && widget.onSaveMyDefault != null)
                    ChipButton(
                      onPressed: () => widget.onSaveMyDefault!(TrainingMethods.fromExercise(ex, m.myDefault!)),
                      child: const Text('★ Usar como meu padrão'),
                    ),
                ]),
                if (copy != null && identical(copy.source, ex)) _copyPanel(routine, copy),
              ],
            ),
          ),
          if (slot != null && !slot.isLast)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x2),
              child: Row(children: [
                AppIcon('arrow-down', size: 20, color: c.textMuted),
                const SizedBox(width: AppSpace.x1),
                Text('sem descanso', style: TextStyle(color: c.textMuted, fontSize: 13)),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _setRow(BuilderRoutine routine, PlanExerciseDraft ex, PlanSetDraft set, bool isMatrix, String? tracking, String? equipment) {
    final c = context.colors;
    final linked = !set.lockedManual && !isMatrix && set.factor != null;
    final state = set.lockedManual ? MiniState.edited : linked ? MiniState.linked : MiniState.normal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: AppSpace.x1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text.rich(TextSpan(
            style: TextStyle(color: isMatrix ? c.accent : c.text, fontWeight: isMatrix ? FontWeight.w800 : null),
            children: [
              const TextSpan(text: 'Série '),
              TextSpan(text: '${set.setNumber}', style: mono(context, color: isMatrix ? c.accent : c.text)),
              TextSpan(text: '${isMatrix ? ' · matriz' : ''}:'),
            ],
          )),
          if (ExerciseTracking.hasReps(tracking))
            Row(mainAxisSize: MainAxisSize.min, children: [
              MiniField(label: 'Repetições mínimas', hint: 'mín', state: state, value: '${set.targetReps ?? ''}',
                  onChanged: (v) => set.targetReps = parseIntOrNull(v)),
              const Padding(padding: EdgeInsets.symmetric(horizontal: AppSpace.x1), child: Text('–')),
              MiniField(label: 'Repetições máximas', hint: 'máx', state: state, value: '${set.targetRepsMax ?? ''}',
                  onChanged: (v) => set.targetRepsMax = parseIntOrNull(v)),
            ]),
          if (ExerciseTracking.hasWeight(tracking))
            MiniField(
              label: 'Carga em kg',
              hint: 'kg',
              decimal: true,
              commitOnBlur: true,
              state: state,
              value: numText(set.targetLoad),
              onChanged: (v) => _do(() => TrainingMethods.onLoadChanged(ex, set, parseDecimal(v), equipment, m.increments)),
            ),
          if (ExerciseTracking.hasDuration(tracking))
            Row(mainAxisSize: MainAxisSize.min, children: [
              MiniField(label: 'Minutos prescritos', hint: 'min', width: 64, value: '${set.targetDurationMinutes ?? ''}',
                  onChanged: (v) => set.targetDurationMinutes = parseIntOrNull(v)),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text(':')),
              MiniField(label: 'Segundos prescritos', hint: '00', width: 64, value: '${set.targetDurationRemainderSeconds ?? ''}',
                  onChanged: (v) => set.targetDurationRemainderSeconds = parseIntOrNull(v)),
            ]),
          if (ExerciseTracking.hasSpeed(tracking))
            MiniField(
              label: 'Velocidade prescrita em quilômetros por hora',
              hint: 'km/h',
              decimal: true,
              value: numText(set.targetSpeed),
              onChanged: (v) => set.targetSpeed = parseDecimal(v),
            ),
          if (ExerciseTracking.hasDistance(tracking))
            MiniField(
              label: 'Distância prescrita em metros',
              hint: 'm',
              value: '${set.targetDistanceMeters ?? ''}',
              onChanged: (v) => set.targetDistanceMeters = parseIntOrNull(v),
            ),
          MiniField(
            label: 'Descanso em segundos',
            hint: 'desc (s)',
            commitOnBlur: true,
            state: state,
            value: '${set.restSeconds ?? ''}',
            onChanged: (v) => _do(() => TrainingMethods.onRestChanged(ex, set, parseIntOrNull(v))),
          ),
          if (ExerciseTracking.hasSetMethod(tracking)) ...[
            MiniField(label: 'RIR da série', hint: 'RIR', width: 64, numeric: false, maxLength: 10, state: state,
                value: set.rir ?? '', onChanged: (v) => set.rir = v),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: AppSpace.x1, children: [
              InlineSelect<String>(
                label: 'Método da série',
                value: set.methodKey ?? set.setType,
                options: [
                  for (final t in SetTypes.all) (t.value, t.label),
                  for (final custom in m.customMethods.where((x) => x.scope == 'serie')) (custom.key, '${custom.name} · meu'),
                  if (widget.createMethod != null) ('__new', '＋ Criar método…'),
                ],
                onChanged: (v) {
                  var open = false;
                  _do(() => open = m.chooseSetMethod(routine, ex, set, v));
                  if (open) _openMethodModal();
                },
              ),
              SetMethodHelp(value: set.setType, compact: true),
            ]),
          ],
          if (set.lockedManual)
            ChipButton(
              onPressed: () => _do(() => TrainingMethods.relink(ex, set, equipment, m.increments)),
              child: const Text('editado · voltar a acompanhar', style: TextStyle(fontSize: 12)),
            ),
          BuilderIconBtn(icon: 'xmark', label: 'Remover série', onPressed: () => _removeSet(ex, set)),
        ],
      ),
    );
  }

  Widget _stageRow(PlanSetDraft set, PlanStageDraft stage, String? tracking, String? equipment) {
    final c = context.colors;
    final state = stage.lockedManual ? MiniState.edited : MiniState.linked;
    return Padding(
      padding: const EdgeInsets.only(left: AppSpace.x3, bottom: AppSpace.x1),
      child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('↳ ${stage.label}', style: TextStyle(fontSize: 13.6, color: c.text)),
        if (stage.pauseSeconds > 0)
          Text.rich(TextSpan(style: TextStyle(fontSize: 13.6, color: c.textMuted), children: [
            const TextSpan(text: 'pausa '),
            TextSpan(text: '${stage.pauseSeconds}', style: mono(context, size: 13.6, color: c.textMuted)),
            const TextSpan(text: ' s'),
          ])),
        if (ExerciseTracking.hasWeight(tracking))
          MiniField(
            label: 'Carga da etapa ${stage.label}',
            hint: 'kg',
            decimal: true,
            commitOnBlur: true,
            state: state,
            value: numText(stage.load),
            onChanged: (v) => _do(() => TrainingMethods.onStageLoadChanged(stage, parseDecimal(v))),
          ),
        MiniField(label: 'Repetições da etapa ${stage.label}', numeric: false, maxLength: 20, state: state,
            value: stage.reps ?? '', onChanged: (v) => stage.reps = v),
        if (stage.lockedManual)
          ChipButton(
            onPressed: () => _do(() => TrainingMethods.relinkStage(set, stage, equipment, m.increments)),
            child: const Text('editado · voltar a acompanhar', style: TextStyle(fontSize: 12)),
          ),
      ]),
    );
  }

  // ---------- painéis ----------

  Widget _similarPanel(BuilderRoutine routine, PlanExerciseDraft ex, Exercise current) {
    final similars = m.similars(routine, current);
    return BuilderPanel(label: 'Parecidos com ${current.name}', children: [
      Text('Parecidos com ${current.name}', style: TextStyle(fontWeight: FontWeight.w700, color: context.colors.text)),
      if (similars.isEmpty) const Muted('Nenhum parecido no catálogo.'),
      for (final similar in similars)
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(similar.exercise.name, style: TextStyle(color: context.colors.text)),
              Muted('${similar.exercise.muscleGroup ?? ''} · ${similar.exercise.equipment ?? ''}'
                  '${similar.reason.isNotEmpty ? ' · ${similar.reason}' : ''}', size: 12.8),
            ]),
          ),
          if (similar.inRoutine)
            const Muted('já na rotina')
          else
            ChipButton(onPressed: () => _do(() => m.swapExercise(ex, similar.exercise)), child: const Text('Trocar')),
        ]),
      const Muted('Séries, métodos e observação são mantidos. Se o equipamento mudar, a carga fica em branco.'),
      ChipButton(onPressed: () => _openFullCatalog(routine, ex), child: const Text('Buscar no catálogo completo')),
    ]);
  }

  Widget _suggestionPanel(Suggestion s) {
    final (label, text, params) = m.suggestionInfo(s);
    return BuilderPanel(label: 'Sugestão Clutch', children: [
      Text('Sugestão Clutch · $label', style: TextStyle(fontWeight: FontWeight.w700, color: context.colors.text)),
      Muted(text),
      for (final param in params)
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(param.label, style: TextStyle(color: context.colors.text)),
          for (final option in param.options)
            ChipButton(
              selected: s.params[param.key] == option,
              onPressed: () => _do(() => s.params[param.key] = option),
              child: Text('${formatDecimalOption(option)}${param.unit}', style: mono(context, size: 14)),
            ),
        ]),
      PreviewBox(m.preview(s)),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton.primary(label: '✓ Aplicar', onPressed: () => _do(() => m.applySuggestion(s))),
        AppButton(label: s.scope == 'combo' ? 'Só combinar' : 'Manter meus valores', onPressed: () => _do(() => m.keepValues(s))),
      ]),
    ]);
  }

  static String formatDecimalOption(double v) => formatDecimalPt(v, 1);

  Widget _copyPanel(BuilderRoutine routine, CopyState copy) {
    final others = routine.exercises.where((e) => !identical(e, copy.source)).toList();
    Widget check(String text, bool value, ValueChanged<bool> onChanged) =>
        BuilderCheck(text: text, value: value, onChanged: (v) => _do(() => onChanged(v)));
    return BuilderPanel(label: 'Copiar séries', children: [
      Text('Copiar séries de ${m.exerciseName(copy.source)} para…',
          style: TextStyle(fontWeight: FontWeight.w700, color: context.colors.text)),
      check('Todos os outros da rotina', copy.targets.length == others.length, (on) {
        copy.targets.clear();
        if (on) copy.targets.addAll(others);
      }),
      for (final other in others)
        check(m.exerciseName(other), copy.targets.contains(other), (on) => on ? copy.targets.add(other) : copy.targets.remove(other)),
      const Muted('Copia nº de séries, reps, descanso, RIR e métodos. Cada um mantém a própria carga.'),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton.primary(label: 'Copiar', onPressed: copy.targets.isEmpty ? null : () => _do(() => m.copySets(routine, copy))),
        AppButton(label: 'Cancelar', onPressed: () => _do(() => m.copy = null)),
      ]),
    ]);
  }

  // ---------- catálogo (no celular, abaixo do editor) ----------

  Widget _library() {
    final c = context.colors;
    final active = m.activeRoutine;
    return Semantics(
      container: true,
      label: 'Catálogo de exercícios',
      child: Container(
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(spacing: AppSpace.x1, children: [
              ChipButton(selected: m.rightTab == 'exercicios', onPressed: () => _do(() => m.rightTab = 'exercicios'), child: const Text('Exercícios')),
              ChipButton(selected: m.rightTab == 'aluno', onPressed: () => _do(() => m.rightTab = 'aluno'), child: const Text('Visão do aluno')),
            ]),
            if (m.rightTab == 'aluno')
              RoutinePreview(
                name: active?.name,
                notes: active?.notes,
                exercises: active?.exercises ?? const [],
                catalog: m.catalog,
                customMethods: m.customMethods,
              )
            else ...[
              Row(children: [
                Expanded(child: Text('Exercícios', style: TextStyle(fontSize: 17.6, fontWeight: FontWeight.w800, color: c.text))),
                Text('${m.filteredCatalog.length}', style: mono(context)),
              ]),
              BoundText(
                label: null,
                semanticLabel: 'Pesquisar exercício',
                value: m.catalogSearch,
                hint: 'Pesquisar por nome',
                onChanged: (v) => _do(() => m.catalogSearch = v),
              ),
              _filter('Filtrar por equipamento', 'Todos os equipamentos', m.equipmentOptions, m.catalogEquipment, (v) => m.catalogEquipment = v),
              _filter('Filtrar por músculo', 'Todos os músculos', m.muscleOptions, m.catalogMuscle, (v) => m.catalogMuscle = v),
              _filter('Filtrar por aparelho', 'Todos os aparelhos', m.apparatusOptions, m.catalogApparatus, (v) => m.catalogApparatus = v),
              _filter('Filtrar por categoria', 'Todas as categorias', m.categoryOptions, m.catalogCategory, (v) => m.catalogCategory = v),
              BuilderCheck(
                text: 'Somente com vídeo oficial',
                value: m.catalogOnlyOfficialVideo,
                onChanged: (v) => _do(() => m.catalogOnlyOfficialVideo = v),
              ),
              // `.plan-exercise-list` com 18rem no celular: rola por dentro.
              SizedBox(
                height: 288,
                child: ListView(
                  children: [for (final exercise in m.filteredCatalog) _catalogItem(exercise)],
                ),
              ),
              // O boneco fica abaixo da lista de exercícios (pedido do usuário).
              Container(
                padding: const EdgeInsets.only(top: AppSpace.x2),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                child: Semantics(
                  button: true,
                  label: 'Abrir distribuição muscular',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _openSummary,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
                      Text('Distribuição muscular da rotina',
                          style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700, color: c.textMuted)),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 288),
                          child: ExcludeSemantics(child: MuscleBodyMap(muscleSummary: m.sessionMuscleSummary)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filter(String label, String all, List<String> options, String value, ValueChanged<String> set) => Semantics(
        label: label,
        child: AppSelect<String>(
          value: value,
          options: [('', all), for (final o in options) (o, o)],
          onChanged: (v) => _do(() => set(v)),
        ),
      );

  Widget _catalogItem(Exercise exercise) {
    final c = context.colors;
    final selected = m.isExerciseSelected(exercise.id);
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      color: selected ? c.surface2 : null,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Semantics(
          button: true,
          selected: selected,
          label: selected ? 'Remover ${exercise.name} da rotina' : 'Adicionar ${exercise.name} à rotina',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _do(() => m.toggleExercise(exercise)),
            child: SizedBox(
              width: kMinTouch,
              height: kMinTouch,
              child: Center(
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? c.sidebarBg : c.surface2,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: AppIcon(selected ? 'check' : 'plus', size: 20, color: selected ? c.sidebarText : c.text),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        ExerciseThumb(exercise: exercise, name: exercise.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(exercise.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.2, color: c.text)),
            if (selected) const Muted('na rotina', size: 14.4),
          ]),
        ),
      ]),
    );
  }

  // ---------- modais ----------

  Future<void> _openSummary() => showTrainingModal<void>(
        context,
        label: 'Distribuição muscular',
        maxWidth: 720,
        builder: (dialog) => StatefulBuilder(builder: (dialog, setModal) {
          final c = dialog.colors;
          final summary = m.summaryTab == 'total' ? m.totalMuscleSummary : m.sessionMuscleSummary;
          return SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
              Row(children: [
                Expanded(
                  child: Wrap(spacing: AppSpace.x1, children: [
                    ChipButton(selected: m.summaryTab == 'current', onPressed: () => setModal(() => m.summaryTab = 'current'), child: const Text('Sessão')),
                    ChipButton(selected: m.summaryTab == 'total', onPressed: () => setModal(() => m.summaryTab = 'total'), child: const Text('Todos os treinos')),
                  ]),
                ),
                BuilderIconBtn(icon: 'xmark', label: 'Fechar distribuição muscular', onPressed: () => Navigator.of(dialog).pop()),
              ]),
              Text('Séries por grupo muscular', style: TextStyle(fontSize: 17.6, fontWeight: FontWeight.w800, color: c.text)),
              MuscleBodyMap(muscleSummary: summary),
              if (summary.isEmpty)
                const Muted('Adicione exercícios para visualizar os grupos musculares.')
              else
                for (final item in summary)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                    child: Row(children: [
                      Expanded(child: Text(item.muscleGroup, style: TextStyle(color: c.text))),
                      Text(formatDecimalPt(item.setCount, 1), style: mono(dialog, weight: FontWeight.w800)),
                    ]),
                  ),
            ]),
          );
        }),
      ).then((_) {
        if (mounted) setState(() {});
      });

  Future<void> _openMethodModal() async {
    final state = m.methodModal;
    if (state == null) return;
    await showTrainingModal<void>(
      context,
      label: 'Criar método',
      maxWidth: 544,
      builder: (dialog) => StatefulBuilder(builder: (dialog, setModal) {
        final c = dialog.colors;
        Future<void> save() async {
          final create = widget.createMethod;
          if (create == null) return;
          if (state.name.trim().isEmpty) {
            setModal(() => state.error = 'Dê um nome ao método.');
            return;
          }
          setModal(() {
            state.saving = true;
            state.error = null;
          });
          final rule = PlanBuilderModel.ruleOf(state);
          final created = await create(SaveTrainingMethodInput(state.scope, state.name.trim(), state.instruction, rule.toJson()));
          if (!dialog.mounted) return;
          if (created == null) {
            setModal(() {
              state.saving = false;
              state.error = 'Não foi possível salvar o método.';
            });
            return;
          }
          m.applyCreatedMethod(state, created);
          Navigator.of(dialog).pop();
        }

        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
            Text('Criar método', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
            BoundText(label: 'Nome', value: state.name, maxLength: 60, onChanged: (v) => state.name = v),
            Semantics(
              label: 'Onde é escolhido',
              child: Wrap(spacing: AppSpace.x1, children: [
                ChipButton(selected: state.scope == 'serie', onPressed: () => setModal(() => state.scope = 'serie'), child: const Text('Na série')),
                ChipButton(
                    selected: state.scope == 'exercicio',
                    onPressed: () => setModal(() => state.scope = 'exercicio'),
                    child: const Text('Na observação')),
              ]),
            ),
            if (state.scope == 'serie') ...[
              const Muted('Etapas depois da série: % da carga da série, repetições e pausa antes de cada etapa.'),
              for (final (i, stage) in state.stages.indexed)
                Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('${i + 1}', style: mono(dialog)),
                  MiniField(label: '% da carga', decimal: true, commitOnBlur: true, value: numText(stage.pct),
                      onChanged: (v) => setModal(() => state.stages[i] = CustomStage(stage.label, parseDecimal(v) ?? stage.pct, stage.reps, stage.pause))),
                  const Text('%'),
                  MiniField(label: 'Repetições', numeric: false, maxLength: 20, commitOnBlur: true, value: stage.reps ?? '',
                      onChanged: (v) => setModal(() => state.stages[i] = CustomStage(stage.label, stage.pct, v, stage.pause))),
                  MiniField(label: 'Pausa em segundos', commitOnBlur: true, value: '${stage.pause}',
                      onChanged: (v) => setModal(() => state.stages[i] = CustomStage(stage.label, stage.pct, stage.reps, parseIntOrNull(v) ?? 0))),
                  const Text('s'),
                  BuilderIconBtn(icon: 'xmark', label: 'Remover etapa', onPressed: () => setModal(() => state.stages.removeAt(i))),
                ]),
              Align(
                alignment: Alignment.centerLeft,
                child: ChipButton(
                  onPressed: () => setModal(() => state.stages.add(CustomStage('Etapa ${state.stages.length + 1}', 70, 'falha', 0))),
                  child: const Text('+ Etapa'),
                ),
              ),
            ] else ...[
              const Muted('A cada série de trabalho: % da carga da série matriz e repetições a mais ou a menos.'),
              for (final (i, step) in state.sets.indexed)
                Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Série '),
                    TextSpan(text: '${i + 1}', style: mono(dialog)),
                  ])),
                  MiniField(label: '% da carga da matriz', decimal: true, commitOnBlur: true, value: numText(step.pct),
                      onChanged: (v) => setModal(() => state.sets[i] = CustomSet(parseDecimal(v) ?? step.pct, step.deltaReps))),
                  const Text('%'),
                  MiniField(label: 'Repetições a mais ou a menos', commitOnBlur: true, value: '${step.deltaReps}',
                      onChanged: (v) => setModal(() => state.sets[i] = CustomSet(step.pct, parseIntOrNull(v) ?? 0))),
                  const Text('reps'),
                  BuilderIconBtn(icon: 'xmark', label: 'Remover série', onPressed: () => setModal(() => state.sets.removeAt(i))),
                ]),
              Align(
                alignment: Alignment.centerLeft,
                child: ChipButton(onPressed: () => setModal(() => state.sets.add(const CustomSet(100, 0))), child: const Text('+ Série')),
              ),
            ],
            BoundText(
              label: 'Instrução para o aluno',
              value: state.instruction ?? '',
              maxLength: 500,
              maxLines: 2,
              onChanged: (v) => setModal(() => state.instruction = v),
            ),
            PreviewBox(m.methodPreview(state)),
            if (state.error != null) AlertBox(state.error!),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton.primary(label: state.saving ? 'Salvando...' : 'Salvar método', onPressed: state.saving ? null : save),
              AppButton(label: 'Cancelar', onPressed: state.saving ? null : () => Navigator.of(dialog).pop()),
            ]),
          ]),
        );
      }),
    );
    if (mounted) setState(() => m.methodModal = null);
  }
}

/// Campo de texto do montador com rótulo e valor ligado ao rascunho (`@bind`): mantém o
/// próprio controlador e só reescreve o texto quando o valor muda por fora.
class BoundText extends StatefulWidget {
  const BoundText({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.maxLength,
    this.maxLines = 1,
    this.numeric = false,
    this.onTap,
    this.semanticLabel,
  });

  final String? label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final int? maxLength;
  final int maxLines;
  final bool numeric;
  final VoidCallback? onTap;

  /// Nome acessível quando o campo não tem rótulo visível (busca).
  final String? semanticLabel;

  @override
  State<BoundText> createState() => _BoundTextState();
}

class _BoundTextState extends State<BoundText> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(BoundText old) {
    super.didUpdateWidget(old);
    if (_text.text != widget.value) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = AppTextField(
      label: widget.label,
      controller: _text,
      hint: widget.hint,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines,
      minLines: widget.maxLines > 1 ? widget.maxLines : null,
      numeric: widget.numeric,
      onTap: widget.onTap,
      onChanged: widget.onChanged,
    );
    return widget.semanticLabel == null ? field : Semantics(label: widget.semanticLabel, child: field);
  }
}
