import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/format.dart';
import '../../api/api_client.dart';
import '../../api/foods_api.dart';
import '../../nutrition/household_measure.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt, roundHalfAway;
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/form.dart';
import '../../widgets/nutrition/food_search_sheet.dart';
import '../../widgets/nutrition/food_swap_picker.dart';
import '../../widgets/nutrition/nutrition_values.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart' show unitSpan;
import '../plan_builder/builder_parts.dart' show BuilderIconBtn;

/// O que o editor passa para a mesa 3D (`<DietMesa ...>` no APP). A mesa é da frente da
/// dieta; o editor só monta os dados e recebe o toque numa refeição.
typedef DietEditorMesa = ({
  List<MesaMeal> meals,
  Map<String, Food> foods,
  String? activeId,
  ValueChanged<String> onPickMeal,
  MesaGhost? ghost,
  String? justAdded,
  bool raised,
});

/// `DietEditor.razor`: faixa de totais, refeições com itens em medida caseira e a mesa 3D.
/// Tocar numa refeição põe ela no centro da mesa. Mesmos parâmetros do componente, mais
/// [mesaBuilder] (onde a mesa entra).
class DietEditor extends StatefulWidget {
  const DietEditor({
    super.key,
    this.initialMeals = const [],
    this.initialFoodNames = const {},
    this.showName = false,
    this.name,
    this.nameChanged,
    this.saving = false,
    this.saveLabel = 'Salvar dieta',
    required this.onSave,
    required this.onCancel,
    this.mesaBuilder,
  });

  final List<DietMealInput> initialMeals;

  /// Nomes dos alimentos já salvos, para mostrar algo enquanto o catálogo carrega.
  final Map<String, String> initialFoodNames;
  final bool showName;
  final String? name;
  final ValueChanged<String?>? nameChanged;
  final bool saving;
  final String saveLabel;
  final ValueChanged<List<DietMealInput>> onSave;
  final VoidCallback onCancel;
  final Widget Function(BuildContext context, DietEditorMesa mesa)? mesaBuilder;

  @override
  State<DietEditor> createState() => _DietEditorState();
}

final _defaultName = RegExp(r'^Refeição \d+$');

const _suggestions = [
  ('Café da manhã', '07:00:00'), ('Lanche da manhã', '10:00:00'), ('Almoço', '12:30:00'),
  ('Lanche da tarde', '16:00:00'), ('Pré-treino', '17:30:00'), ('Pós-treino', '19:30:00'),
  ('Jantar', '20:00:00'), ('Ceia', '22:30:00'),
];

var _seq = 0;

class _MealDraft {
  _MealDraft({String name = '', this.time, String? observations})
      : nameText = TextEditingController(text: name),
        notesText = TextEditingController(text: observations ?? '');

  final key = 'm${_seq++}';
  final TextEditingController nameText, notesText;

  /// `TimeOnly` ("HH:mm:ss").
  String? time;
  final items = <_ItemDraft>[];

  String get name => nameText.text;

  void dispose() {
    nameText.dispose();
    notesText.dispose();
    for (final i in items) {
      i.qtyText.dispose();
    }
  }
}

class _ItemDraft {
  _ItemDraft({required this.foodId, this.fallbackName, this.initialGrams = 0, this.quantity = 100, this.servingName});

  final key = 'i${_seq++}';
  String foodId;
  final String? fallbackName;
  final double initialGrams;

  /// Na medida (passos de ½) ou, sem medida, em g/ml.
  double quantity;
  String? servingName;
  final qtyText = TextEditingController();
}

/// `Math.Round(x).ToString("0")`.
String _round(double v) => '${roundHalfEven(v)}';

/// `ToString("0.#", pt-BR)`.
String _one(double v) => formatDecimalPt(v, 1);

String _hhmm(String? time) => time == null || time.length < 5 ? '--:--' : time.substring(0, 5);

/// `SetQuantityText`: aceita "1,5", "1.5", "½", "1½"; inválido ou ≤ 0 = `null`.
double? parseQuantityText(String? text, {required bool serving}) {
  var s = (text ?? '').trim().replaceAll('½', ',5').replaceAll('.', ',');
  if (s.startsWith(',')) s = '0$s';
  final value = double.tryParse(s.replaceAll(',', '.'));
  if (value == null || value <= 0) return null;
  return serving ? math.max(0.5, roundHalfAway(value * 2) / 2) : roundHalfAway(value);
}

