import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/nutrition/nutrition_models.dart';
import 'package:clutch/pages/diet/diet_logic.dart';
import 'package:clutch/pages/diet/diet_mesa.dart';
import 'package:clutch/pages/diet/diet_editor.dart';
import 'package:clutch/pages/diet/diet_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _item(String id, String food, double grams, double kcal) => {
      'id': id, 'foodId': food, 'foodName': 'Alimento $food', 'grams': grams, 'calories': kcal,
      'protein': 10, 'carbohydrates': 20, 'fat': 5, 'fiber': 1, 'quantity': null, 'servingName': null,
    };

Map<String, Object?> _meal(String id, String name, String? time, int order, List<Map<String, Object?>> items) => {
      'id': id, 'name': name, 'time': time, 'sortOrder': order, 'observations': null,
      'calories': items.fold<double>(0, (a, i) => a + (i['calories'] as double)),
      'protein': 10, 'carbohydrates': 20, 'fat': 5, 'fiber': 1, 'items': items,
    };

Map<String, Object?> _dietJson({String? nutritionistId, String role = 'student'}) => {
      'id': 'd1', 'ownerId': '1', 'version': 3,
      'originalAuthorId': '1', 'originalAuthorName': 'Maria', 'originalAuthorRole': role,
      'lastAuthorId': '1', 'lastAuthorName': 'Maria', 'lastAuthorRole': role,
      'createdAt': '2026-11-02T12:00:00Z', 'updatedAt': '2026-12-01T12:00:00Z',
      'isAdaptedByStudent': false, 'isReadOnly': false, 'responsibleNutritionistId': nutritionistId,
      'responsibleNutritionistName': nutritionistId == null ? null : 'Bia', 'name': null,
      'content': {
        'calories': 2000, 'protein': 150, 'carbohydrates': 200, 'fat': 60, 'fiber': 25,
        'meals': [
          _meal('m2', 'Almoço', '12:00:00', 2, [_item('i2', 'f2', 150, 300), _item('i3', 'f3', 100, 130)]),
          _meal('m1', 'Café', '07:00:00', 1, [_item('i1', 'f1', 50, 180)]),
          _meal('m3', 'Ceia', null, 3, const []),
        ],
      },
    };

Diet _diet({String? nutritionistId, String role = 'student'}) =>
    Diet.fromJson(jsonDecode(jsonEncode(_dietJson(nutritionistId: nutritionistId, role: role))) as Map<String, dynamic>);

MealLog _log(int order, DateTime date) => MealLog.fromJson({
      'id': 'l$order', 'dietId': 'd1', 'date': formatDay(date), 'mealSortOrder': order, 'mealName': 'Café',
      'loggedAt': '2026-12-05T10:05:00Z', 'deviatesFromDiet': false, 'calories': 180, 'protein': 10,
      'carbohydrates': 20, 'fat': 5, 'fiber': 1, 'items': const [],
    });

String formatDay(DateTime d) => d.toIso8601String().substring(0, 10);

