import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/foods_api.dart';
import '../../nutrition/household_measure.dart';
import '../../nutrition/nutrition_models.dart';
import '../../pages/home/home_widgets.dart' show unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt, roundHalfAway;
import '../app_icon.dart';
import '../buttons.dart';
import 'nutrition_values.dart';

/// Abre o `FoodSearchSheet` como folha de baixo e devolve o alimento escolhido (`null` =
/// fechou). [onHover] só dispara com mouse (o alimento apagado no prato).
Future<Food?> showFoodSearchSheet(
  BuildContext context, {
  required String mealName,
  bool swapping = false,
  String? initialCategory,
  ValueChanged<Food?>? onHover,
}) {
  final c = context.colors;
  return showModalBottomSheet<Food>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    barrierColor: c.bg.withValues(alpha: 0.72),
    sheetAnimationStyle: AnimationStyle(duration: AppMotion.of(context, const Duration(milliseconds: 220))),
    shape: RoundedRectangleBorder(
      side: BorderSide(color: c.border),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    // `.food-search-sheet`: a miniatura da mesa fica acima, a folha começa abaixo dela.
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height - 168),
    builder: (sheet) => FoodSearchSheet(
      mealName: mealName,
      swapping: swapping,
      initialCategory: initialCategory,
      onPick: (food) => Navigator.of(sheet).pop(food),
      onClose: () => Navigator.of(sheet).pop(),
      onHover: onHover,
    ),
  );
}

/// `FoodSearchSheet.razor`: a busca roda no servidor (ignora acento, maiúsculas e ordem das
/// palavras, usa sinônimos). Sem texto, a lista vem pelos mais usados nas dietas.
class FoodSearchSheet extends StatefulWidget {
  const FoodSearchSheet({
    super.key,
    required this.mealName,
    this.swapping = false,
    this.initialCategory,
    required this.onPick,
    required this.onClose,
    this.onHover,
  });

  final String mealName;
  final bool swapping;

  /// Categoria inicial (ao trocar, a do alimento atual).
  final String? initialCategory;
  final ValueChanged<Food> onPick;
  final VoidCallback onClose;
  final ValueChanged<Food?>? onHover;

  static const categories = [
    'Proteínas', 'Carboidratos', 'Verduras e legumes', 'Frutas',
    'Laticínios', 'Gorduras e sementes', 'Bebidas', 'Suplementos',
  ];

  @override
  State<FoodSearchSheet> createState() => _FoodSearchSheetState();
}

class _FoodSearchSheetState extends State<FoodSearchSheet> {
  static const _pageSize = 30;
  late final _api = FoodsApi(context.read<ApiClient>());
  final _results = <Food>[];
  var _counts = <String, int>{};
  String _text = '', _query = '';
  String? _category, _error;
  int _page = 0, _total = 0, _allCount = 0;
  bool _loading = false;
  Timer? _debounce;
  Food? _hovered;

  @override
  void initState() {
    super.initState();
    _category = FoodSearchSheet.categories.contains(widget.initialCategory) ? widget.initialCategory : null;
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onInput(String text) {
    _text = text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _search);
  }

  void _setCategory(String? category) {
    _category = category;
    _search();
  }

  Future<void> _search() {
    _query = _text.trim();
    _page = 0;
    _results.clear();
    return _loadMore();
  }

  Future<void> _loadMore() async {
    final (query, category) = (_query, _category);
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.search(query, _page + 1, _pageSize, category);
    // Resposta de uma busca já substituída por outra: descarta.
    if (!mounted || query != _query || category != _category) return;
    setState(() {
      _loading = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      final page = result.value!;
      _page++;
      _total = page.total;
      _results.addAll(page.items);
      _counts = {for (final x in page.categories ?? const <FoodCategoryCount>[]) x.category: x.count};
      // "Todos" conta também o que não tem categoria; filtrado, a soma é o melhor palpite.
      final sum = _counts.values.fold(0, (a, b) => a + b);
      _allCount = category == null ? _total : (sum > _allCount ? sum : _allCount);
    });
  }

