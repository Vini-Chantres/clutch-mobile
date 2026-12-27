import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/main_shell.dart' show goBackTo;
import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/links_api.dart';
import '../../api/training_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/circuit_layout.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/set_method_help.dart';
import '../system_pages.dart';
import 'builder_parts.dart';
import 'plan_builder.dart';
import 'plan_manager.dart';

/// Moldura das páginas desta pasta: rolagem com o respiro das demais telas.
class _PageBody extends StatelessWidget {
  const _PageBody({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
        children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.x2), w],
        ],
      );
}

/// `PlanView.razor` (`/treinos/:planId`): o plano em leitura, rotinas recolhidas com o resumo
/// de séries por grupo; quem pode, edita (`?editar=true` abre já no montador) ou clona rotina.
class PlanViewPage extends StatefulWidget {
  const PlanViewPage({super.key, required this.planId, this.openEditing = false});

  final String planId;
  final bool openEditing;

  @override
  State<PlanViewPage> createState() => _PlanViewPageState();
}

class _PlanViewPageState extends State<PlanViewPage> {
  late final _api = TrainingApi(context.read<ApiClient>());

  WorkoutPlan? _plan;
  List<Exercise> _catalog = const [];
  String? _error;
  bool _editing = false, _saving = false, _loading = true;
  String? _cloningRoutineId;
  int _generation = 0;
  bool _isOwner = false, _canEdit = false;
  final Set<String> _expanded = {};

  AuthUser? get _user => context.read<AuthState>().currentUser;

  bool get _canTrain {
    final p = _plan;
    return p != null && !p.isTemplate && (_isOwner || (!p.isReadOnly && _user?.role == Roles.personal));
  }

