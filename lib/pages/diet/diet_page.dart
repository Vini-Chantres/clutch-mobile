import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'diet_editor.dart';
import 'diet_mesa.dart';

import '../../layout/main_shell.dart' show goBackTo;
import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/diets_api.dart';
import '../../api/links_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/pager.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/training_modal.dart';
import '../home/home_widgets.dart' show unitSpan;
import '../links/link_widgets.dart' show StatusBadge;
import '../plan_builder/builder_parts.dart' show AiBadge, AiPlanHistory;
import '../system_pages.dart';
import 'diet_logic.dart';
import 'diet_view.dart';

/// De qual endereço a dieta foi aberta (o APP decide pelo caminho da URL).
enum DietScope { self, student, patient, admin }

/// `DietPage.razor` (`/dieta`, `/alunos/:id/dieta`, `/pacientes/:id/dieta`,
/// `/admin/users/:id/dieta`). [embedded] = dentro da ficha do aluno (Meus alunos): sem
/// título e sem "Voltar". [openEditing] = `?editar=true` (ex.: "Editar" depois de replicar).
class DietPage extends StatefulWidget {
  const DietPage({
    super.key,
    this.ownerId,
    this.embedded = false,
    this.scope = DietScope.self,
    this.openEditing = false,
  });

  final String? ownerId;
  final bool embedded, openEditing;
  final DietScope scope;

  @override
  State<DietPage> createState() => _DietPageState();
}

class _DietPageState extends State<DietPage> {
  static const _logDays = 7;
  static const _notFound = 'Dieta não encontrada.';

  late final _client = context.read<ApiClient>();
  late final _api = DietsApi(_client);

  Diet? _diet;
  List<MealLog>? _logs;
  DietHistoryPage? _history;
  DietRevision? _revision;
  String? _dietName, _logsError, _error, _info;
  bool _loading = true, _editing = false, _saving = false, _showHistory = false, _historyLoading = false;
  bool _conflict = false, _canCreate = false, _unavailable = false, _replicating = false;
  (String, String)? _replicated;
  int _generation = 0;

  String? get _role => context.read<AuthState>().currentUser?.role;
  bool get _isAdmin => widget.scope == DietScope.admin;
  bool get _isPatient => widget.scope == DietScope.patient;
  String? get _target =>
      (widget.embedded || widget.scope != DietScope.self) && (widget.ownerId ?? '').isNotEmpty ? widget.ownerId : null;

  // Só o dono registra o que comeu; quem acompanha (nutricionista, personal) vê a lista.
  bool get _canLog => _target == null && (_role == Roles.student || _role == Roles.personal);
  bool get _canEditDiet => canEditDiet(_diet, canLog: _canLog);

  // Só o nutricionista prescreve para outra pessoa: replica a dieta de um paciente para outro.
  bool get _canReplicate => _isPatient && _role == Roles.nutritionist && _diet != null;

  String get _backHref => _isAdmin ? '/admin/users' : _isPatient ? '/pacientes' : _target == null ? '/alunos' : studentSheet(_target!, 'dieta');
  String get _title => _target == null
      ? 'Minha dieta'
      : _isAdmin
          ? 'Dieta do usuário'
          : _isPatient
              ? 'Dieta do paciente'
              : 'Dieta do aluno';

