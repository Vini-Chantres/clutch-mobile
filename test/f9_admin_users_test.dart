// Portados de AdminBillingAndUsersTests.cs (contas e retroativa) e ProfessionalReviewPagesTests.cs
// (moderação) do APP.
import 'dart:convert';

import 'package:clutch/api/admin_users_api.dart';
import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/assessment_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/admin/users/admin_user_detail_page.dart';
import 'package:clutch/pages/admin/users/admin_users_page.dart';
import 'package:clutch/pages/admin/users/review_moderation_page.dart';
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

http.Response _fail(String message) => http.Response.bytes(
    utf8.encode(jsonEncode({'error': message, 'errors': [message]})), 409,
    headers: {'content-type': 'application/json'});

Map<String, Object?> _user(String id, String email, String name, String role,
        {bool verified = true, bool active = true}) =>
    {
      'id': id,
      'email': email,
      'username': name,
      'role': role,
      'emailVerified': verified,
      'isActive': active,
      'createdAt': '2026-01-10T12:00:00Z',
    };

/// Faz o que a API faz: filtra, conta e corta a página.
http.Response _listUsers(http.Request r, List<Map<String, Object?>> users) {
  final q = r.url.queryParametersAll;
  final roles = q['role'] ?? const [];
  final search = (r.url.queryParameters['search'] ?? '').toLowerCase();
  bool? yn(String k) => r.url.queryParameters[k] == null ? null : r.url.queryParameters[k] == 'true';
  final active = yn('active'), verified = yn('verified');
  final page = int.parse(r.url.queryParameters['page']!), size = int.parse(r.url.queryParameters['pageSize']!);
  final found = users
      .where((u) =>
          (roles.isEmpty || roles.contains(u['role'])) &&
          (search.isEmpty ||
              (u['username'] as String).toLowerCase().contains(search) ||
              (u['email'] as String).toLowerCase().contains(search)) &&
          (active == null || u['isActive'] == active) &&
          (verified == null || u['emailVerified'] == verified))
      .toList();
  return _ok({'items': found.skip((page - 1) * size).take(size).toList(), 'page': page, 'pageSize': size, 'total': found.length});
}

Future<(List<http.Request>, GoRouter)> _pump(WidgetTester tester, Widget page, http.Response Function(http.Request) handler,
    {double height = 4000}) async {
  tester.view.physicalSize = Size(390, height);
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
  final api = ApiClient(
      baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
      billing: BillingGate(), client: mock);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)),
    GoRoute(path: '/alunos/:id/avaliacao/presencial', builder: (_, _) => const Scaffold(body: Text('ROTA presencial'))),
  ]);
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    child: MaterialApp.router(theme: buildTheme(Brightness.dark), routerConfig: router),
  ));
  await _settle(tester);
  return (calls, router);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Abre o `AppSelect` que mostra [current] e escolhe [option].
Future<void> _choose(WidgetTester tester, String current, String option) async {
  await tester.tap(find.text(current).first);
  await _settle(tester);
  await tester.tap(find.text(option).last);
  await _settle(tester);
}

Finder _cards() => find.textContaining('@clutch.app.br');