  String get _backHref => _plan?.isTemplate == true
      ? '/biblioteca-treinos'
      : _isOwner
          ? '/treinos'
          : _user?.role == Roles.nutritionist
              ? '/pacientes'
              : _plan == null
                  ? '/alunos'
                  : studentSheet(_plan!.ownerId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PlanViewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.planId != widget.planId) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _plan = null;
      _catalog = const [];
      _error = null;
      _editing = false;
      _saving = false;
      _cloningRoutineId = null;
      _isOwner = false;
      _canEdit = false;
    });
    final result = await _api.getPlan(widget.planId);
    if (!mounted || generation != _generation) return;
    if (!result.isSuccess) {
      setState(() {
        _error = result.error;
        _loading = false;
      });
      return;
    }
    final plan = result.value!;
    final role = _user?.role;
    _isOwner = plan.ownerId == _user?.id;
    // Plano da temporada: quem muda o treino é a sessão da temporada.
    _canEdit = !plan.isReadOnly &&
        plan.seasonId == null &&
        (_isOwner || role == Roles.personal || role == Roles.manager || role == Roles.admin);

    final catalog = await _api.listExercises();
    if (!mounted || generation != _generation) return;
    setState(() {
      _plan = plan;
      if (catalog.isSuccess) {
        _catalog = catalog.value!;
      } else {
        _error = catalog.error;
      }
      _editing = widget.openEditing && _canEdit;
      _loading = false;
    });
  }

  Future<void> _save(PlanDraft draft) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _saving = true;
    });
    final result = await _api.updatePlan(widget.planId, draft.toUpdateRequest());
    if (!mounted || generation != _generation) return;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        _plan = result.value;
        _editing = false;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _cloneRoutine(RoutineView routine) async {
    final plan = _plan;
    if (plan == null || !_canEdit) return;
    final generation = _generation;
    setState(() {
      _error = null;
      _cloningRoutineId = routine.id;
    });
    final ordered = [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final request = UpdateWorkoutPlanRequest(
      name: plan.name,
      startDate: plan.startDate,
      endDate: plan.endDate,
      routines: [
        for (final r in ordered) ...[
          routineInputOf(r, keepIds: true),
          if (r.id == routine.id) routineInputOf(r, name: '${r.name} - Cópia'),
        ],
      ],
    );
    final result = await _api.updatePlan(plan.id, request);
    if (!mounted || generation != _generation) return;
    setState(() {
      _cloningRoutineId = null;
      if (result.isSuccess) {
        _plan = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return _PageBody(children: [
      if (_error != null)
        plan == null
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
                AlertBox(_error!),
                ChipButton(onPressed: _load, child: const Text('Tentar novamente')),
              ])
            : AlertBox(_error!),
      if (_loading)
        const Skeleton(lines: 5)
      else if (plan != null && _editing) ...[
        PlanBuilder(
          catalog: _catalog,
          saving: _saving,
          onSave: _save,
          editPlan: plan,
          title: 'Editar: ${plan.name}',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(
              onPressed: _saving ? null : () => setState(() => _editing = false),
              child: const Text('Cancelar edição')),
        ),
      ] else if (plan != null) ...[
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          PageTitle(plan.name),
          if (plan.generatedByAi) const AiBadge(),
        ]),
        if (!_isOwner) Muted('Aluno: ${plan.ownerName}'),
        if (plan.seasonId != null)
          AppCard(
            outlined: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
              const Muted('Este plano é montado pela temporada. Para mudar um treino, abra a sessão dela.'),
              AppButton(
                  label: 'Abrir a temporada',
                  onPressed: () => context.go(_isOwner ? '/temporada' : '/alunos/${plan.ownerId}/temporada?visao=treinos')),
            ]),
          ),
        for (final routine in plan.routines) _routine(context, routine),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          if (_canEdit) AppButton(label: 'Editar', onPressed: () => setState(() => _editing = true)),
          AppButton(label: 'Voltar', onPressed: () => goBackTo(context, _backHref)),
        ]),
      ],
    ]);
  }

  Widget _routine(BuildContext context, RoutineView routine) {
    final c = context.colors;
    final collapsed = !_expanded.contains(routine.id);
    return AppCard(
      outlined: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            Semantics(
              header: true,
              child: Text(routine.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text)),
            ),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              ExpandChip(
                expanded: !collapsed,
                name: routine.name,
                onPressed: () => setState(() => collapsed ? _expanded.add(routine.id) : _expanded.remove(routine.id)),
              ),
              if (!collapsed && _canEdit)
                ChipButton(
                  onPressed: _cloningRoutineId != null ? null : () => _cloneRoutine(routine),
                  child: Text(_cloningRoutineId == routine.id ? 'Clonando...' : 'Clonar rotina'),
                ),
              // Treinar fica visível recolhido ou não: é a ação principal da rotina.
              if (_canTrain) AppButton(label: 'Treinar', onPressed: () => context.go('/treinar/${routine.id}')),
            ]),
          ],
        ),
        if (collapsed)
          _setSummary(context, routine)
        else ...[
          if ((routine.notes ?? '').trim().isNotEmpty) _note(context, 'Observação', routine.notes!),
          ..._exercises(context, routine),
        ],
      ]),
    );
  }

  /// Mesma conta do montador: principal 1 e secundário ½ por série.
  Widget _setSummary(BuildContext context, RoutineView routine) {
    final c = context.colors;
    final summary = MuscleVolume.summarize(
        routine.exercises.map((e) => (exerciseId: e.exerciseId, muscleGroup: e.muscleGroup, sets: e.sets.length)),
        _catalog);
    return Wrap(spacing: AppSpace.x2, runSpacing: 4, children: [
      Muted('Séries por grupo muscular'),
      for (final item in summary)
        Text.rich(TextSpan(style: TextStyle(color: c.text), children: [
          TextSpan(text: '${item.muscleGroup} '),
          TextSpan(text: formatDecimalPt(item.setCount, 1), style: mono(context, weight: FontWeight.w700)),
        ])),
    ]);
  }

  Widget _note(BuildContext context, String label, String text) => Text.rich(TextSpan(
        style: TextStyle(color: context.colors.text),
        children: [TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: text)],
      ));

  List<Widget> _exercises(BuildContext context, RoutineView routine) {
    final c = context.colors;
    final slots = CircuitLayout.forItems(routine.exercises, (x) => x.circuitId, (x) => x.sets.length);
    final muted = mono(context, size: 13.6, color: c.textMuted);
    final unit = mono(context, size: 11, color: c.textMuted);
    return [
      for (final (i, ex) in routine.exercises.indexed)
        Builder(builder: (context) {
          final slot = slots[i];
          final catalogEx = _catalog.where((x) => x.id == ex.exerciseId).firstOrNull;
          final hasWeight = ExerciseTracking.hasWeight(ex.trackingType);
          final hasReps = ExerciseTracking.hasReps(ex.trackingType);
          final hasDuration = ExerciseTracking.hasDuration(ex.trackingType);
          final hasSpeed = ExerciseTracking.hasSpeed(ex.trackingType);
          final hasDistance = ExerciseTracking.hasDistance(ex.trackingType);
          final hasSetMethod = ExerciseTracking.hasSetMethod(ex.trackingType);
          final combination = slot != null && slot.isFirst
              ? TrainingMethods.combination(ex.combinationType ?? TrainingMethods.defaultCombination(slot.count))
              : null;
          final exerciseMethod = TrainingMethods.exerciseMethod(ex.exerciseMethod);
          return Container(
            padding: const EdgeInsets.all(AppSpace.x2),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border(
                left: BorderSide(color: slot == null ? c.border : c.accent),
                top: BorderSide(color: c.border),
                right: BorderSide(color: c.border),
                bottom: BorderSide(color: c.border),
              ),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
              if (slot != null && slot.isFirst) ...[
                Row(children: [
                  Expanded(
                      child: Text('${combination?.label ?? slot.title} ${slot.letter}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
                  Text(slot.roundsText, style: mono(context, size: 13.6, color: c.textMuted)),
                ]),
                if (combination != null) Muted(combination.studentText, size: 12.8),
              ],
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x2, children: [
                ExerciseThumb(exercise: catalogEx, name: ex.exerciseName),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(TextSpan(children: [
                      if (slot != null)
                        TextSpan(text: '${slot.label}  ', style: mono(context, weight: FontWeight.w800, color: c.accent)),
                      TextSpan(text: ex.exerciseName, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    ])),
                    if ((ex.muscleGroup ?? '').trim().isNotEmpty) Muted(ex.muscleGroup!, size: 12.8),
                  ]),
                ),
              ]),
              if (exerciseMethod != null && exerciseMethod.key != 'retas')
                _note(context, exerciseMethod.label, exerciseMethod.studentText),
              if ((ex.notes ?? '').trim().isNotEmpty) _note(context, 'Observação', ex.notes!),
              for (final s in ex.sets)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(
                      spacing: AppSpace.x1,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text.rich(TextSpan(style: TextStyle(color: c.text), children: [
                          const TextSpan(text: 'Série '),
                          TextSpan(text: '${s.setNumber}', style: mono(context)),
                        ])),
                        if (hasSetMethod) SetMethodHelp(value: s.setType, compact: true),
                        Text.rich(TextSpan(style: muted, children: [
                          if (hasReps) ...[TextSpan(text: s.repetitionLabel), TextSpan(text: ' reps', style: unit)],
                          if (hasWeight) ...[
                            TextSpan(text: ' · ${s.targetLoad == null ? '—' : formatDecimalPt(s.targetLoad!)}'),
                            TextSpan(text: ' kg', style: unit),
                          ],
                          if (hasDuration)
                            TextSpan(
                                text: s.targetDurationSeconds == null
                                    ? '—'
                                    : TrainingFormat.duration(s.targetDurationSeconds!)),
                          if (hasSpeed) ...[
                            TextSpan(text: ' · ${s.targetSpeed == null ? '—' : formatDecimalPt(s.targetSpeed!, 1)}'),
                            TextSpan(text: ' km/h', style: unit),
                          ],
                          if (hasDistance) ...[
                            TextSpan(text: ' · ${s.targetDistanceMeters ?? '—'}'),
                            TextSpan(text: ' m', style: unit),
                          ],
                          // No circuito só o último exercício descansa: o descanso dele é o da volta.
                          if (s.restSeconds != null && !(slot != null && !slot.isLast))
                            TextSpan(text: ' · descanso ${TrainingFormat.restSeconds(s.restSeconds!)}'),
                          if ((s.rir ?? '').trim().isNotEmpty) TextSpan(text: ' · RIR ${s.rir}'),
                        ])),
                      ],
                    ),
                    for (final stage in s.stages ?? const <PlannedSetStage>[])
                      Text(
                        '↳ ${stage.pauseSeconds > 0 ? 'pausa ${stage.pauseSeconds} s → ' : 'sem pausa → '}'
                        '${TrainingMethods.loadText(stage.load)} × ${stage.reps}',
                        style: mono(context, size: 12.8, color: c.textMuted),
                      ),
                  ]),
                ),
              if (slot != null && !slot.isLast)
                Row(spacing: 4, children: [
                  AppIcon('arrow-down', size: 20, color: c.textMuted),
                  Muted('sem descanso'),
                ]),
            ]),
          );
        }),
    ];
  }
}

