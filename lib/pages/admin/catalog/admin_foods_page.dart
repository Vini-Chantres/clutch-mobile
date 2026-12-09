import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/foods_api.dart';
import '../../../nutrition/nutrition_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../training/training_models.dart' show Json, formatDecimalPt;
import '../../../widgets/app_icon.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/pager.dart';
import '../../../widgets/surfaces.dart';
import '../../home/home_widgets.dart' show unitSpan;
import '../../links/link_widgets.dart' show MutedText, SectionTitle, feedbackBoxes;
import '../../system_pages.dart';
import 'catalog_picker.dart';

const _pageSize = 50;
const _importBatchSize = 100;
const _maxImportBytes = 10 * 1024 * 1024;

/// Lê `{ "foods": [ ... ] }` (chave sem diferença de maiúscula, como o `JsonSerializerDefaults.Web`).
/// Nulo = arquivo inválido; lista vazia = arquivo sem alimentos.
List<Json>? parseFoodImportFile(String text) {
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) return null;
    final key = decoded.keys.where((k) => k.toLowerCase() == 'foods').firstOrNull;
    final foods = key == null ? null : decoded[key];
    if (foods == null) return const [];
    if (foods is! List || foods.any((f) => f is! Map<String, dynamic>)) return null;
    return foods.cast<Json>();
  } on FormatException {
    return null;
  }
}

class _ServingForm {
  _ServingForm([String name = '', double grams = 100])
    : name = TextEditingController(text: name),
      grams = TextEditingController(text: formatDecimalPt(grams));
  final TextEditingController name, grams;

  void dispose() {
    name.dispose();
    grams.dispose();
  }
}

class _FoodForm {
  _FoodForm([Food? food])
    : id = food?.id,
      version = food?.version ?? 0,
      source = food?.source,
      externalId = food?.externalId,
      name = TextEditingController(text: food?.name ?? ''),
      group = TextEditingController(text: food?.group ?? ''),
      macros = [
        for (final v in [food?.calories, food?.protein, food?.carbohydrates, food?.fat, food?.fiber])
          TextEditingController(text: formatDecimalPt(v ?? 0)),
      ],
      servings = [for (final s in food?.servings ?? const <FoodServing>[]) _ServingForm(s.name, s.grams)];

  final String? id, source, externalId;
  final int version;
  final TextEditingController name, group;

  /// Energia, proteína, carboidrato, gordura e fibra, nessa ordem.
  final List<TextEditingController> macros;
  final List<_ServingForm> servings;

  void dispose() {
    name.dispose();
    group.dispose();
    for (final m in macros) {
      m.dispose();
    }
    for (final s in servings) {
      s.dispose();
    }
  }
}

/// `Foods.razor` (`/admin/alimentos`): busca paginada na API, cadastro com medidas caseiras e a
/// importação de `{ "foods": [...] }` em lotes de 100 (rodar de novo continua sem duplicar).
class AdminFoodsPage extends StatefulWidget {
  const AdminFoodsPage({super.key, this.pick = pickCatalogFile});

  final CatalogPicker pick;

  @override
  State<AdminFoodsPage> createState() => _AdminFoodsPageState();
}

class _AdminFoodsPageState extends State<AdminFoodsPage> {
  late final _api = FoodsApi(context.read<ApiClient>());
  final _search = TextEditingController();

  FoodPage? _page;
  _FoodForm? _form;
  bool _saving = false, _importing = false;
  int _importDone = 0, _importTotal = 0;
  List<FoodImportFailure> _importFailures = [];
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void dispose() {
    _search.dispose();
    _form?.dispose();
    super.dispose();
  }

  Future<void> _load(int page) async {
    final text = _search.text.trim();
    final result = await _api.search(text.isEmpty ? null : text, page < 1 ? 1 : page, _pageSize);
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _page = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  void _openForm([Food? food]) => setState(() {
    _info = null;
    _form?.dispose();
    _form = _FoodForm(food);
  });

  void _closeForm() => setState(() {
    _form?.dispose();
    _form = null;
  });

  Future<void> _save() async {
    final form = _form;
    if (form == null) return;
    final name = form.name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Informe o nome do alimento.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    double num(TextEditingController c) => parseDecimal(c.text) ?? 0;
    final servings = [
      for (final s in form.servings)
        if (s.name.text.trim().isNotEmpty) FoodServingInput(s.name.text.trim(), num(s.grams)),
    ];
    final group = form.group.text.trim().isEmpty ? null : form.group.text.trim();
    final request = SaveFoodRequest(
      expectedVersion: form.id == null ? null : form.version,
      name: name,
      calories: num(form.macros[0]),
      protein: num(form.macros[1]),
      carbohydrates: num(form.macros[2]),
      fat: num(form.macros[3]),
      fiber: num(form.macros[4]),
      source: form.source,
      externalId: form.externalId,
      servings: servings,
      group: group,
    );
    final result = form.id == null ? await _api.create(request) : await _api.update(form.id!, request);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() => _info = '${result.value!.name} salvo.');
    _closeForm();
    await _load(_page?.page ?? 1);
  }

