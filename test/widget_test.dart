import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/local_navigation.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/layout/nav_menu.dart';
import 'package:clutch/main.dart';
import 'package:clutch/models/history_period.dart';
import 'package:clutch/pages/auth/auth_widgets.dart';
import 'package:clutch/routing/route_table.dart';
import 'package:clutch/routing/router.dart';
import 'package:clutch/theme/theme_controller.dart';
import 'package:clutch/widgets/surfaces.dart';
import 'package:clutch/widgets/birth_data_fields.dart';
import 'package:clutch/widgets/form.dart';
import 'package:clutch/widgets/pager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _base = Uri.parse('http://api.test/');

AuthUser _user(String role, {bool needsTerms = false}) => AuthUser(
    id: '11111111-1111-1111-1111-111111111111',
    email: 'a@a',
    username: 'a',
    role: role,
    needsTermsAcceptance: needsTerms);

Future<AuthState> _loggedAs(String role) async {
  final store = MemorySessionStore()..stored = StoredSession('A1', 'R1', _user(role));
  final auth = AuthState(store);
  await auth.initialize();
  return auth;
}

AuthState _anon() => AuthState(MemorySessionStore());

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Map<String, Object?> _session(String access, String refresh) => {
      'data': {'accessToken': access, 'refreshToken': refresh, 'expiresInSeconds': 900, 'user': _user('student').toJson()},
    };

/// Monta o app como o `main`, com a API falsa.
Future<void> _pumpApp(WidgetTester tester, MemorySessionStore store, MockClient mock) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final authApi = AuthApi(_base, mock);
  final auth = AuthState(store, authApi);
  await auth.initialize();
  final billing = BillingGate();
  final api = ApiClient(
      baseUrl: _base, auth: auth, authApi: authApi, language: ExerciseLanguage(prefs), billing: billing, client: mock);
  await tester.pumpWidget(
      ClutchApp(auth: auth, theme: ThemeController(prefs), authApi: authApi, api: api, billing: billing));
  await tester.pumpAndSettle();
}