void main() {
  test('query das contas: um role por papel e sim/não como true/false', () {
    expect(
        adminUsersQuery(const AdminUserFilter(search: ' ana ', roles: ['admin', 'student'], active: false, access: true), 2, 50),
        'api/admin/users?page=2&pageSize=50&search=ana&role=admin&role=student&active=false&access=true');
    expect(retroactiveAssessedAt(DateTime(2025, 3, 10)), '2025-03-10T12:00:00-03:00');
    expect(retroactiveRoute('a1', const RetroactiveDraft('d1', 'autoavaliacao', 'student')),
        '/autoavaliacao?retroativa=d1&aluno=a1');
    expect(retroactiveRoute('a1', const RetroactiveDraft('d1', 'presencial', 'nutritionist')),
        '/pacientes/a1/avaliacao/presencial?retroativa=d1');
  });

  testWidgets('contas filtram por texto e situação e abrem os formulários em modal', (tester) async {
    final users = [
      _user('u1', 'ana@clutch.app.br', 'Ana Souza', 'student'),
      _user('u2', 'bruno@clutch.app.br', 'Bruno Lima', 'personal', verified: false),
      _user('u3', 'carla@clutch.app.br', 'Carla Dias', 'student', active: false),
      _user('u4', 'gestor@clutch.app.br', 'Gestor Oculto', 'manager'),
    ];
    final (calls, _) = await _pump(
        tester,
        const AdminUsersPage(debounce: Duration(milliseconds: 50)),
        (r) => r.url.path == '/api/admin/billing/lifetime'
            ? _ok({'grants': [], 'plans': []})
            : r.url.path == '/api/admin/users'
                ? _listUsers(r, users)
                : http.Response('', 404));
    List<http.Request> lists() => calls.where((c) => c.url.path == '/api/admin/users').toList();

    expect(find.text('Sincronizar'), findsNothing);
    expect(_cards(), findsNWidgets(3), reason: 'gestor segue fora: "todos" pede os quatro papéis');
    expect(lists().last.url.queryParametersAll['role'], ['admin', 'personal', 'nutritionist', 'student']);

    await tester.enterText(find.byType(TextField).first, 'bruno');
    await _settle(tester);
    expect(_cards(), findsOneWidget);
    expect(find.text('Bruno Lima'), findsOneWidget);
    expect(lists().last.url.queryParameters['search'], 'bruno');

    await tester.enterText(find.byType(TextField).first, '');
    await _settle(tester);
    expect(_cards(), findsNWidgets(3));

    await _choose(tester, 'Ativas e inativas', 'Só inativas');
    expect(_cards(), findsOneWidget);
    expect(find.text('Carla Dias'), findsOneWidget);
    expect(lists().last.url.queryParameters['active'], 'false');

    await _choose(tester, 'Só inativas', 'Ativas e inativas');
    await _choose(tester, 'E-mail verificado ou não', 'E-mail não verificado');
    expect(find.text('Bruno Lima'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('users-count'))).textSpan!.toPlainText(), '1 conta');

    await tester.tap(find.text('Senha'));
    await _settle(tester);
    expect(find.text('Redefinir senha — Bruno Lima'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await _settle(tester);
    expect(find.text('Redefinir senha — Bruno Lima'), findsNothing);

    await _choose(tester, 'E-mail não verificado', 'E-mail verificado ou não');
    await _choose(tester, 'Com ou sem acesso liberado', 'Com acesso liberado');
    expect(lists().last.url.queryParameters['access'], 'true');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin torna Embaixador sem dias e confirma antes de passar para o gratuito', (tester) async {
    final (calls, _) = await _pump(tester, const AdminUsersPage(), (r) {
      if (r.url.path == '/api/admin/billing/lifetime') {
        return _ok({
          'grants': [],
          'plans': [
            {'role': 'personal', 'code': 'ambassador', 'name': 'Embaixador', 'needsDays': false},
            {'role': 'personal', 'code': 'professional-base', 'name': 'Base', 'needsDays': false},
            {'role': 'personal', 'code': 'professional-unlimited', 'name': 'Pódio', 'needsDays': true},
          ],
        });
      }
      if (r.url.path == '/api/admin/billing/users/u2/subscription') {
        return _ok({'planCode': 'professional-base', 'planName': 'Base', 'hasAccess': true});
      }
      if (r.method == 'PUT') {
        return _ok({
          'userId': 'u2', 'planCode': 'ambassador', 'planName': 'Embaixador',
          'grantedAt': '2026-12-27T00:00:00Z', 'endsAt': null,
        });
      }
      return _listUsers(r, [_user('u2', 'bia@clutch.app.br', 'Bia Personal', 'personal')]);
    });
    List<http.Request> puts() => calls.where((c) => c.method == 'PUT').toList();

    await tester.tap(find.text('Plano'));
    await _settle(tester);
    expect(find.textContaining('Hoje: Base', findRichText: true), findsOneWidget);
    expect(find.text('Dias grátis'), findsOneWidget);
    await _choose(tester, 'Pódio', 'Embaixador');
    expect(find.text('Dias grátis'), findsNothing, reason: 'Embaixador não tem prazo');
    await tester.tap(find.text('Trocar plano'));
    await _settle(tester);
    expect(jsonDecode(puts().single.body), {'planCode': 'ambassador', 'days': null});

    await tester.tap(find.text('Plano'));
    await _settle(tester);
    await _choose(tester, 'Pódio', 'Base');
    await tester.tap(find.text('Trocar plano'));
    await _settle(tester);
    expect(puts(), hasLength(1), reason: 'passar para o gratuito pede confirmação antes');
    expect(find.text('Passar para o gratuito'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contas são paginadas pela API', (tester) async {
    final users = [
      for (var i = 1; i <= 120; i++)
        _user('u$i', 'c${i.toString().padLeft(3, '0')}@clutch.app.br', 'Conta ${i.toString().padLeft(3, '0')}', 'student')
    ];
    final (calls, _) = await _pump(
        tester,
        const AdminUsersPage(),
        (r) => r.url.path == '/api/admin/billing/lifetime'
            ? _ok({'grants': [], 'plans': []})
            : _listUsers(r, users),
        height: 20000);
    List<http.Request> lists() => calls.where((c) => c.url.path == '/api/admin/users').toList();

    expect(_cards(), findsNWidgets(50));
    expect(tester.widget<Text>(find.byKey(const Key('users-count'))).textSpan!.toPlainText(), '120 contas');
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tap(find.text('Próximos →'));
    await _settle(tester);
    expect(lists().last.url.queryParameters['page'], '2');
    expect(find.text('Conta 051'), findsOneWidget);

    await _choose(tester, 'Todos os papéis', 'Aluno');
    expect(lists().last.url.queryParameters['page'], '1', reason: 'trocar o filtro volta à primeira página');
  });

  testWidgets('retroativa abre a presencial em nome do profissional', (tester) async {
    Map<String, dynamic>? started;
    final (_, router) = await _pump(tester, const AdminUserDetailPage(id: 'a1'), (r) {
      switch (r.url.path) {
        case '/api/admin/users/a1':
          return _ok(_user('a1', 'ana@teste.com', 'Ana Lima', 'student'));
        case '/api/admin/users/a1/avaliacao-retroativa':
          return _ok({
            'student': {'id': 'a1', 'email': 'ana@teste.com', 'username': 'Ana Lima', 'role': 'student'},
            'professionals': [
              {'id': 'p1', 'name': 'Bruno Personal', 'role': 'personal'}
            ],
          });
        case '/api/admin/avaliacoes/retroativas':
          started = jsonDecode(r.body) as Map<String, dynamic>;
          return _ok({
            'id': 'd1', 'studentId': 'a1', 'origem': 'presencial', 'authorId': 'p1',
            'authorName': 'Bruno Personal', 'authorRole': 'personal',
          });
      }
      return http.Response('', 404);
    });
    AssessmentActingContext.instance.retroactiveId = null;

    await tester.tap(find.text('Inserir avaliação física retroativa'));
    await _settle(tester);
    expect(find.text('Bruno Personal · Personal'), findsOneWidget);
    await tester.tap(find.text('Começar'));
    await _settle(tester);

    final now = DateTime.now();
    expect(started!['professionalId'], 'p1');
    expect(started!['assessedAt'], retroactiveAssessedAt(DateTime(now.year, now.month, now.day)));
    expect(AssessmentActingContext.instance.retroactiveId, 'd1');
    expect(router.state.uri.toString(), '/alunos/a1/avaliacao/presencial?retroativa=d1');
    AssessmentActingContext.instance.retroactiveId = null;
  });

  group('moderação', () {
    Map<String, Object?> item(String id, String comment, {int version = 1}) => {
          'id': id, 'professionalId': 'p1', 'professionalName': 'Bruno', 'reviewerName': 'Ana',
          'rating': 2, 'comment': comment, 'version': version, 'createdAt': '2026-11-01T12:00:00Z',
        };
    Map<String, Object?> page(List<Object?> items, int page, int total) =>
        {'items': items, 'page': page, 'pageSize': 20, 'total': total};

    testWidgets('oculta sem oferecer criar avaliação', (tester) async {
      Map<String, dynamic>? hidden;
      await _pump(tester, const ReviewModerationPage(), (r) {
        if (r.url.path.endsWith('/hide-comment')) {
          hidden = jsonDecode(r.body) as Map<String, dynamic>;
          return http.Response('', 204);
        }
        return _ok(page(hidden == null ? [item('r1', 'Comentário impróprio', version: 3)] : [], 1, hidden == null ? 1 : 0));
      });
      expect(find.text('Comentário impróprio'), findsOneWidget);
      expect(find.text('Publicar avaliação'), findsNothing);
      await tester.tap(find.text('Ocultar comentário'));
      await _settle(tester);
      expect(hidden, {'expectedVersion': 3});
      expect(find.textContaining('nota e a auditoria foram preservadas'), findsOneWidget);
    });

    testWidgets('pagina e trava os botões nos limites', (tester) async {
      final pages = <int>[];
      await _pump(tester, const ReviewModerationPage(), (r) {
        final p = int.parse(r.url.queryParameters['page']!);
        pages.add(p);
        return _ok(page([item('r$p', 'Comentário da página $p')], p, 21));
      });
      expect(find.text('Comentário da página 1'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      await tester.tap(find.text('Próximos →'));
      await _settle(tester);
      expect(find.text('Comentário da página 2'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(pages, [1, 2]);
    });

    testWidgets('conflito recarrega a versão e a nova tentativa usa a nova', (tester) async {
      final versions = <int>[];
      var reloaded = false;
      await _pump(tester, const ReviewModerationPage(), (r) {
        if (r.url.path.endsWith('/hide-comment')) {
          versions.add((jsonDecode(r.body) as Map)['expectedVersion'] as int);
          if (versions.length == 1) {
            reloaded = true;
            return _fail('A avaliação foi alterada por outra pessoa.');
          }
          return http.Response('', 204);
        }
        return _ok(page([reloaded ? item('r1', 'Versão atualizada', version: 2) : item('r1', 'Versão inicial')], 1, 1));
      });
      expect(find.text('Versão inicial'), findsOneWidget);
      await tester.tap(find.text('Ocultar comentário'));
      await _settle(tester);
      expect(find.textContaining('Recarregamos a versão mais recente'), findsOneWidget);
      expect(find.text('Versão atualizada'), findsOneWidget);
      await tester.tap(find.text('Ocultar comentário'));
      await _settle(tester);
      expect(versions, [1, 2]);
      expect(find.textContaining('nota e a auditoria foram preservadas'), findsOneWidget);
    });

    testWidgets('conflito normaliza a página que sumiu', (tester) async {
      final pages = <int>[];
      var shrunk = false;
      await _pump(tester, const ReviewModerationPage(), (r) {
        if (r.url.path.endsWith('/hide-comment')) {
          shrunk = true;
          return _fail('A avaliação foi alterada por outra pessoa.');
        }
        final p = int.parse(r.url.queryParameters['page']!);
        pages.add(p);
        if (shrunk) {
          return _ok(page(p == 1 ? [for (var i = 1; i <= 20; i++) item('a$i', 'Item $i da página 1')] : [], p, 20));
        }
        return _ok(page(p == 1 ? [for (var i = 1; i <= 20; i++) item('a$i', 'Item $i da página 1')] : [item('b', 'Único item da página 2')],
            p, 21));
      }, height: 10000);
      await tester.tap(find.text('Próximos →'));
      await _settle(tester);
      expect(find.text('Único item da página 2'), findsOneWidget);
      await tester.tap(find.text('Ocultar comentário'));
      await _settle(tester);
      expect(find.textContaining('Recarregamos a versão mais recente'), findsOneWidget);
      expect(find.text('Item 20 da página 1'), findsOneWidget);
      expect(find.text('Único item da página 2'), findsNothing);
      expect(find.text('Próximos →'), findsNothing);
      expect(pages, [1, 2, 2, 1]);
    });
  });
}
