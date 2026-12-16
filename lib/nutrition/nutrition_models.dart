import '../app/format.dart';
import '../auth/models.dart' show formatDateOnly, parseDateOnly;
import '../training/training_models.dart' show Json, jsonDouble, jsonList;

// `NutritionModels.cs`: DTOs de Application.Nutrition na API (JSON em camelCase).
// `decimal` vira `double`; `TimeOnly` fica como veio ("HH:mm:ss"); `DateOnly` vira
// [DateTime] sem hora.

double _d(Object? v) => jsonDouble(v) ?? 0;

// --- Alimentos ---

/// Medida caseira de um alimento (ex.: "fatia média" = 30 g).
class FoodServing {
  const FoodServing({required this.id, required this.name, required this.grams, this.plural, this.source});

  factory FoodServing.fromJson(Json j) => FoodServing(
        id: j['id'] as String,
        name: j['name'] as String,
        grams: _d(j['grams']),
        plural: j['plural'] as String?,
        source: j['source'] as String?,
      );

  final String id, name;
  final double grams;
  final String? plural, source;

  /// Gramas estimadas (ainda não revisadas pela nutricionista).
  bool get isEstimate => source?.toLowerCase() == 'estimativa';
}

class Food {
  const Food({
    required this.id,
    required this.version,
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    this.source,
    this.externalId,
    this.servings = const [],
    this.group,
    this.displayName,
    this.synonyms,
    this.isLiquid = false,
    this.defaultServingName,
    this.defaultServingQuantity,
    this.tableModel,
    this.category,
  });

  factory Food.fromJson(Json j) => Food(
        id: j['id'] as String,
        version: j['version'] as int,
        name: j['name'] as String,
        calories: _d(j['calories']),
        protein: _d(j['protein']),
        carbohydrates: _d(j['carbohydrates']),
        fat: _d(j['fat']),
        fiber: _d(j['fiber']),
        source: j['source'] as String?,
        externalId: j['externalId'] as String?,
        servings: jsonList(j['servings'], FoodServing.fromJson),
        group: j['group'] as String?,
        displayName: j['displayName'] as String?,
        synonyms: (j['synonyms'] as List?)?.cast<String>(),
        isLiquid: j['isLiquid'] as bool? ?? false,
        defaultServingName: j['defaultServingName'] as String?,
        defaultServingQuantity: jsonDouble(j['defaultServingQuantity']),
        tableModel: j['tableModel'],
        category: j['category'] as String?,
      );

  final String id, name;
  final int version;
  final double calories, protein, carbohydrates, fat, fiber;
  final String? source, externalId, group, displayName, defaultServingName, category;
  final List<String>? synonyms;
  final List<FoodServing> servings;
  final bool isLiquid;
  final double? defaultServingQuantity;

  /// Modelo da mesa 3D (`JsonElement?` no APP): o JSON cru.
  final Object? tableModel;

  String get label => displayName ?? name;
  String get unit => isLiquid ? 'ml' : 'g';
}

/// Alimento parecido sugerido pelo servidor, já nas gramas de mesma caloria.
class FoodReplacement {
  const FoodReplacement(this.food, this.grams, this.sameGroup);

  factory FoodReplacement.fromJson(Json j) =>
      FoodReplacement(Food.fromJson(j['food'] as Json), _d(j['grams']), j['sameGroup'] as bool? ?? false);

  final Food food;
  final double grams;
  final bool sameGroup;

  FoodReplacement withGrams(double grams) => FoodReplacement(food, grams, sameGroup);
}

class FoodServingInput {
  const FoodServingInput(this.name, this.grams);
  final String name;
  final double grams;
  Json toJson() => {'name': name, 'grams': grams};
}

/// Macros de uma porção.
class FoodMacros {
  const FoodMacros(this.calories, this.protein, this.carbohydrates, this.fat, this.fiber);

  static const zero = FoodMacros(0, 0, 0, 0, 0);

  factory FoodMacros.from(Food food) =>
      FoodMacros(food.calories, food.protein, food.carbohydrates, food.fat, food.fiber);

