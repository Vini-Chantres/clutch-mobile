// Portados de ExerciseImportTests.cs e AdminFoodsTests.cs do APP (catálogo do admin).
import 'dart:convert';
import 'dart:typed_data';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/nutrition/nutrition_models.dart';
import 'package:clutch/pages/admin/catalog/admin_exercises_page.dart';
import 'package:clutch/pages/admin/catalog/admin_foods_page.dart';
import 'package:clutch/pages/admin/catalog/catalog_picker.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/buttons.dart';
import 'package:clutch/widgets/form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object? data, [int status = 200]) => http.Response(
  jsonEncode(status < 300 ? {'data': data} : data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<List<http.Request>> _pump(WidgetTester tester, http.Response Function(http.Request) handler, Widget page) async {
  // Alta o bastante para a lista inteira existir: a contagem das linhas é o que se testa.
  tester.view.physicalSize = const Size(390, 16000);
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
    ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Admin', role: 'admin'));
  final auth = AuthState(store);
  await auth.initialize();
  final client = ApiClient(
    baseUrl: base,
    auth: auth,
    authApi: AuthApi(base, mock),
    language: ExerciseLanguage(prefs),
    billing: BillingGate(),
    client: mock,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider.value(value: client),
      ],
      child: MaterialApp.router(
        theme: buildTheme(Brightness.dark),
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(body: page),
            ),
          ],
        ),
      ),
    ),
  );
  await _settle(tester);
  return calls;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _button(String label) => find.widgetWithText(AppButton, label);
Finder _chip(String label) => find.widgetWithText(ChipButton, label);

PickedFile _file(String name, String content) {
  final bytes = Uint8List.fromList(utf8.encode(content));
  return (name: name, size: bytes.length, read: () async => bytes);
}

Map<String, Object?> _ex(String nome, [String? regiao, String? equipamento]) => {
  'id': 'id-$nome',
  'name': nome,
  'muscleGroup': regiao,
  'trackingType': 'weightreps',
  'bodyPart': regiao,
  'equipment': equipamento,
};

List<Map<String, Object?>> _catalogo(int quantos) => [
  for (var i = 1; i <= quantos; i++)
    _ex('Exercicio ${i.toString().padLeft(3, '0')}', 'pernas', i.isEven ? 'barra' : 'halter'),
];

/// Nomes na tela, na ordem.
List<String> _nomes(WidgetTester tester) =>
    tester.widgetList<Text>(find.textContaining(RegExp(r'^Exercicio \d{3}$'))).map((t) => t.data!).toList();

String _plain(WidgetTester tester, Key key) => tester.widget<Text>(find.byKey(key)).textSpan!.toPlainText();

Future<void> _select(WidgetTester tester, Key key, String option) async {
  await tester.tap(find.byKey(key));
  await _settle(tester);
  await tester.tap(find.text(option).last);
  await _settle(tester);
}