  int get _historyPages {
    final h = _history;
    return h == null || h.total == 0 ? 1 : Pager.totalPages(h.total, h.pageSize);
  }

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (mounted && widget.openEditing && _diet?.isReadOnly == false) setState(() => _editing = true);
    });
  }

  @override
  void didUpdateWidget(DietPage old) {
    super.didUpdateWidget(old);
    if (old.ownerId != widget.ownerId || old.scope != widget.scope) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = _info = _logsError = null;
      _conflict = _editing = _saving = _historyLoading = _canCreate = _unavailable = _showHistory = false;
      _diet = null;
      _history = null;
      _revision = null;
      _replicated = null;
      _logs = null;
    });
    final result = await _api.getCurrent(_target);
    if (!mounted || generation != _generation) return;
    _diet = result.isSuccess ? result.value : null;
    _dietName = _diet?.name;
    // A lista de registros não segura a dieta: carrega por fora e aparece quando chegar.
    if (_diet != null && !_isAdmin) _loadLogs(generation);
    if (!result.isSuccess) {
      if (result.error == _notFound && (_role == Roles.student || _role == Roles.personal) && _target == null) {
        _canCreate = true;
      } else if (result.error == _notFound && _role == Roles.nutritionist && _target != null) {
        final patients = await LinksApi(_client).listPatients();
        if (!mounted || generation != _generation) return;
        _canCreate = patients.isSuccess && patients.value!.any((x) => x.patientId == _target);
        _unavailable = !_canCreate;
        if (!patients.isSuccess) _error = patients.error;
      } else if (result.error != _notFound) {
        _error = result.error;
        _unavailable = true;
      }
    }
    setState(() => _loading = false);
  }

  Future<void> _loadLogs(int generation) async {
    final today = dateOnly(DateTime.now());
    final result = await _api.listLogs(today.subtract(const Duration(days: _logDays - 1)), today, _target);
    if (!mounted || generation != _generation) return;
    setState(() {
      if (result.isSuccess) {
        _logs = [...result.value!];
      } else {
        _logsError = 'Não foi possível carregar as refeições registradas.';
      }
    });
  }

  void _startCreate() => setState(() {
        _dietName = null;
        _editing = true;
      });

  void _startEdit() {
    if (_canEditDiet) setState(() => _editing = true);
  }

  void _cancelEdit() => setState(() {
        _dietName = _diet?.name;
        _editing = false;
      });

  Future<void> _save(List<DietMealInput> meals) async {
    final generation = _generation;
    setState(() {
      _error = _info = null;
      _conflict = false;
    });
    final ownerId = _target ?? context.read<AuthState>().currentUser?.id;
    if (ownerId == null) {
      setState(() => _error = 'Não foi possível identificar o dono da dieta.');
      return;
    }
    setState(() => _saving = true);
    final diet = _diet;
    final result = diet == null
        ? await _api.create(SaveDietRequest(meals, ownerId: ownerId, name: _dietName))
        : await _api.update(diet.id, SaveDietRequest(meals, expectedVersion: diet.version, name: _dietName ?? ''));
    if (!mounted || generation != _generation) return;
    setState(() {
      _saving = false;
      if (!result.isSuccess) {
        _conflict = isConflict(result.error);
        _error = _conflict
            ? 'A dieta foi alterada em outra sessão. Recarregue a versão atual antes de tentar novamente.'
            : result.error;
        return;
      }
      _diet = result.value;
      _editing = false;
      _history = null;
      _revision = null;
      _showHistory = false;
      _info = 'Dieta salva.';
    });
    // Dieta recém-criada: os registros do dia ainda não foram buscados (o "Hoje" depende deles).
    if (result.isSuccess && _logs == null && !_isAdmin) _loadLogs(generation);
  }

  void _logRemoved(DateTime date, int sortOrder) => setState(() {
        _info = null;
        _logs?.removeWhere((x) => x.date == date && x.mealSortOrder == sortOrder);
      });

  void _mealRegistered(RegisterMealLogResult result) => setState(() {
        _logs?.removeWhere((x) => x.date == result.log.date && x.mealSortOrder == result.log.mealSortOrder);
        _logs?.add(result.log);
        if (result.diet case final diet?) {
          _diet = diet;
          _history = null;
          _revision = null;
          _info = 'Refeição registrada. A dieta foi alterada para a v${diet.version}.';
        } else {
          _info = 'Refeição registrada.';
        }
      });

  Future<void> _toggleHistory() async {
    setState(() => _showHistory = !_showHistory);
    if (!_showHistory || _history != null || _diet == null) return;
    await _loadHistory(1);
  }

  Future<void> _loadHistory(int page) async {
    final generation = _generation;
    final diet = _diet;
    if (diet == null || page < 1 || (_history != null && page > _historyPages)) return;
    setState(() {
      _historyLoading = true;
      _revision = null;
    });
    final result = await _api.listHistory(diet.id, page);
    if (!mounted || generation != _generation) return;
    setState(() {
      _historyLoading = false;
      if (result.isSuccess) {
        _history = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _openRevision(String id) async {
    final generation = _generation;
    final diet = _diet;
    if (diet == null) return;
    final result = await _api.getRevision(diet.id, id);
    if (!mounted || generation != _generation) return;
    setState(() {
      if (result.isSuccess) {
        _revision = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  // ---------- replicar (nutricionista) ----------

  Future<void> _startReplication() async {
    setState(() {
      _error = _info = null;
      _replicated = null;
    });
    final patients = await LinksApi(_client).listPatients();
    if (!mounted) return;
    if (!patients.isSuccess) {
      setState(() => _error = patients.error);
      return;
    }
    final targets = patients.value!.where((x) => x.patientId != widget.ownerId).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    var targetId = targets.firstOrNull?.patientId ?? '';
    String? modalError;
    await showTrainingModal<void>(
      context,
      label: 'Replicar dieta',
      maxWidth: 480,
      builder: (dialog) => StatefulBuilder(builder: (dialog, setModal) {
        final c = dialog.colors;
        Future<void> replicate() async {
          final target = targets.where((x) => x.patientId == targetId).firstOrNull;
          if (target == null) return;
          setState(() => _replicating = true);
          setModal(() => modalError = null);
          final error = await _replicate(target);
          if (!mounted) return;
          setState(() => _replicating = false);
          if (error == null) {
            if (dialog.mounted) Navigator.of(dialog).pop();
          } else if (dialog.mounted) {
            setModal(() => modalError = error.isEmpty ? null : error);
          }
        }

        return PopScope(
          canPop: !_replicating,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
            Text('Replicar dieta', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
            if (targets.isEmpty) ...[
              Text('Nenhum outro paciente vinculado para receber a cópia.', style: TextStyle(color: c.textMuted)),
              AppButton(label: 'Fechar', expand: true, onPressed: () => Navigator.of(dialog).pop()),
            ] else ...[
              Text('A cópia será independente e poderá ser editada sem alterar a dieta de origem.',
                  style: TextStyle(color: c.textMuted)),
              AppSelect<String>(
                label: 'Paciente',
                value: targetId,
                options: [for (final t in targets) (t.patientId, t.name)],
                onChanged: _replicating ? null : (v) => setModal(() => targetId = v),
              ),
              if (modalError != null) AlertBox(modalError!),
              AppButton.primary(
                label: _replicating ? 'Replicando...' : 'Replicar para paciente',
                expand: true,
                onPressed: _replicating ? null : replicate,
              ),
              AppButton(
                  label: 'Cancelar', expand: true, onPressed: _replicating ? null : () => Navigator.of(dialog).pop()),
            ],
          ]),
        );
      }),
    );
  }

  /// `null` = replicou; `''` = desistiu na confirmação; texto = erro.
  Future<String?> _replicate(PatientRosterItem target) async {
    final diet = _diet;
    if (diet == null) return '';
    final current = await _api.getCurrent(target.patientId);
    if (!current.isSuccess && current.error != _notFound) return current.error ?? '';
    // Mesmo cuidado do modelo de dieta: substituir a dieta de outra pessoa pede confirmação.
    if (current.isSuccess &&
        (!mounted ||
            !await askConfirmation(context,
                title: 'Substituir dieta do paciente',
                message: '${target.name} já tem uma dieta. A cópia substituirá o conteúdo dela. Deseja continuar?'))) {
      return '';
    }
    final meals = editorMeals(diet);
    final result = current.isSuccess
        ? await _api.update(current.value!.id, SaveDietRequest(meals, expectedVersion: current.value!.version, name: diet.name))
        : await _api.create(SaveDietRequest(meals, ownerId: target.patientId, name: diet.name));
    if (!result.isSuccess) return result.error ?? '';
    if (mounted) setState(() => _replicated = (target.patientId, target.name));
    return null;
  }

  // ---------- tela ----------

  @override
  Widget build(BuildContext context) {
    final diet = _diet;
    final children = <Widget>[
      if (!widget.embedded) ...[
        if (_target != null)
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(onPressed: () => goBackTo(context, _backHref), child: const Text('← Voltar')),
          ),
        Row(children: [Flexible(child: PageTitle(_title)), if (diet?.generatedByAi == true) const AiBadge()]),
      ],
      if (_target case final owner?) AiPlanHistory(studentId: owner, part: 'diet'),
      if (_error != null)
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
          AlertBox(_error!),
          if (_conflict) ChipButton(onPressed: _load, child: const Text('Recarregar versão atual')),
        ]),
      if (_info != null) AlertBox(_info!, kind: AlertKind.info),
      if (_replicated case (final id, final name)) _replicatedToast(context, id, name),
      if (_loading)
        const Skeleton.cards(count: 3)
      else if (diet == null && !_editing)
        AppCard(
          child: EmptyState(
            iconName: 'clipboard-check',
            title: _unavailable ? 'Dieta indisponível' : 'Nenhuma dieta prescrita',
            description: _unavailable
                ? 'Não foi possível acessar a dieta deste paciente.'
                : _canCreate
                    ? _target == null
                        ? 'Crie sua primeira dieta.'
                        : 'Crie a primeira prescrição para este paciente.'
                    : 'A dieta aparecerá aqui quando o nutricionista fizer a prescrição.',
            action: _canCreate ? AppButton(label: 'Criar dieta', onPressed: _startCreate) : null,
          ),
        )
      else if (_editing)
        DietEditor(
          key: ValueKey(diet?.id),
          initialMeals: editorMeals(diet),
          initialFoodNames: editorFoodNames(diet),
          showName: true,
          name: _dietName,
          nameChanged: (v) => _dietName = v,
          saving: _saving,
          onSave: _save,
          onCancel: _cancelEdit,
          mesaBuilder: (_, m) => DietMesa(
            meals: m.meals,
            foods: m.foods,
            activeId: m.activeId,
            onPickMeal: m.onPickMeal,
            ghost: m.ghost,
            justAdded: m.justAdded,
            raised: m.raised,
          ),
        )
      else if (diet != null) ...[
        DietView(
          key: ValueKey(diet.id),
          diet: diet,
          logs: _logs,
          isOwner: _canLog,
          canEdit: _canEditDiet,
          onEdit: _startEdit,
          onLogged: _mealRegistered,
          onLogRemoved: _logRemoved,
        ),
        if (_target != null || !diet.isReadOnly || _canReplicate) _meta(context, diet),
        if (!_isAdmin) _mealLogs(context),
        if (_showHistory && !diet.isReadOnly) _historySection(context),
      ],
    ];
    final content = [
      for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.x2), w],
    ];
    if (widget.embedded) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content);
    // Coluna inteira, não ListView preguiçoso: a mesa (miniatura flutuante) mora na DietView
    // e não pode sumir quando ela sai da tela. O fim tem espaço para a miniatura não cobrir
    // a última linha.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4 + 144),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
    );
  }

  Widget _replicatedToast(BuildContext context, String id, String name) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.successBg,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Semantics(
          liveRegion: true,
          child: Text('Dieta replicada para $name.', style: TextStyle(color: c.successText, fontSize: 14.4)),
        ),
        ChipButton(onPressed: () => context.go('/pacientes/$id/dieta'), child: const Text('Abrir')),
        ChipButton(onPressed: () => context.go('/pacientes/$id/dieta?editar=true'), child: const Text('Editar')),
        ChipButton(onPressed: () => setState(() => _replicated = null), child: const Text('Fechar')),
      ]),
    );
  }

  Widget _meta(BuildContext context, Diet diet) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: 'Versão da dieta',
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 4, children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(text: 'v${diet.version}', style: mono(context, size: 14)),
                TextSpan(text: ' · última alteração por ${diet.lastAuthorName} · ${roleLabel(diet.lastAuthorRole)} · '),
                TextSpan(text: fmtDateTime(diet.updatedAt), style: mono(context, size: 14)),
                if (diet.isAdaptedByStudent) const TextSpan(text: ' · já adaptada pelo aluno'),
                if (diet.isReadOnly) const TextSpan(text: ' '),
              ]),
              style: TextStyle(color: c.textMuted, fontSize: 14),
            ),
            if (diet.isReadOnly) const StatusBadge('Somente leitura'),
          ]),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            if (!diet.isReadOnly)
              ChipButton(onPressed: _toggleHistory, child: Text(_showHistory ? 'Fechar histórico' : 'Histórico')),
            if (_canReplicate) ChipButton(onPressed: _startReplication, child: const Text('Replicar')),
          ]),
        ]),
      ),
    );
  }

  Widget _mealLogs(BuildContext context) {
    final c = context.colors;
    final logs = _logs;
    final days = <DateTime, List<MealLog>>{};
    for (final l in logs ?? const <MealLog>[]) {
      days.putIfAbsent(l.date, () => []).add(l);
    }
    final ordered = days.keys.toList()..sort((a, b) => b.compareTo(a));
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Semantics(
          header: true,
          child: Text('Refeições registradas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.text)),
        ),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Últimos '),
            TextSpan(text: '$_logDays', style: mono(context, size: 14)),
            const TextSpan(text: ' dias'),
          ]),
          style: TextStyle(color: c.textMuted),
        ),
        if (_logsError != null)
          Text(_logsError!, style: TextStyle(color: c.textMuted))
        else if (logs == null)
          const Skeleton(lines: 3)
        else if (logs.isEmpty)
          const EmptyState(compact: true, iconName: 'clipboard-check', description: 'Nenhuma refeição registrada no período.')
        else
          for (final day in ordered) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Text(fmtDate(day), style: mono(context, size: 13, weight: FontWeight.w700, color: c.textMuted)),
            ),
            for (final log in days[day]!..sort((a, b) => a.mealSortOrder.compareTo(b.mealSortOrder)))
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  Wrap(spacing: AppSpace.x1, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(log.mealName, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: fmt2(log.calories), style: mono(context, size: 14)),
                      unitSpan(context, 'kcal', 14),
                    ])),
                    if (log.deviatesFromDiet) const StatusBadge('Diferente da dieta'),
                  ]),
                  Text(log.items.map((i) => '${i.foodName} ${fmt2(i.grams)} g').join(' · '),
                      style: TextStyle(color: c.textMuted, fontSize: 14)),
                ]),
              ),
          ],
      ]),
    );
  }

  Widget _historySection(BuildContext context) {
    final c = context.colors;
    final history = _history;
    final revision = _revision;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Semantics(
          header: true,
          child: Text('Histórico da dieta', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.text)),
        ),
        if (_historyLoading)
          const Skeleton(lines: 3)
        else if (history == null || history.items.isEmpty)
          const EmptyState(compact: true, iconName: 'activity', description: 'Nenhuma revisão disponível.')
        else ...[
          for (final r in history.items)
            Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.x2,
                runSpacing: 4,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'v${r.version}', style: mono(context, size: 14)),
                      TextSpan(text: ' · ${r.authorName} · ${roleLabel(r.authorRole)} · '),
                      TextSpan(text: '${fmtShortDate(r.createdAt)} ${fmtTime(r.createdAt)}', style: mono(context, size: 14)),
                    ]),
                    style: TextStyle(color: c.text, fontSize: 14),
                  ),
                  ChipButton(onPressed: () => _openRevision(r.id), child: const Text('Ver')),
                ],
              ),
            ),
          if (_historyPages > 1)
            Semantics(
              container: true,
              label: 'Páginas do histórico da dieta',
              child: Row(children: [
                ChipButton(
                  onPressed: _historyLoading || history.page <= 1 ? null : () => _loadHistory(history.page - 1),
                  child: const Text('← Anteriores'),
                ),
                const SizedBox(width: AppSpace.x2),
                Text('${history.page} / $_historyPages', style: mono(context, color: c.textMuted)),
                const SizedBox(width: AppSpace.x2),
                ChipButton(
                  onPressed: _historyLoading || history.page >= _historyPages ? null : () => _loadHistory(history.page + 1),
                  child: const Text('Próximos →'),
                ),
              ]),
            ),
        ],
        if (revision != null)
          Container(
            padding: const EdgeInsets.only(top: AppSpace.x2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
              Text.rich(TextSpan(children: [
                const TextSpan(text: 'Versão '),
                TextSpan(text: '${revision.version}', style: mono(context, size: 16)),
              ]), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
              for (final meal in [...revision.content.meals]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
                Text.rich(TextSpan(children: [
                  TextSpan(text: meal.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const TextSpan(text: ' · '),
                  TextSpan(text: fmt2(meal.calories), style: mono(context, size: 14)),
                  unitSpan(context, 'kcal', 14),
                ]), style: TextStyle(color: c.text, fontSize: 14)),
            ]),
          ),
      ]),
    );
  }
}