  /// Por 100 g a partir de um item já calculado (alimento fora do catálogo carregado).
  factory FoodMacros.per100(DietItem item) => item.grams <= 0
      ? zero
      : FoodMacros(item.calories, item.protein, item.carbohydrates, item.fat, item.fiber).forGrams(100 * 100 / item.grams);

  final double calories, protein, carbohydrates, fat, fiber;

  FoodMacros forGrams(double grams) {
    final f = grams / 100;
    return FoodMacros(calories * f, protein * f, carbohydrates * f, fat * f, fiber * f);
  }

  FoodMacros operator +(FoodMacros b) => FoodMacros(calories + b.calories, protein + b.protein,
      carbohydrates + b.carbohydrates, fat + b.fat, fiber + b.fiber);
}

/// Corpo de criar/editar alimento (admin). [expectedVersion] só na edição.
class SaveFoodRequest {
  const SaveFoodRequest({
    this.expectedVersion,
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    this.source,
    this.externalId,
    this.servings = const [],
    this.group,
  });

  final int? expectedVersion;
  final String name;
  final double calories, protein, carbohydrates, fat, fiber;
  final String? source, externalId, group;
  final List<FoodServingInput> servings;

  Json toJson() => {
        if (expectedVersion != null) 'expectedVersion': expectedVersion,
        'name': name,
        'calories': calories,
        'protein': protein,
        'carbohydrates': carbohydrates,
        'fat': fat,
        'fiber': fiber,
        'source': source,
        'externalId': externalId,
        'servings': [for (final s in servings) s.toJson()],
        'group': group,
      };
}

class FoodImportFailure {
  const FoodImportFailure(this.item, this.error);
  factory FoodImportFailure.fromJson(Json j) => FoodImportFailure(j['item'] as String, j['error'] as String);
  final String item;
  final String error;
}

class FoodImportResult {
  const FoodImportResult(this.created, this.updated, this.unchanged, this.failures);
  factory FoodImportResult.fromJson(Json j) => FoodImportResult(
      j['created'] as int, j['updated'] as int, j['unchanged'] as int, jsonList(j['failures'], FoodImportFailure.fromJson));
  final int created, updated, unchanged;
  final List<FoodImportFailure> failures;
}

class FoodCategoryCount {
  const FoodCategoryCount(this.category, this.count);
  factory FoodCategoryCount.fromJson(Json j) => FoodCategoryCount(j['category'] as String, j['count'] as int);
  final String category;
  final int count;
}

class FoodPage {
  const FoodPage(this.items, this.page, this.pageSize, this.total, [this.categories]);

  factory FoodPage.fromJson(Json j) => FoodPage(
        jsonList(j['items'], Food.fromJson),
        j['page'] as int,
        j['pageSize'] as int,
        j['total'] as int,
        j['categories'] == null ? null : jsonList(j['categories'], FoodCategoryCount.fromJson),
      );

  final List<Food> items;
  final int page, pageSize, total;
  final List<FoodCategoryCount>? categories;
}

// --- Dieta: entradas ---

class DietItemInput {
  const DietItemInput(this.foodId, this.grams, {this.quantity, this.servingName});
  final String foodId;
  final double grams;
  final double? quantity;
  final String? servingName;
  Json toJson() => {'foodId': foodId, 'grams': grams, 'quantity': quantity, 'servingName': servingName};
}

class DietMealInput {
  const DietMealInput(this.name, this.time, this.sortOrder, this.observations, this.items);
  final String name;

  /// `TimeOnly` ("HH:mm:ss").
  final String? time;
  final int sortOrder;
  final String? observations;
  final List<DietItemInput> items;
  Json toJson() => {
        'name': name,
        'time': time,
        'sortOrder': sortOrder,
        'observations': observations,
        'items': [for (final i in items) i.toJson()],
      };
}

class RegisterMealLogRequest {
  const RegisterMealLogRequest(this.date, this.mealSortOrder, this.items,
      {this.updateDiet = false, this.expectedDietVersion});
  final DateTime date;
  final int mealSortOrder;
  final List<DietItemInput> items;
  final bool updateDiet;
  final int? expectedDietVersion;
  Json toJson() => {
        'date': formatDateOnly(date),
        'mealSortOrder': mealSortOrder,
        'items': [for (final i in items) i.toJson()],
        'updateDiet': updateDiet,
        'expectedDietVersion': expectedDietVersion,
      };
}

