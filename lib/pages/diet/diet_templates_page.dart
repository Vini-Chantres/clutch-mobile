import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/diet_templates_api.dart';
import '../../api/diets_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt;
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';
import 'diet_editor.dart';

/// Refeições do modelo como entrada do editor/da dieta (só gramas: o modelo não tem medida).
List<DietMealInput> templateToInputs(DietTemplate? template) {
  if (template == null) return const [];
  final meals = [...template.meals]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return [
    for (final m in meals)
      DietMealInput(m.name, m.time, m.sortOrder, m.observations, [
        for (final i in m.items) DietItemInput(i.foodId, i.grams),
      ]),
  ];
}

/// `DietTemplates.razor` (`/dietas-padrao`): o admin cria e edita os modelos globais; a
/// nutricionista escolhe um para criar ou substituir a própria dieta.
class DietTemplatesPage extends StatefulWidget {
  const DietTemplatesPage({super.key});

  @override
  State<DietTemplatesPage> createState() => _DietTemplatesPageState();
}

class _DietTemplatesPageState extends State<DietTemplatesPage> {
  late final _api = DietTemplatesApi(context.read<ApiClient>());
  late final _diets = DietsApi(context.read<ApiClient>());
  late final _isAdmin = context.read<AuthState>().currentUser?.role == 'admin';
  final _name = TextEditingController();
  List<DietTemplateSummary>? _templates;
  DietTemplate? _editingTemplate, _preview;
  bool _loading = true, _editing = false, _saving = false, _applying = false;
  int _editorKey = 0;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.list();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _templates = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  void _startCreate() {
    if (_editing) return _cancelEdit();
    setState(() {
      _editingTemplate = null;
      _name.text = '';
      _error = _info = null;
      _preview = null;
      _editing = true;
      _editorKey++;
    });
  }

