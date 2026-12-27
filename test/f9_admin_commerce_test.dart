import 'dart:convert';
import 'dart:typed_data';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/coupon_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/admin/commerce/admin_plans_page.dart';
import 'package:clutch/pages/admin/commerce/commerce_widgets.dart';
import 'package:clutch/pages/admin/commerce/coupons_page.dart';
import 'package:clutch/pages/admin/commerce/playlist_page.dart';
import 'package:clutch/pages/admin/commerce/stores_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

Map<String, Object?> _profissional({String code = 'professional-10', String name = 'Profissional'}) => {
      'code': code, 'audience': 'professional', 'name': name, 'description': 'Até 10 alunos.',
      'monthlyPriceCents': 4990, 'annualPriceCents': 50898, 'isFree': false, 'maxClients': 10, 'maxWorkoutRoutines': null, 'maxDiets': null,
      'includesAiWorkout': false, 'includesAiDiet': false, 'trialDays': 7, 'active': true, 'subscribers': 3,
      'prices': [
        {'cycle': 'monthly', 'months': 1, 'discountPercent': 0, 'totalPriceCents': 4990},
        {'cycle': 'annual', 'months': 12, 'discountPercent': 15, 'totalPriceCents': 50898},
      ],
    };

Map<String, Object?> _store(String id, String name, {int coupons = 0}) =>
    {'id': id, 'name': name, 'active': true, 'logoUrl': null, 'couponCount': coupons};

Map<String, Object?> _coupon(String id, String title, {String? from, String? to, bool visible = true}) => {
      'id': id, 'storeId': 's1', 'storeName': 'Loja A', 'title': title, 'description': null, 'code': 'CLUTCH20',
      'destinationUrl': null, 'imageUrl': null, 'validFrom': from, 'expiresAt': to, 'published': true,
      'sortOrder': 0, 'rules': null, 'visible': visible,
    };

Future<List<http.BaseRequest>> pump(WidgetTester tester, Widget page, Future<http.Response> Function(http.BaseRequest) handler) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final calls = <http.BaseRequest>[];
  final mock = MockClient.streaming((r, body) async {
    final bytes = await body.toBytes();
    calls.add(r is http.Request ? (http.Request(r.method, r.url)..bodyBytes = bytes) : r);
    final res = await handler(r);
    return http.StreamedResponse(Stream.value(res.bodyBytes), res.statusCode, headers: res.headers);
  });
  final base = Uri.parse('http://api.test/');
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Admin', role: 'admin'));
  final auth = AuthState(store);
  await auth.initialize();
  final api = ApiClient(
      baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
      billing: BillingGate(), client: mock);
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.dark),
      routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: page))]),
    ),
  ));
  await settle(tester);
  return calls;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Map<String, dynamic> bodyOf(http.BaseRequest r) => jsonDecode((r as http.Request).body) as Map<String, dynamic>;