class _DietEditorState extends State<DietEditor> {
  late final _foodsApi = FoodsApi(context.read<ApiClient>());
  late final _nameText = TextEditingController(text: widget.name ?? '');
  final _foods = <String, Food>{};
  final _draft = <_MealDraft>[];
  _MealDraft? _active;
  _ItemDraft? _open;
  _MealDraft? _search;
  MesaGhost? _ghost;
  String? _justAdded;
  String? _error;

  @override
  void initState() {
    super.initState();
    final meals = [...widget.initialMeals]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    for (final meal in meals) {
      final draft = _MealDraft(name: meal.name, time: meal.time, observations: meal.observations);
      for (final item in meal.items) {
        draft.items.add(_ItemDraft(
          foodId: item.foodId,
          fallbackName: widget.initialFoodNames[item.foodId],
          initialGrams: item.grams,
          servingName: item.servingName,
          quantity: item.servingName == null ? item.grams : item.quantity ?? 1,
        ));
      }
      _draft.add(draft);
    }
    if (_draft.isEmpty) _addMeal();
    _active = _draft.first;
    for (final i in _draft.expand((m) => m.items)) {
      _syncQty(i);
    }
    _loadFoods();
  }

  @override
  void didUpdateWidget(DietEditor old) {
    super.didUpdateWidget(old);
    if (widget.name != old.name && widget.name != _nameText.text) _nameText.text = widget.name ?? '';
  }

  @override
  void dispose() {
    _nameText.dispose();
    for (final m in _draft) {
      m.dispose();
    }
    super.dispose();
  }