  void _hover(Food? food) {
    if (food == _hovered || widget.swapping) return;
    _hovered = food;
    widget.onHover?.call(food);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget chip(String label, int count, String? category) => Padding(
          padding: const EdgeInsets.only(right: AppSpace.x1),
          child: ChipButton(
            selected: _category == category,
            onPressed: () => _setCategory(category),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: AppSpace.x1, children: [
              Text(label),
              Opacity(opacity: 0.75, child: Text('$count', style: monoInherit)),
            ]),
          ),
        );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: '${widget.swapping ? 'Trocar alimento em' : 'Adicionando em'} ${widget.mealName}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x1),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                Row(
                  spacing: AppSpace.x1,
                  children: [
                    Expanded(
                      child: Semantics(
                        label: 'Buscar alimento',
                        child: TextField(
                          autofocus: true,
                          maxLength: 120,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.search,
                          onChanged: _onInput,
                          style: TextStyle(color: c.text),
                          decoration: const InputDecoration(
                            hintText: 'Buscar alimento (ex.: pao, whey, feijao)',
                            counterText: '',
                          ),
                        ),
                      ),
                    ),
                    ChipButton(onPressed: widget.onClose, child: const Text('Fechar')),
                  ],
                ),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: widget.swapping ? 'Trocar alimento em ' : 'Adicionando em '),
                    TextSpan(text: widget.mealName, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                  ]),
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    chip('Todos', _allCount, null),
                    for (final category in FoodSearchSheet.categories) chip(category, _counts[category] ?? 0, category),
                  ]),
                ),
              ],
            ),
          ),
          Flexible(
            child: MouseRegion(
              onExit: (_) => _hover(null),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x1, AppSpace.x2, AppSpace.x2),
                children: [
                  if (_query.isEmpty && _category == null && _results.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.x1, bottom: AppSpace.x1),
                      child: Semantics(
                        header: true,
                        child: Text('MAIS USADOS',
                            style: TextStyle(
                                color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.72)),
                      ),
                    ),
                  for (final food in _results)
                    MouseRegion(
                      onEnter: (_) => _hover(food),
                      child: FoodResult(food: food, onTap: () => widget.onPick(food)),
                    ),
                  if (_loading)
                    Semantics(liveRegion: true, child: Text('Buscando...', style: TextStyle(color: c.textMuted)))
                  else if (_error != null)
                    Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: c.dangerText)))
                  else if (_results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpace.x3),
                      child: Column(
                        spacing: AppSpace.x1,
                        children: [
                          Text('Nada encontrado para "$_query"',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                          Text('Tente outro nome ou cadastre o alimento pelo rótulo.',
                              textAlign: TextAlign.center, style: TextStyle(color: c.textMuted)),
                          // O fluxo de cadastro pelo rótulo ainda não foi desenhado.
                          const Tooltip(
                              message: 'Em breve',
                              child: ChipButton(onPressed: null, child: Text('Cadastrar alimento'))),
                        ],
                      ),
                    )
                  else if (_results.length < _total)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.x1),
                      child: Center(child: ChipButton(onPressed: _loadMore, child: const Text('Mostrar mais'))),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.food-result`: cor, nome com a fonte, a porção padrão e o "+".
class FoodResult extends StatelessWidget {
  const FoodResult({super.key, required this.food, required this.onTap});

  final Food food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (qty, servingName) = HouseholdMeasure.defaultPortion(food);
    final grams = HouseholdMeasure.grams(food, qty, servingName);
    final serving = HouseholdMeasure.find(food, servingName);
    final others = food.servings.length - (serving == null ? 0 : 1);
    final isNew = HouseholdMeasure.isNew(food);
    return InkWell(
      onTap: onTap,
      hoverColor: c.surface2,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.all(AppSpace.x1),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
        child: Row(
          spacing: AppSpace.x1,
          children: [
            FoodSwatch(food: food),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpace.x1,
                    children: [
                      Text(food.label, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                        decoration: BoxDecoration(
                          border: Border.all(color: isNew ? c.accent : c.border),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '${isNew ? 'Novo · ' : ''}${HouseholdMeasure.sourceLabel(food.source)}'.toUpperCase(),
                          style: mono(context, size: 10, weight: FontWeight.w700, color: isNew ? c.accent : c.textMuted)
                              .copyWith(height: 1.8, letterSpacing: 0.4),
                        ),
                      ),
                    ],
                  ),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: HouseholdMeasure.text(food, qty, servingName),
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                      if (serving?.isEstimate ?? false)
                        TextSpan(
                            text: ' ≈',
                            semanticsLabel: ' (estimativa: a nutricionista ainda vai revisar)',
                            style: TextStyle(color: c.above, fontWeight: FontWeight.w700)),
                      const TextSpan(text: ' · '),
                      TextSpan(text: formatDecimalPt(grams, 1), style: mono(context, size: 13, color: c.textMuted)),
                      unitSpan(context, food.unit, 13),
                      const TextSpan(text: ' · '),
                      TextSpan(
                          text: roundHalfAway(food.calories * grams / 100).toInt().toString(),
                          style: mono(context, size: 13, color: c.textMuted)),
                      unitSpan(context, 'kcal', 13),
                      if (others > 0) TextSpan(text: ' · +$others ${others == 1 ? 'medida' : 'medidas'}'),
                    ]),
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ],
              ),
            ),
            AppIcon('plus', size: 20, color: c.text),
          ],
        ),
      ),
    );
  }
}
