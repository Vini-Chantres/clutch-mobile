
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../api/training_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/library_models.dart';
import '../../training/text_key.dart';
import '../../training/training_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/training_kind_tabs.dart';
import '../../widgets/training/training_modal.dart';
import '../system_pages.dart';
import 'clutch_widgets.dart';
import '../plan_builder/plan_manager.dart';
import '../endurance/endurance_library_tab.dart';
import 'plans_page.dart' show plansPagePadding;

typedef PlanTarget = ({String id, String name});

/// `LibraryPage.razor` (`/biblioteca-treinos`): pastas fixas por divisão e as do personal,
/// cada uma com Feminino/Masculino; Treinos Clutch fixos antes dos do personal. A lista
/// "Meus treinos" é o PlanManager de sempre, filtrado.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.endurance, this.queryStudents = const []});

  /// A rota é `/biblioteca-treinos/endurance`.
  final bool endurance;

  /// `?aluno=` (vários): alunos marcados em Meus alunos para "Aplicar treino da biblioteca".
  final List<String> queryStudents;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const _sexes = [('F', 'Feminino'), ('M', 'Masculino')];

  late final _api = context.read<ApiClient>();
  late final _training = TrainingApi(_api);
  List<Exercise> _catalog = const [];
  List<PlanTarget> _targets = const [];
  List<PlanFolder> _folders = const [];
  ClutchPrograms? _programs;
  List<WorkoutPlanSummary> _plans = const [];
  final Map<String, String> _levels = {};
  late final bool _isAdmin = context.read<AuthState>().currentUser?.role == Roles.admin;
  final _query = TextEditingController();
  String? _openFolder;
  String _openSex = 'F';
  String? _movingPlan;
  String? _error;
  ({String text, String? planId})? _notice;

  bool _creatingFolder = false, _renaming = false, _confirmDelete = false, _folderBusy = false;
  final _folderName = TextEditingController();

  bool get _isPersonal => context.read<AuthState>().currentUser?.role == Roles.personal;
  bool get _isEndurance => _isPersonal && widget.endurance;

  String? get _q => _query.text.trim().isEmpty ? null : _query.text.trim();
  bool get _searching => _q != null;
  PlanFolder? get _folder => _folders.where((f) => f.id == _openFolder).firstOrNull;
  List<String> get _preselected =>
      widget.queryStudents.where((id) => _targets.any((t) => t.id == id)).toSet().toList();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    _folderName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _training.listExercises(),
      _training.listPlanFolders(),
      _training.listClutchPrograms(),
      if (!_isAdmin) DashboardApi(_api).studentRoster(),
    ]);
    if (!mounted) return;
    setState(() {
      if (results[0].isSuccess) _catalog = results[0].value as List<Exercise>;
      if (results[1].isSuccess) _folders = results[1].value as List<PlanFolder>;
      if (results[2].isSuccess) _programs = results[2].value as ClutchPrograms?;
      if (results.length > 3 && results[3].isSuccess) {
        _targets = [
          for (final s in results[3].value as List<StudentRosterItem>) (id: s.studentId, name: s.name),
        ]..sort((a, b) => a.name.compareTo(b.name));
      }
    });
  }

  // `OnPlansLoaded` do PlanManager.
  void _plansLoaded(List<WorkoutPlanSummary> plans) => setState(() => _plans = plans.where((p) => p.active).toList());

  // Pasta de outro dono (ex.: a do admin num modelo global) não aparece: conta como "Sem pasta".
  String? _folderOf(WorkoutPlanSummary plan) =>
      plan.folderId != null && _folders.any((f) => f.id == plan.folderId) ? plan.folderId : null;

  // `Filter` do PlanManager.
  bool _showsInList(WorkoutPlanSummary plan) {
    if (_searching) return TextKey.contains(plan.name, _q);
    if (_openFolder != null) return _folderOf(plan) == _openFolder && plan.librarySex == _openSex;
    return _folderOf(plan) == null;
  }

  String? get _listTitle => _searching
      ? 'Meus treinos'
      : _openFolder != null
          ? 'Meus treinos · ${_sexLabel(_openSex)}'
          : null;

  String get _emptyText => _searching
      ? 'Nenhum treino seu com esse nome.'
      : _openFolder != null
          ? 'Nenhum treino seu nesta subpasta. Use "Mover" ou arraste um card para cá.'
          : 'Nenhum treino solto.';

  List<ClutchProgram> get _all => _programs?.treinos ?? const [];

  List<ClutchProgram> _programsIn(String folderId, String sex) =>
      _all.where((p) => p.folderId == folderId && p.sex == sex).toList();

  int _countIn(String folderId, String sex) =>
      _programsIn(folderId, sex).length + _plans.where((p) => _folderOf(p) == folderId && p.librarySex == sex).length;

  String _levelOf(ClutchProgram program) =>
      _levels.putIfAbsent(program.id, () => ClutchProgramMath.defaultLevel(program));

  static String _sexLabel(String sex) => sex == 'F' ? 'Feminino' : 'Masculino';

  // `_manager.ReloadAsync()`.
  final _managerKey = GlobalKey<PlanManagerState>();

  Future<void> _reloadManager() async => _managerKey.currentState?.reload();

  void _open(String folderId, String sex) => setState(() {
        _openFolder = folderId;
        _openSex = sex;
        _renaming = _confirmDelete = false;
      });

  void _closeFolder() => setState(() {
        _openFolder = null;
        _renaming = _confirmDelete = false;
      });

  Future<void> _move(String planId, String? folderId, String? sex) async {
    setState(() {
      _movingPlan = null;
      _error = null;
    });
    final result = await _training.placeTemplate(planId, folderId, sex);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    await _reloadManager();
  }

  Future<void> _createFolder() async {
    setState(() {
      _folderBusy = true;
      _error = null;
    });
    final result = await _training.createPlanFolder(_folderName.text);
    if (!mounted) return;
    setState(() {
      _folderBusy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _folders = [..._folders, result.value!];
      _creatingFolder = false;
    });
  }

  Future<void> _rename() async {
    final id = _openFolder;
    if (id == null) return;
    setState(() {
      _folderBusy = true;
      _error = null;
    });
    final result = await _training.renamePlanFolder(id, _folderName.text);
    if (!mounted) return;
    setState(() {
      _folderBusy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _folders = [for (final f in _folders) f.id == id ? result.value! : f];
      _renaming = false;
    });
  }

  Future<void> _deleteFolder() async {
    final id = _openFolder;
    if (id == null) return;
    setState(() {
      _folderBusy = true;
      _error = null;
    });
    final result = await _training.deletePlanFolder(id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _folderBusy = false;
        _error = result.error;
      });
      return;
    }
    setState(() {
      _folderBusy = false;
      _folders = _folders.where((f) => f.id != id).toList();
      _confirmDelete = false;
      _openFolder = null;
    });
    await _reloadManager();
  }

  Future<void> _openProgram(ClutchProgram program, String level) async {
    _levels[program.id] = level;
    final folderName = _folders.where((f) => f.id == program.folderId).firstOrNull?.name;
    await showSideDrawer<void>(
      context,
      title: program.nome,
      eyebrow: 'Treinos Clutch',
      subtitle: '${folderName ?? ''} · ${_sexLabel(program.sex)}',
      builder: (drawer) => StatefulBuilder(
        builder: (drawer, setDrawer) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClutchProgramDetail(
              program: program,
              level: _levelOf(program),
              levelChanged: (l) {
                setState(() => _levels[program.id] = l);
                setDrawer(() {});
              },
              rules: _programs?.regras,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                if (!_isAdmin)
                  AppButton.primary(
                    label: 'Aplicar a alunos',
                    onPressed: () {
                      Navigator.of(drawer).pop();
                      _startApply(program, _levelOf(program));
                    },
                  ),
                AppButton(
                  label: _copying ? 'Salvando...' : 'Salvar cópia em Meus treinos',
                  onPressed: _copying
                      ? null
                      : () async {
                          setDrawer(() => _copying = true);
                          final ok = await _saveCopy(program, _levelOf(program));
                          if (drawer.mounted) {
                            setDrawer(() {});
                            if (ok) Navigator.of(drawer).pop();
                          }
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGuide(String level) async {
    final guide = await ClutchGuideAsset.load();
    if (!mounted) return;
    await showSideDrawer<void>(
      context,
      title: guide.titulo,
      subtitle: guide.subtitulo,
      eyebrow: 'Treinos Clutch',
      builder: (_) => ClutchLevelGuideView(guide: guide, focus: level),
    );
  }

  bool _copying = false;

  Future<bool> _saveCopy(ClutchProgram program, String level) async {
    setState(() {
      _copying = true;
      _error = null;
    });
    final result = await _training.copyClutchProgram(program.id, level);
    if (!mounted) return false;
    setState(() {
      _copying = false;
      if (!result.isSuccess) {
        _error = result.error;
      } else {
        _notice = (text: 'Cópia salva em Meus treinos: ${result.value!.name}.', planId: result.value!.id);
      }
    });
    if (!result.isSuccess) return false;
    await _reloadManager();
    return true;
  }

  Future<void> _startApply(ClutchProgram program, String level) async {
    final selected = {..._preselected};
    var busy = false;
    await showTrainingModal<void>(
      context,
      label: 'Aplicar a alunos',
      maxWidth: 480,
      builder: (modal) => StatefulBuilder(builder: (modal, setModal) {
        final c = modal.colors;
        final n = selected.length;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Aplicar a alunos', style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: AppSpace.x1),
            Text(
              '${program.nome} · ${ClutchLevels.label(level)}. Cada aluno recebe um plano próprio, que pode ser editado depois.',
              style: TextStyle(color: c.textMuted),
            ),
            const SizedBox(height: AppSpace.x2),
            if (_targets.isEmpty)
              Text('Nenhum aluno vinculado.', style: TextStyle(color: c.textMuted))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 288),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final t in _targets)
                      CheckboxListTile(
                        value: selected.contains(t.id),
                        onChanged: (on) => setModal(() => on == true ? selected.add(t.id) : selected.remove(t.id)),
                        title: Text(t.name, style: TextStyle(color: c.text)),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        activeColor: c.accent,
                        dense: true,
                      ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpace.x2),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                AppButton.primary(
                  label: busy ? 'Aplicando...' : 'Aplicar a $n ${n == 1 ? 'aluno' : 'alunos'}',
                  onPressed: n == 0 || busy
                      ? null
                      : () async {
                          setModal(() => busy = true);
                          final done = await _apply(program, level, selected.toList());
                          if (!modal.mounted) return;
                          setModal(() => busy = false);
                          if (done) Navigator.of(modal).pop();
                        },
                ),
                AppButton(label: 'Cancelar', onPressed: busy ? null : () => Navigator.of(modal).pop()),
              ],
            ),
          ],
        );
      }),
    );
  }

  Future<bool> _apply(ClutchProgram program, String level, List<String> students) async {
    setState(() => _error = null);
    final result = await _training.applyClutchProgram(program.id, level, students);
    if (!mounted) return false;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return false;
    }
    final failed = result.value!.where((r) => r.error != null).toList();
    final done = result.value!.length - failed.length;
    setState(() => _notice = (
          text: failed.isEmpty
              ? '${program.nome} (${ClutchLevels.label(level)}) aplicado a $done ${done == 1 ? 'aluno' : 'alunos'}.'
              : 'Aplicado a $done; não foi possível aplicar a ${failed.length}: ${failed.first.error}',
          planId: null,
        ));
    return true;
  }

  Widget _programCard(ClutchProgram program) => ClutchProgramCard(
        key: ValueKey(program.id),
        program: program,
        level: _levelOf(program),
        highlight: _q,
        levelChanged: (l) => setState(() => _levels[program.id] = l),
        canApply: !_isAdmin,
        onView: (l) => _openProgram(program, l),
        onApply: (l) => _startApply(program, l),
        onGuide: _openGuide,
      );

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.x3, bottom: AppSpace.x1),
        child: Semantics(
          header: true,
          child: Text(text, style: TextStyle(color: context.colors.text, fontSize: 16.8, fontWeight: FontWeight.w800)),
        ),
      );

  Widget _cards(List<ClutchProgram> programs) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [for (final p in programs) _programCard(p)],
      );

  Widget _sexChip(String folderId, String key, String label, {bool selected = false, VoidCallback? onTap}) => ChipButton(
        selected: selected,
        onPressed: onTap,
        child: Text.rich(TextSpan(children: [
          TextSpan(text: label),
          TextSpan(text: '  ${_countIn(folderId, key)}', style: const TextStyle(fontFamily: AppFonts.mono)),
        ])),
      );

  Widget _inlineForm({required String hint, required String submit, required VoidCallback onSubmit, required VoidCallback onCancel}) =>
      Padding(
        padding: const EdgeInsets.only(top: AppSpace.x1, bottom: AppSpace.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: hint,
              child: AppTextField(controller: _folderName, hint: hint, maxLength: 60, onSubmitted: (_) => onSubmit()),
            ),
            const SizedBox(height: AppSpace.x1),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton.primary(label: submit, onPressed: _folderBusy ? null : onSubmit),
              AppButton(label: 'Cancelar', onPressed: onCancel),
            ]),
          ],
        ),
      );

  /// `BeforeList` do PlanManager: busca, pasta aberta ou a grade de pastas.
  List<Widget> _beforeList() {
    final c = context.colors;
    if (_searching) {
      final found = _all.where((p) => TextKey.contains(p.nome, _q)).toList();
      return [
        _sectionTitle('Treinos Clutch'),
        if (found.isEmpty) Text('Nenhum Treino Clutch com esse nome.', style: TextStyle(color: c.textMuted)),
        _cards(found),
      ];
    }
    final folder = _folder;
    if (folder != null) {
      final natives = _programsIn(folder.id, _openSex);
      return [
        Semantics(
          container: true,
          label: 'Caminho',
          child: Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChipButton(onPressed: _closeFolder, child: const Text('Biblioteca')),
              ExcludeSemantics(child: Text('/', style: TextStyle(color: c.textMuted))),
              Text(folder.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
              if (!folder.isFixed) ...[
                ChipButton(
                  onPressed: () => setState(() {
                    _renaming = true;
                    _confirmDelete = false;
                    _folderName.text = folder.name;
                  }),
                  child: const Text('Renomear'),
                ),
                ChipButton(onPressed: () => setState(() => _confirmDelete = true), child: const Text('Excluir')),
              ],
            ],
          ),
        ),
        if (_renaming)
          _inlineForm(
            hint: 'Novo nome da pasta',
            submit: 'Salvar',
            onSubmit: _rename,
            onCancel: () => setState(() => _renaming = false),
          ),
        if (_confirmDelete)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: AlertBox.rich(
              WidgetSpan(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.x1,
                  children: [
                    Text(
                      'Excluir a pasta "${folder.name}"? Os treinos dela voltam para "Sem pasta"; nenhum treino é apagado.',
                      style: TextStyle(color: c.successText),
                    ),
                    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                      AppButton.danger(label: 'Excluir pasta', onPressed: _folderBusy ? null : _deleteFolder),
                      AppButton(label: 'Cancelar', onPressed: () => setState(() => _confirmDelete = false)),
                    ]),
                  ],
                ),
              ),
              kind: AlertKind.info,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1, bottom: AppSpace.x2),
          child: Wrap(spacing: AppSpace.x1, children: [
            for (final (key, label) in _sexes)
              _sexChip(folder.id, key, label, selected: key == _openSex, onTap: () => setState(() => _openSex = key)),
          ]),
        ),
        if (natives.isNotEmpty) ...[
          _sectionTitle('Treinos Clutch · ${_sexLabel(_openSex)}'),
          _cards(natives),
        ],
      ];
    }
    return [
      if (_creatingFolder)
        _inlineForm(
          hint: 'Nome da pasta',
          submit: 'Criar pasta',
          onSubmit: _createFolder,
          onCancel: () => setState(() => _creatingFolder = false),
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [
          for (final item in _folders)
            AppCard(
              outlined: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.x1,
                children: [
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => _open(item.id, _openSex),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: kMinTouch),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(item.name,
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 16.8)),
                        ),
                      ),
                    ),
                  ),
                  Wrap(spacing: AppSpace.x1, children: [
                    for (final (key, label) in _sexes) _sexChip(item.id, key, label, onTap: () => _open(item.id, key)),
                  ]),
                ],
              ),
            ),
        ],
      ),
      _sectionTitle('Sem pasta'),
    ];
  }

  /// `CardActions` do PlanManager: "Mover" só nos treinos do próprio personal.
  Widget _moveAction(WorkoutPlanSummary plan) {
    if (plan.isReadOnly) return const SizedBox.shrink();
    final c = context.colors;
    final open = _movingPlan == plan.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Semantics(
          expanded: open,
          child: ChipButton(
            onPressed: () => setState(() => _movingPlan = open ? null : plan.id),
            child: const Text('Mover'),
          ),
        ),
        if (open)
          Container(
            margin: const EdgeInsets.only(top: AppSpace.x1),
            padding: const EdgeInsets.all(AppSpace.x2),
            constraints: const BoxConstraints(minWidth: 256),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                for (final folder in _folders)
                  Row(children: [
                    Expanded(child: Text(folder.name, style: TextStyle(color: c.text))),
                    for (final (key, _) in _sexes)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpace.x1),
                        child: ChipButton(
                          onPressed: () => _move(plan.id, folder.id, key),
                          child: Text(key == 'F' ? 'Fem' : 'Masc'),
                        ),
                      ),
                  ]),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ChipButton(onPressed: () => _move(plan.id, null, null), child: const Text('Sem pasta')),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final preselected = _preselected.length;
    final toolbar = [
      if (!_searching && _openFolder == null)
        AppButton(
          label: '+ Nova pasta',
          onPressed: () => setState(() {
            _creatingFolder = true;
            _folderName.clear();
          }),
        ),
    ];
    return ListView(
      padding: plansPagePadding,
      children: [
        const PageTitle('Biblioteca de treinos'),
        const SizedBox(height: AppSpace.x2),
        if (_isPersonal) ...[
          TrainingKindTabs(
            endurance: _isEndurance,
            enduranceChanged: (e) => context.go(e ? '/biblioteca-treinos/endurance' : '/biblioteca-treinos'),
          ),
          const SizedBox(height: AppSpace.x2),
        ],
        if (_isEndurance)
          const EnduranceLibraryTab()
        else ...[
          Text('Treinos Clutch prontos e os seus, organizados por divisão.', style: TextStyle(color: c.textMuted)),
          if (preselected > 0)
            InlineNote(
              '',
              live: true,
              span: TextSpan(children: [
                const TextSpan(text: 'Escolha um Treino Clutch e o nível: '),
                TextSpan(text: '$preselected', style: mono(context, color: c.text)),
                TextSpan(text: ' ${preselected == 1 ? 'aluno já vem marcado' : 'alunos já vêm marcados'} ao aplicar.'),
              ]),
            ),
          const SizedBox(height: AppSpace.x2),
          Semantics(
            label: 'Buscar treino pelo nome',
            child: AppTextField(
              controller: _query,
              hint: 'Buscar treino pelo nome',
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.search,
            ),
          ),
          const SizedBox(height: AppSpace.x2),
          if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x1)],
          if (_notice case final notice?) ...[
            AlertBox.rich(
              WidgetSpan(
                child: Wrap(
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(notice.text, style: TextStyle(color: c.successText)),
                    if (notice.planId case final planId?)
                      ChipButton(
                          onPressed: () => context.go('/treinos/$planId?editar=true'), child: const Text('Editar')),
                  ],
                ),
              ),
              kind: AlertKind.success,
            ),
            const SizedBox(height: AppSpace.x1),
          ],
          // O OnCardDragStart do APP fica de fora: no celular o "Mover" cobre o arrastar.
          PlanManager(
            key: _managerKey,
            studentId: null,
            catalog: _catalog,
            templateMode: true,
            replicationTargets: [for (final t in _targets) WorkoutPlanTarget(t.id, t.name)],
            filter: _showsInList,
            highlight: _q,
            listTitle: _listTitle,
            emptyListText: _emptyText,
            onPlansLoaded: _plansLoaded,
            beforeList: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _beforeList()),
            cardActions: _moveAction,
            toolbarExtra: toolbar,
          ),
        ],
      ],
    );
  }
}
