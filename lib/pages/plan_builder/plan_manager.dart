import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/plan_editing.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/text_highlight.dart';
import '../../widgets/training/training_modal.dart';
import '../../widgets/training/volume_chart.dart';
import '../professionals/professional_widgets.dart' show RetryError;
import 'builder_parts.dart';
import 'plan_builder.dart';

/// `WorkoutPlanTarget`: aluno para quem um treino pode ser replicado.
class WorkoutPlanTarget {
  const WorkoutPlanTarget(this.id, this.name);
  final String id, name;
}

/// `PlanManager.razor`: lista + criar + editar + arquivar os planos de um aluno. Reusado
/// pela página do aluno ([studentId] nulo = o próprio), pela do personal (aluno gerido) e
/// pela Biblioteca ([templateMode]). Para recarregar de fora (`ReloadAsync`), use uma
/// `GlobalKey<PlanManagerState>` e chame [PlanManagerState.reload].
class PlanManager extends StatefulWidget {
  const PlanManager({
    super.key,
    this.studentId,
    required this.catalog,
    this.readOnly = false,
    this.templateMode = false,
    this.replicationTargets = const [],
    this.toolbarExtra = const [],
    this.filter,
    this.beforeList,
    this.listTitle,
    this.emptyListText,
    this.cardActions,
    this.highlight,
    this.onPlansLoaded,
    this.startCreating = false,
  });

  /// Aluno-alvo. Nulo = o próprio usuário autenticado.
  final String? studentId;
  final List<Exercise> catalog;
  final bool readOnly, templateMode;
  final List<WorkoutPlanTarget> replicationTargets;

  /// Botões extras da página hospedeira, ao lado do "Novo plano".
  final List<Widget> toolbarExtra;

  /// Quais treinos ativos aparecem. Nulo = todos (recorte da Biblioteca).
  final bool Function(WorkoutPlanSummary)? filter;

  /// Conteúdo entre o montador e a lista (grade de pastas, treinos Clutch).
  final Widget? beforeList;
  final String? listTitle;

  /// Texto quando o recorte do [filter] fica vazio.
  final String? emptyListText;

  /// Ações extras no card (ex.: "Mover").
  final Widget Function(WorkoutPlanSummary)? cardActions;

  /// Trecho a destacar no nome (busca).
  final String? highlight;

  /// Avisa a página a cada carga da lista (ex.: contagens das pastas).
  final ValueChanged<List<WorkoutPlanSummary>>? onPlansLoaded;

  /// Abre o montador de plano novo assim que a lista carrega.
  final bool startCreating;

  @override
  State<PlanManager> createState() => PlanManagerState();
}

class PlanManagerState extends State<PlanManager> {
  late final _api = TrainingApi(context.read<ApiClient>());

  List<WorkoutPlanSummary>? _plans;
  bool _showArchived = false, _building = false, _saving = false, _loading = false, _replicating = false;
  String? _cloningPlanId, _replicatingPlanId, _replicationTargetId, _error, _info;
  // PROMPT 13: o ⋯ do card aberto (Abrir, Clonar, Replicar, Editar, Arquivar e as ações da tela).
  String? _menuPlanId;
  (String planId, String studentName)? _replicated;
  WorkoutPlan? _editingPlan;
  List<MuscleSetSummary> _baselineMuscleSummary = const [];

  // Do profissional, carregados ao abrir o editor. Sem preferências (ex.: aluno), o montador
  // funciona sem Meu padrão e sem "Criar método".
  ProfessionalPreferences? _preferences;
  Increments? _increments;
  List<TrainingMethodView> _customMethods = const [];
  bool _editorSettingsLoaded = false;
  final Set<String> _expandedPlans = {};
  final Map<String, WorkoutPlan> _details = {};
  int _generation = 0;

  String? get _role => context.read<AuthState>().currentUser?.role;

  // O dono treina o próprio plano; o personal também conduz o treino pelo aluno (a API
  // grava quem registrou). Gestor e nutricionista só acompanham.
  bool get _canTrain =>
      !widget.templateMode && (widget.studentId == null || (!widget.readOnly && _role == Roles.personal));

  // O aluno vê só as rotinas; o volume por grupo continua em Estatísticas.
  bool get _showVolume => _role != Roles.student;

  // A API devolve ativos e inativos; quem filtra para a lista é a tela.
  List<WorkoutPlanSummary> get _active =>
      _plans?.where((p) => p.active && (widget.filter?.call(p) ?? true)).toList() ?? const [];

