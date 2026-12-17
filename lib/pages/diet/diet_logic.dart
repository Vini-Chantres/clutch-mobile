import '../../nutrition/household_measure.dart';
import '../../nutrition/nutrition_models.dart';
import '../../training/training_models.dart' show formatDecimalPt;

/// Regras de tela da dieta (`DietPage`, `DietView`, `MealLogForm`), puras para os testes.

/// `TimeOnly` da API ("HH:mm:ss") em minutos do dia; `null` sem horário.
int? timeMinutes(String? time) {
  if (time == null || time.length < 5) return null;
  final h = int.tryParse(time.substring(0, 2)), m = int.tryParse(time.substring(3, 5));
  return h == null || m == null ? null : h * 60 + m;
}

/// `TimeOnly.ToString("HH:mm")`, ou "—" sem horário.
String timeText(String? time) => timeMinutes(time) == null ? '—' : time!.substring(0, 5);

/// `Math.Round(x).ToString("0")`.
String round0(double v) => v.round().toString();

/// `decimal.ToString("0.##")`.
String fmt2(double v) => formatDecimalPt(v);

String roleLabel(String role) => switch (role.toLowerCase()) {
      'nutritionist' => 'Nutricionista',
      'personal' => 'Personal',
      'student' => 'Aluno',
      _ => role,
    };

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Refeições na ordem do dia: horário (sem horário por último), depois a ordem salva.
List<DietMeal> orderedMeals(Diet diet) {
  final list = [...diet.content.meals];
  list.sort((a, b) {
    final c = (timeMinutes(a.time) ?? 1 << 20).compareTo(timeMinutes(b.time) ?? 1 << 20);
    return c != 0 ? c : a.sortOrder.compareTo(b.sortOrder);
  });
  return list;
}

/// Registros de hoje desta dieta.
List<MealLog> todayLogs(Diet diet, List<MealLog>? logs, DateTime now) =>
    (logs ?? const <MealLog>[]).where((x) => x.date == dateOnly(now) && x.dietId == diet.id).toList();

MealLog? logOf(DietMeal meal, List<MealLog> today) => today.where((x) => x.mealSortOrder == meal.sortOrder).firstOrNull;

enum MealState {
  done('Feita'),
  now('Agora'),
  next('Próxima'),
  open('Não marcada');

  const MealState(this.label);
  final String label;
}

/// Agora = do horário até 2h30 depois. O `TimeOnly.Add` do APP dá a volta na meia-noite;
/// a conta aqui faz o mesmo.
MealState mealState(DietMeal meal, List<MealLog> today, DateTime now) {
  if (logOf(meal, today) != null) return MealState.done;
  final time = timeMinutes(meal.time);
  if (time == null) return MealState.open;
  final current = now.hour * 60 + now.minute;
  if (current >= time && current <= (time + 150) % 1440) return MealState.now;
  if (time > current) return MealState.next;
  return MealState.open;
}

/// Abre na refeição de agora, senão na próxima não feita, senão na primeira.
DietMeal? currentMeal(List<DietMeal> meals, List<MealLog> today, DateTime now) {
  final current = now.hour * 60 + now.minute;
  return meals.where((m) => mealState(m, today, now) == MealState.now).firstOrNull ??
      meals.where((m) {
        final t = timeMinutes(m.time);
        return t != null && t > current && logOf(m, today) == null;
      }).firstOrNull ??
      meals.firstOrNull;
}

/// Medida do item; antes do catálogo chegar (ou se a medida sumiu), o nome salvo.
String measureText(DietItem item, Food? food) {
  final quantity = item.quantity;
  if (item.servingName == null || quantity == null) return '${round0(item.grams)} ${food?.unit ?? 'g'}';
  return HouseholdMeasure.find(food, item.servingName) != null
      ? HouseholdMeasure.text(food, quantity, item.servingName)
      : '${HouseholdMeasure.quantity(quantity)} ${item.servingName}';
}

bool byNutritionist(Diet diet) => diet.responsibleNutritionistId != null || diet.originalAuthorRole == 'nutritionist';

/// Linha de autoria sob o título da dieta.
String authorship(Diet diet, {required bool isOwner, String? trainerName}) {
  final since = '${diet.createdAt.day.toString().padLeft(2, '0')}/${diet.createdAt.month.toString().padLeft(2, '0')}';
  if (byNutritionist(diet)) {
    return 'Prescrita por ${diet.responsibleNutritionistName ?? diet.originalAuthorName}, nutricionista · desde $since';
  }
  if (isOwner) {
    return trainerName == null ? 'Criada por você · desde $since' : 'Criada por você · seu personal $trainerName também vê';
  }
  return 'Criada por ${diet.originalAuthorName} · desde $since';
}

/// Dieta da nutricionista: o dono não edita, só pede ajuste. A dele mesmo ele edita.
bool canEditDiet(Diet? diet, {required bool canLog}) =>
    diet != null && !diet.isReadOnly && !(canLog && byNutritionist(diet));

/// A dieta como entrada do editor (e da cópia ao replicar).
List<DietMealInput> editorMeals(Diet? diet) {
  if (diet == null) return const [];
  final meals = [...diet.content.meals]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return [
    for (final m in meals)
      DietMealInput(m.name, m.time, m.sortOrder, m.observations, [
        for (final i in m.items) DietItemInput(i.foodId, i.grams, quantity: i.quantity, servingName: i.servingName),
      ]),
  ];
}

/// Nome de cada alimento da dieta (o primeiro que aparece).
Map<String, String> editorFoodNames(Diet? diet) {
  final names = <String, String>{};
  for (final m in diet?.content.meals ?? const <DietMeal>[]) {
    for (final i in m.items) {
      names.putIfAbsent(i.foodId, () => i.foodName);
    }
  }
  return names;
}

/// Diferente da dieta = outro conjunto de (alimento, gramas); a ordem não conta. Mesma regra do servidor.
bool deviatesFromDiet(Iterable<(String, double)> planned, Iterable<(String, double)> eaten) {
  List<String> keys(Iterable<(String, double)> items) =>
      [for (final (id, g) in items) '${id.replaceAll('-', '').toLowerCase()}:${_invariant4(g)}']..sort();
  final a = keys(planned), b = keys(eaten);
  if (a.length != b.length) return true;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return true;
  }
  return false;
}

/// `ToString("0.####", InvariantCulture)`.
String _invariant4(double v) {
  var s = v.toStringAsFixed(4);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s;
}

/// O que a mesa 3D desenha: refeições com itens já em gramas e macros.
List<MesaMeal> mesaMeals(List<DietMeal> meals, Map<String, Food> foods) => [
      for (final m in meals)
        MesaMeal(m.id, m.name, m.time, [
          for (final i in m.items)
            MesaItem(i.id, i.foodId, i.grams, FoodMacros(i.calories, i.protein, i.carbohydrates, i.fat, i.fiber),
                measureText(i, foods[i.foodId])),
        ]),
    ];

/// Erro de versão da API (outra sessão salvou antes).
bool isConflict(String? error) {
  final e = error?.toLowerCase() ?? '';
  return e.contains('alterad') || e.contains('conflito');
}