  Future<void> _delete(Food food) async {
    if (!await askConfirmation(
      context,
      title: 'Excluir alimento',
      message: 'Confirma a exclusão de ${food.name}? Alimento em uso em alguma dieta não pode ser excluído.',
    )) {
      return;
    }
    setState(() => _error = null);
    final result = await _api.delete(food.id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() => _info = '${food.name} excluído.');
    await _load(_page?.page ?? 1);
  }

  Future<void> _import() async {
    final file = await widget.pick(FileType.any);
    if (file == null || !mounted) return;
    setState(() {
      _error = null;
      _info = null;
      _importFailures = [];
    });
    final foods = file.size > _maxImportBytes
        ? null
        : parseFoodImportFile(utf8.decode(await file.read(), allowMalformed: true));
    if (!mounted) return;
    if (foods == null) {
      setState(() => _error = 'Arquivo inválido. Use um JSON no formato { "foods": [ ... ] }.');
      return;
    }
    if (foods.isEmpty) {
      setState(() => _error = 'O arquivo não tem alimentos.');
      return;
    }

    setState(() {
      _importing = true;
      _importTotal = foods.length;
      _importDone = 0;
    });
    var created = 0, updated = 0, unchanged = 0;
    for (var i = 0; i < foods.length; i += _importBatchSize) {
      final batch = foods.sublist(i, (i + _importBatchSize).clamp(0, foods.length));
      final result = await _api.import(batch);
      if (!mounted) return;
      if (!result.isSuccess) {
        setState(() {
          _importing = false;
          _error =
              'A importação parou em $_importDone de $_importTotal: ${result.error} Rodar de novo continua sem duplicar.';
        });
        await _load(1);
        return;
      }
      final r = result.value!;
      created += r.created;
      updated += r.updated;
      unchanged += r.unchanged;
      setState(() {
        _importFailures.addAll(r.failures);
        _importDone += batch.length;
      });
    }
    setState(() {
      _importing = false;
      _info =
          'Importação concluída: $created criados, $updated atualizados, $unchanged sem mudança'
          '${_importFailures.isNotEmpty ? ', ${_importFailures.length} com erro.' : '.'}';
    });
    await _load(1);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x4),
      children: [
        const PageTitle('Alimentos'),
        const SizedBox(height: AppSpace.x2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AppTextField(
                key: const ValueKey('food-search'),
                label: 'Buscar alimento',
                hint: 'Buscar por nome',
                controller: _search,
                maxLength: 120,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _load(1),
              ),
            ),
            const SizedBox(width: AppSpace.x1),
            ChipButton(onPressed: () => _load(1), child: const Text('Buscar')),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            AppButton(label: 'Novo alimento', onPressed: () => _openForm()),
            AppButton(
              label: _importing ? 'Importando $_importDone/$_importTotal...' : 'Importar arquivo',
              onPressed: _importing ? null : _import,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        for (final w in feedbackBoxes(_error, _info)) ...[w, const SizedBox(height: AppSpace.x2)],
        if (_importFailures.isNotEmpty) ...[_failures(), const SizedBox(height: AppSpace.x2)],
        if (_form != null) ...[_formCard(_form!), const SizedBox(height: AppSpace.x2)],
        if (page == null)
          const Skeleton.cards(count: 3)
        else if (page.items.isEmpty)
          const EmptyState(
            iconName: 'clipboard-check',
            title: 'Nenhum alimento',
            description: 'Cadastre um alimento ou importe uma base.',
          )
        else ...[
          Text.rich(
            TextSpan(
              style: TextStyle(color: context.colors.textMuted),
              children: [
                TextSpan(text: '${page.total}', style: monoInherit),
                const TextSpan(text: ' alimento(s)'),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          for (final food in page.items) ...[_row(food), const SizedBox(height: AppSpace.x1)],
          const SizedBox(height: AppSpace.x1),
          Pager(page: page.page, pageSize: _pageSize, total: page.total, onPage: _load, label: 'Páginas de alimentos'),
        ],
      ],
    );
  }

  Widget _failures() {
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_importFailures.length} item(ns) não importado(s)',
            style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
          ),
          const SizedBox(height: AppSpace.x1),
          for (final f in _importFailures.take(50))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(color: c.text, fontSize: 14),
                  children: [
                    TextSpan(text: f.item, style: monoInherit),
                    TextSpan(text: ': ${f.error}'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _formCard(_FoodForm form) {
    Widget macro(String label, String unit, int i) => AppTextField(
      label: '$label ($unit)',
      controller: form.macros[i],
      enabled: !_saving,
      decimal: true,
      monoText: true,
    );
    final half = (MediaQuery.sizeOf(context).width - AppSpace.x2 * 2 - AppSpace.x2 * 2 - AppSpace.x1) / 2;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(form.id == null ? 'Novo alimento' : 'Editar alimento'),
          const SizedBox(height: 4),
          const MutedText('Valores por 100 g da parte comestível.'),
          const SizedBox(height: AppSpace.x2),
          AppTextField(label: 'Nome', controller: form.name, enabled: !_saving, maxLength: 200),
          const SizedBox(height: AppSpace.x2),
          // O grupo ordena as sugestões de troca: mesmo grupo vem primeiro.
          AppTextField(
            label: 'Grupo',
            hint: 'Ex.: Frutas e derivados',
            controller: form.group,
            enabled: !_saving,
            maxLength: 100,
          ),
          const SizedBox(height: AppSpace.x2),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x2,
            children: [
              for (final (i, label, unit) in const [
                (0, 'Energia', 'kcal'),
                (1, 'Proteína', 'g'),
                (2, 'Carboidrato', 'g'),
                (3, 'Gordura', 'g'),
                (4, 'Fibra', 'g'),
              ])
                SizedBox(width: half, child: macro(label, unit, i)),
            ],
          ),
          const SizedBox(height: AppSpace.x3),
          Text(
            'Medidas caseiras',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.colors.text),
          ),
          const SizedBox(height: AppSpace.x1),
          for (final s in form.servings) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 3,
                  child: AppTextField(
                    label: 'Medida',
                    hint: 'Ex.: colher de sopa',
                    controller: s.name,
                    enabled: !_saving,
                    maxLength: 100,
                  ),
                ),
                const SizedBox(width: AppSpace.x1),
                Expanded(
                  flex: 2,
                  child: AppTextField(
                    label: 'Peso (g)',
                    controller: s.grams,
                    enabled: !_saving,
                    decimal: true,
                    monoText: true,
                  ),
                ),
                SizedBox(
                  width: kMinTouch,
                  height: kMinTouch,
                  child: IconButton(
                    tooltip: 'Remover medida',
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            form.servings.remove(s);
                            s.dispose();
                          }),
                    icon: AppIcon('trash', size: 20, color: context.colors.textMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.x1),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(
              onPressed: _saving ? null : () => setState(() => form.servings.add(_ServingForm())),
              child: const Text('+ Medida'),
            ),
          ),
          const SizedBox(height: AppSpace.x2),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
              ChipButton(onPressed: _saving ? null : _closeForm, child: const Text('Cancelar')),
            ],
          ),
        ],
      ),
    );
  }

  /// A linha da tabela vira cartão: nome (e a origem em selo), os macros por 100 g e as ações.
  Widget _row(Food food) {
    final c = context.colors;
    TextSpan value(double v, String unit) => TextSpan(
      children: [
        TextSpan(text: formatDecimalPt(v)),
        unitSpan(context, unit, 14),
      ],
    );
    return AppCard(
      key: ValueKey('food-${food.id}'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                food.name,
                style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
              ),
              if (food.source != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    food.source!.toUpperCase(),
                    style: mono(context, size: 10, weight: FontWeight.w700, color: c.textMuted).copyWith(height: 1.8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: mono(context, size: 14, color: c.text),
              children: [
                value(food.calories, 'kcal'),
                const TextSpan(text: ' · P '),
                value(food.protein, 'g'),
                const TextSpan(text: ' · C '),
                value(food.carbohydrates, 'g'),
                const TextSpan(text: ' · G '),
                value(food.fat, 'g'),
                const TextSpan(text: ' · F '),
                value(food.fiber, 'g'),
              ],
            ),
          ),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: c.textMuted),
              children: [
                TextSpan(text: '${food.servings.length}', style: monoInherit),
                const TextSpan(text: ' medida(s)'),
              ],
            ),
          ),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              ChipButton(onPressed: () => _openForm(food), child: const Text('Editar')),
              ChipButton(onPressed: () => _delete(food), child: const Text('Excluir')),
            ],
          ),
        ],
      ),
    );
  }
}