  List<WorkoutPlanSummary> get _archived => (_plans?.where((p) => !p.active && !p.isTemplate).toList() ?? [])
    ..sort((a, b) => (b.endDate ?? b.startDate).compareTo(a.endDate ?? a.startDate));

  List<WorkoutPlanTarget> get _availableTargets =>
      widget.replicationTargets.where((t) => t.id != widget.studentId).toList()..sort((a, b) => a.name.compareTo(b.name));

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(PlanManager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studentId != widget.studentId || oldWidget.readOnly != widget.readOnly || oldWidget.templateMode != widget.templateMode) {
      _reset();
    }
  }

  Future<void> _reset() async {
    _building = false;
    _editingPlan = null;
    await reload();
    if (mounted && widget.startCreating && !widget.readOnly) await _startCreate();
  }

  /// `ReloadAsync`: recarrega a lista (ex.: depois de mover um treino de pasta).
  Future<void> reload() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _saving = false;
      _cloningPlanId = null;
      _replicatingPlanId = null;
      _replicationTargetId = null;
      _replicating = false;
      _replicated = null;
      _building = false;
      _editingPlan = null;
      _baselineMuscleSummary = const [];
      _expandedPlans.clear();
      _details.clear();
      _plans = null;
      _error = null;
      _info = null;
    });
    final result = widget.templateMode ? await _api.listTemplatePlans() : await _api.listPlans(widget.studentId);
    if (!mounted || generation != _generation) return;
    setState(() {
      if (result.isSuccess) {
        _plans = result.value;
      } else {
        _error = result.error;
      }
      _loading = false;
    });
    if (_plans != null) widget.onPlansLoaded?.call(_plans!);
  }

  // O resumo da lista não traz as rotinas: busca o plano na primeira vez que expande.
  Future<void> _togglePlan(String planId) async {
    if (!_expandedPlans.add(planId)) {
      setState(() => _expandedPlans.remove(planId));
      return;
    }
    setState(() {});
    if (_details.containsKey(planId)) return;
    final generation = _generation;
    final result = await _api.getPlan(planId);
    if (!mounted || generation != _generation) return;
    setState(() {
      if (result.isSuccess) {
        _details[planId] = result.value!;
      } else {
        _expandedPlans.remove(planId);
        _error = result.error;
      }
    });
  }

  Future<void> _startCreate() async {
    setState(() => _error = null);
    if (_building) {
      setState(() => _building = false);
      return;
    }
    _editingPlan = null;
    final baseline = await _loadMuscleSummary();
    await _loadEditorSettings();
    if (!mounted) return;
    setState(() {
      _baselineMuscleSummary = baseline;
      _building = true;
    });
  }

  Future<void> _loadEditorSettings() async {
    if (_editorSettingsLoaded || widget.readOnly) return;
    _editorSettingsLoaded = true;
    final preferences = await _api.getProfessionalPreferences();
    final methods = await _api.listTrainingMethods();
    if (preferences.isSuccess && preferences.value != null) {
      _preferences = preferences.value;
      _increments = TrainingMethods.increments(preferences.value!.loadIncrements);
    }
    if (methods.isSuccess) _customMethods = methods.value!;
  }

  Future<void> _saveMyDefault(MyDefault value) async {
    final p = _preferences;
    if (p == null) return;
    final updated = ProfessionalPreferences(
      defaultSets: value.sets,
      defaultRepsMin: value.repsMin,
      defaultRepsMax: value.repsMax,
      defaultRestSeconds: value.restSeconds,
      defaultRir: value.rir,
      loadIncrements: p.loadIncrements,
      alertInactiveDays: p.alertInactiveDays,
      alertNeverTrainedDays: p.alertNeverTrainedDays,
      alertPlanStaleDays: p.alertPlanStaleDays,
      alertAssessmentDays: p.alertAssessmentDays,
      alertLowAdherencePercent: p.alertLowAdherencePercent,
      assessmentSections: p.assessmentSections,
    );
    final result = await _api.saveProfessionalPreferences(updated);
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _preferences = result.value;
        _info = 'Meu padrão salvo.';
      } else {
        _error = result.error;
      }
    });
  }

  Future<TrainingMethodView?> _createMethod(SaveTrainingMethodInput input) async {
    final result = await _api.createTrainingMethod(input);
    if (!result.isSuccess) return null;
    if (mounted) setState(() => _customMethods = [..._customMethods, result.value!]);
    return result.value;
  }

  Future<void> _startEdit(String planId) async {
    final generation = _generation;
    setState(() => _error = null);
    final result = await _api.getPlan(planId);
    if (!mounted || generation != _generation) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    final baseline = await _loadMuscleSummary(planId);
    await _loadEditorSettings();
    if (!mounted) return;
    setState(() {
      _editingPlan = result.value;
      _baselineMuscleSummary = baseline;
      _building = true;
    });
  }

  Future<List<MuscleSetSummary>> _loadMuscleSummary([String? excludePlanId]) async {
    if (widget.templateMode) return const [];
    final result = await _api.getMuscleSummary(widget.studentId, excludePlanId);
    return result.isSuccess ? result.value ?? const [] : const [];
  }

  Future<void> _save(PlanDraft draft) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _saving = true;
    });
    final ApiResult<WorkoutPlan> result = draft.planId == null
        ? await _api.createPlan(CreateWorkoutPlanRequest(
            ownerId: widget.studentId,
            name: draft.name,
            routines: draft.toCreateRoutines(),
            isTemplate: widget.templateMode,
            workoutsPerWeek: draft.workoutsPerWeek,
          ))
        : await _api.updatePlan(draft.planId!, draft.toUpdateRequest());
    if (!mounted || generation != _generation) return;
    setState(() => _saving = false);
    if (result.isSuccess) {
      setState(() {
        _building = false;
        _editingPlan = null;
      });
      await reload();
    } else {
      setState(() => _error = result.error);
    }
  }

  /// O plano como pedido de criação (clonar e replicar), na ordem salva.
  static CreateWorkoutPlanRequest toCreateRequest(WorkoutPlan plan, String? ownerId, String name, bool isTemplate) {
    final routines = [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return CreateWorkoutPlanRequest(
      ownerId: ownerId,
      name: name,
      isTemplate: isTemplate,
      workoutsPerWeek: plan.workoutsPerWeek > 0 ? plan.workoutsPerWeek : null,
      routines: [for (final r in routines) routineInputOf(r)],
    );
  }


  Future<void> _clonePlan(String planId) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _cloningPlanId = planId;
    });
    final source = await _api.getPlan(planId);
    if (!mounted || generation != _generation) return;
    if (!source.isSuccess) {
      setState(() {
        _error = source.error;
        _cloningPlanId = null;
      });
      return;
    }
    final plan = source.value!;
    final result = await _api.createPlan(
        toCreateRequest(plan, widget.templateMode ? null : plan.ownerId, '${plan.name} - Cópia', plan.isTemplate));
    if (!mounted || generation != _generation) return;
    setState(() => _cloningPlanId = null);
    if (result.isSuccess) {
      await reload();
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _startReplication(String planId) async {
    final first = _availableTargets.firstOrNull;
    if (first == null) return;
    setState(() {
      _error = null;
      _info = null;
      _replicated = null;
      _replicatingPlanId = planId;
      _replicationTargetId = first.id;
    });
    await showTrainingModal<void>(
      context,
      label: 'Replicar treino',
      maxWidth: 480,
      builder: (dialog) => StatefulBuilder(builder: (dialog, setModal) {
        final c = dialog.colors;
        Future<void> replicate() async {
          setModal(() {});
          await _replicatePlan(() => setModal(() {}));
          if (dialog.mounted && _replicatingPlanId == null) Navigator.of(dialog).pop();
        }

        return PopScope(
          canPop: !_replicating,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
            Text('Replicar treino', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
            Text('A cópia será independente e poderá ser editada sem alterar o treino de origem.',
                style: TextStyle(color: c.textMuted)),
            AppSelect<String>(
              label: 'Aluno',
              value: _replicationTargetId ?? first.id,
              options: [for (final t in _availableTargets) (t.id, t.name)],
              onChanged: _replicating ? null : (v) => setModal(() => _replicationTargetId = v),
            ),
            if (_error != null) AlertBox(_error!),
            AppButton.primary(
              label: _replicating ? 'Replicando...' : 'Replicar para aluno',
              expand: true,
              onPressed: _replicating ? null : replicate,
            ),
            AppButton(label: 'Cancelar', expand: true, onPressed: _replicating ? null : () => Navigator.of(dialog).pop()),
          ]),
        );
      }),
    );
    if (mounted && !_replicating) {
      setState(() {
        _replicatingPlanId = null;
        _replicationTargetId = null;
      });
    }
  }

  Future<void> _replicatePlan(VoidCallback refreshModal) async {
    final planId = _replicatingPlanId, targetId = _replicationTargetId;
    if (planId == null || targetId == null || _availableTargets.every((t) => t.id != targetId)) return;
    final generation = _generation;
    setState(() {
      _replicating = true;
      _error = null;
    });
    refreshModal();
    final source = await _api.getPlan(planId);
    if (!mounted || generation != _generation) return;
    if (!source.isSuccess) {
      setState(() {
        _error = source.error;
        _replicating = false;
      });
      refreshModal();
      return;
    }
    final result = await _api.createPlan(toCreateRequest(source.value!, targetId, source.value!.name, false));
    if (!mounted || generation != _generation) return;
    setState(() {
      _replicating = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      final targetName = _availableTargets.firstWhere((t) => t.id == targetId).name;
      _replicatingPlanId = null;
      _replicationTargetId = null;
      _replicated = (result.value!.id, targetName);
    });
    refreshModal();
  }

  Future<void> _deactivate(String planId) async {
    if (!await askConfirmation(context,
        title: 'Arquivar plano',
        message: 'O plano sai da lista de treinos ativos e fica em Rotinas arquivadas, com o histórico.')) {
      return;
    }
    final generation = _generation;
    setState(() => _error = null);
    final result = await _api.deactivatePlan(planId);
    if (!mounted || generation != _generation) return;
    if (result.isSuccess) {
      await reload();
    } else {
      setState(() => _error = result.error);
    }
  }

  // ---------- tela ----------

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = _active;
    final replicated = _replicated;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x2),
            child: _plans == null && !_loading ? RetryError(message: _error!, onRetry: reload) : AlertBox(_error!),
          ),
        if (_info != null)
          Padding(padding: const EdgeInsets.only(bottom: AppSpace.x2), child: AlertBox(_info!, kind: AlertKind.info)),
        // Depois de replicar, o próximo passo costuma ser conferir ou ajustar a cópia.
        if (replicated != null)
          Container(
            margin: const EdgeInsets.only(bottom: AppSpace.x2),
            padding: const EdgeInsets.all(AppSpace.x2),
            decoration: BoxDecoration(
              color: c.successBg,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Semantics(
              liveRegion: true,
              child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Treino replicado para ${replicated.$2}.', style: TextStyle(color: c.successText)),
                ChipButton(onPressed: () => context.go('/treinos/${replicated.$1}'), child: const Text('Abrir')),
                ChipButton(onPressed: () => context.go('/treinos/${replicated.$1}?editar=true'), child: const Text('Editar')),
                ChipButton(onPressed: () => setState(() => _replicated = null), child: const Text('Fechar')),
              ]),
            ),
          ),
        if (!widget.readOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x2),
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              AppButton(
                label: _building ? 'Fechar' : widget.templateMode ? 'Novo treino padrão' : 'Novo plano',
                onPressed: _startCreate,
              ),
              if (!widget.templateMode)
                Semantics(
                  expanded: _showArchived,
                  child: AppButton(
                    label: 'Rotinas arquivadas${_archived.isNotEmpty ? ' (${_archived.length})' : ''}',
                    onPressed: () => setState(() => _showArchived = !_showArchived),
                  ),
                ),
              ...widget.toolbarExtra,
            ]),
          )
        else if (widget.toolbarExtra.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x2),
            child: Wrap(spacing: 12, runSpacing: 12, children: widget.toolbarExtra),
          ),
        // Arquivar tira o plano da lista sem apagar nada: ele fica aqui, com o histórico.
        if (_showArchived && !widget.templateMode && !_building) _archivedSection(),
        if (_building)
          PlanBuilder(
            key: ValueKey(_editingPlan?.id ?? 'novo'),
            catalog: widget.catalog,
            saving: _saving,
            onSave: _save,
            editPlan: _editingPlan,
            myDefault: _preferences?.myDefault,
            onSaveMyDefault: _saveMyDefault,
            loadIncrements: _increments,
            customMethods: _customMethods,
            createMethod: _preferences == null ? null : _createMethod,
            baselineMuscleSummary: _baselineMuscleSummary,
            title: _editingPlan == null
                ? widget.templateMode
                    ? 'Novo treino padrão'
                    : 'Novo plano'
                : 'Editar: ${_editingPlan!.name}',
          ),
        if (!_building && widget.beforeList != null) widget.beforeList!,
        if (widget.listTitle != null && !_building && !_loading && _plans != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x2),
            child: Text(widget.listTitle!, style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
          ),
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (_plans != null && active.isEmpty && !_building && widget.filter != null) ...[
          if (widget.emptyListText != null) Muted(widget.emptyListText!),
        ] else if (_plans != null && active.isEmpty && !_building)
          EmptyState(
            iconName: 'task-square',
            title: widget.templateMode ? 'Nenhum treino padrão' : 'Nenhum plano ativo',
            description: widget.templateMode
                ? 'Crie um treino padrão para replicar aos seus alunos.'
                : widget.readOnly
                    ? 'O paciente não possui plano ativo para acompanhamento.'
                    : 'Crie um plano de treino acima pra começar.',
          )
        else if (_plans != null && !_building)
          for (final p in active) _planCard(p),
      ],
    );
  }

  Widget _archivedSection() {
    final c = context.colors;
    final archived = _archived;
    return Semantics(
      container: true,
      label: 'Rotinas arquivadas',
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpace.x2),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Rotinas arquivadas', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
          if (archived.isEmpty)
            const EmptyState(compact: true, iconName: 'task-square', description: 'Nenhuma rotina arquivada.')
          else
            for (final p in archived)
              InkWell(
                onTap: () => context.go('/treinos/${p.id}'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(p.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
                        if (p.generatedByAi) const AiBadge(),
                      ]),
                      Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 13.6), children: [
                        TextSpan(text: '${p.routineCount}', style: mono(context, size: 13.6, color: c.textMuted)),
                        TextSpan(text: p.routineCount == 1 ? ' rotina' : ' rotinas'),
                        if (p.endDate != null) ...[
                          const TextSpan(text: ' · arquivado em '),
                          TextSpan(text: fmtShortDate(p.endDate!), style: mono(context, size: 13.6, color: c.textMuted)),
                        ],
                      ])),
                      if (!widget.readOnly)
                        ChipButton(
                            onPressed: _cloningPlanId != null ? null : () => _clonePlan(p.id),
                            child: Text(_cloningPlanId == p.id ? 'Clonando...' : 'Clonar')),
                    ]),
                  ),
                ),
              ),
        ]),
      ),
    );
  }

  Widget _planCard(WorkoutPlanSummary p) {
    final c = context.colors;
    final expanded = _expandedPlans.contains(p.id);
    final plan = _details[p.id];
    final titleStyle = TextStyle(fontSize: 17.6, fontWeight: FontWeight.w800, color: c.text);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.x2),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              // PROMPT 13: o nome abre o treino.
              Semantics(
                link: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.go('/treinos/${p.id}'),
                  child: TextHighlight(text: p.name, query: widget.highlight, style: titleStyle),
                ),
              ),
              if (p.generatedByAi) const AiBadge(),
            ]),
          ),
          const SizedBox(width: AppSpace.x1),
          Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
            TextSpan(text: '${p.routineCount}', style: mono(context, color: c.textMuted)),
            TextSpan(text: p.routineCount == 1 ? ' rotina' : ' rotinas'),
          ])),
          ExpandChip(expanded: expanded, name: p.name, onPressed: () => _togglePlan(p.id)),
          // No topo do cartão desde 2026-12-15: com o plano aberto, ele ficava embaixo das rotinas.
          if (!widget.readOnly || widget.cardActions != null) ...[
            const SizedBox(width: AppSpace.x1),
            Semantics(
              button: true,
              expanded: _menuPlanId == p.id,
              label: 'Mais ações para ${p.name}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _menuPlanId = _menuPlanId == p.id ? null : p.id),
                child: Container(
                  width: kMinTouch,
                  height: kMinTouch,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surface2,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: ExcludeSemantics(child: Text('⋯', style: TextStyle(color: c.text, fontSize: 17.6, height: 1))),
                ),
              ),
            ),
          ],
        ]),
        if (_menuPlanId == p.id) _planMenu(p),
        if (expanded)
          plan == null
              ? const Padding(padding: EdgeInsets.only(top: AppSpace.x2), child: Skeleton(lines: 3))
              : _planDetail(plan),
        if (_canTrain && p.firstRoutineId != null) ...[
          const SizedBox(height: AppSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(
                onPressed: () => context.go('/treinar/${p.firstRoutineId}'), child: const Text('Iniciar treino')),
          ),
        ],
      ]),
    );
  }

  /// `.mya-menu.plan-card-menu`: aberto embaixo do ⋯, no fluxo do card (o "Mover" da biblioteca
  /// abre a lista de pastas aqui dentro).
  Widget _planMenu(WorkoutPlanSummary p) {
    final c = context.colors;
    Widget item(String label, VoidCallback? onTap) => Semantics(
          button: true,
          enabled: onTap != null,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
              child: Text(label, style: TextStyle(color: onTap == null ? c.textFaint : c.text)),
            ),
          ),
        );
    void close() => setState(() => _menuPlanId = null);
    final cloning = _cloningPlanId != null;
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.x1),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        item('Abrir', () => context.go('/treinos/${p.id}')),
        if (!widget.readOnly) ...[
          item(_cloningPlanId == p.id ? 'Clonando...' : 'Clonar', cloning ? null : () {
            close();
            _clonePlan(p.id);
          }),
          if (_availableTargets.isNotEmpty)
            item('Replicar', cloning ? null : () {
              close();
              _startReplication(p.id);
            }),
          if (p.seasonId != null)
            item('Editar na temporada',
                () => context.go(widget.studentId == null ? '/temporada' : '/alunos/${widget.studentId}/temporada?visao=treinos'))
          else if (!p.isReadOnly) ...[
            item('Editar', () {
              close();
              _startEdit(p.id);
            }),
            item('Arquivar', () {
              close();
              _deactivate(p.id);
            }),
          ],
        ],
        if (widget.cardActions != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
            child: Align(alignment: Alignment.centerLeft, child: widget.cardActions!(p)),
          ),
      ]),
    );
  }

  /// Rotinas (e, para o profissional, o volume programado logo abaixo).
  Widget _planDetail(WorkoutPlan plan) {
    final c = context.colors;
    final routines = [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: AppSpace.x2),
      for (final routine in routines) ...[
        Builder(builder: (context) {
          final sets = routine.exercises.fold<int>(0, (n, e) => n + e.sets.length);
          final exercises = [...routine.exercises]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: AppSpace.x2, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(routine.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
                  TextSpan(text: '${routine.exercises.length}', style: mono(context, color: c.textMuted)),
                  TextSpan(text: routine.exercises.length == 1 ? ' exercício · ' : ' exercícios · '),
                  TextSpan(text: '$sets', style: mono(context, color: c.textMuted)),
                  TextSpan(text: sets == 1 ? ' série' : ' séries'),
                ])),
                if (_canTrain) ChipButton(onPressed: () => context.go('/treinar/${routine.id}'), child: const Text('Treinar')),
              ]),
              Text(exercises.map((e) => e.exerciseName).join(' · '), style: TextStyle(color: c.textMuted, fontSize: 14)),
            ]),
          );
        }),
        const SizedBox(height: AppSpace.x1),
      ],
      if (_showVolume) ...[
        const SizedBox(height: AppSpace.x1),
        VolumeChart(plan: plan, catalog: widget.catalog),
      ],
    ]);
  }
}