void main() {
  group('Exercícios: importação', () {
    late List<http.Request> calls;
    PickedFile? next;
    var result = <String, Object?>{'created': 0, 'skipped': 0, 'issues': [], 'updated': 0};
    String? apiError;

    http.Response handler(http.Request r) {
      if (r.url.path.endsWith('importar/arquivo')) {
        return apiError == null ? _json(result) : _json({'error': apiError}, 400);
      }
      if (r.url.path.endsWith('importar/modelo')) return http.Response.bytes([1, 2, 3], 200);
      return _json(<Object>[]);
    }

    final saved = <String>[];
    Future<void> open(WidgetTester tester) async {
      calls = await _pump(
        tester,
        handler,
        AdminExercisesPage(pick: (_) async => next, save: (_, name, _) async => saved.add(name)),
      );
      await tester.tap(_button('Importar base'));
      await _settle(tester);
    }

    Future<void> send(WidgetTester tester, String name, String content) async {
      next = _file(name, content);
      await tester.tap(_button('Escolher arquivo'));
      await _settle(tester);
    }

    http.Request? importCall() => calls.where((r) => r.url.path.endsWith('importar/arquivo')).firstOrNull;

    setUp(() {
      apiError = null;
      saved.clear();
      result = {'created': 0, 'skipped': 0, 'issues': [], 'updated': 0};
    });

    testWidgets('começa fechada', (tester) async {
      // O modal aberto por padrão tamparia o catálogo toda vez que alguém entra para procurar.
      await _pump(tester, handler, const AdminExercisesPage());
      expect(_button('Escolher arquivo'), findsNothing);
      expect(_button('Importar base'), findsOneWidget);
    });

    testWidgets('o arquivo vai inteiro para a API', (tester) async {
      result = {'created': 2, 'skipped': 0, 'issues': []};
      await open(tester);
      await send(tester, 'base.csv', 'name;body_part\nAgachamento;pernas\n');

      final call = importCall()!;
      expect(call.url.query, 'substituir=false');
      expect(call.body, contains('filename="base.csv"'));
      expect(call.body, contains('Agachamento'));
      expect(find.textContaining('criado(s)'), findsOneWidget);
      // O modal fecha quando dá certo: o resumo fica atrás.
      expect(_button('Escolher arquivo'), findsNothing);
    });

    for (final nome in ['base.json', 'base.txt', 'base.csv', 'base.xlsx']) {
      testWidgets('aceita $nome', (tester) async {
        await open(tester);
        await send(tester, nome, 'conteudo');
        expect(importCall()!.body, contains('filename="$nome"'));
      });
    }

    testWidgets('formato desconhecido nunca chega à API', (tester) async {
      await open(tester);
      await send(tester, 'base.pdf', 'conteudo');
      expect(importCall(), isNull);
      expect(find.textContaining('.pdf'), findsOneWidget);
    });

    testWidgets('arquivo acima do limite é recusado antes do envio', (tester) async {
      await open(tester);
      next = (name: 'base.json', size: 21 * 1024 * 1024, read: () async => Uint8List(0));
      await tester.tap(_button('Escolher arquivo'));
      await _settle(tester);
      expect(importCall(), isNull);
      expect(find.textContaining('O arquivo tem 21 MB; o limite é 20 MB.'), findsOneWidget);
    });

    testWidgets('o erro da API fica dentro do modal', (tester) async {
      apiError = 'Arquivo invalido: virgula sobrando na linha 3.';
      await open(tester);
      await send(tester, 'base.json', '[{');
      expect(find.textContaining('virgula sobrando'), findsOneWidget);
      expect(_button('Escolher arquivo'), findsOneWidget);
    });

    for (final formato in ['json', 'csv', 'xlsx']) {
      testWidgets('o modelo é pedido no formato $formato', (tester) async {
        await open(tester);
        await _select(tester, const ValueKey('formato'), switch (formato) {
          'csv' => 'CSV (.csv)',
          'xlsx' => 'Excel (.xlsx)',
          _ => 'JSON (.json)',
        });
        await tester.tap(_button('Baixar modelo'));
        await _settle(tester);
        final call = calls.where((r) => r.url.path.endsWith('importar/modelo')).single;
        expect(call.url.queryParameters['formato'], formato);
        expect(saved.single, 'modelo-exercicios.$formato');
      });
    }

    testWidgets('o que ficou de fora aparece com a linha', (tester) async {
      result = {
        'created': 1,
        'skipped': 1,
        'issues': [
          {'index': 1, 'name': 'Agachamento', 'reason': 'Ja existe no catalogo.'},
        ],
      };
      await open(tester);
      await send(tester, 'base.json', '[]');
      final linha = tester.widget<Text>(
        find.descendant(of: find.byKey(const ValueKey('issue-1')), matching: find.byType(Text)),
      );
      expect(linha.textSpan!.toPlainText(), allOf(contains('Linha 1'), contains('Agachamento'), contains('Ja existe')));
    });

    testWidgets('o modal mostra o formato esperado', (tester) async {
      await open(tester);
      await tester.tap(find.text('O que vai em cada coluna'));
      await _settle(tester);
      expect(find.textContaining('tracking_type', findRichText: true), findsOneWidget);
      expect(find.textContaining('"name"'), findsOneWidget);
    });
  });

  group('Exercícios: filtro e paginação', () {
    Future<void> pump(WidgetTester tester, List<Map<String, Object?>> itens) =>
        _pump(tester, (_) => _json(itens), const AdminExercisesPage());

    Future<void> buscar(WidgetTester tester, String texto) async {
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('busca')), matching: find.byType(TextField)),
        texto,
      );
      await _settle(tester);
    }

    testWidgets('a busca olha além do nome', (tester) async {
      await pump(tester, [_ex('Rosca direta', 'bracos', 'halter'), _ex('Agachamento', 'pernas', 'barra')]);
      await buscar(tester, 'halter');
      expect(find.text('Rosca direta'), findsOneWidget);
      expect(find.text('Agachamento'), findsNothing);
    });

    testWidgets('todas as palavras precisam casar', (tester) async {
      await pump(tester, [_ex('Rosca direta', 'bracos', 'halter'), _ex('Supino', 'peito', 'halter')]);
      await buscar(tester, 'halter peito');
      expect(find.text('Supino'), findsOneWidget);
      expect(find.text('Rosca direta'), findsNothing);
    });

    testWidgets('o filtro de equipamento usa o que o catálogo tem', (tester) async {
      await pump(tester, [_ex('Rosca direta', 'bracos', 'halter'), _ex('Agachamento', 'pernas', 'barra')]);
      final select = tester
          .widgetList<AppSelect<String>>(find.byType(AppSelect<String>))
          .singleWhere((w) => w.label == 'Equipamento');
      expect(select.options.map((o) => o.$2), ['Todos', 'barra', 'halter']);
    });

    testWidgets('uma página por vez, 50 por padrão', (tester) async {
      await pump(tester, _catalogo(60));
      expect(_nomes(tester), hasLength(50));
      expect(_nomes(tester).first, 'Exercicio 001');
      expect(_plain(tester, const ValueKey('roster-count')).replaceAll(' ', ''), contains('1–50'));
    });

    testWidgets('a próxima continua de onde a anterior parou, e a última tem o resto', (tester) async {
      await pump(tester, _catalogo(60));
      await tester.tap(_chip('Próxima'));
      await _settle(tester);
      expect(_nomes(tester).first, 'Exercicio 051');
      expect(_nomes(tester), hasLength(10));
      expect(_plain(tester, const ValueKey('paginacao-posicao')), startsWith('2'));
      expect(tester.widget<ChipButton>(_chip('Próxima')).onPressed, isNull);
      expect(_plain(tester, const ValueKey('roster-count')).replaceAll(' ', ''), contains('51–60'));
    });

    testWidgets('o tamanho da página é escolha de quem lê', (tester) async {
      await pump(tester, _catalogo(60));
      await _select(tester, const ValueKey('page-size'), '100');
      expect(_nomes(tester), hasLength(60));
    });

    testWidgets('"Todos" tira o paginador', (tester) async {
      await pump(tester, _catalogo(60));
      await _select(tester, const ValueKey('page-size'), 'Todos');
      expect(_nomes(tester), hasLength(60));
      expect(find.byKey(const ValueKey('paginacao-navegacao')), findsNothing);
    });

    testWidgets('trocar o tamanho volta ao começo', (tester) async {
      await pump(tester, _catalogo(300));
      await tester.tap(_chip('Próxima'));
      await _settle(tester);
      await tester.tap(_chip('Próxima'));
      await _settle(tester);
      await _select(tester, const ValueKey('page-size'), '100');
      expect(_nomes(tester).first, 'Exercicio 001');
    });

    testWidgets('filtrar volta à primeira página', (tester) async {
      await pump(tester, _catalogo(300));
      await tester.tap(_chip('Próxima'));
      await _settle(tester);
      await tester.tap(_chip('Próxima'));
      await _settle(tester);
      await buscar(tester, 'halter');
      expect(_nomes(tester).first, 'Exercicio 001');
      expect(_plain(tester, const ValueKey('paginacao-posicao')), startsWith('1'));
    });

    testWidgets('o paginador some quando tudo cabe; o tamanho fica', (tester) async {
      await pump(tester, _catalogo(10));
      expect(find.byKey(const ValueKey('paginacao-navegacao')), findsNothing);
      expect(find.byKey(const ValueKey('page-size')), findsOneWidget);
    });

    testWidgets('filtro que não acha nada não diz que o catálogo está vazio', (tester) async {
      await pump(tester, [_ex('Agachamento', 'pernas', 'barra')]);
      await buscar(tester, 'natacao');
      expect(find.text('Nada encontrado'), findsOneWidget);
      expect(find.text('Nenhum exercício'), findsNothing);
    });

    testWidgets('novo exercício sem nome não vai para a API', (tester) async {
      final calls = await _pump(tester, (_) => _json(<Object>[]), const AdminExercisesPage());
      await tester.tap(_button('Novo exercício'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(_button('Salvar'));
      await _settle(tester);
      expect(find.text('Informe o nome.'), findsOneWidget);
      expect(find.text('Informe a parte do corpo.'), findsOneWidget);
      expect(find.text('Informe o equipamento.'), findsOneWidget);
      expect(calls.where((r) => r.method == 'POST'), isEmpty);
    });

    Finder campo(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
      matching: find.byType(TextField),
    );

    testWidgets('novo exercício manda parte do corpo e equipamento', (tester) async {
      final calls = await _pump(
        tester,
        (r) => r.method == 'POST' ? _json(_ex('Remada', 'costas', 'barra')) : _json([_ex('Supino', 'peito', 'halter')]),
        const AdminExercisesPage(),
      );
      await tester.tap(_button('Novo exercício'));
      await _settle(tester);
      await tester.enterText(campo('Nome'), 'Remada');
      await tester.enterText(campo('Parte do corpo'), ' costas ');
      await tester.enterText(campo('Equipamento'), 'barra');
      await _settle(tester);
      await tester.tap(_button('Salvar'));
      await _settle(tester);
      final body = jsonDecode(calls.singleWhere((r) => r.method == 'POST').body) as Map;
      expect(body['bodyPart'], 'costas');
      expect(body['equipment'], 'barra');
      expect(tester.takeException(), isNull);
    });

    testWidgets('editar vem preenchido e aceita a sugestão do catálogo', (tester) async {
      final calls = await _pump(
        tester,
        (r) => r.method == 'PUT'
            ? _json(_ex('Agachamento', 'pernas', 'halter'))
            : _json([_ex('Agachamento', 'pernas', 'barra'), _ex('Supino', 'peito', 'halter')]),
        const AdminExercisesPage(),
      );
      await tester.tap(_chip('Editar').first);
      await _settle(tester);
      expect(tester.widget<TextField>(campo('Parte do corpo')).controller!.text, 'pernas');
      expect(tester.widget<TextField>(campo('Equipamento')).controller!.text, 'barra');
      await tester.enterText(campo('Equipamento'), 'hal');
      await _settle(tester);
      await tester.tap(find.widgetWithText(ListTile, 'halter'));
      await _settle(tester);
      await tester.tap(_button('Salvar'));
      await _settle(tester);
      final body = jsonDecode(calls.singleWhere((r) => r.method == 'PUT').body) as Map;
      expect(body['bodyPart'], 'pernas');
      expect(body['equipment'], 'halter');
      expect(tester.takeException(), isNull);
    });
  });

  group('Alimentos', () {
    Map<String, Object?> food(int i) => {
      'name': 'Alimento $i',
      'calories': 100,
      'protein': 1,
      'carbohydrates': 1,
      'fat': 1,
      'fiber': 0,
      'source': 'taco',
      'externalId': 'taco-${i.toString().padLeft(3, '0')}',
      'servings': [],
      'group': 'Frutas e derivados',
    };

    http.Response handler(http.Request r) {
      if (r.url.path.endsWith('api/foods/import')) {
        final foods = (jsonDecode(r.body) as Map)['foods'] as List;
        return _json({'created': foods.length, 'updated': 0, 'unchanged': 0, 'failures': []});
      }
      return _json({'items': [], 'page': 1, 'pageSize': 50, 'total': 0});
    }

    testWidgets('importa em lotes e soma o resultado', (tester) async {
      final file = _file(
        'taco.json',
        jsonEncode({
          'foods': [for (var i = 1; i <= 250; i++) food(i)],
        }),
      );
      final calls = await _pump(tester, handler, AdminFoodsPage(pick: (_) async => file));
      await tester.tap(_button('Importar arquivo'));
      await _settle(tester);

      expect(find.textContaining('250 criados'), findsOneWidget);
      final batches = [
        for (final r in calls.where((r) => r.url.path.endsWith('api/foods/import')))
          ((jsonDecode(r.body) as Map)['foods'] as List).cast<Map>(),
      ];
      expect(batches.map((b) => b.length), [100, 100, 50]);
      // Sem o grupo, a importação apagaria a ordem das sugestões de troca.
      expect(batches.expand((b) => b).every((f) => f['group'] == 'Frutas e derivados'), isTrue);
    });

    testWidgets('arquivo inválido mostra o formato esperado', (tester) async {
      await _pump(tester, handler, AdminFoodsPage(pick: (_) async => _file('x.json', 'não é json')));
      await tester.tap(_button('Importar arquivo'));
      await _settle(tester);
      expect(find.textContaining('"foods"'), findsOneWidget);
    });

    testWidgets('editar manda a versão, a origem e as medidas', (tester) async {
      final calls = await _pump(tester, (r) {
        if (r.method == 'PUT') return _json({...food(1), 'id': 'f1', 'version': 4, 'servings': []});
        return _json({
          'items': [
            {
              ...food(1),
              'id': 'f1',
              'version': 3,
              'servings': [
                {'id': 's1', 'name': 'colher de sopa', 'grams': 25},
              ],
            },
          ],
          'page': 1,
          'pageSize': 50,
          'total': 1,
        });
      }, const AdminFoodsPage());
      expect(find.text('TACO'), findsOneWidget);
      await tester.tap(_chip('Editar'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(_button('Salvar'));
      await _settle(tester);
      final put = calls.singleWhere((r) => r.method == 'PUT');
      final body = jsonDecode(put.body) as Map;
      expect(put.url.path, endsWith('api/foods/f1'));
      expect(body['expectedVersion'], 3);
      expect(body['externalId'], 'taco-001');
      expect(body['servings'], [
        {'name': 'colher de sopa', 'grams': 25},
      ]);
      expect(find.text('Alimento 1 salvo.'), findsOneWidget);
    });

    test('falha da importação vem com o item em texto', () {
      final r = FoodImportResult.fromJson({
        'created': 0,
        'updated': 0,
        'unchanged': 0,
        'failures': [
          {'item': 'taco-001', 'error': 'Nome vazio.'},
        ],
      });
      expect(r.failures.single.item, 'taco-001');
    });

    test('sinônimos chegam como lista', () {
      final f = Food.fromJson({
        'id': '1',
        'version': 1,
        'name': 'Arroz',
        'calories': 128,
        'protein': 2.5,
        'carbohydrates': 28,
        'fat': 0.2,
        'fiber': 1.6,
        'servings': [],
        'synonyms': ['arroz branco'],
      });
      expect(f.synonyms, ['arroz branco']);
    });

    test('lê { "foods": [...] } e recusa o resto', () {
      expect(parseFoodImportFile('{"Foods":[{"name":"A"}]}'), hasLength(1));
      expect(parseFoodImportFile('{"foods":[]}'), isEmpty);
      expect(parseFoodImportFile('[]'), isNull);
      expect(parseFoodImportFile('{"foods":[1]}'), isNull);
      expect(parseFoodImportFile('x'), isNull);
    });
  });
}