void main() {
  group('tabela de rotas', () {
    test('tem as 72 páginas do Shared, sem caminho repetido', () {
      expect(kPages, hasLength(72));
      final paths = [for (final p in kPages) ...p.paths];
      expect(paths.toSet(), hasLength(paths.length));
      expect(paths.every((p) => p.startsWith('/')), isTrue);
    });

    test('academias desligadas não abrem para papel nenhum', () {
      final gyms = pageForPattern('/academias')!;
      for (final r in [Roles.student, Roles.personal, Roles.nutritionist, Roles.manager, Roles.admin]) {
        expect(gyms.allows(r), isFalse);
      }
    });

    test('[Authorize] sem papel aceita qualquer logado; anônima aceita todos', () {
      expect(pageForPattern('/inicio')!.allows(Roles.manager), isTrue);
      expect(pageForPattern('/inicio')!.allows(null), isFalse);
      expect(pageForPattern('/login')!.allows(null), isTrue);
      expect(pageForPattern('/alunos')!.allows(Roles.student), isFalse);
    });
  });

  group('guarda', () {
    test('sem login vai para o login com returnUrl sem a barra', () {
      expect(guard(_anon(), location: '/treinos/abc', pattern: '/treinos/:planId'), '/login?returnUrl=treinos%2Fabc');
    });

    test('anônima e logado passam; raiz abre o início', () async {
      expect(guard(_anon(), location: '/termos', pattern: '/termos'), isNull);
      expect(guard(_anon(), location: '/excluir-conta', pattern: '/excluir-conta'), isNull);
      expect(guard(await _loggedAs(Roles.student), location: '/inicio', pattern: '/inicio'), isNull);
      expect(guard(_anon(), location: '/', pattern: '/'), '/inicio');
      // Relógios saíram do Endurance para Configurações; a volta do OAuth antiga segue valendo.
      expect(guard(_anon(), location: '/endurance/conexoes?provedor=polar&concluir=x', pattern: '/endurance/:tab'),
          '/configuracoes/relogios?provedor=polar&concluir=x');
      expect(guard(_anon(), location: '/treinos/endurance/conexoes', pattern: '/treinos/endurance/:enduranceTab'), '/configuracoes/relogios');
    });

    test('logado no login vai ao returnUrl; convite curto abre o cadastro', () async {
      final auth = await _loggedAs(Roles.student);
      expect(guard(auth, location: '/login?returnUrl=treinos%2Fabc', pattern: '/login'), '/treinos/abc');
      expect(guard(auth, location: '/register', pattern: '/register'), '/inicio');
      expect(guard(_anon(), location: '/c/AB12', pattern: '/c/:code'), '/register?invite=AB12');
      expect(guard(_anon(), location: '/verify-email', pattern: '/verify-email'), '/register');
    });

    test('returnUrl externo cai no início (LocalNavigation)', () {
      expect(localDestination(null), '/inicio');
      expect(localDestination('treinos/abc'), '/treinos/abc');
      expect(localDestination('https://mal.com/x'), '/inicio');
      expect(localDestination('//mal.com'), '/inicio');
      expect(localDestination('%2F%2Fmal.com'), '/inicio');
      expect(localDestination(r'\mal.com'), '/inicio');
    });
  });

  group('menu', () {
    test('acende o href mais longo do grupo', () {
      const items = [NavItem('/treinos', 'Musculação', 'gym'), NavItem('/treinos/endurance', 'Endurance', 'running')];
      expect(currentItemOf('/treinos/endurance', items)?.label, 'Endurance');
      expect(currentItemOf('/treinos/123', items)?.label, 'Musculação');
      expect(currentItemOf('/treinosx', items), isNull);
    });

    test('Início acende só na rota exata', () {
      const inicio = NavItem('/inicio', 'Início', 'home', matchAll: true);
      expect(isCurrent('/inicio', inicio), isTrue);
      expect(isCurrent('/inicio/x', inicio), isFalse);
    });

    test('nutricionista só vê "Meu personal" com vínculo', () {
      bool has(NavCounters n) =>
          buildNavEntries(Roles.nutritionist, n).whereType<NavItem>().any((i) => i.href == '/meu-personal');
      expect(has(const NavCounters()), isFalse);
      expect(has(const NavCounters(showMyPersonal: true)), isTrue);
    });

    test('aluno: ordem de 15/12, Calendário com consultas e Solicitações em Profissionais', () {
      const n = NavCounters(pendingRequests: 2, pendingAppointments: 3);
      final entries = buildNavEntries(Roles.student, n);
      expect([for (final e in entries) e is NavItem ? e.label : (e as NavGroup).label],
          ['Início', 'Perfil', 'Calendário', 'Treinos', 'Minha dieta', 'Avaliação física', 'Profissionais']);
      final calendar = entries.whereType<NavItem>().singleWhere((i) => i.href == '/calendario');
      expect(calendar.badge, 3);
      expect(isCurrent('/agenda', calendar), isTrue);
      expect(isCurrent('/calendario', calendar), isTrue);
      final pros = entries.whereType<NavGroup>().singleWhere((g) => g.key == 'profissionais');
      expect([for (final i in pros.items) i.label], ['Personal', 'Nutricionista', 'Solicitações', 'Ranking']);
      expect(pros.items.singleWhere((i) => i.href == '/solicitacoes').badge, 2);
      // O personal continua com o grupo Agenda.
      expect(buildNavEntries(Roles.personal, n).whereType<NavGroup>().any((g) => g.key == 'agenda'), isTrue);
    });
  });

  group('regras portadas', () {
    test('período: mesmas mensagens do PeriodFilter', () {
      expect(HistoryPeriod(DateTime(2026, 2, 1), DateTime(2026, 1, 1)).validate(),
          'A data inicial deve ser anterior ou igual à final.');
      expect(HistoryPeriod(DateTime(2025, 1, 1), DateTime(2026, 6, 1)).validate(),
          'O período deve ter no máximo 400 dias.');
      expect(HistoryPeriod(DateTime(2026, 1, 1), DateTime(2026, 1, 31)).validate(), isNull);
    });

    test('últimos 30 dias contam hoje', () {
      final p = HistoryPeriod.lastDays(30, today: DateTime(2026, 3, 10));
      expect(p.from, DateTime(2026, 2, 9));
      expect(p.spanDays, 29);
    });

    test('decimal aceita vírgula e ponto (Postel)', () {
      expect(parseDecimal(' 72,5 '), 72.5);
      expect(parseDecimal('72.5'), 72.5);
      expect(parseDecimal(''), isNull);
      expect(parseDecimal('abc'), isNull);
    });

    test('e-mail segue o [EmailAddress] do .NET', () {
      expect(Rules.email(''), 'Informe o e-mail.');
      expect(Rules.email('a@b'), isNull);
      expect(Rules.email('@b'), 'E-mail inválido.');
      expect(Rules.email('a@b@c'), 'E-mail inválido.');
    });

    test('nascimento: obrigatório e idade de 5 a 100 anos', () {
      final today = DateTime(2026, 12, 2);
      expect(BirthDataFields.validate(null, 'male', today), 'Informe a data de nascimento.');
      expect(BirthDataFields.validate(DateTime(2023, 1, 1), 'male', today), 'A idade deve ficar entre 5 e 100 anos.');
      expect(BirthDataFields.validate(DateTime(2000, 1, 1), null, today), 'Informe o sexo.');
      expect(BirthDataFields.ageOf(DateTime(2000, 12, 3), today), 25);
      expect(BirthDataFields.ageOf(DateTime(2000, 12, 2), today), 26);
    });

    test('sessão guardada inválida é descartada', () {
      expect(SecureSessionStore.decode('{}'), isNull);
      expect(SecureSessionStore.decode('lixo'), isNull);
      final ok = jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'user': _user('student').toJson()});
      expect(SecureSessionStore.decode(ok)?.user.role, 'student');
      final noRefresh = jsonEncode({'accessToken': 'a', 'refreshToken': null, 'user': _user('student').toJson()});
      expect(SecureSessionStore.decode(noRefresh), isNull);
    });

    test('paginação some com uma página', () {
      expect(Pager.totalPages(0, 20), 1);
      expect(Pager.totalPages(41, 20), 3);
    });
  });

  group('cliente da API', () {
    Future<ApiClient> client(AuthState auth, MockClient mock, {BillingGate? billing}) async {
      SharedPreferences.setMockInitialValues({});
      return ApiClient(
        baseUrl: _base,
        auth: auth,
        authApi: AuthApi(_base, mock),
        language: ExerciseLanguage(await SharedPreferences.getInstance()),
        billing: billing ?? BillingGate(),
        client: mock,
      );
    }

    test('401 em paralelo faz UM refresh e repete cada pedido com o token novo', () async {
      final auth = await _loggedAs(Roles.student);
      var refreshes = 0;
      final mock = MockClient((req) async {
        if (req.url.path == '/api/auth/refresh') {
          refreshes++;
          expect(jsonDecode(req.body), {'refreshToken': 'R1'});
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return _json(_session('A2', 'R2'));
        }
        expect(req.headers['Accept-Language'], 'pt-BR');
        return req.headers['Authorization'] == 'Bearer A2' ? _json({'data': 'ok'}) : http.Response('', 401);
      });
      final api = await client(auth, mock);
      final results = await Future.wait([
        api.call('GET', 'api/x', parse: (d) => d as String),
        api.call('GET', 'api/y', parse: (d) => d as String),
      ]);
      expect(refreshes, 1);
      expect(results.map((r) => r.value), ['ok', 'ok']);
      expect(auth.refreshToken, 'R2');
    });

    test('refresh recusado encerra a sessão', () async {
      final auth = await _loggedAs(Roles.student);
      final mock = MockClient((req) async =>
          req.url.path == '/api/auth/refresh' ? _json({'error': 'Sessão expirada.'}, 401) : http.Response('', 401));
      final r = await (await client(auth, mock)).call('GET', 'api/x', parse: (d) => d);
      expect(r.isSuccess, isFalse);
      expect(auth.isAuthenticated, isFalse);
    });

    for (final (caso, resposta) in [
      ('sem sinal', () async => throw http.ClientException('offline')),
      ('API fora', () async => http.Response('', 503)),
      ('limite de taxa', () async => _json({'error': 'Muitas tentativas.'}, 429)),
    ]) {
      test('refresh com falha passageira ($caso) mantém a sessão', () async {
        final auth = await _loggedAs(Roles.student);
        final mock = MockClient((req) async => req.url.path == '/api/auth/refresh' ? resposta() : http.Response('', 401));
        final r = await (await client(auth, mock)).call('GET', 'api/x', parse: (d) => d);
        expect(r.isSuccess, isFalse);
        expect(auth.isAuthenticated, isTrue);
        expect(auth.refreshToken, 'R1');
      });
    }

    test('envelope: 204 é sucesso, erro lê { error }, 500 sem corpo usa o texto padrão', () async {
      final auth = await _loggedAs(Roles.student);
      final mock = MockClient((req) async => switch (req.url.path) {
            '/api/vazio' => http.Response('', 204),
            '/api/erro' => _json({'error': 'Plano não encontrado.'}, 400),
            _ => http.Response('boom', 500),
          });
      final api = await client(auth, mock);
      expect((await api.call('DELETE', 'api/vazio', parse: (d) => d)).isSuccess, isTrue);
      expect((await api.call('GET', 'api/erro', parse: (d) => d)).error, 'Plano não encontrado.');
      expect((await api.call('GET', 'api/500', parse: (d) => d)).error, 'Operação não permitida.');
    });

    test('402 avisa o BillingGate', () async {
      final auth = await _loggedAs(Roles.personal);
      final billing = BillingGate();
      final events = <(String, String)>[];
      billing.paymentRequired.listen(events.add);
      final mock = MockClient((_) async => _json({'code': 'plan_limit', 'error': 'Limite do plano: x'}, 402));
      await (await client(auth, mock, billing: billing)).call('POST', 'api/x', parse: (d) => d);
      await Future<void>.delayed(Duration.zero);
      expect(events, [('plan_limit', 'Limite do plano: x')]);
    });

    test('sem conexão vira a mensagem do APP', () async {
      final auth = await _loggedAs(Roles.student);
      final mock = MockClient((_) async => throw http.ClientException('offline'));
      expect((await (await client(auth, mock)).call('GET', 'api/x', parse: (d) => d)).error,
          'Não foi possível conectar ao servidor.');
    });
  });

  testWidgets('login de verdade leva ao início; papel sem permissão vê "Acesso negado"', (tester) async {
    final store = MemorySessionStore();
    await _pumpApp(
        tester,
        store,
        MockClient((req) async {
          if (req.url.path != '/api/auth/login') return http.Response('', 404);
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return body['password'] == 'certa'
              ? _json(_session('A1', 'R1'))
              : _json({'error': 'E-mail ou senha inválidos.'}, 401);
        }));
    expect(find.text('Acesse sua conta para gerenciar treinos.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'aluno@clutch.test');
    await tester.enterText(find.byType(TextField).at(1), 'errada');
    await tester.ensureVisible(find.text('Entrar').last);
    await tester.tap(find.text('Entrar').last);
    await tester.pumpAndSettle();
    expect(find.text('E-mail ou senha inválidos.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'certa');
    await tester.ensureVisible(find.text('Entrar').last);
    await tester.tap(find.text('Entrar').last);
    await tester.pumpAndSettle();
    // O início real cumprimenta pelo primeiro nome (as demais chamadas dão 404 e somem em silêncio).
    expect(find.textContaining('Olá, '), findsOneWidget);
    expect(store.stored?.refreshToken, 'R1');

    // Aluno abrindo uma tela só de personal: a página vira "Acesso negado", sem redirecionar.
    GoRouter.of(tester.element(find.textContaining('Olá, '))).go('/alunos');
    await tester.pumpAndSettle();
    expect(find.text('Acesso negado'), findsOneWidget);
  });

  testWidgets('conta sem aceite dos Termos fica no portão até aceitar', (tester) async {
    final store = MemorySessionStore()..stored = StoredSession('A1', 'R1', _user('student', needsTerms: true));
    await _pumpApp(
        tester,
        store,
        MockClient((req) async => req.url.path == '/api/auth/me/accept-terms'
            ? _json({'data': _user('student').toJson()})
            : http.Response('', 404)));
    expect(find.text('Atualizamos nossos termos'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Aceitar e continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Atualizamos nossos termos'), findsNothing);
    expect(store.stored?.user.needsTermsAcceptance, isFalse);
  });

  // Fumaça da F2: cada tela abre em 390 px em cada papel, com a API fora do ar (404 em
  // tudo), sem estouro de layout nem exceção. Cobre os estados de erro e vazio.
  for (final role in ['student', 'personal', 'nutritionist', 'admin']) {
    testWidgets('telas da F2 à F9 abrem sem erro como $role', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = MemorySessionStore()..stored = StoredSession('A1', 'R1', _user(role));
      await _pumpApp(tester, store, MockClient((_) async => http.Response('', 404)));
      for (final path in [
        '/inicio', '/perfil', '/configuracoes', '/notificacoes', '/vinculos', '/meu-personal',
        '/meu-nutricionista', '/treino-e-dieta', '/pacientes', '/profissionais', '/profissionais/ranking',
        '/profissionais/22222222-2222-2222-2222-222222222222/avaliacoes', '/noticias',
        '/noticias/33333333-3333-3333-3333-333333333333',
        '/treinos', '/treinos/44444444-4444-4444-4444-444444444444', '/treinar/55555555-5555-5555-5555-555555555555',
        '/historico', '/estatisticas', '/evolucao', '/evolucao/treinos', '/conquistas', '/biblioteca-treinos',
        '/treinos-padrao', '/alunos', '/alunos/66666666-6666-6666-6666-666666666666/treinos',
        '/alunos/66666666-6666-6666-6666-666666666666/estatisticas', '/alunos/66666666-6666-6666-6666-666666666666/evolucao',
        '/alunos/66666666-6666-6666-6666-666666666666/historico',
        '/dieta', '/dietas-padrao', '/alunos/66666666-6666-6666-6666-666666666666/dieta',
        '/pacientes/77777777-7777-7777-7777-777777777777/dieta',
        '/avaliacao', '/autoavaliacao', '/avaliacao/presencial',
        '/alunos/66666666-6666-6666-6666-666666666666/avaliacao',
        '/alunos/66666666-6666-6666-6666-666666666666/avaliacao/presencial',
        '/pacientes/77777777-7777-7777-7777-777777777777/avaliacao',
        '/avaliacao/88888888-8888-8888-8888-888888888888/apresentacao',
        '/agenda', '/agenda?aluno=66666666-6666-6666-6666-666666666666&tipo=avaliacao', '/calendario', '/solicitacoes',
        '/endurance', '/endurance/atividades', '/endurance/zonas', '/endurance/relogios', '/treinos/endurance',
        '/endurance/atividades/99999999-9999-9999-9999-999999999999', '/endurance/treino/novo',
        '/endurance/treino/99999999-9999-9999-9999-999999999999', '/endurance/biblioteca/novo',
        '/endurance/executar/99999999-9999-9999-9999-999999999999', '/plano-ia',
        '/planos', '/assinatura', '/assinatura/retorno', '/financeiro', '/financeiro/meu', '/atividades',
        '/admin/users', '/admin/users/66666666-6666-6666-6666-666666666666', '/admin/exercises', '/admin/alimentos',
        '/admin/lojas', '/admin/planos', '/admin/cupons', '/admin/noticias', '/admin/playlist',
        '/admin/avaliacoes-profissionais', '/admin/relogios', '/admin/comissao',
      ]) {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        // pump com tempo, não pumpAndSettle: o carrossel de cupons e o Skeleton animam sem fim.
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(tester.takeException(), isNull, reason: '$role em $path');
        // Com a API fora do ar nenhuma tela fica presa no "Carregando" sem dizer o erro
        // (o Perfil mostra o erro com o Skeleton embaixo, igual ao APP).
        if (find.bySemanticsLabel('Carregando').evaluate().isNotEmpty) {
          expect(find.byType(AlertBox), findsWidgets, reason: '$role preso em $path');
        }
      }
    });
  }

  testWidgets('voltar do Android volta à tela anterior; no início, sem histórico, fecha o app', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemorySessionStore()..stored = StoredSession('A1', 'R1', _user('student'));
    await _pumpApp(tester, store, MockClient((_) async => http.Response('', 404)));
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    String here() => router.routerDelegate.currentConfiguration.uri.toString();
    Future<bool> back() async {
      final handled = await tester.binding.handlePopRoute();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      return handled;
    }

    for (final path in ['/perfil', '/agenda?tipo=avaliacao', '/historico']) {
      router.go(path);
      await tester.pump(const Duration(milliseconds: 400));
    }

    // O menu aberto fecha primeiro, sem trocar de tela.
    await tester.tap(find.bySemanticsLabel('Mostrar menu'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(await back(), isTrue);
    expect(find.bySemanticsLabel('Mostrar menu'), findsOneWidget);
    expect(here(), '/historico');

    expect(await back(), isTrue);
    expect(here(), '/agenda?tipo=avaliacao', reason: 'volta com a query');
    expect(await back(), isTrue);
    expect(here(), '/perfil');
    expect(await back(), isTrue);
    expect(here(), '/inicio');
    expect(await back(), isFalse, reason: 'no início, sem histórico, o sistema fecha o app');

    // Depois de fechar no início, a navegação segue normal: ir e voltar de novo.
    router.go('/conquistas');
    await tester.pump(const Duration(milliseconds: 400));
    expect(await back(), isTrue);
    expect(here(), '/inicio');
  });
}