void main() {
  group('regras da dieta', () {
    final diet = _diet();
    final meals = orderedMeals(diet);

    test('refeições na ordem do horário, sem horário no fim', () {
      expect(meals.map((m) => m.name), ['Café', 'Almoço', 'Ceia']);
      expect(timeText(meals[0].time), '07:00');
      expect(timeText(meals[2].time), '—');
    });

    test('estado da refeição: agora até 2h30 depois, próxima, feita', () {
      final at = DateTime(2026, 12, 5, 13, 0);
      expect(mealState(meals[1], const [], at), MealState.now);
      expect(mealState(meals[1], const [], DateTime(2026, 12, 5, 14, 31)), MealState.open);
      expect(mealState(meals[1], const [], DateTime(2026, 12, 5, 9, 0)), MealState.next);
      expect(mealState(meals[2], const [], at), MealState.open);
      final today = todayLogs(diet, [_log(1, at), _log(2, at.subtract(const Duration(days: 1)))], at);
      expect(today, hasLength(1));
      expect(mealState(meals[0], today, at), MealState.done);
    });

    test('abre na de agora, senão na próxima não feita, senão na primeira', () {
      expect(currentMeal(meals, const [], DateTime(2026, 12, 5, 12, 30))?.id, 'm2');
      expect(currentMeal(meals, const [], DateTime(2026, 12, 5, 10, 0))?.id, 'm2');
      expect(currentMeal(meals, const [], DateTime(2026, 12, 5, 23, 0))?.id, 'm1');
    });

    test('diferente da dieta ignora a ordem e compara as gramas', () {
      expect(deviatesFromDiet([('A', 100), ('B', 50)], [('B', 50.0), ('a', 100)]), isFalse);
      expect(deviatesFromDiet([('A', 100)], [('A', 100.5)]), isTrue);
      expect(deviatesFromDiet([('A', 100)], [('A', 100), ('A', 100)]), isTrue);
    });

    test('medida, autoria e quem edita', () {
      expect(measureText(meals[0].items.single, null), '50 g');
      final withServing = DietItem.fromJson({..._item('x', 'f', 60, 100), 'quantity': 2, 'servingName': 'fatia'});
      expect(measureText(withServing, null), '2 fatia');
      expect(authorship(diet, isOwner: true), 'Criada por você · desde 02/11');
      expect(authorship(diet, isOwner: true, trainerName: 'Rafa'), 'Criada por você · seu personal Rafa também vê');
      final prescribed = _diet(nutritionistId: 'n1', role: 'nutritionist');
      expect(authorship(prescribed, isOwner: true), startsWith('Prescrita por Bia, nutricionista'));
      expect(canEditDiet(diet, canLog: true), isTrue);
      expect(canEditDiet(prescribed, canLog: true), isFalse);
      expect(canEditDiet(prescribed, canLog: false), isTrue);
    });

    test('a dieta vira entrada do editor e da cópia', () {
      final input = editorMeals(diet);
      expect(input.map((m) => m.sortOrder), [1, 2, 3]);
      expect(input[1].items.map((i) => i.foodId), ['f2', 'f3']);
      expect(editorFoodNames(diet), {'f2': 'Alimento f2', 'f3': 'Alimento f3', 'f1': 'Alimento f1'});
      expect(isConflict('A dieta foi alterada'), isTrue);
    });

    test('estado da mesa no formato do clutchMesa.update', () {
      final json = jsonDecode(mesaState(
          meals: mesaMeals(meals, const {}), foods: const {}, active: 'm2', day: false, top: true)) as Map;
      expect(json['active'], 'm2');
      expect(json['cam'], 'top');
      expect(json['view'], 'meal');
      final first = (json['meals'] as List).first as Map;
      expect(first['time'], '07:00');
      expect((first['items'] as List).single, {'key': 'i1', 'fid': 'f1', 'g': 50.0, 'kcal': 180.0});
      expect((json['meals'] as List).last['time'], '');
    });
  });

  group('tela da dieta em 390 px', () {
    setUp(() => mesaViewBuilder = (kind, state, onPick) => SizedBox.expand(key: ValueKey('mesa-$kind')));

    Future<List<http.Request>> pump(WidgetTester tester, http.Response Function(http.Request) handler,
        {String role = 'student', Widget? page}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <http.Request>[];
      final mock = MockClient((r) async {
        calls.add(r);
        return handler(r);
      });
      final base = Uri.parse('http://api.test/');
      final store = MemorySessionStore()
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Maria', role: role));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => Scaffold(body: page ?? const DietPage())),
          ]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    http.Response fail(int code, String error) => http.Response.bytes(
        utf8.encode(jsonEncode({'error': error})), code, headers: {'content-type': 'application/json'});

    testWidgets('aluno vê a dieta, marca a refeição e abre a mesa', (tester) async {
      final calls = await pump(tester, (r) => switch ((r.method, r.url.path)) {
            ('GET', '/api/diets/current') => ok(_dietJson()),
            ('GET', '/api/diets/logs') => ok(const []),
            ('GET', '/api/foods/batch') => ok(const []),
            ('POST', '/api/diets/d1/logs') => ok({'log': {
                'id': 'l', 'dietId': 'd1', 'date': formatDay(DateTime.now()),
                'mealSortOrder': jsonDecode(r.body)['mealSortOrder'], 'mealName': 'X',
                'loggedAt': DateTime.now().toUtc().toIso8601String(), 'deviatesFromDiet': false,
                'calories': 1, 'protein': 1, 'carbohydrates': 1, 'fat': 1, 'fiber': 0, 'items': const [],
              }, 'diet': null}),
            _ => fail(404, 'Não encontrado.'),
          });
      expect(find.text('Minha dieta'), findsOneWidget);
      expect(find.text('HOJE'), findsOneWidget);
      expect(find.text('Outras refeições'), findsOneWidget);
      expect(find.byKey(const ValueKey('mesa-fab')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Marcar como feita'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.where((c) => c.method == 'POST'), hasLength(1));
      expect(find.text('Refeição registrada.'), findsOneWidget);
      expect(find.text('Desfazer'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel(RegExp('Ver a mesa de')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('mesa-sheet')), findsOneWidget);
      await tester.tap(find.text('Dia'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Dia inteiro'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Fechar mesa'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('mesa-fab')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('comi diferente pergunta o que fazer com a dieta', (tester) async {
      await pump(tester, (r) => switch (r.url.path) {
            '/api/diets/current' => ok(_dietJson()),
            '/api/diets/logs' => ok(const []),
            '/api/foods/batch' => ok(const []),
            _ => fail(404, 'Não encontrado.'),
          });
      await tester.ensureVisible(find.text('Comi diferente'));
      await tester.tap(find.text('Comi diferente'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Registrar refeição'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, '999');
      await tester.pump();
      await tester.ensureVisible(find.text('Registrar refeição'));
      await tester.tap(find.text('Registrar refeição'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Manter a dieta'), findsOneWidget);
      expect(find.text('Alterar a dieta'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem dieta o aluno pode criar; abre o DietEditor', (tester) async {
      await pump(tester, (_) => fail(404, 'Dieta não encontrada.'));
      expect(find.text('Nenhuma dieta prescrita'), findsOneWidget);
      await tester.tap(find.text('Criar dieta'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(DietEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nutricionista vê a dieta do paciente com versão, histórico e replicar', (tester) async {
      await pump(
        tester,
        (r) => switch (r.url.path) {
          '/api/diets/current' => ok(_dietJson(nutritionistId: 'n1', role: 'nutritionist')),
          '/api/diets/logs' => ok(const []),
          '/api/foods/batch' => ok(const []),
          '/api/diets/d1/history' => ok({
              'items': [
                {'id': 'r1', 'version': 2, 'authorId': 'n', 'authorName': 'Bia', 'authorRole': 'nutritionist',
                  'createdAt': '2026-11-20T10:00:00Z'},
              ],
              'page': 1, 'pageSize': 20, 'total': 1,
            }),
          _ => fail(404, 'Não encontrado.'),
        },
        role: 'nutritionist',
        page: const DietPage(ownerId: 'p1', scope: DietScope.patient),
      );
      expect(find.text('Dieta do paciente'), findsOneWidget);
      expect(find.text('Marcar como feita'), findsNothing);
      await tester.scrollUntilVisible(find.text('Replicar'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Replicar'), findsOneWidget);
      await tester.tap(find.text('Histórico'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Histórico da dieta'), findsOneWidget);
      expect(find.text('Ver'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
