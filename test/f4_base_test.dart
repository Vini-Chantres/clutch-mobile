import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/diets_api.dart';
import 'package:clutch/api/foods_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/nutrition/household_measure.dart';
import 'package:clutch/nutrition/nutrition_models.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/nutrition/food_combobox.dart';
import 'package:clutch/widgets/nutrition/food_search_sheet.dart';
import 'package:clutch/widgets/nutrition/food_swap_picker.dart';
import 'package:clutch/widgets/nutrition/measure_ruler.dart';
import 'package:clutch/widgets/nutrition/nutrition_values.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

Future<ApiClient> _client(MockClient mock) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('https://clutch.test/');
  final auth = AuthState(MemorySessionStore());
  await auth.initialize();
  return ApiClient(
      baseUrl: base,
      auth: auth,
      authApi: AuthApi(base, mock),
      language: ExerciseLanguage(prefs),
      billing: BillingGate(),
      client: mock);
}

Json _foodJson(String id, String name, {double kcal = 100, String? source = 'taco', List<Json> servings = const []}) => {
      'id': id, 'version': 1, 'name': name, 'calories': kcal, 'protein': 10, 'carbohydrates': 10, 'fat': 2,
      'fiber': 0, 'source': source, 'servings': servings, 'group': 'Cereais',
    };

typedef Json = Map<String, dynamic>;

const _bread = Food(
  id: 'b', version: 1, name: 'Pão, de forma, integral', calories: 253, protein: 9.4, carbohydrates: 49.9, fat: 3.7,
  fiber: 6.9, source: 'taco', externalId: 'taco-1',
  servings: [FoodServing(id: 's', name: 'fatia média', grams: 30, plural: 'fatias médias', source: 'ufg')],
  defaultServingName: 'fatia média', defaultServingQuantity: 2,
);

const _milk = Food(
  id: 'm', version: 1, name: 'Leite integral', calories: 61, protein: 3.2, carbohydrates: 4.7, fat: 3.3, fiber: 0,
  source: 'rotulo', externalId: 'clutch-leite', isLiquid: true, defaultServingName: 'ml', defaultServingQuantity: 200,
);

