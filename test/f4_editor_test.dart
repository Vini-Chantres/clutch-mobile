import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/nutrition/nutrition_models.dart';
import 'package:clutch/pages/diet/diet_editor.dart';
import 'package:clutch/pages/diet/diet_templates_page.dart';
import 'package:clutch/pages/diet/template_screens.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

http.Response _fail(int status, String message) => http.Response.bytes(
    utf8.encode(jsonEncode({'error': message})), status,
    headers: {'content-type': 'application/json'});

final _breadJson = {
  'id': 'b', 'version': 1, 'name': 'Pão, de forma, integral', 'calories': 250, 'protein': 10, 'carbohydrates': 50,
  'fat': 4, 'fiber': 7, 'source': 'taco', 'isLiquid': false,
  'servings': [
    {'id': 's', 'name': 'fatia média', 'grams': 30, 'plural': 'fatias médias', 'source': 'ufg'},
  ],
};

Future<void> _pump(WidgetTester tester, Widget child, MockClient mock, {String role = 'nutritionist'}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('http://api.test/');
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: 'eu', email: 'n@n', username: 'Nutri', role: role));
  final auth = AuthState(store);
  await auth.initialize();
  final api = ApiClient(
      baseUrl: base,
      auth: auth,
      authApi: AuthApi(base, mock),
      language: ExerciseLanguage(prefs),
      billing: BillingGate(),
      client: mock);
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.dark),
      routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: child))]),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('SetQuantityText: vírgula, ponto, ½ e meia medida', () {
    expect(parseQuantityText('1,5', serving: true), 1.5);
    expect(parseQuantityText('1.5', serving: true), 1.5);
    expect(parseQuantityText('½', serving: true), 0.5);
    expect(parseQuantityText('1½', serving: true), 1.5);
    expect(parseQuantityText('1,3', serving: true), 1.5);
    expect(parseQuantityText('0,1', serving: true), 0.5);
    expect(parseQuantityText('152,6', serving: false), 153);
    for (final bad in [null, '', 'abc', '0', '-2']) {
      expect(parseQuantityText(bad, serving: false), isNull, reason: '$bad');
    }
  });

  test('modelo vira entrada da dieta só em gramas, na ordem', () {
    final t = DietTemplate('t', 'Base', 3, DateTime(2026), DateTime(2026), const [
      DietTemplateMeal('Jantar', '20:00:00', 1, null, [DietTemplateItem('b', 'Pão', 60)]),
      DietTemplateMeal('Café', '07:00:00', 0, 'obs', [DietTemplateItem('b', 'Pão', 30)]),
    ]);
    final inputs = templateToInputs(t);
    expect(inputs.map((m) => m.name), ['Café', 'Jantar']);
    expect(inputs.first.items.single.toJson(), {'foodId': 'b', 'grams': 30.0, 'quantity': null, 'servingName': null});
    expect(templateToInputs(null), isEmpty);
  });

  test('rota /dietas-padrao registrada', () {
    expect(dietTemplateScreens.keys, ['/dietas-padrao']);
  });

  group('DietEditor (390 px)', () {
    MockClient foods() => MockClient((r) async {
          if (r.url.path == '/api/foods/batch') return _ok([_breadJson]);
          return _fail(404, 'não esperado ${r.url}');
        });

    testWidgets('carrega, soma e salva gramas com a medida', (tester) async {
      List<DietMealInput>? saved;
      await _pump(
        tester,
        SingleChildScrollView(
          child: DietEditor(
            initialMeals: const [
              DietMealInput('Café da manhã', '07:00:00', 0, null,
                  [DietItemInput('b', 60, quantity: 2, servingName: 'fatia média')]),
            ],
            initialFoodNames: const {'b': 'Pão'},
            onSave: (m) => saved = m,
            onCancel: () {},
          ),
        ),
        foods(),
      );
      expect(find.text('Pão, de forma, integral'), findsOneWidget);
      expect(find.textContaining('150kcal', findRichText: true), findsWidgets); // 60 g × 250 kcal/100 g
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('na mesa'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Salvar dieta'));
      await tester.pump();
      final meal = saved!.single;
      expect(meal.sortOrder, 0);
      expect(meal.items.single.grams, 60);
      expect(meal.items.single.quantity, 2);
      expect(meal.items.single.servingName, 'fatia média');
    });

    testWidgets('medida que sumiu do catálogo volta para gramas', (tester) async {
      List<DietMealInput>? saved;
      await _pump(
        tester,
        SingleChildScrollView(
          child: DietEditor(
            initialMeals: const [
              DietMealInput('Almoço', '12:30:00', 0, null, [DietItemInput('b', 90, quantity: 1, servingName: 'concha')]),
            ],
            onSave: (m) => saved = m,
            onCancel: () {},
          ),
        ),
        foods(),
      );
      await tester.tap(find.text('Salvar dieta'));
      await tester.pump();
      final item = saved!.single.items.single;
      expect(item.grams, 90);
      expect(item.servingName, isNull);
      expect(item.quantity, isNull);
    });

    testWidgets('sem refeição válida mostra o erro e não salva', (tester) async {
      var calls = 0;
      await _pump(
        tester,
        SingleChildScrollView(child: DietEditor(onSave: (_) => calls++, onCancel: () {})),
        foods(),
      );
      // Dieta nova começa com uma refeição de nome padrão e as sugestões de nome.
      expect(find.text('Café da manhã'), findsOneWidget);
      await tester.tap(find.text('Salvar dieta'));
      await tester.pump();
      expect(find.text('Cada refeição precisa de nome e ao menos um alimento com quantidade válida.'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('item abre o editor e o + soma meia medida', (tester) async {
      List<DietMealInput>? saved;
      await _pump(
        tester,
        SingleChildScrollView(
          child: DietEditor(
            initialMeals: const [
              DietMealInput('Café', '07:00:00', 0, null, [DietItemInput('b', 30, quantity: 1, servingName: 'fatia média')]),
            ],
            onSave: (m) => saved = m,
            onCancel: () {},
          ),
        ),
        foods(),
      );
      await tester.tap(find.text('Pão, de forma, integral'));
      await tester.pump();
      expect(find.text('MEDIDA'), findsOneWidget);
      await tester.tap(find.text('+'));
      await tester.pump();
      expect(find.textContaining('1½ fatias médias', findRichText: true), findsOneWidget);
      // Trocar para gramas mantém o peso (45 g, múltiplo de 5).
      await tester.tap(find.text('g').last);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Salvar dieta'));
      await tester.tap(find.text('Salvar dieta'));
      await tester.pump();
      expect(saved!.single.items.single.grams, 45);
      expect(saved!.single.items.single.servingName, isNull);
    });
  });

  group('Biblioteca de dietas (390 px)', () {
    final summary = {'id': 't', 'name': 'Hipertrofia', 'version': 2, 'updatedAt': '2026-11-30T12:00:00Z'};
    final template = {
      'id': 't', 'name': 'Hipertrofia', 'version': 2, 'createdAt': '2026-11-01T12:00:00Z',
      'updatedAt': '2026-11-30T12:00:00Z',
      'meals': [
        {'name': 'Café', 'time': '07:00:00', 'sortOrder': 0, 'observations': null,
          'items': [{'foodId': 'b', 'foodName': 'Pão', 'grams': 60}]},
      ],
    };

    testWidgets('nutricionista sem dieta aplica o modelo criando a dieta', (tester) async {
      Map<String, dynamic>? created;
      final mock = MockClient((r) async {
        switch ((r.method, r.url.path)) {
          case ('GET', '/api/diet-templates'):
            return _ok([summary]);
          case ('GET', '/api/diet-templates/t'):
            return _ok(template);
          case ('GET', '/api/diets/current'):
            return _fail(404, 'Dieta não encontrada.');
          case ('POST', '/api/diets'):
            created = jsonDecode(r.body) as Map<String, dynamic>;
            return _ok(null);
        }
        return _fail(404, 'não esperado ${r.url}');
      });
      await _pump(tester, const DietTemplatesPage(), mock);
      expect(find.text('Biblioteca de dietas'), findsOneWidget);
      expect(find.text('Escolha um modelo global para criar ou substituir a sua dieta.'), findsOneWidget);
      expect(find.text('Editar'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Usar modelo'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(created?['ownerId'], 'eu');
      expect((created?['meals'] as List).single['items'], [
        {'foodId': 'b', 'grams': 60, 'quantity': null, 'servingName': null},
      ]);
    });

    testWidgets('admin vê o modelo e abre o editor', (tester) async {
      final mock = MockClient((r) async {
        switch ((r.method, r.url.path)) {
          case ('GET', '/api/diet-templates'):
            return _ok([summary]);
          case ('GET', '/api/diet-templates/t'):
            return _ok(template);
          case ('GET', '/api/foods/batch'):
            return _ok([_breadJson]);
        }
        return _fail(404, 'não esperado ${r.url}');
      });
      await _pump(tester, const DietTemplatesPage(), mock, role: 'admin');
      await tester.tap(find.text('Ver'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Pão 60 g', findRichText: true), findsOneWidget);

      await tester.tap(find.text('Editar'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Salvar modelo'), findsOneWidget);
      expect(find.text('Fechar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