/// Corpo de criar ([ownerId]) ou editar ([expectedVersion]) a dieta.
class SaveDietRequest {
  const SaveDietRequest(this.meals, {this.ownerId, this.expectedVersion, this.name});
  final String? ownerId;
  final int? expectedVersion;
  final List<DietMealInput> meals;
  final String? name;
  Json toJson() => {
        if (ownerId != null) 'ownerId': ownerId,
        if (expectedVersion != null) 'expectedVersion': expectedVersion,
        'meals': [for (final m in meals) m.toJson()],
        'name': name,
      };
}

// --- Registro de refeição ---

class MealLogItem {
  const MealLogItem(this.foodId, this.foodName, this.grams, this.calories, this.protein, this.carbohydrates, this.fat,
      this.fiber);
  factory MealLogItem.fromJson(Json j) => MealLogItem(j['foodId'] as String, j['foodName'] as String, _d(j['grams']),
      _d(j['calories']), _d(j['protein']), _d(j['carbohydrates']), _d(j['fat']), _d(j['fiber']));
  final String foodId, foodName;
  final double grams, calories, protein, carbohydrates, fat, fiber;
}

class MealLog {
  const MealLog({
    required this.id,
    required this.dietId,
    required this.date,
    required this.mealSortOrder,
    required this.mealName,
    required this.loggedAt,
    required this.deviatesFromDiet,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    required this.items,
  });

  factory MealLog.fromJson(Json j) => MealLog(
        id: j['id'] as String,
        dietId: j['dietId'] as String,
        date: parseDateOnly(j['date'])!,
        mealSortOrder: j['mealSortOrder'] as int,
        mealName: j['mealName'] as String,
        loggedAt: parseInstant(j['loggedAt']),
        deviatesFromDiet: j['deviatesFromDiet'] as bool? ?? false,
        calories: _d(j['calories']),
        protein: _d(j['protein']),
        carbohydrates: _d(j['carbohydrates']),
        fat: _d(j['fat']),
        fiber: _d(j['fiber']),
        items: jsonList(j['items'], MealLogItem.fromJson),
      );

  final String id, dietId, mealName;
  final DateTime date, loggedAt;
  final int mealSortOrder;
  final bool deviatesFromDiet;
  final double calories, protein, carbohydrates, fat, fiber;
  final List<MealLogItem> items;
}

class RegisterMealLogResult {
  const RegisterMealLogResult(this.log, this.diet);
  factory RegisterMealLogResult.fromJson(Json j) =>
      RegisterMealLogResult(MealLog.fromJson(j['log'] as Json), j['diet'] == null ? null : Diet.fromJson(j['diet'] as Json));
  final MealLog log;
  final Diet? diet;
}

// --- Modelos de dieta ---

/// Corpo de criar/editar modelo. [expectedVersion] só na edição.
class SaveDietTemplateRequest {
  const SaveDietTemplateRequest(this.name, this.meals, {this.expectedVersion});
  final int? expectedVersion;
  final String name;
  final List<DietMealInput> meals;
  Json toJson() => {
        if (expectedVersion != null) 'expectedVersion': expectedVersion,
        'name': name,
        'meals': [for (final m in meals) m.toJson()],
      };
}

class DietTemplateItem {
  const DietTemplateItem(this.foodId, this.foodName, this.grams);
  factory DietTemplateItem.fromJson(Json j) =>
      DietTemplateItem(j['foodId'] as String, j['foodName'] as String, _d(j['grams']));
  final String foodId, foodName;
  final double grams;
}

class DietTemplateMeal {
  const DietTemplateMeal(this.name, this.time, this.sortOrder, this.observations, this.items);
  factory DietTemplateMeal.fromJson(Json j) => DietTemplateMeal(j['name'] as String, j['time'] as String?,
      j['sortOrder'] as int, j['observations'] as String?, jsonList(j['items'], DietTemplateItem.fromJson));
  final String name;
  final String? time, observations;
  final int sortOrder;
  final List<DietTemplateItem> items;
}

