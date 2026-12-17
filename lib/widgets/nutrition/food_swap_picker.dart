import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/foods_api.dart';
import '../../nutrition/nutrition_models.dart';
import '../../pages/home/home_widgets.dart' show unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt, roundHalfAway;
import '../app_icon.dart';
import '../buttons.dart';
import '../feedback.dart';
import '../form.dart';
import '../surfaces.dart';
import '../training/training_modal.dart';
import 'nutrition_values.dart';

/// Abre o `FoodSwapPicker` no modal e devolve o alimento com as gramas ajustadas
/// (`null` = cancelou).
Future<FoodReplacement?> showFoodSwapPicker(
  BuildContext context, {
  required String foodId,
  required String foodName,
  required double grams,
  required double sourceCalories,
}) =>
    showTrainingModal<FoodReplacement>(
      context,
      label: 'Trocar alimento',
      maxWidth: 480,
      builder: (dialog) => FoodSwapPicker(
        foodId: foodId,
        foodName: foodName,
        grams: grams,
        sourceCalories: sourceCalories,
        onPick: (r) => Navigator.of(dialog).pop(r),
        onCancel: () => Navigator.of(dialog).pop(),
      ),
    );

/// `FoodSwapPicker.razor`: primeiro os parecidos que o servidor ranqueia, já nas gramas de
/// mesma caloria; a busca livre cobre o resto. Escolhido, o usuário ajusta as gramas.
class FoodSwapPicker extends StatefulWidget {
  const FoodSwapPicker({
    super.key,
    required this.foodId,
    required this.foodName,
    required this.grams,
    required this.sourceCalories,
    required this.onPick,
    required this.onCancel,
  });

  final String foodId, foodName;
  final double grams;

  /// Calorias por 100 g do alimento que sai: base da equivalência na busca livre.
  final double sourceCalories;

  /// Devolve o alimento escolhido e as gramas já ajustadas.
  final ValueChanged<FoodReplacement> onPick;
  final VoidCallback onCancel;

  /// `FoodSimilarity.EquivalentGrams` do servidor: mesma caloria, arredondado, nunca
  /// abaixo de 1 g; sem caloria em um dos lados, mantém as gramas.
  static double equivalentGrams(double grams, double sourceCalories, Food food) =>
      sourceCalories <= 0 || food.calories <= 0
          ? grams
          : math.max(1, roundHalfAway(grams * sourceCalories / food.calories));

  @override
  State<FoodSwapPicker> createState() => _FoodSwapPickerState();
}

