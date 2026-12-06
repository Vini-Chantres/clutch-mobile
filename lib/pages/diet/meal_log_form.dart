import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/diets_api.dart';
import '../../api/foods_api.dart';
import '../../app/format.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt;
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/nutrition/food_swap_picker.dart';
import '../../widgets/nutrition/nutrition_values.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart' show unitSpan;
import 'diet_logic.dart';

class _LogItem {
  _LogItem(this.foodId, this.name, double grams, this.macros) : grams = TextEditingController(text: formatDecimalPt(grams, 4));

  String foodId, name;
  final TextEditingController grams;
  FoodMacros macros;

  double get value => double.tryParse(grams.text.trim().replaceAll(',', '.')) ?? 0;
}

/// `MealLogForm.razor`: o que foi comido numa refeição. Parte da refeição da dieta e deixa
/// trocar, ajustar, tirar e acrescentar antes de gravar. Se ficou diferente da dieta,
/// pergunta se a dieta continua como está ou passa a ter a refeição assim (nova versão).
class MealLogForm extends StatefulWidget {
  const MealLogForm({
    super.key,
    required this.diet,
    required this.meal,
    this.canChangeDiet = false,
    required this.onRegistered,
    required this.onCancel,
  });

  final Diet diet;
  final DietMeal meal;

  /// Dieta somente leitura para o dono: ele registra, mas não altera a dieta.
  final bool canChangeDiet;
  final ValueChanged<RegisterMealLogResult> onRegistered;
  final VoidCallback onCancel;

  @override
  State<MealLogForm> createState() => _MealLogFormState();
}

