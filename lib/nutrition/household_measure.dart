import 'dart:math' as math;

import '../training/training_models.dart' show formatDecimalPt, roundHalfAway;
import 'nutrition_models.dart';

/// `HouseholdMeasure.cs`: quantidade em medida caseira ("2 fatias médias") ou em g/ml.
/// Sem medida ([serving] nulo), a quantidade já é a massa.
abstract final class HouseholdMeasure {
  /// Passo do −/+: meia medida, 50 ml ou 10 g.
  static double step(Food? food, String? serving) => serving != null ? 0.5 : (food?.isLiquid ?? false) ? 50 : 10;

  /// Atalhos de quantidade.
  static List<double> shortcuts(Food? food, String? serving) => serving != null
      ? const [0.5, 1, 2, 3]
      : (food?.isLiquid ?? false)
          ? const [100, 200, 300]
          : const [50, 100, 150, 200];

  static FoodServing? find(Food? food, String? name) {
    if (food == null || name == null) return null;
    final key = name.toLowerCase();
    for (final s in food.servings) {
      if (s.name.toLowerCase() == key) return s;
    }
    return null;
  }

  /// Massa em gramas.
  static double grams(Food? food, double quantity, String? serving) {
    final s = find(food, serving);
    return s == null ? quantity : quantity * s.grams;
  }

  /// "½", "1½", "2", "2,25".
  static String quantity(double value) {
    final whole = value.floorToDouble();
    if (value - whole == 0.5) return whole == 0 ? '½' : '${whole.toInt()}½';
    return formatDecimalPt(value);
  }

  /// "2 fatias médias" ou "200 ml".
  static String text(Food? food, double qty, String? serving) {
    final s = find(food, serving);
    if (s == null) return '${formatDecimalPt(qty, 1)} ${food?.unit ?? 'g'}';
    final label = qty > 1 ? (s.plural ?? s.name) : s.name;
    return '${quantity(qty)} $label';
  }

  /// Porção inicial ao adicionar: a do catálogo, senão a menor medida, senão 100 g/ml.
  static (double, String?) defaultPortion(Food food) {
    final name = food.defaultServingName;
    final qty = food.defaultServingQuantity;
    if (name != null && qty != null && qty > 0) {
      final s = find(food, name);
      if (s != null) return (qty, s.name);
      if (name.toLowerCase() == 'g' || name.toLowerCase() == 'ml') return (qty, null);
    }
    if (food.servings.isNotEmpty) {
      final smallest = food.servings.reduce((a, b) => b.grams < a.grams ? b : a);
      return (1, smallest.name);
    }
    return (100, null);
  }

  /// Converte gramas para a medida escolhida: meia medida (mín. ½) ou 5 g (mín. 5).
  static double convert(Food? food, double grams, String? toServing) {
    final s = find(food, toServing);
    if (s != null) return math.max(0.5, roundHalfAway(grams / s.grams * 2) / 2);
    return math.max(5, roundHalfAway(grams / 5) * 5);
  }

  static String sourceLabel(String? source) => switch (source?.toLowerCase()) {
        'taco' => 'TACO',
        'tbca' => 'TBCA',
        'rotulo' => 'Rótulo',
        'estimativa' => 'Estimativa',
        null || '' => 'Cadastro',
        _ => source!,
      };

  /// Fora da TACO: entrou depois, com o selo "Novo".
  static bool isNew(Food food) => food.source?.toLowerCase() != 'taco';
}

/// Item no prato da mesa 3D.
class MesaItem {
  const MesaItem(this.key, this.foodId, this.grams, this.macros, this.measure);
  final String key, foodId, measure;
  final double grams;
  final FoodMacros macros;
}

class MesaMeal {
  const MesaMeal(this.id, this.name, this.time, this.items);
  final String id, name;
  final String? time;
  final List<MesaItem> items;

  FoodMacros get totals => items.fold(FoodMacros.zero, (a, i) => a + i.macros);
}

/// Alimento apagado no prato durante a busca (hover).
class MesaGhost {
  const MesaGhost(this.foodId, this.grams);
  final String foodId;
  final double grams;
}