class _FoodSwapPickerState extends State<FoodSwapPicker> {
  static const _step = 10.0;
  late final _api = FoodsApi(context.read<ApiClient>());
  final _search = TextEditingController();
  final _gramsText = TextEditingController();
  var _options = <FoodReplacement>[];
  FoodReplacement? _selected;
  double _grams = 0;
  String? _searched, _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSimilar();
  }

  @override
  void dispose() {
    _search.dispose();
    _gramsText.dispose();
    super.dispose();
  }

  Future<void> _loadSimilar() async {
    final result = await _api.listReplacements(widget.foodId, widget.grams);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _options = result.value!;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _runSearch() async {
    final text = _search.text;
    setState(() {
      _error = null;
      _loading = true;
    });
    if (text.trim().isEmpty) {
      _searched = null;
      return _loadSimilar();
    }
    final result = await _api.search(text, 1, 20);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _searched = text;
      _options = [
        for (final f in result.value!.items)
          if (f.id != widget.foodId)
            FoodReplacement(f, FoodSwapPicker.equivalentGrams(widget.grams, widget.sourceCalories, f), false),
      ];
    });
  }

  void _select(FoodReplacement option) => setState(() {
        _selected = option;
        _setGrams(option.grams);
      });

  void _setGrams(double g) {
    _grams = g;
    _gramsText.text = formatDecimalPt(g, 1);
  }

  TextSpan _num(BuildContext context, double v, String unit, {double size = 14}) => TextSpan(children: [
        TextSpan(text: formatDecimalPt(v, 1), style: mono(context, size: size)),
        unitSpan(context, unit, size),
      ]);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final height = MediaQuery.sizeOf(context).height;
    final bold = TextStyle(color: c.text, fontWeight: FontWeight.w700);
    final selected = _selected;
    return ConstrainedBox(
      // `.picker-card`: até 80% da altura (ou 640), a lista rola no meio.
      constraints: BoxConstraints(maxHeight: math.min(height * 0.8, 640)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Trocar alimento', style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
          if (selected == null) ..._list(context, bold) else ..._adjust(context, selected, bold),
        ],
      ),
    );
  }

  List<Widget> _list(BuildContext context, TextStyle bold) {
    final c = context.colors;
    return [
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Substituindo '),
          TextSpan(text: widget.foodName, style: bold),
          const TextSpan(text: ' ('),
          _num(context, widget.grams, 'g'),
          const TextSpan(text: '). As quantidades sugeridas têm as mesmas calorias.'),
        ]),
        style: TextStyle(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.x2),
      Row(
        spacing: AppSpace.x1,
        children: [
          Expanded(
            child: AppTextField(
              controller: _search,
              hint: 'Buscar outro alimento',
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _runSearch(),
            ),
          ),
          ChipButton(onPressed: _loading ? null : _runSearch, child: const Text('Buscar')),
        ],
      ),
      if (_error != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_error!)],
      Flexible(
        child: _loading
            ? const Padding(padding: EdgeInsets.only(top: 12), child: Skeleton(lines: 4))
            : _options.isEmpty
                ? const EmptyState(compact: true, iconName: 'search', description: 'Nenhum alimento encontrado.')
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(top: 12),
                    children: [
                      if (_searched == null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.x1),
                          child: Semantics(
                            header: true,
                            child: Text('Mais parecidos',
                                style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w800)),
                          ),
                        ),
                      for (final option in _options)
                        InkWell(
                          onTap: () => _select(option),
                          hoverColor: c.surface2,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: kMinTouch),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(option.food.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                                  Text.rich(
                                    TextSpan(children: [
                                      _num(context, option.grams, 'g', size: 12.5),
                                      const TextSpan(text: ' · '),
                                      _num(context, option.food.calories * option.grams / 100, 'kcal', size: 12.5),
                                      if (option.food.group case final group?) TextSpan(text: ' · $group'),
                                    ]),
                                    style: TextStyle(color: c.textMuted, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
      const SizedBox(height: AppSpace.x2),
      Align(alignment: Alignment.centerRight, child: AppButton(label: 'Cancelar', onPressed: widget.onCancel)),
    ];
  }

  List<Widget> _adjust(BuildContext context, FoodReplacement selected, TextStyle bold) {
    final c = context.colors;
    final food = selected.food;
    double per(double per100) => per100 * _grams / 100;
    Widget iconButton(String label, Widget child, VoidCallback? onTap) => Semantics(
          button: true,
          enabled: onTap != null,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Opacity(
              opacity: onTap == null ? 0.5 : 1,
              child: Container(
                width: kMinTouch,
                height: kMinTouch,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: child,
              ),
            ),
          ),
        );
    return [
      Text.rich(
        TextSpan(children: [
          TextSpan(text: widget.foodName, style: bold),
          const TextSpan(text: ' ('),
          _num(context, widget.grams, 'g'),
          const TextSpan(text: ') por '),
          TextSpan(text: food.name, style: bold),
          const TextSpan(text: '. Ajuste a quantidade se quiser.'),
        ]),
        style: TextStyle(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.x2),
      Row(
        spacing: AppSpace.x1,
        children: [
          iconButton('Diminuir 10 gramas', Text('−', style: mono(context, size: 20)),
              _grams <= _step ? null : () => setState(() => _setGrams(math.max(1, _grams - _step)))),
          SizedBox(
            width: 112,
            child: Semantics(
              label: 'Quantidade em gramas',
              child: AppTextField(
                controller: _gramsText,
                numeric: true,
                decimal: true,
                onChanged: (v) => setState(() => _grams = parseDecimal(v) ?? 0),
              ),
            ),
          ),
          Text.rich(unitSpan(context, 'g', 16)),
          iconButton('Aumentar 10 gramas', AppIcon('plus', size: 20, color: c.text),
              () => setState(() => _setGrams(_grams + _step))),
        ],
      ),
      MealMacros(
        label: 'Com esta quantidade',
        calories: food.calories * _grams / 100,
        protein: per(food.protein),
        carbohydrates: per(food.carbohydrates),
        fat: per(food.fat),
      ),
      const SizedBox(height: AppSpace.x1),
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Antes: '),
          _num(context, widget.sourceCalories * widget.grams / 100, 'kcal'),
        ]),
        style: TextStyle(color: c.textMuted),
      ),
      const SizedBox(height: AppSpace.x2),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          AppButton.primary(
              label: 'Trocar', onPressed: _grams <= 0 ? null : () => widget.onPick(selected.withGrams(_grams))),
          AppButton(label: 'Escolher outro', onPressed: () => setState(() => _selected = null)),
        ],
      ),
    ];
  }
}