class _MealLogFormState extends State<MealLogForm> {
  late final _client = context.read<ApiClient>();
  late final List<_LogItem> _items = [
    for (final x in widget.meal.items) _LogItem(x.foodId, x.foodName, x.grams, FoodMacros.per100(x)),
  ];
  final _search = TextEditingController();
  DateTime _date = dateOnly(DateTime.now());
  List<Food>? _results;
  bool _searching = false, _askChoice = false, _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final i in _items) {
      i.grams.dispose();
    }
    _search.dispose();
    super.dispose();
  }

  FoodMacros get _totals =>
      _items.where((x) => x.value > 0).fold(FoodMacros.zero, (sum, i) => sum + i.macros.forGrams(i.value));

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today.subtract(const Duration(days: 60)),
      lastDate: today,
    );
    if (picked != null && mounted) setState(() => _date = dateOnly(picked));
  }

  void _remove(_LogItem item) => setState(() {
        _items.remove(item);
        item.grams.dispose();
        _askChoice = false;
      });

  Future<void> _swap(_LogItem item) async {
    final choice = await showFoodSwapPicker(context,
        foodId: item.foodId, foodName: item.name, grams: item.value, sourceCalories: item.macros.calories);
    if (choice == null || !mounted) return;
    setState(() {
      item.foodId = choice.food.id;
      item.name = choice.food.name;
      item.macros = FoodMacros.from(choice.food);
      item.grams.text = formatDecimalPt(choice.grams, 4);
      _askChoice = false;
    });
  }

  Future<void> _searchToAdd() async {
    if (_search.text.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    final result = await FoodsApi(_client).search(_search.text, 1, 10);
    if (!mounted) return;
    setState(() {
      _searching = false;
      if (result.isSuccess) {
        _results = result.value!.items;
      } else {
        _error = result.error;
      }
    });
  }

  void _add(Food food) => setState(() {
        _items.add(_LogItem(food.id, food.name, 100, FoodMacros.from(food)));
        _results = null;
        _search.clear();
        _askChoice = false;
      });

  void _submit() {
    setState(() => _error = null);
    if (_items.isEmpty || _items.any((x) => x.value <= 0)) {
      setState(() => _error = 'Informe ao menos um alimento, todos com quantidade maior que zero.');
      return;
    }
    final deviates = deviatesFromDiet(
      [for (final x in widget.meal.items) (x.foodId, x.grams)],
      [for (final x in _items) (x.foodId, x.value)],
    );
    if (!deviates) {
      _register(false);
    } else {
      setState(() => _askChoice = true);
    }
  }

  Future<void> _register(bool updateDiet) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final request = RegisterMealLogRequest(
      _date,
      widget.meal.sortOrder,
      [for (final x in _items) DietItemInput(x.foodId, x.value)],
      updateDiet: updateDiet,
      expectedDietVersion: updateDiet ? widget.diet.version : null,
    );
    final result = await DietsApi(_client).registerMeal(widget.diet.id, request);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess) {
      setState(() {
        _askChoice = false;
        _error = result.error;
      });
      return;
    }
    widget.onRegistered(result.value!);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final totals = _totals;
    return Semantics(
      container: true,
      label: 'Registrar ${widget.meal.name}',
      child: Container(
        padding: const EdgeInsets.only(top: AppSpace.x2),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
            const FieldLabel('Dia'),
            Semantics(
              button: true,
              label: 'Dia ${fmtDate(_date)}',
              excludeSemantics: true,
              child: InkWell(
                onTap: _saving ? null : _pickDate,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: c.fieldBg,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(fmtDate(_date), style: mono(context, size: 16)),
                ),
              ),
            ),
          ]),
          for (final item in _items)
            Container(
              padding: const EdgeInsets.only(bottom: AppSpace.x2),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
                Text(item.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: AppSpace.x1, children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Quantidade (g)',
                      controller: item.grams,
                      decimal: true,
                      enabled: !_saving,
                      onChanged: (_) => setState(() => _askChoice = false),
                    ),
                  ),
                  ChipButton(
                      onPressed: _saving || item.value <= 0 ? null : () => _swap(item), child: const Text('Trocar')),
                  ChipButton(onPressed: _saving ? null : () => _remove(item), child: const Text('Remover')),
                ]),
              ]),
            ),
          if (_items.isEmpty)
            Text('Nenhum alimento. Acrescente o que foi comido.', style: TextStyle(color: c.textMuted)),
          Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: AppSpace.x1, children: [
            Expanded(
              child: AppTextField(
                label: 'Acrescentar alimento',
                controller: _search,
                hint: 'Ex.: banana',
                maxLength: 120,
                enabled: !_saving,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _searchToAdd(),
              ),
            ),
            ChipButton(
              onPressed: _saving || _searching ? null : _searchToAdd,
              child: Text(_searching ? 'Buscando...' : 'Buscar'),
            ),
          ]),
          if (_results case final results?)
            results.isEmpty
                ? const EmptyState(compact: true, iconName: 'search', description: 'Nenhum alimento encontrado.')
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final food in results)
                      InkWell(
                        onTap: () => _add(food),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: kMinTouch),
                          padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(food.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(text: formatDecimalPt(food.calories, 1), style: mono(context, size: 13)),
                                unitSpan(context, 'kcal', 13),
                                const TextSpan(text: ' em '),
                                TextSpan(text: '100', style: mono(context, size: 13)),
                                unitSpan(context, 'g', 13),
                              ]),
                              style: TextStyle(fontSize: 13, color: c.textMuted),
                            ),
                          ]),
                        ),
                      ),
                  ]),
          MealMacros(
            label: 'O que foi comido',
            calories: totals.calories,
            protein: totals.protein,
            carbohydrates: totals.carbohydrates,
            fat: totals.fat,
          ),
          if (_error != null) AlertBox(_error!),
          if (_askChoice)
            Semantics(
              liveRegion: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: 'Esta refeição ficou diferente da dieta.', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' O que fazer com a dieta?'),
                ]), style: TextStyle(color: c.text)),
                Text(
                  'Manter: registra o que foi comido e a dieta continua igual.'
                  '${widget.canChangeDiet ? ' Alterar: a dieta passa a ter esta refeição assim, numa nova versão.' : ''}',
                  style: TextStyle(color: c.textMuted),
                ),
                Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                  AppButton.primary(label: 'Manter a dieta', onPressed: _saving ? null : () => _register(false)),
                  if (widget.canChangeDiet)
                    AppButton(label: 'Alterar a dieta', onPressed: _saving ? null : () => _register(true)),
                  ChipButton(
                      onPressed: _saving ? null : () => setState(() => _askChoice = false), child: const Text('Voltar')),
                ]),
              ]),
            )
          else
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton.primary(label: _saving ? 'Registrando...' : 'Registrar refeição', onPressed: _saving ? null : _submit),
              ChipButton(onPressed: _saving ? null : widget.onCancel, child: const Text('Cancelar')),
            ]),
        ]),
      ),
    );
  }
}