class DietTemplateSummary {
  const DietTemplateSummary(this.id, this.name, this.version, this.updatedAt);
  factory DietTemplateSummary.fromJson(Json j) =>
      DietTemplateSummary(j['id'] as String, j['name'] as String, j['version'] as int, parseInstant(j['updatedAt']));
  final String id, name;
  final int version;
  final DateTime updatedAt;
}

class DietTemplate {
  const DietTemplate(this.id, this.name, this.version, this.createdAt, this.updatedAt, this.meals);
  factory DietTemplate.fromJson(Json j) => DietTemplate(j['id'] as String, j['name'] as String, j['version'] as int,
      parseInstant(j['createdAt']), parseInstant(j['updatedAt']), jsonList(j['meals'], DietTemplateMeal.fromJson));
  final String id, name;
  final int version;
  final DateTime createdAt, updatedAt;
  final List<DietTemplateMeal> meals;
}

// --- Dieta ---

class DietItem {
  const DietItem({
    required this.id,
    required this.foodId,
    required this.foodName,
    required this.grams,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    this.quantity,
    this.servingName,
  });

  factory DietItem.fromJson(Json j) => DietItem(
        id: j['id'] as String,
        foodId: j['foodId'] as String,
        foodName: j['foodName'] as String,
        grams: _d(j['grams']),
        calories: _d(j['calories']),
        protein: _d(j['protein']),
        carbohydrates: _d(j['carbohydrates']),
        fat: _d(j['fat']),
        fiber: _d(j['fiber']),
        quantity: jsonDouble(j['quantity']),
        servingName: j['servingName'] as String?,
      );

  final String id, foodId, foodName;
  final double grams, calories, protein, carbohydrates, fat, fiber;
  final double? quantity;
  final String? servingName;
}

class DietMeal {
  const DietMeal({
    required this.id,
    required this.name,
    this.time,
    required this.sortOrder,
    this.observations,
    required this.calories,
    required this.protein,
    required this.carbohydrates,
    required this.fat,
    required this.fiber,
    required this.items,
  });

  factory DietMeal.fromJson(Json j) => DietMeal(
        id: j['id'] as String,
        name: j['name'] as String,
        time: j['time'] as String?,
        sortOrder: j['sortOrder'] as int,
        observations: j['observations'] as String?,
        calories: _d(j['calories']),
        protein: _d(j['protein']),
        carbohydrates: _d(j['carbohydrates']),
        fat: _d(j['fat']),
        fiber: _d(j['fiber']),
        items: jsonList(j['items'], DietItem.fromJson),
      );

  final String id, name;
  final String? time, observations;
  final int sortOrder;
  final double calories, protein, carbohydrates, fat, fiber;
  final List<DietItem> items;
}

class DietContent {
  const DietContent(this.calories, this.protein, this.carbohydrates, this.fat, this.fiber, this.meals);
  factory DietContent.fromJson(Json j) => DietContent(_d(j['calories']), _d(j['protein']), _d(j['carbohydrates']),
      _d(j['fat']), _d(j['fiber']), jsonList(j['meals'], DietMeal.fromJson));
  final double calories, protein, carbohydrates, fat, fiber;
  final List<DietMeal> meals;
}

class Diet {
  const Diet({
    required this.id,
    required this.ownerId,
    required this.version,
    required this.originalAuthorId,
    required this.originalAuthorName,
    required this.originalAuthorRole,
    required this.lastAuthorId,
    required this.lastAuthorName,
    required this.lastAuthorRole,
    required this.createdAt,
    required this.updatedAt,
    required this.isAdaptedByStudent,
    required this.content,
    this.isReadOnly = false,
    this.lastModifiedByOwner = false,
    this.responsibleNutritionistId,
    this.responsibleNutritionistName,
    this.name,
    this.generatedByAi = false,
  });

  factory Diet.fromJson(Json j) => Diet(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        version: j['version'] as int,
        originalAuthorId: j['originalAuthorId'] as String,
        originalAuthorName: j['originalAuthorName'] as String,
        originalAuthorRole: j['originalAuthorRole'] as String,
        lastAuthorId: j['lastAuthorId'] as String,
        lastAuthorName: j['lastAuthorName'] as String,
        lastAuthorRole: j['lastAuthorRole'] as String,
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        isAdaptedByStudent: j['isAdaptedByStudent'] as bool? ?? false,
        content: DietContent.fromJson(j['content'] as Json),
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        lastModifiedByOwner: j['lastModifiedByOwner'] as bool? ?? false,
        responsibleNutritionistId: j['responsibleNutritionistId'] as String?,
        responsibleNutritionistName: j['responsibleNutritionistName'] as String?,
        name: j['name'] as String?,
        generatedByAi: j['generatedByAi'] as bool? ?? false,
      );