  Future<void> _loadFoods() async {
    final ids = _draft.expand((m) => m.items).map((i) => i.foodId).where((id) => id.isNotEmpty).toSet();
    final result = await _foodsApi.getMany(ids);
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      for (final f in result.value!) {
        _foods[f.id] = f;
      }
      // Medida que sumiu do catálogo: o item volta para gramas, sem mudar o peso.
      for (final item in _draft.expand((m) => m.items)) {
        if (item.servingName == null) continue;
        final food = _foods[item.foodId];
        if (food != null && HouseholdMeasure.find(food, item.servingName) == null) {
          item.quantity = item.initialGrams;
          item.servingName = null;
          _syncQty(item);
        }
      }
    });
  }

  double _gramsOf(_ItemDraft item) => HouseholdMeasure.grams(_foods[item.foodId], item.quantity, item.servingName);

  FoodMacros _macrosOf(_ItemDraft item) {
    final food = _foods[item.foodId];
    return food == null ? FoodMacros.zero : FoodMacros.from(food).forGrams(_gramsOf(item));
  }

  FoodMacros _totals(Iterable<_ItemDraft> items) => items.fold(FoodMacros.zero, (sum, i) => sum + _macrosOf(i));

  static String _mealLabel(_MealDraft meal) => meal.name.trim().isEmpty ? 'Refeição sem nome' : meal.name;

  void _syncQty(_ItemDraft item) => item.qtyText.text =
      item.servingName == null ? _round(item.quantity) : HouseholdMeasure.quantity(item.quantity);

  List<MesaMeal> get _mesaMeals => [
        for (final meal in _draft)
          MesaMeal(meal.key, _mealLabel(meal), meal.time, [
            for (final item in meal.items.where((i) => i.foodId.isNotEmpty))
              MesaItem(item.key, item.foodId, _gramsOf(item), _macrosOf(item),
                  HouseholdMeasure.text(_foods[item.foodId], item.quantity, item.servingName)),
          ]),
      ];

  void _pickFromMesa(String id) => setState(() {
        _active = _draft.where((m) => m.key == id).firstOrNull ?? _active;
        _open = null;
      });

  void _toggle(_MealDraft meal, _ItemDraft item) => setState(() {
        _active = meal;
        _open = _open == item ? null : item;
      });

  void _changeServing(_ItemDraft item, String? serving) => setState(() {
        final grams = _gramsOf(item);
        item.servingName = serving;
        item.quantity = HouseholdMeasure.convert(_foods[item.foodId], grams, serving);
        _syncQty(item);
      });

  void _stepBy(_ItemDraft item, int direction) => setState(() {
        final step = HouseholdMeasure.step(_foods[item.foodId], item.servingName);
        item.quantity = math.max(step, item.quantity + step * direction);
        _syncQty(item);
      });

  void _setQuantityText(_ItemDraft item, String text) {
    final value = parseQuantityText(text, serving: item.servingName != null);
    if (value != null) setState(() => item.quantity = value);
  }

  Future<void> _openSearch(_MealDraft meal) async {
    setState(() {
      _active = meal;
      _search = meal;
    });
    final food = await showFoodSearchSheet(context, mealName: _mealLabel(meal), onHover: _hover);
    if (!mounted) return;
    setState(() {
      _search = null;
      _ghost = null;
    });
    if (food != null) _add(meal, food);
  }

  void _hover(Food? food) {
    if (!mounted) return;
    setState(() {
      if (food != null) _foods.putIfAbsent(food.id, () => food);
      _ghost = food == null ? null : MesaGhost(food.id, _defaultGrams(food));
    });
  }

  static double _defaultGrams(Food food) {
    final (quantity, serving) = HouseholdMeasure.defaultPortion(food);
    return HouseholdMeasure.grams(food, quantity, serving);
  }

  void _add(_MealDraft meal, Food food) {
    final (quantity, serving) = HouseholdMeasure.defaultPortion(food);
    final item = _ItemDraft(foodId: food.id, quantity: quantity, servingName: serving);
    _syncQty(item);
    setState(() {
      _foods[food.id] = food;
      meal.items.add(item);
      _open = item;
    });
    _flash(item);
  }

  Future<void> _swap(_ItemDraft item) async {
    final food = _foods[item.foodId];
    if (food == null) return;
    final choice = await showFoodSwapPicker(context,
        foodId: item.foodId, foodName: food.label, grams: _gramsOf(item), sourceCalories: food.calories);
    if (choice == null || !mounted) return;
    setState(() {
      _foods[choice.food.id] = choice.food;
      final (_, serving) = HouseholdMeasure.defaultPortion(choice.food);
      item.foodId = choice.food.id;
      item.servingName = serving;
      // Sem medida caseira vale a quantidade sugerida (mesmas calorias), sem arredondar.
      item.quantity = serving == null ? choice.grams : HouseholdMeasure.convert(choice.food, choice.grams, serving);
      _syncQty(item);
    });
    _flash(item);
  }

  // Item novo entra com uma animação curta na lista e na mesa.
  Future<void> _flash(_ItemDraft item) async {
    setState(() => _justAdded = item.key);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted && _justAdded == item.key) setState(() => _justAdded = null);
  }

  void _addMeal() {
    final used = _draft.map((m) => m.name).toSet();
    final next = _suggestions.where((s) => !used.contains(s.$1)).firstOrNull;
    final meal = _MealDraft(name: 'Refeição ${_draft.length + 1}', time: next?.$2 ?? '12:00:00');
    _draft.add(meal);
    _active = meal;
  }

  Future<void> _removeMeal(_MealDraft meal) async {
    if (!await askConfirmation(context,
        title: 'Remover refeição', message: 'Confirma a remoção desta refeição e de todos os seus alimentos?')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _draft.remove(meal);
      if (_active == meal) _active = _draft.firstOrNull;
    });
    meal.dispose();
  }

  Future<void> _removeItem(_MealDraft meal, _ItemDraft item) async {
    if (!await askConfirmation(context,
        title: 'Remover alimento', message: 'Confirma a remoção deste alimento da refeição?')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      meal.items.remove(item);
      if (_open == item) _open = null;
    });
  }

  Future<void> _pickTime(_MealDraft meal) async {
    final parts = (meal.time ?? '12:00').split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 12, minute: int.tryParse(parts[1]) ?? 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    String two(int v) => v.toString().padLeft(2, '0');
    setState(() => meal.time = '${two(picked.hour)}:${two(picked.minute)}:00');
  }

  void _save() {
    setState(() => _error = null);
    final invalid = _draft
        .where((m) =>
            m.name.trim().isEmpty || m.items.isEmpty || m.items.any((i) => i.foodId.isEmpty || i.quantity <= 0))
        .toList();
    if (_draft.isEmpty || invalid.isNotEmpty) {
      setState(() {
        _active = invalid.firstOrNull ?? _active;
        _error = 'Cada refeição precisa de nome e ao menos um alimento com quantidade válida.';
      });
      return;
    }
    final meals = [
      for (final (index, meal) in _draft.indexed)
        DietMealInput(
          meal.name.trim(),
          meal.time,
          index,
          meal.notesText.text.trim().isEmpty ? null : meal.notesText.text.trim(),
          [
            for (final item in meal.items)
              DietItemInput(item.foodId, roundHalfAway(_gramsOf(item), 4),
                  quantity: item.servingName == null ? null : item.quantity, servingName: item.servingName),
          ],
        ),
    ];
    widget.onSave(meals);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final totals = _totals(_draft.expand((m) => m.items));
    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        _TotalsStrip(totals: totals),
        if (_error != null) AlertBox(_error!),
        if (widget.showName)
          AppTextField(
            label: 'Nome da dieta',
            controller: _nameText,
            maxLength: 100,
            hint: 'Ex.: Hipertrofia — outubro',
            onChanged: (v) => widget.nameChanged?.call(v),
          ),
        for (final meal in _draft) _mealCard(context, meal),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Chip(label: '+ Refeição', onPressed: () => setState(_addMeal)),
            AppButton.primary(
                label: widget.saving ? 'Salvando...' : widget.saveLabel, onPressed: widget.saving ? null : _save),
            _Chip(label: 'Cancelar', onPressed: widget.saving ? null : widget.onCancel),
          ],
        ),
        Text(
          'Composição: TACO 4ª ed. (NEPA/Unicamp) e médias de rótulos. Medidas caseiras: tabela da Faculdade de '
          'Nutrição da UFG; as marcadas com ≈ são estimativas em revisão.',
          style: TextStyle(color: c.textMuted, fontSize: 12),
        ),
      ],
    );
    final mesa = widget.mesaBuilder?.call(context, (
      meals: _mesaMeals,
      foods: _foods,
      activeId: _active?.key,
      onPickMeal: _pickFromMesa,
      ghost: _ghost,
      justAdded: _justAdded,
      raised: _search != null,
    ));
    return Semantics(
      container: true,
      label: 'Editor da dieta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [editor, ?mesa],
      ),
    );
  }

  Widget _mealCard(BuildContext context, _MealDraft meal) {
    final c = context.colors;
    final t = _totals(meal.items);
    final isActive = meal == _active;
    final suggestions = _defaultName.hasMatch(meal.name)
        ? _suggestions.where((s) => !_draft.any((m) => m.name == s.$1)).take(6).toList()
        : const <(String, String)>[];
    final sumStyle = TextStyle(color: c.textMuted, fontSize: 13);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _active = meal),
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.quick),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: isActive ? c.accent : c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x1,
          children: [
            Row(
              spacing: AppSpace.x1,
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Nome da refeição',
                    child: AppTextField(
                      controller: meal.nameText,
                      maxLength: 100,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: Semantics(
                    button: true,
                    label: 'Horário',
                    child: InkWell(
                      onTap: () => _pickTime(meal),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: Container(
                        height: kMinTouch,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.fieldBg,
                          border: Border.all(color: c.border),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Text(_hhmm(meal.time), style: mono(context, size: 16, color: c.text)),
                      ),
                    ),
                  ),
                ),
                BuilderIconBtn(icon: 'trash', label: 'Remover ${_mealLabel(meal)}', onPressed: () => _removeMeal(meal)),
              ],
            ),
            if (suggestions.isNotEmpty)
              Semantics(
                label: 'Sugestões de nome',
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: AppSpace.x1,
                    children: [
                      for (final (name, time) in suggestions)
                        ChipButton(
                          onPressed: () => setState(() {
                            meal.nameText.text = name;
                            meal.time = time;
                          }),
                          child: Row(mainAxisSize: MainAxisSize.min, spacing: AppSpace.x1, children: [
                            Text(name),
                            Opacity(opacity: 0.75, child: Text(_hhmm(time), style: mono(context, size: 12))),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(style: sumStyle, children: [
                      TextSpan(
                          text: _round(t.calories),
                          style: mono(context, size: 13, weight: FontWeight.w700, color: c.text)),
                      unitSpan(context, 'kcal', 13),
                      const TextSpan(text: ' · P '),
                      TextSpan(text: _round(t.protein), style: mono(context, size: 13)),
                      const TextSpan(text: ' · C '),
                      TextSpan(text: _round(t.carbohydrates), style: mono(context, size: 13)),
                      const TextSpan(text: ' · G '),
                      TextSpan(text: _round(t.fat), style: mono(context, size: 13)),
                    ]),
                  ),
                ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
                    decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
                    child: Text('na mesa', style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            for (final item in meal.items) _itemTile(context, meal, item),
            Align(
              alignment: Alignment.centerLeft,
              child: _Chip(label: '+ Alimento', onPressed: () => _openSearch(meal)),
            ),
            AppTextField(
              label: 'Observação',
              controller: meal.notesText,
              maxLength: 1000,
              maxLines: 2,
              minLines: 2,
              hint: 'Ex.: pode trocar o arroz por 1 batata média',
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemTile(BuildContext context, _MealDraft meal, _ItemDraft item) {
    final c = context.colors;
    final food = _foods[item.foodId];
    final unit = food?.unit ?? 'g';
    final grams = _gramsOf(item);
    final macros = _macrosOf(item);
    final open = item == _open;
    final serving = HouseholdMeasure.find(food, item.servingName);
    final isNew = item.key == _justAdded;
    final muted = TextStyle(color: c.textMuted, fontSize: 13);

    final row = Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        onTap: () => _toggle(meal, item),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
            child: Row(
              spacing: AppSpace.x1,
              children: [
                FoodSwatch(food: food),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(food?.label ?? item.fallbackName ?? 'Alimento',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                      Text.rich(TextSpan(style: muted, children: [
                        TextSpan(text: HouseholdMeasure.text(food, item.quantity, item.servingName)),
                        if (serving?.isEstimate ?? false)
                          TextSpan(
                              text: ' ≈',
                              semanticsLabel: 'estimativa',
                              style: TextStyle(color: c.above, fontWeight: FontWeight.w700)),
                        const TextSpan(text: ' · '),
                        TextSpan(text: _round(grams), style: mono(context, size: 13, color: c.textMuted)),
                        unitSpan(context, unit, 13),
                      ])),
                    ],
                  ),
                ),
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text: _round(macros.calories), style: mono(context, size: 14, weight: FontWeight.w700, color: c.text)),
                  unitSpan(context, 'kcal', 14),
                ])),
              ],
            ),
          ),
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      key: ValueKey('${item.key}-$isNew'),
      tween: Tween(begin: isNew ? 0 : 1, end: 1),
      duration: AppMotion.of(context, const Duration(milliseconds: 500)),
      curve: Curves.easeOut,
      builder: (context, v, child) => Container(
        decoration: BoxDecoration(
          color: Color.lerp(c.accentSoft, c.surface2, v),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: child,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          if (open) _itemEditor(context, meal, item, food, unit, grams, macros, serving),
        ],
      ),
    );
  }

  Widget _itemEditor(BuildContext context, _MealDraft meal, _ItemDraft item, Food? food, String unit, double grams,
      FoodMacros macros, FoodServing? serving) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, fontSize: 13);
    TextSpan num(String v, {bool strong = false}) =>
        TextSpan(text: v, style: mono(context, size: 13, weight: strong ? FontWeight.w700 : null, color: strong ? c.text : null));
    Widget qtyBtn(String label, String text, int dir) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _stepBy(item, dir),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.raise,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(text, style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w700)),
            ),
          ),
        );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {}, // `@onclick:stopPropagation`: tocar no editor não muda a refeição ativa.
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x2,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.x1,
              children: [
                Text('MEDIDA',
                    style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.72)),
                Semantics(
                  label: 'Medida',
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: AppSpace.x1,
                      children: [
                        if (food != null)
                          for (final option in [...food.servings]..sort((a, b) => a.grams.compareTo(b.grams)))
                            _Chip(
                              label: '${option.name}${option.isEstimate ? ' ≈' : ''}',
                              selected: item.servingName == option.name,
                              onPressed: () => _changeServing(item, option.name),
                            ),
                        _Chip(
                            label: unit, selected: item.servingName == null, onPressed: () => _changeServing(item, null)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Row(
              spacing: AppSpace.x1,
              children: [
                qtyBtn('Diminuir', '−', -1),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: AppSpace.x1,
                    children: [
                      SizedBox(
                        width: 80,
                        child: Semantics(
                          label: 'Quantidade',
                          child: TextField(
                            controller: item.qtyText,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textAlign: TextAlign.center,
                            style: mono(context, size: 20, weight: FontWeight.w700, color: c.text),
                            cursorColor: c.text,
                            onChanged: (v) => _setQuantityText(item, v),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: c.fieldBg,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                  borderSide: BorderSide(color: c.border)),
                              focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                  borderSide: BorderSide(color: c.sand)),
                            ),
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          serving == null ? unit : item.quantity > 1 ? serving.plural ?? serving.name : serving.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textMuted, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
                qtyBtn('Aumentar', '+', 1),
              ],
            ),
            Semantics(
              label: 'Atalhos de quantidade',
              child: Wrap(
                spacing: AppSpace.x1,
                runSpacing: AppSpace.x1,
                children: [
                  for (final s in HouseholdMeasure.shortcuts(food, item.servingName))
                    _Chip(
                      label: item.servingName == null ? '${_round(s)} $unit' : HouseholdMeasure.quantity(s),
                      selected: item.quantity == s,
                      onPressed: () => setState(() {
                        item.quantity = s;
                        _syncQty(item);
                      }),
                    ),
                ],
              ),
            ),
            Text.rich(TextSpan(style: muted, children: [
              const TextSpan(text: '= '),
              num(_round(grams), strong: true),
              unitSpan(context, unit, 13),
              const TextSpan(text: ' · '),
              num(_round(macros.calories)),
              unitSpan(context, 'kcal', 13),
              const TextSpan(text: ' · P '),
              num(_one(macros.protein)),
              const TextSpan(text: ' · C '),
              num(_one(macros.carbohydrates)),
              const TextSpan(text: ' · G '),
              num(_one(macros.fat)),
            ])),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                _Chip(label: 'Trocar alimento', onPressed: food == null ? null : () => _swap(item)),
                _Chip(label: 'Remover', onPressed: () => _removeItem(meal, item)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// `.diet-totals-strip`: total do dia em cima, macros com o ponto da cor e a barra embaixo.
class _TotalsStrip extends StatelessWidget {
  const _TotalsStrip({required this.totals});

  final FoodMacros totals;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget macro(Color? dot, String name, double v) => Text.rich(TextSpan(children: [
          if (dot != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(color: dot, borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
            ),
          TextSpan(text: '$name '),
          TextSpan(text: _round(v), style: mono(context, size: 13, weight: FontWeight.w700, color: c.text)),
          unitSpan(context, 'g', 13),
        ]));
    return Semantics(
      liveRegion: true,
      label: 'Totais do dia',
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        decoration: BoxDecoration(color: c.bg, border: Border(bottom: BorderSide(color: c.border))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x1,
          children: [
            Wrap(
              spacing: AppSpace.x2,
              runSpacing: AppSpace.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: _round(totals.calories), style: mono(context, size: 22, weight: FontWeight.w700, color: c.text)),
                  unitSpan(context, 'kcal/dia', 22),
                ])),
                DefaultTextStyle.merge(
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                  child: Wrap(
                    spacing: AppSpace.x2,
                    runSpacing: 4,
                    children: [
                      macro(c.accent, 'P', totals.protein),
                      macro(c.above, 'C', totals.carbohydrates),
                      macro(c.good, 'G', totals.fat),
                      macro(null, 'Fibras', totals.fiber),
                    ],
                  ),
                ),
              ],
            ),
            MacroBar(protein: totals.protein, carbohydrates: totals.carbohydrates, fat: totals.fat),
          ],
        ),
      ),
    );
  }
}

/// `.diet-builder .chip-btn` (o tracejado do `+ Alimento` não existe no ChipButton).
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onPressed, this.selected = false});

  final String label;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => ChipButton(selected: selected, onPressed: onPressed, child: Text(label));
}
