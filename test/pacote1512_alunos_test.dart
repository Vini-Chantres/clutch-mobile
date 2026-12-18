import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/links/former_clients_drawer.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/side_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

Future<void> _pump(WidgetTester tester, MockClient mock, Widget Function(BuildContext) home) async {
  tester.view.physicalSize = const Size(390 * 3, 1600 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('http://api.test/');
  final auth = AuthState(MemorySessionStore());
  final api = ApiClient(
      baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs), billing: BillingGate(), client: mock);
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    child: MaterialApp(theme: buildTheme(Brightness.dark), home: Scaffold(body: Builder(builder: home))),
  ));
}

void main() {
  testWidgets('ex-alunos: total, últimos 90 dias, quem encerrou e contatos', (tester) async {
    late Uri seen;
    final now = DateTime.now().toUtc();
    final mock = MockClient((req) async {
      seen = req.url;
      return _ok([
        {
          'id': '1',
          'name': 'Ana',
          'email': 'ana@x.com',
          'whatsapp': '5511988887777',
          'linkedSince': now.subtract(const Duration(days: 200)).toIso8601String(),
          'endedAt': now.subtract(const Duration(days: 10)).toIso8601String(),
          'endedByClient': true,
        },
        {
          'id': '2',
          'name': 'Bruno',
          'email': 'bruno@x.com',
          'whatsapp': null,
          'linkedSince': now.subtract(const Duration(days: 400)).toIso8601String(),
          'endedAt': now.subtract(const Duration(days: 120)).toIso8601String(),
          'endedByClient': false,
        },
      ]);
    });
    await _pump(tester, mock, (_) => const SingleChildScrollView(child: FormerClientsList()));
    await tester.pumpAndSettle();

    expect(seen.path, '/api/trainer/former-students');
    expect(find.textContaining('no total', findRichText: true), findsOneWidget);
    expect(find.text('2 no total · 1 nos últimos 90 dias', findRichText: true), findsOneWidget);
    expect(find.textContaining('o aluno encerrou', findRichText: true), findsOneWidget);
    expect(find.textContaining('você encerrou', findRichText: true), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget); // só quem tem número
    expect(find.text('E-mail'), findsNWidgets(2));
  });

  testWidgets('reativar ex-aluno envia o convite e marca como enviado', (tester) async {
    final now = DateTime.now().toUtc();
    final posts = <String>[];
    await _pump(tester, MockClient((req) async {
      if (req.method == 'POST') {
        posts.add(req.url.path);
        return http.Response('', 204);
      }
      return _ok([
        {
          'id': 'a1',
          'name': 'Ana',
          'email': 'ana@x.com',
          'linkedSince': now.subtract(const Duration(days: 200)).toIso8601String(),
          'endedAt': now.subtract(const Duration(days: 10)).toIso8601String(),
          'endedByClient': true,
        },
      ]);
    }), (_) => const SingleChildScrollView(child: FormerClientsList()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reativar'));
    await tester.pumpAndSettle();

    expect(posts, ['/api/trainer/former-students/a1/reactivate']);
    expect(find.text('Convite enviado'), findsOneWidget);
    expect(find.text('Reativar'), findsNothing);
  });

  testWidgets('ex-pacientes: rota do nutricionista e vazio', (tester) async {
    late Uri seen;
    await _pump(tester, MockClient((req) async {
      seen = req.url;
      return _ok([]);
    }), (_) => const FormerClientsList(nutritionist: true));
    await tester.pumpAndSettle();

    expect(seen.path, '/api/nutritionist-patient-links/patients/former');
    expect(find.text('Nenhum paciente saiu até agora.'), findsOneWidget);
  });

  testWidgets('gaveta expansível vai à tela inteira e volta', (tester) async {
    await _pump(tester, MockClient((_) async => _ok(null)), (context) => Center(
          child: TextButton(
            onPressed: () => showSideDrawer<void>(context,
                title: 'Ficha', expandable: true, builder: (_) => const Text('conteúdo')),
            child: const Text('abrir'),
          ),
        ));
    // Celular: a gaveta já ocupa a largura toda; num tablet o expandir faz diferença.
    tester.view.physicalSize = const Size(1000 * 3, 1600 * 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    double drawerWidth() => tester.getSize(find.ancestor(of: find.text('Ficha'), matching: find.byType(AnimatedContainer)).first).width;
    expect(drawerWidth(), 560);
    await tester.tap(find.bySemanticsLabel('Expandir para a tela inteira'));
    await tester.pumpAndSettle();
    expect(drawerWidth(), 1000);
    await tester.tap(find.bySemanticsLabel('Voltar ao tamanho da gaveta'));
    await tester.pumpAndSettle();
    expect(drawerWidth(), 560);
  });

  testWidgets('gaveta comum não tem o expandir', (tester) async {
    await _pump(tester, MockClient((_) async => _ok(null)), (context) => Center(
          child: TextButton(
            onPressed: () => showSideDrawer<void>(context, title: 'Ficha', builder: (_) => const Text('conteúdo')),
            child: const Text('abrir'),
          ),
        ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Expandir para a tela inteira'), findsNothing);
    expect(find.bySemanticsLabel('Fechar'), findsWidgets);
  });

  testWidgets('gaveta fecha quando um botão dela troca de página', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showSideDrawer<void>(context,
                  title: 'Ficha',
                  builder: (sheet) =>
                      TextButton(onPressed: () => sheet.go('/temporada'), child: const Text('Temporada'))),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
      GoRoute(path: '/temporada', builder: (_, _) => const Scaffold(body: Text('página da temporada'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(theme: buildTheme(Brightness.dark), routerConfig: router));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Temporada'));
    await tester.pumpAndSettle();
    expect(find.text('Ficha'), findsNothing, reason: 'a gaveta não fica por cima da página nova');
    expect(find.text('página da temporada'), findsOneWidget);
  });
}