  final String id, ownerId;
  final int version;
  final String originalAuthorId, originalAuthorName, originalAuthorRole;
  final String lastAuthorId, lastAuthorName, lastAuthorRole;
  final DateTime createdAt, updatedAt;
  final bool isAdaptedByStudent, isReadOnly, lastModifiedByOwner, generatedByAi;
  final DietContent content;
  final String? responsibleNutritionistId, responsibleNutritionistName, name;
}

// --- Histórico ---

class DietSnapshotItem {
  const DietSnapshotItem(this.foodName, this.grams, this.calories, this.protein, this.carbohydrates, this.fat, this.fiber);
  factory DietSnapshotItem.fromJson(Json j) => DietSnapshotItem(j['foodName'] as String, _d(j['grams']),
      _d(j['calories']), _d(j['protein']), _d(j['carbohydrates']), _d(j['fat']), _d(j['fiber']));
  final String foodName;
  final double grams, calories, protein, carbohydrates, fat, fiber;
}

class DietSnapshotMeal {
  const DietSnapshotMeal(this.name, this.time, this.sortOrder, this.observations, this.calories, this.protein,
      this.carbohydrates, this.fat, this.fiber, this.items);
  factory DietSnapshotMeal.fromJson(Json j) => DietSnapshotMeal(
      j['name'] as String,
      j['time'] as String?,
      j['sortOrder'] as int,
      j['observations'] as String?,
      _d(j['calories']),
      _d(j['protein']),
      _d(j['carbohydrates']),
      _d(j['fat']),
      _d(j['fiber']),
      jsonList(j['items'], DietSnapshotItem.fromJson));
  final String name;
  final String? time, observations;
  final int sortOrder;
  final double calories, protein, carbohydrates, fat, fiber;
  final List<DietSnapshotItem> items;
}

class DietSnapshot {
  const DietSnapshot(this.calories, this.protein, this.carbohydrates, this.fat, this.fiber, this.meals);
  factory DietSnapshot.fromJson(Json j) => DietSnapshot(_d(j['calories']), _d(j['protein']), _d(j['carbohydrates']),
      _d(j['fat']), _d(j['fiber']), jsonList(j['meals'], DietSnapshotMeal.fromJson));
  final double calories, protein, carbohydrates, fat, fiber;
  final List<DietSnapshotMeal> meals;
}

class DietRevisionSummary {
  const DietRevisionSummary(this.id, this.version, this.authorId, this.authorName, this.authorRole, this.createdAt);
  factory DietRevisionSummary.fromJson(Json j) => DietRevisionSummary(j['id'] as String, j['version'] as int,
      j['authorId'] as String, j['authorName'] as String, j['authorRole'] as String, parseInstant(j['createdAt']));
  final String id, authorId, authorName, authorRole;
  final int version;
  final DateTime createdAt;
}

class DietHistoryPage {
  const DietHistoryPage(this.items, this.page, this.pageSize, this.total);
  factory DietHistoryPage.fromJson(Json j) => DietHistoryPage(
      jsonList(j['items'], DietRevisionSummary.fromJson), j['page'] as int, j['pageSize'] as int, j['total'] as int);
  final List<DietRevisionSummary> items;
  final int page, pageSize, total;
}

class DietRevision {
  const DietRevision(this.id, this.version, this.authorId, this.authorName, this.authorRole, this.createdAt, this.content);
  factory DietRevision.fromJson(Json j) => DietRevision(j['id'] as String, j['version'] as int, j['authorId'] as String,
      j['authorName'] as String, j['authorRole'] as String, parseInstant(j['createdAt']), DietSnapshot.fromJson(j['content'] as Json));
  final String id, authorId, authorName, authorRole;
  final int version;
  final DateTime createdAt;
  final DietSnapshot content;
}