/// `StudentPlans.razor` (`/alunos/:id/treinos`, `/pacientes/:id/treinos`): os planos de um
/// aluno pelo lado do profissional. Nutricionista lê (histórico e progressão ao lado);
/// personal edita e replica para os alunos vinculados. [embedded] = dentro da ficha do aluno
/// (Meus alunos): sem título e sem "Voltar". [startCreating] abre já no plano novo.
class StudentPlansPage extends StatefulWidget {
  const StudentPlansPage({super.key, required this.studentId, this.embedded = false, this.startCreating = false});

  final String studentId;
  final bool embedded, startCreating;

  @override
  State<StudentPlansPage> createState() => _StudentPlansPageState();
}

class _StudentPlansPageState extends State<StudentPlansPage> {
  late final _client = context.read<ApiClient>();

  List<Exercise> _catalog = const [];
  List<WorkoutPlanTarget> _targets = const [];
  String _title = 'Treinos do aluno';
  late String _backHref = studentSheet(widget.studentId);
  bool _clinicalReadOnly = false;
  bool _ready = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(StudentPlansPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studentId != widget.studentId) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final role = context.read<AuthState>().currentUser?.role;
    final links = LinksApi(_client);
    var catalog = const <Exercise>[];
    var targets = const <WorkoutPlanTarget>[];
    var title = 'Treinos do aluno';
    var back = studentSheet(widget.studentId);
    final clinical = role == Roles.nutritionist;
    setState(() => _ready = false);