Future<void> tap(WidgetTester tester, Finder f) async {
  // O foco do campo digitado rola a lista com animação: espera parar antes de mirar.
  await settle(tester);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

void main() {
  group('regras', () {
    test('reais viram centavos; negativo vira 0', () {
      expect(reaisToCents(69.9), 6990);
      expect(reaisToCents(0.015), 2);
      expect(reaisToCents(-3), 0);
    });

    test('vigência mostra o último dia que vale; o pedido manda o fim do dia', () {
      final c = Coupon.fromJson(_coupon('c', 'X', from: '2026-07-01T00:00:00-03:00', to: '2026-08-01T00:00:00-03:00'));
      expect(couponWindow(c), '01/07/26 → 31/07/26');
      expect(couponWindow(Coupon.fromJson(_coupon('c', 'X'))), '— → —');
      final body = SaveCouponRequest(storeId: 's', title: 't', expiresOn: DateTime(2026, 7, 31)).toJson();
      expect((body['expiresAt'] as String).startsWith('2026-08-01T00:00:00'), isTrue);
      expect(body['validFrom'], isNull);
    });
  });

  group('telas em 390 px', () {
    // Do AdminBillingAndUsersTests do APP.
    testWidgets('planos mostram preço por ciclo e quem assina', (tester) async {
      await pump(tester, const AdminPlansPage(), (r) async => ok([_profissional()]));
      expect(tester.takeException(), isNull);
      for (final t in ['Profissional', 'professional-10', '49,90', '508,98', '· Até 10 alunos ou pacientes',
        '· 7 dias de teste no cartão']) {
        expect(find.textContaining(t), findsWidgets, reason: t);
      }
      expect(find.textContaining('assinaturas em vigor'), findsOneWidget);
    });

    testWidgets('plano novo manda o preço em centavos e avisa quando o gateway falhou', (tester) async {
      final calls = await pump(tester, const AdminPlansPage(), (r) async => switch (r.method) {
            'POST' => ok({
                'plan': _profissional(code: 'professional-20', name: 'Profissional 20'),
                'productSync': null,
                'productSyncError': 'Pagamentos indisponíveis.',
              }),
            _ => ok([_profissional()]),
          });
      await tap(tester, find.text('Novo plano'));
      Finder field(String label) =>
          find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first, matching: find.byType(TextField));
      await tester.enterText(field('Código'), 'professional-20');
      await tester.enterText(field('Nome'), 'Profissional 20');
      await tester.enterText(field('Preço mensal (R\$)'), '69,9');
      await tester.pump(); // com preço, o anual destrava
      await tester.enterText(field('Preço anual (R\$)'), '699');
      await tester.enterText(field('Máximo de alunos ou pacientes'), '20');
      await tester.enterText(field('Dias de teste no cartão'), '7');
      await tap(tester, find.text('Salvar'));

      final sent = bodyOf(calls.singleWhere((r) => r.method == 'POST'));
      expect(sent['code'], 'professional-20');
      expect(sent['monthlyPriceCents'], 6990);
      expect(sent['annualPriceCents'], 69900);
      expect(sent['maxClients'], 20);
      expect(sent['trialDays'], 7);
      expect(sent['maxDiets'], isNull);
      expect(find.text('Salvar'), findsNothing, reason: 'a gaveta fecha');
      expect(find.textContaining('Sincronizar produtos do pagamento".'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cupons: sem loja não deixa criar; com loja cria e manda a vigência', (tester) async {
      var stores = <Object?>[];
      await pump(tester, const CouponsPage(), (r) async => switch ((r.method, r.url.path)) {
            ('GET', '/api/admin/stores') => ok(stores),
            ('GET', '/api/admin/coupons') => ok([]),
            ('POST', '/api/admin/coupons') => ok(_coupon('c9', 'Novo')),
            _ => http.Response('', 404),
          });
      expect(find.text('Nenhuma loja cadastrada'), findsOneWidget);
      expect(tester.takeException(), isNull);

      stores = [_store('s1', 'Loja A')];
      final calls = await pump(tester, CouponsPage(key: UniqueKey()), (r) async => switch ((r.method, r.url.path)) {
            ('GET', '/api/admin/stores') => ok(stores),
            ('GET', '/api/admin/coupons') => ok([_coupon('c1', 'Dez por cento', from: '2026-07-01T00:00:00-03:00')]),
            ('POST', '/api/admin/coupons') => ok(_coupon('c9', 'Novo')),
            _ => http.Response('', 404),
          });
      expect(find.textContaining('01/07/26 → —'), findsOneWidget);
      await tap(tester, find.text('Novo cupom'));
      await tap(tester, find.text('Salvar'));
      expect(find.text('Informe o título.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Novo');
      await tap(tester, find.text('Salvar'));
      final sent = bodyOf(calls.singleWhere((r) => r.method == 'POST'));
      expect(sent['storeId'], 's1');
      expect(sent['title'], 'Novo');
      expect(sent['published'], true);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lojas: valida o nome, cria e envia o logo em multipart', (tester) async {
      final calls = await pump(
        tester,
        StoresPage(pickImage: () async => (bytes: Uint8List.fromList([1, 2, 3]), contentType: 'image/png', fileName: 'l.png')),
        (r) async => switch ((r.method, r.url.path)) {
          ('GET', '/api/admin/stores') => ok([_store('s1', 'Loja A', coupons: 2)]),
          ('POST', '/api/admin/stores') => ok(_store('s2', 'Loja B')),
          ('POST', '/api/admin/stores/s1/logo') => ok(_store('s1', 'Loja A')),
          _ => http.Response('', 404),
        },
      );
      expect(find.text('Loja A'), findsOneWidget);
      await tap(tester, find.text('Nova loja'));
      await tap(tester, find.text('Salvar'));
      expect(find.text('Informe o nome da loja.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Loja B');
      await tap(tester, find.text('Salvar'));
      expect(bodyOf(calls.singleWhere((r) => r.url.path == '/api/admin/stores' && r.method == 'POST')),
          {'name': 'Loja B', 'active': true});

      await tap(tester, find.text('Logo'));
      final upload = calls.singleWhere((r) => r.url.path.endsWith('/logo'));
      expect(upload, isA<http.MultipartRequest>());
      expect((upload as http.MultipartRequest).files.single.field, 'file');
      expect(tester.takeException(), isNull);
    });

    testWidgets('playlist mostra o ID recortado pela API e o link para conferir', (tester) async {
      final calls = await pump(tester, const PlaylistAdminPage(), (r) async => switch (r.method) {
            'PUT' => ok({'playlistId': '37i9dQZF1DX76Wlfdnj7AP'}),
            _ => ok({'playlistId': null}),
          });
      expect(find.text('Abrir no Spotify'), findsNothing);
      await tester.enterText(find.byType(TextField), 'https://open.spotify.com/playlist/37i9dQZF1DX76Wlfdnj7AP?si=x');
      await tap(tester, find.text('Salvar'));
      expect(bodyOf(calls.singleWhere((r) => r.method == 'PUT'))['playlistId'], startsWith('https://'));
      expect(find.text('37i9dQZF1DX76Wlfdnj7AP'), findsOneWidget);
      expect(find.text('Playlist salva.'), findsOneWidget);
      expect(find.text('Abrir no Spotify'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('limite de envio é 10 MB', () => expect(kMaxUploadBytes, 10 * 1024 * 1024));
}