  Future<void> _startEdit(String id) async {
    final result = await _api.get(id);
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _editingTemplate = result.value;
      _name.text = result.value!.name;
      _error = _info = null;
      _preview = null;
      _editing = true;
      _editorKey++;
    });
  }

  void _cancelEdit() {
    if (_saving) return;
    setState(() {
      _editing = false;
      _editingTemplate = null;
      _name.text = '';
    });
  }

  Future<void> _save(List<DietMealInput> meals) async {
    setState(() => _error = _info = null);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Informe o nome do modelo.');
      return;
    }
    setState(() => _saving = true);
    final editing = _editingTemplate;
    final result = editing == null
        ? await _api.create(SaveDietTemplateRequest(name, meals))
        : await _api.update(editing.id, SaveDietTemplateRequest(name, meals, expectedVersion: editing.version));
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() {
      _editing = false;
      _editingTemplate = null;
      _info = 'Modelo de dieta salvo.';
    });
    await _load();
  }

  Future<void> _showPreview(String id) async {
    final result = await _api.get(id);
    if (!mounted) return;
    setState(() => result.isSuccess ? _preview = result.value : _error = result.error);
  }

  Future<void> _apply(String id) async {
    final ownerId = context.read<AuthState>().currentUser?.id;
    if (_applying || ownerId == null) return;
    setState(() {
      _applying = true;
      _error = _info = null;
    });
    void fail(String? error) => setState(() {
          _error = error;
          _applying = false;
        });

    final template = await _api.get(id);
    if (!mounted) return;
    if (!template.isSuccess) return fail(template.error);

    final current = await _diets.getCurrent();
    if (!mounted) return;
    if (!current.isSuccess && current.error != 'Dieta não encontrada.') return fail(current.error);
    if (current.isSuccess &&
        !await askConfirmation(context,
            title: 'Substituir dieta atual',
            message: 'O modelo substituirá o conteúdo da sua dieta atual. Deseja continuar?')) {
      if (mounted) setState(() => _applying = false);
      return;
    }

    final meals = templateToInputs(template.value);
    final result = current.isSuccess
        ? await _diets.update(current.value!.id, SaveDietRequest(meals, expectedVersion: current.value!.version))
        : await _diets.create(SaveDietRequest(meals, ownerId: ownerId));
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (result.isSuccess) {
        _info = 'Modelo "${template.value!.name}" aplicado à sua dieta.';
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _deactivate(String id) async {
    if (!await askConfirmation(context,
        title: 'Desativar modelo de dieta',
        message: 'O modelo deixará de aparecer para os personais. Deseja continuar?')) {
      return;
    }
    final result = await _api.deactivate(id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() {
      _preview = null;
      _info = 'Modelo de dieta desativado.';
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final templates = _templates;
    final editing = _editingTemplate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Biblioteca de dietas'),
        const SizedBox(height: AppSpace.x1),
        Text(
            _isAdmin
                ? 'Crie modelos globais para os personais.'
                : 'Escolha um modelo global para criar ou substituir a sua dieta.',
            style: TextStyle(color: c.textMuted)),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],
        if (_isAdmin) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: _editing ? 'Fechar' : 'Nova dieta padrão', onPressed: _startCreate),
          ),
          const SizedBox(height: AppSpace.x2),
        ],
        if (_editing) ...[
          AppTextField(label: 'Nome do modelo', controller: _name, maxLength: 120),
          const SizedBox(height: AppSpace.x2),
          DietEditor(
            key: ValueKey(_editorKey),
            initialMeals: templateToInputs(editing),
            initialFoodNames: {
              for (final i in editing?.meals.expand((m) => m.items) ?? const <DietTemplateItem>[])
                i.foodId: i.foodName,
            },
            saving: _saving,
            saveLabel: 'Salvar modelo',
            onSave: _save,
            onCancel: _cancelEdit,
          ),
          const SizedBox(height: AppSpace.x2),
        ],
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (!_editing && (templates == null || templates.isEmpty))
          const EmptyState(
            iconName: 'clipboard-check',
            title: 'Nenhuma dieta padrão',
            description: 'O administrador ainda não cadastrou modelos de dieta.',
          )
        else if (!_editing)
          for (final t in templates!) _templateRow(context, t),
        if (_preview != null && !_editing) ...[const SizedBox(height: AppSpace.x2), _previewCard(context, _preview!)],
      ],
    );
  }

  /// `.link-list li`: nome e data em cima, ações embaixo, separados por linha de 1 px.
  Widget _templateRow(BuildContext context, DietTemplateSummary t) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(style: TextStyle(color: c.text), children: [
            TextSpan(text: t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            const TextSpan(text: ' · atualizado em '),
            TextSpan(text: fmtDate(t.updatedAt), style: mono(context, size: 14)),
          ])),
          Wrap(
            spacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChipButton(onPressed: () => _showPreview(t.id), child: const Text('Ver')),
              if (_isAdmin) ...[
                ChipButton(onPressed: () => _startEdit(t.id), child: const Text('Editar')),
                ChipButton(onPressed: () => _deactivate(t.id), child: const Text('Desativar')),
              ] else
                AppButton(label: 'Usar modelo', onPressed: _applying ? null : () => _apply(t.id)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _previewCard(BuildContext context, DietTemplate preview) {
    final c = context.colors;
    final meals = [...preview.meals]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return Semantics(
      container: true,
      label: preview.name,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x1,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(preview.name,
                        style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                ),
                ChipButton(onPressed: () => setState(() => _preview = null), child: const Text('Fechar')),
              ],
            ),
            for (final meal in meals)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: AppSpace.x1, children: [
                      Text(meal.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                      if (meal.time case final time? when time.length >= 5)
                        Text(time.substring(0, 5), style: mono(context, color: c.text)),
                    ]),
                    Text.rich(
                      TextSpan(children: [
                        for (final (index, item) in meal.items.indexed) ...[
                          if (index > 0) const TextSpan(text: ' · '),
                          TextSpan(text: '${item.foodName} '),
                          TextSpan(text: '${formatDecimalPt(item.grams)} g', style: mono(context, size: 14)),
                        ],
                      ]),
                      style: TextStyle(color: c.textMuted),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
