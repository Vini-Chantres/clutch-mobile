import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/diets_api.dart';
import '../../api/foods_api.dart';
import '../../api/links_api.dart';
import '../../app/format.dart';
import '../../nutrition/household_measure.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/nutrition/nutrition_values.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/training_modal.dart';
import '../home/home_widgets.dart' show frac, unitSpan;
import 'diet_logic.dart';
import 'diet_mesa.dart';
import 'meal_log_form.dart';

/// `DietView.razor`: o que comer agora, o acompanhamento do dia ("Marcar como feita") e a
/// mesa da refeição escolhida. Abre na refeição de agora ou na próxima.
class DietView extends StatefulWidget {
  const DietView({
    super.key,
    required this.diet,
    this.logs,
    this.isOwner = false,
    this.canEdit = false,
    this.onEdit,
    this.onLogged,
    this.onLogRemoved,
    this.now,
  });

  final Diet diet;

  /// Registros dos últimos dias; nulo enquanto carrega (o Hoje não aparece).
  final List<MealLog>? logs;

  /// Quem vê é o dono: marca como feita e pede ajuste.
  final bool isOwner;
  final bool canEdit;
  final VoidCallback? onEdit;
  final ValueChanged<RegisterMealLogResult>? onLogged;
  final void Function(DateTime date, int sortOrder)? onLogRemoved;

  /// Relógio da tela (testes); nulo = agora.
  final DateTime Function()? now;

  @override
  State<DietView> createState() => _DietViewState();
}

class _DietViewState extends State<DietView> {
  late final _client = context.read<ApiClient>();
  final Map<String, Food> _foods = {};
  String? _selectedId, _loadedDiet, _trainerName, _error, _info;
  bool _busy = false, _logging = false;

  Diet get _diet => widget.diet;
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  List<DietMeal> get _meals => orderedMeals(_diet);
  List<MealLog> get _today => todayLogs(_diet, widget.logs, _now);
  bool get _byNutritionist => byNutritionist(_diet);
  bool get _canRequestAdjustment => widget.isOwner && _diet.responsibleNutritionistId != null;

  DietMeal? get _selected => _meals.where((m) => m.id == _selectedId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _selectedId = currentMeal(_meals, _today, _now)?.id;
    _loadFoods();
  }

  @override
  void didUpdateWidget(DietView old) {
    super.didUpdateWidget(old);
    if (_selected == null) _selectedId = currentMeal(_meals, _today, _now)?.id;
    _loadFoods();
  }

  Future<void> _loadFoods() async {
    final items = _diet.content.meals.expand((m) => m.items);
    if (_loadedDiet == _diet.id && items.every((i) => _foods.containsKey(i.foodId))) return;
    _loadedDiet = _diet.id;
    final foods = await FoodsApi(_client).getMany(items.map((i) => i.foodId));
    if (!mounted) return;
    if (foods.isSuccess) setState(() => _foods.addAll({for (final f in foods.value!) f.id: f}));
    if (widget.isOwner && !_byNutritionist && _trainerName == null) {
      final trainer = await LinksApi(_client).myTrainer();
      if (mounted && trainer.isSuccess) setState(() => _trainerName = trainer.value!.name);
    }
  }

  void _select(DietMeal meal) => setState(() {
        _selectedId = meal.id;
        _logging = false;
      });

  void _pickFromMesa(String id) {
    final meal = _meals.where((m) => m.id == id).firstOrNull;
    if (meal != null) _select(meal);
  }

