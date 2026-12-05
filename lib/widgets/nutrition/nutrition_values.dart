import 'package:material_ui/material_ui.dart';

import '../../nutrition/nutrition_models.dart';
import '../../pages/home/home_widgets.dart' show unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt;

/// `MacroBar.razor`: a fatia das calorias de cada macro (P 4, C 4, G 9 kcal/g).
class MacroBar extends StatelessWidget {
  const MacroBar({super.key, required this.protein, required this.carbohydrates, required this.fat});

  final double protein, carbohydrates, fat;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final parts = [(protein * 4, c.accent), (carbohydrates * 4, c.above), (fat * 9, c.good)];
    final total = parts.fold(0.0, (a, p) => a + p.$1);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          height: 8,
          color: c.surface2,
          child: total <= 0
              ? null
              : LayoutBuilder(
                  builder: (_, box) => Row(children: [
                    for (final (v, color) in parts) Container(width: box.maxWidth * v / total, color: color),
                  ]),
                ),
        ),
      ),
    );
  }
}

/// `MealMacros.razor`: resumo de macros de uma refeição numa linha, com o rótulo antes.
class MealMacros extends StatelessWidget {
  const MealMacros({
    super.key,
    this.label = 'Macros da refeição',
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
  });

  final String label;
  final double calories, protein, carbohydrates, fat;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget value(String name, double v, String unit) => Text.rich(TextSpan(children: [
          TextSpan(text: '$name '),
          TextSpan(
              text: formatDecimalPt(v, 1), style: mono(context, size: 14, weight: FontWeight.w700, color: c.text)),
          unitSpan(context, unit, 14),
        ]));
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 14, color: c.text),
        child: Wrap(
          spacing: AppSpace.x2,
          runSpacing: AppSpace.x1,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(label, style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w800)),
            value('Energia', calories, 'kcal'),
            value('Proteína', protein, 'g'),
            value('Carboidrato', carbohydrates, 'g'),
            value('Gordura', fat, 'g'),
          ],
        ),
      ),
    );
  }
}

/// `NutritionValue.razor`: número grande com unidade e o rótulo embaixo.
class NutritionValue extends StatelessWidget {
  const NutritionValue({super.key, required this.value, required this.unit, required this.label});

  final double value;
  final String unit, label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpace.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.x1,
          children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: formatDecimalPt(value), style: mono(context, size: 21.6, weight: FontWeight.w700)),
              unitSpan(context, unit, 21.6),
            ])),
            Text(label, style: TextStyle(color: context.colors.textMuted)),
          ],
        ),
      );
}

/// `FoodSwatch.razor`: a cor do alimento na mesa 3D (dado do catálogo, não da marca).
class FoodSwatch extends StatelessWidget {
  const FoodSwatch({super.key, this.food});

  final Food? food;

  static final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

  /// `tableModel.cor` quando é `#rrggbb`.
  static Color? colorOf(Food? food) {
    final model = food?.tableModel;
    final hex = model is Map ? model['cor'] : null;
    return hex is String && _hex.hasMatch(hex) ? Color(int.parse('FF${hex.substring(1)}', radix: 16)) : null;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: colorOf(food) ?? context.colors.sand,
            border: Border.all(color: context.colors.border),
            shape: BoxShape.circle,
          ),
        ),
      );
}