void main() {
  // --- HouseholdMeasureTests ---
  test('Quantity usa metades', () {
    expect(HouseholdMeasure.quantity(0.5), '½');
    expect(HouseholdMeasure.quantity(1.5), '1½');
    expect(HouseholdMeasure.quantity(2), '2');
    expect(HouseholdMeasure.quantity(2.25), '2,25');
  });

  test('Text usa singular, plural e a unidade do líquido', () {
    expect(HouseholdMeasure.text(_bread, 1, 'fatia média'), '1 fatia média');
    expect(HouseholdMeasure.text(_bread, 2, 'fatia média'), '2 fatias médias');
    expect(HouseholdMeasure.text(_milk, 200, null), '200 ml');
  });

  test('Converter arredonda em meia medida ou 5 g', () {
    expect(HouseholdMeasure.convert(_bread, 75, 'fatia média'), 2.5);
    expect(HouseholdMeasure.convert(_bread, 10, 'fatia média'), 0.5);
    expect(HouseholdMeasure.convert(_bread, 62, null), 60);
  });

  test('Porção padrão vem do catálogo', () {
    expect(HouseholdMeasure.defaultPortion(_bread), (2.0, 'fatia média'));
    expect(HouseholdMeasure.defaultPortion(_milk), (200.0, null));
    expect(HouseholdMeasure.grams(_bread, 2, 'fatia média'), 60);
  });

  test('fonte, selo novo, passo e atalhos', () {
    expect(HouseholdMeasure.sourceLabel('taco'), 'TACO');
    expect(HouseholdMeasure.sourceLabel(null), 'Cadastro');
    expect(HouseholdMeasure.isNew(_bread), isFalse);
    expect(HouseholdMeasure.isNew(_milk), isTrue);
    expect(HouseholdMeasure.step(_milk, null), 50);
    expect(HouseholdMeasure.shortcuts(_bread, 'fatia média'), [0.5, 1, 2, 3]);
  });

  test('FoodMacros: por gramas, soma e por 100 g de um item', () {
    final m = FoodMacros.from(_bread).forGrams(50);
    expect(m.calories, closeTo(126.5, 1e-9));
    expect((m + m).protein, closeTo(9.4, 1e-9));
    const item = DietItem(
        id: 'i', foodId: 'b', foodName: 'x', grams: 50, calories: 126.5, protein: 4.7, carbohydrates: 0, fat: 0, fiber: 0);
    expect(FoodMacros.per100(item).calories, closeTo(253, 1e-9));
  });

  test('FoodSwatch só aceita #rrggbb', () {
    Food withModel(Object? m) => Food(
        id: 'x', version: 1, name: 'x', calories: 0, protein: 0, carbohydrates: 0, fat: 0, fiber: 0, tableModel: m);
    expect(FoodSwatch.colorOf(withModel({'cor': '#AABBCC'})), const Color(0xFFAABBCC));
    expect(FoodSwatch.colorOf(withModel({'cor': 'red'})), isNull);
    expect(FoodSwatch.colorOf(withModel(null)), isNull);
  });

  test('equivalência de gramas da troca (FoodSimilarity.EquivalentGrams)', () {
    expect(FoodSwapPicker.equivalentGrams(100, 200, _bread), 79); // 100*200/253 = 79,05
    expect(FoodSwapPicker.equivalentGrams(100, 0, _bread), 100);
    expect(FoodSwapPicker.equivalentGrams(1, 1, _bread), 1);
  });

  // --- NutritionApiTests ---
  test('busca de alimentos codifica o termo e a paginação', () async {
    final urls = <Uri>[];
    final api = FoodsApi(await _client(MockClient((req) async {
      urls.add(req.url);
      return _ok({'items': [], 'page': 3, 'pageSize': 7, 'total': 0});
    })));
    final result = await api.search(' arroz integral ', 3, 7);
    expect(result.isSuccess, isTrue);
    expect(urls.single.toString(), 'https://clutch.test/api/foods?page=3&pageSize=7&name=arroz%20integral');
  });

  test('histórico da dieta usa a página e o detalhe', () async {
    final urls = <String>[];
    final api = DietsApi(await _client(MockClient((req) async {
      urls.add(req.url.toString());
      return urls.length == 1
          ? _ok({'items': [], 'page': 2, 'pageSize': 5, 'total': 0})
          : _ok({
              'id': 'r', 'version': 1, 'authorId': 'a', 'authorName': 'Nutri', 'authorRole': 'nutritionist',
              'createdAt': '2026-08-24T12:00:00Z',
              'content': {'calories': 0, 'protein': 0, 'carbohydrates': 0, 'fat': 0, 'fiber': 0, 'meals': []},
            });
    })));
    expect((await api.listHistory('d', 2, 5)).isSuccess, isTrue);
    expect((await api.getRevision('d', 'r')).isSuccess, isTrue);
    expect(urls, ['https://clutch.test/api/diets/d/history?page=2&pageSize=5', 'https://clutch.test/api/diets/d/history/r']);
  });

  test('lote sem ids não chama a API; com ids repete ids= sem duplicar', () async {
    final urls = <String>[];
    final api = FoodsApi(await _client(MockClient((req) async {
      urls.add(req.url.toString());
      return _ok([_foodJson('a', 'Arroz')]);
    })));
    expect((await api.getMany([])).value, isEmpty);
    expect(urls, isEmpty);
    await api.getMany(['a', 'b', 'a']);
    expect(urls.single, 'https://clutch.test/api/foods/batch?ids=a&ids=b');
  });

  test('registro de refeição manda DateOnly e lê o resultado', () async {
    dynamic sent;
    final api = DietsApi(await _client(MockClient((req) async {
      sent = jsonDecode(req.body);
      return _ok({
        'log': {
          'id': 'l', 'dietId': 'd', 'date': '2026-12-05', 'mealSortOrder': 1, 'mealName': 'Almoço',
          'loggedAt': '2026-12-05T15:00:00Z', 'deviatesFromDiet': false, 'calories': 500, 'protein': 30,
          'carbohydrates': 50, 'fat': 10, 'fiber': 5, 'items': [],
        },
        'diet': null,
      });
    })));
    final r = await api.registerMeal(
        'd', RegisterMealLogRequest(DateTime(2026, 12, 5), 1, const [DietItemInput('a', 100, quantity: 1, servingName: 'x')]));
    expect(r.value!.log.date, DateTime(2026, 12, 5));
    expect(r.value!.diet, isNull);
    expect(sent['date'], '2026-12-05');
    expect(sent['items'][0]['servingName'], 'x');
  });

  // --- Widgets ---
  Future<void> pump(WidgetTester tester, Widget child, MockClient mock) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = await _client(mock);
    await tester.pumpWidget(Provider.value(
      value: api,
      child: MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: child)),
    ));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('busca de alimento mostra a porção padrão e devolve o escolhido', (tester) async {
    final rice = _foodJson('a', 'Arroz branco', kcal: 128, servings: [
      {'id': 's', 'name': 'colher de sopa', 'grams': 25, 'plural': 'colheres de sopa', 'source': 'estimativa'},
    ]);
    Food? picked;
    await pump(
      tester,
      Builder(builder: (context) {
        return TextButton(
          onPressed: () async => picked = await showFoodSearchSheet(context, mealName: 'Almoço'),
          child: const Text('abrir'),
        );
      }),
      MockClient((req) async => _ok({
            'items': [rice],
            'page': 1,
            'pageSize': 30,
            'total': 1,
            'categories': [
              {'category': 'Carboidratos', 'count': 1},
            ],
          })),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('MAIS USADOS'), findsOneWidget);
    expect(find.textContaining('1 colher de sopa'), findsOneWidget);
    expect(find.textContaining('32'), findsWidgets); // 128 * 25 / 100
    await tester.tap(find.text('Arroz branco'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'a');
    expect(tester.takeException(), isNull);
  });

  testWidgets('troca mostra os parecidos e devolve as gramas ajustadas', (tester) async {
    FoodReplacement? picked;
    await pump(
      tester,
      FoodSwapPicker(
        foodId: 'x',
        foodName: 'Arroz',
        grams: 100,
        sourceCalories: 128,
        onPick: (r) => picked = r,
        onCancel: () {},
      ),
      MockClient((req) async {
        expect(req.url.toString(), 'https://clutch.test/api/foods/x/replacements?grams=100');
        return _ok([
          {'food': _foodJson('q', 'Quinoa', kcal: 120), 'grams': 107, 'sameGroup': true},
        ]);
      }),
    );
    expect(find.text('Mais parecidos'), findsOneWidget);
    await tester.tap(find.text('Quinoa'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Aumentar 10 gramas'));
    await tester.pump();
    await tester.tap(find.text('Trocar').last);
    expect(picked?.food.id, 'q');
    expect(picked?.grams, 117);
    expect(tester.takeException(), isNull);
  });

  testWidgets('régua: +/− no passo, digitar com vírgula e aviso da fita', (tester) async {
    var value = 80.0;
    await pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => MeasureRuler(
          value: value,
          onChanged: (v) => setState(() => value = v),
          label: 'Cintura',
          unit: 'cm',
          last: 78,
          lastLabel: '01/11',
          warn: 1.5,
          better: -1,
        ),
      ),
      MockClient((_) async => _ok(null)),
    );
    expect(find.text('80,0'), findsOneWidget);
    expect(find.textContaining('Confere a posição da fita'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Diminuir Cintura'));
    await tester.pump();
    expect(value, closeTo(79.9, 1e-9));
    await tester.enterText(find.byType(TextField), '78,4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(value, 78.4);
    expect(find.textContaining('Confere a posição da fita'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MealMacros e MacroBar desenham sem estourar em 390 px', (tester) async {
    await pump(
      tester,
      const Column(children: [
        MealMacros(calories: 1234.56, protein: 120.25, carbohydrates: 150, fat: 40.04),
        MacroBar(protein: 120, carbohydrates: 150, fat: 40),
        MacroBar(protein: 0, carbohydrates: 0, fat: 0),
        NutritionValue(value: 2.25, unit: 'kcal', label: 'Energia'),
      ]),
      MockClient((_) async => _ok(null)),
    );
    expect(find.textContaining('1234,6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('combobox abre no foco, busca ao digitar e devolve o escolhido', (tester) async {
    final names = <String?>[];
    Food? picked;
    await pump(
      tester,
      FoodCombobox(id: 'f', selectedName: 'Arroz', onPick: (f) => picked = f),
      MockClient((req) async {
        names.add(req.url.queryParameters['name']);
        return _ok({'items': [_foodJson('b', 'Banana', kcal: 98.4)], 'page': 1, 'pageSize': 50, 'total': 1});
      }),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Banana'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ban');
    await tester.pump(const Duration(milliseconds: 350));
    expect(names, [null, 'ban']);
    await tester.tap(find.text('Banana'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(picked?.id, 'b');
    expect(find.text('Banana'), findsOneWidget); // só no campo: a lista fechou
    expect(tester.takeException(), isNull);
  });
}