  Future<void> _markDone(DietMeal meal) async {
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    final result = await DietsApi(_client).registerMeal(
        _diet.id,
        RegisterMealLogRequest(
            dateOnly(_now), meal.sortOrder, [for (final x in meal.items) DietItemInput(x.foodId, x.grams)]));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) _error = result.error;
    });
    if (result.isSuccess) widget.onLogged?.call(result.value!);
  }

  Future<void> _undo(DietMeal meal) async {
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    final today = dateOnly(_now);
    final result = await DietsApi(_client).deleteLog(_diet.id, today, meal.sortOrder);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) _error = result.error;
    });
    if (result.isSuccess) widget.onLogRemoved?.call(today, meal.sortOrder);
  }

  void _registered(RegisterMealLogResult result) {
    setState(() => _logging = false);
    widget.onLogged?.call(result);
  }

  Future<void> _askAdjustment() async {
    final message = TextEditingController();
    await showTrainingModal<void>(
      context,
      label: 'Pedir ajuste',
      maxWidth: 480,
      builder: (dialog) => StatefulBuilder(builder: (dialog, setModal) {
        final c = dialog.colors;
        Future<void> send() async {
          setModal(() {});
          final ok = await _requestAdjustment(message.text, () => setModal(() {}));
          if (ok && dialog.mounted) Navigator.of(dialog).pop();
        }

        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
          Text('Pedir ajuste', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
          Text('${_diet.responsibleNutritionistName ?? 'Sua nutricionista'} recebe o aviso e ajusta a dieta.',
              style: TextStyle(color: c.textMuted)),
          AppTextField(
            label: 'O que você quer mudar? (opcional)',
            controller: message,
            hint: 'Ex.: não consigo comer no lanche da manhã',
            maxLength: 500,
            maxLines: 3,
            minLines: 3,
          ),
          if (_error != null) AlertBox(_error!),
          AppButton.primary(label: 'Enviar pedido', expand: true, onPressed: _busy ? null : send),
          AppButton(label: 'Cancelar', expand: true, onPressed: _busy ? null : () => Navigator.of(dialog).pop()),
        ]);
      }),
    );
    message.dispose();
  }

  Future<bool> _requestAdjustment(String text, VoidCallback refresh) async {
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    refresh();
    final message = text.trim();
    final result = await DietsApi(_client).requestAdjustment(_diet.id, message.isEmpty ? null : message);
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _info = 'Pedido enviado. A nutricionista vai receber o aviso.';
      } else {
        _error = result.error;
      }
    });
    refresh();
    return result.isSuccess;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meals = _meals;
    final today = _today;
    final selected = _selected;
    final now = _now;
    return Semantics(
      container: true,
      label: 'Dieta',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          // Sem nome, o título da página já diz "Minha dieta"; não repete.
          if (_diet.name case final name?)
            Semantics(
                header: true,
                child: Text(name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text))),
          Text(authorship(_diet, isOwner: widget.isOwner, trainerName: _trainerName),
              style: TextStyle(color: c.textMuted)),
        ]),
        if (_error != null) AlertBox(_error!),
        if (_info != null) AlertBox(_info!, kind: AlertKind.info),
        if (widget.logs != null) _todayCard(context, meals, today),
        _mealStrip(context, meals, today, now),
        if (selected != null) _detail(context, selected, today, now),
        if (meals.length > 1) _otherMeals(context, meals, today, now),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          if (_canRequestAdjustment) AppButton(label: 'Pedir ajuste', onPressed: _askAdjustment),
          if (widget.canEdit) AppButton(label: 'Editar dieta', onPressed: widget.onEdit),
          Tooltip(message: 'Em breve', child: ChipButton(onPressed: null, child: const Text('Lista de compras'))),
          Tooltip(message: 'Em breve', child: ChipButton(onPressed: null, child: const Text('Substituições'))),
        ]),
        DietMesa(
          meals: mesaMeals(meals, _foods),
          foods: _foods,
          activeId: selected?.id,
          onPickMeal: _pickFromMesa,
        ),
      ]),
    );
  }

  Widget _todayCard(BuildContext context, List<DietMeal> meals, List<MealLog> done) {
    final c = context.colors;
    final eaten = done.fold(FoodMacros.zero,
        (sum, l) => sum + FoodMacros(l.calories, l.protein, l.carbohydrates, l.fat, l.fiber));
    final plan = _diet.content;
    return Semantics(
      container: true,
      label: 'Hoje',
      child: AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('HOJE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.accent, letterSpacing: 1.1)),
            Text.rich(TextSpan(children: [
              TextSpan(text: '${done.length}/${meals.length} ', style: mono(context, size: 14)),
              unitSpan(context, 'refeições', 14),
            ])),
          ]),
          Text.rich(TextSpan(children: [
            TextSpan(text: round0(eaten.calories), style: mono(context, size: 28, weight: FontWeight.w700)),
            TextSpan(text: ' / ', style: TextStyle(color: c.textMuted, fontSize: 15)),
            TextSpan(text: round0(plan.calories), style: mono(context, size: 15)),
            unitSpan(context, 'kcal', 15),
          ])),
          for (final (label, color, value, goal) in [
            ('P', c.accent, eaten.protein, plan.protein),
            ('C', c.above, eaten.carbohydrates, plan.carbohydrates),
            ('G', c.good, eaten.fat, plan.fat),
          ])
            Row(spacing: AppSpace.x1, children: [
              SizedBox(width: 16, child: Text(label, style: TextStyle(fontSize: 13, color: c.text))),
              Expanded(
                child: Semantics(
                  label: '$label: ${round0(value)} de ${round0(goal)} gramas',
                  excludeSemantics: true,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      height: 8,
                      color: c.surface2,
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(widthFactor: frac(value, goal), child: Container(color: color)),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${round0(value)}/${round0(goal)}', style: mono(context, size: 13)),
                    unitSpan(context, 'g', 13),
                  ]),
                  textAlign: TextAlign.right,
                ),
              ),
            ]),
        ]),
      ),
    );
  }

  (Color, FontWeight) _stateStyle(BuildContext context, MealState s) => switch (s) {
        MealState.done => (context.colors.good, FontWeight.w400),
        MealState.now => (context.colors.accent, FontWeight.w700),
        _ => (context.colors.textMuted, FontWeight.w400),
      };

  Widget _mealStrip(BuildContext context, List<DietMeal> meals, List<MealLog> today, DateTime now) {
    final c = context.colors;
    return Semantics(
      label: 'Refeições do dia',
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(spacing: AppSpace.x1, children: [
          for (final meal in meals)
            Builder(builder: (context) {
              final state = mealState(meal, today, now);
              final (stateColor, stateWeight) = _stateStyle(context, state);
              final selected = meal.id == _selectedId;
              return Semantics(
                selected: selected,
                button: true,
                child: GestureDetector(
                  onTap: () => _select(meal),
                  child: AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.base),
                    constraints: const BoxConstraints(minWidth: 120, minHeight: 64),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border.all(color: selected ? c.accent : c.border),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                      Text(meal.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                      Text(timeText(meal.time), style: mono(context, size: 14)),
                      Text(state.label, style: TextStyle(fontSize: 12, color: stateColor, fontWeight: stateWeight)),
                    ]),
                  ),
                ),
              );
            }),
        ]),
      ),
    );
  }

  Widget _stateBadge(BuildContext context, MealState s) {
    final c = context.colors;
    final (bg, fg) = switch (s) {
      MealState.done => (c.successBg, c.successText),
      MealState.now => (c.accent, c.onAccent),
      _ => (c.surface2, c.text),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(s.label, style: TextStyle(fontSize: 12, color: fg)),
    );
  }

  Widget _detail(BuildContext context, DietMeal meal, List<MealLog> today, DateTime now) {
    final c = context.colors;
    final log = logOf(meal, today);
    final state = mealState(meal, today, now);
    TextSpan num(String v) => TextSpan(text: v, style: mono(context, size: 14));
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              Semantics(
                header: true,
                child: Text(meal.name, style: TextStyle(fontSize: 17.6, fontWeight: FontWeight.w800, color: c.text)),
              ),
              Text.rich(
                TextSpan(children: [
                  if (timeMinutes(meal.time) != null) ...[num(timeText(meal.time)), const TextSpan(text: ' · ')],
                  num(round0(meal.calories)),
                  unitSpan(context, 'kcal', 14),
                  const TextSpan(text: ' · P '),
                  num(round0(meal.protein)),
                  const TextSpan(text: ' · C '),
                  num(round0(meal.carbohydrates)),
                  const TextSpan(text: ' · G '),
                  num(round0(meal.fat)),
                ]),
                style: TextStyle(color: c.textMuted, fontSize: 14),
              ),
            ]),
          ),
          _stateBadge(context, state),
        ]),
        const SizedBox(height: AppSpace.x1),
        for (final item in meal.items)
          Builder(builder: (context) {
            final food = _foods[item.foodId];
            final serving = HouseholdMeasure.find(food, item.servingName);
            return Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: Row(spacing: AppSpace.x1, children: [
                FoodSwatch(food: food),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    Text.rich(TextSpan(children: [
                      TextSpan(text: measureText(item, food)),
                      if (serving?.isEstimate == true)
                        WidgetSpan(
                          child: Tooltip(
                            message: 'Estimativa: a nutricionista ainda vai revisar',
                            child: Text(' ≈', style: TextStyle(color: c.textMuted, fontSize: 16)),
                          ),
                        ),
                    ]), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.text)),
                    Text(item.foodName, style: TextStyle(fontSize: 13, color: c.textMuted)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: round0(item.calories), style: mono(context, size: 13)),
                    unitSpan(context, 'kcal', 13),
                  ])),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: round0(item.grams), style: mono(context, size: 13, color: c.textMuted)),
                    unitSpan(context, food?.unit ?? 'g', 13),
                  ])),
                ]),
              ]),
            );
          }),
        if ((meal.observations ?? '').trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x2),
            child: Text(meal.observations!, style: TextStyle(color: c.text)),
          ),
        if (widget.isOwner) ...[
          const SizedBox(height: AppSpace.x2),
          if (_logging)
            MealLogForm(
              key: ValueKey(meal.id),
              diet: _diet,
              meal: meal,
              canChangeDiet: widget.canEdit,
              onRegistered: _registered,
              onCancel: () => setState(() => _logging = false),
            )
          else
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (log == null)
                AppButton.primary(label: 'Marcar como feita', onPressed: _busy ? null : () => _markDone(meal))
              else ...[
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: log.deviatesFromDiet ? 'Registrada diferente às ' : 'Feita às '),
                    TextSpan(text: fmtTime(log.loggedAt), style: mono(context, size: 14, color: c.good)),
                  ]),
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.good),
                ),
                ChipButton(onPressed: _busy ? null : () => _undo(meal), child: const Text('Desfazer')),
              ],
              ChipButton(
                  onPressed: _busy ? null : () => setState(() => _logging = true), child: const Text('Comi diferente')),
            ]),
        ],
      ]),
    );
  }

  Widget _otherMeals(BuildContext context, List<DietMeal> meals, List<MealLog> today, DateTime now) {
    final c = context.colors;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Semantics(
          header: true,
          child: Text('Outras refeições', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
        ),
        for (final meal in meals.where((m) => m.id != _selectedId))
          Builder(builder: (context) {
            final state = mealState(meal, today, now);
            final (stateColor, stateWeight) = _stateStyle(context, state);
            return InkWell(
              onTap: () => _select(meal),
              child: Container(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                child: Row(spacing: AppSpace.x1, children: [
                  SizedBox(width: 48, child: Text(timeText(meal.time), style: mono(context, size: 14))),
                  Expanded(child: Text(meal.name, style: TextStyle(fontSize: 14, color: c.text))),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: round0(meal.calories), style: mono(context, size: 14)),
                    unitSpan(context, 'kcal', 14),
                  ])),
                  Text(state.label, style: TextStyle(fontSize: 12, color: stateColor, fontWeight: stateWeight)),
                ]),
              ),
            );
          }),
      ]),
    );
  }
}