    void done() {
      if (!mounted || generation != _generation) return;
      setState(() {
        _catalog = catalog;
        _targets = targets;
        _title = title;
        _backHref = back;
        _clinicalReadOnly = clinical;
        _ready = true;
      });
    }

    if (clinical) {
      back = '/pacientes';
      final patients = await links.listPatients();
      if (generation != _generation) return;
      final patient = patients.value?.where((x) => x.patientId == widget.studentId).firstOrNull;
      if (patient != null) title = 'Treinos de ${patient.name}';
      return done();
    }

    final cat = await TrainingApi(_client).listExercises();
    if (generation != _generation) return;
    if (cat.isSuccess) catalog = cat.value!;

    final trainer = await links.listTrainerStudent();
    if (generation != _generation) return;
    if (trainer.isSuccess) {
      final accepted = trainer.value!.where((l) => l.status == 'accepted' && l.studentId != null);
      final seen = <String>{};
      targets = [
        for (final l in accepted)
          if (seen.add(l.studentId!)) WorkoutPlanTarget(l.studentId!, l.studentName),
      ];
      final link = accepted.where((l) => l.studentId == widget.studentId).firstOrNull;
      if (link != null) {
        title = 'Treinos de ${link.studentName}';
        return done();
      }
    }

    if (role == Roles.personal) {
      final clients = await links.listPersonalNutritionist();
      if (generation != _generation) return;
      final client = clients.value
          ?.where((x) => x.nutritionistId == widget.studentId && x.status == 'accepted')
          .firstOrNull;
      if (client != null) {
        title = 'Treinos de ${client.nutritionistName}';
        return done();
      }
    }

    if (role == Roles.manager) back = '/gestao';
    done();
  }

  @override
  Widget build(BuildContext context) {
    final content = <Widget>[
      if (!widget.embedded) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: () => goBackTo(context, _backHref), child: const Text('← Voltar')),
        ),
        PageTitle(_title),
      ],
      AiPlanHistory(studentId: widget.studentId),
      if (!_ready)
        const Skeleton.cards()
      else
        PlanManager(
          studentId: widget.studentId,
          catalog: _catalog,
          readOnly: _clinicalReadOnly,
          replicationTargets: _targets,
          startCreating: widget.startCreating,
          toolbarExtra: [
            if (_clinicalReadOnly) ...[
              AppButton(label: 'Histórico', onPressed: () => context.go('/pacientes/${widget.studentId}/historico')),
              AppButton(
                  label: 'Progressão',
                  onPressed: () => context.go('/pacientes/${widget.studentId}/evolucao/treinos')),
            ],
            AppButton(
                label: 'Temporada',
                onPressed: () => context.go('/${_clinicalReadOnly ? 'pacientes' : 'alunos'}/${widget.studentId}/temporada')),
          ],
        ),
    ];
    if (widget.embedded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: content);
    }
    return _PageBody(children: content);
  }
}

/// `TemplatePlans.razor` (`/treinos-padrao`): virou a Biblioteca de treinos; o endereço
/// antigo continua valendo e só redireciona.
class TemplatePlansPage extends StatefulWidget {
  const TemplatePlansPage({super.key});

  @override
  State<TemplatePlansPage> createState() => _TemplatePlansPageState();
}

class _TemplatePlansPageState extends State<TemplatePlansPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/biblioteca-treinos');
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