/// Rotina lida -> entrada de gravação, na ordem salva. [keepIds] mantém os ids (atualizar
/// no lugar); sem ele vira cópia nova (clonar plano/rotina, replicar).
RoutineInput routineInputOf(RoutineView r, {bool keepIds = false, String? name}) => RoutineInput(
      id: keepIds ? r.id : null,
      name: name ?? r.name,
      notes: r.notes,
      studentTitle: r.studentTitle,
      coverExerciseId: r.coverExerciseId,
      exercises: [
        for (final e in [...r.exercises]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
          RoutineExerciseInput(
            id: keepIds ? e.id : null,
            exerciseId: e.exerciseId,
            notes: e.notes,
            circuitId: e.circuitId,
            combinationType: e.combinationType,
            exerciseMethod: e.exerciseMethod,
            methodParams: e.methodParams,
            sets: [
              for (final s in [...e.sets]..sort((a, b) => a.setNumber.compareTo(b.setNumber)))
                PlannedSetInput(
                  id: keepIds ? s.id : null,
                  setNumber: s.setNumber,
                  targetReps: s.targetReps,
                  targetLoad: s.targetLoad,
                  setType: s.setType,
                  restSeconds: s.restSeconds,
                  targetDurationSeconds: s.targetDurationSeconds,
                  targetRepsMax: s.targetRepsMax,
                  targetSpeed: s.targetSpeed,
                  targetDistanceMeters: s.targetDistanceMeters,
                  rir: s.rir,
                  factor: s.factor,
                  deltaReps: s.deltaReps,
                  lockedManual: s.lockedManual,
                  methodKey: s.methodKey,
                  stages: s.stages,
                ),
            ],
          ),
      ],
    );
