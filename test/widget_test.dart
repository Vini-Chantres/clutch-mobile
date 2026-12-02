import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/layout/nav_menu.dart';
import 'package:clutch/main.dart';
import 'package:clutch/models/history_period.dart';
import 'package:clutch/routing/route_table.dart';
import 'package:clutch/routing/router.dart';
import 'package:clutch/theme/theme_controller.dart';
import 'package:clutch/widgets/form.dart';
import 'package:clutch/widgets/pager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

AuthState _loggedAs(String role) =>
    AuthState()..setUser(AuthUser(id: '1', email: 'a@a', username: 'a', role: role));

void main() {
  group('tabela de rotas', () {
    test('tem as 67 páginas do Shared, sem caminho repetido', () {
      expect(kPages, hasLength(67));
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
      expect(guard(AuthState(), location: '/treinos/abc', pattern: '/treinos/:planId'),
          '/login?returnUrl=treinos%2Fabc');
    });

    test('anônima e logado passam; raiz abre o início', () {
      expect(guard(AuthState(), location: '/termos', pattern: '/termos'), isNull);
      expect(guard(_loggedAs(Roles.student), location: '/inicio', pattern: '/inicio'), isNull);
      expect(guard(AuthState(), location: '/', pattern: '/'), '/inicio');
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

    test('paginação some com uma página', () {
      expect(Pager.totalPages(0, 20), 1);
      expect(Pager.totalPages(41, 20), 3);
    });
  });

  testWidgets('sem login abre o login; papel sem permissão vê "Acesso negado"', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthState();
    await auth.initialize();
    await tester.pumpWidget(ClutchApp(auth: auth, theme: ThemeController(prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);

    await tester.ensureVisible(find.text('Entrar como aluno'));
    await tester.tap(find.text('Entrar como aluno'));
    await tester.pumpAndSettle();
    expect(find.text('Início'), findsOneWidget);

    // Aluno abrindo uma tela só de personal: a página vira "Acesso negado", sem redirecionar.
    GoRouter.of(tester.element(find.text('Início'))).go('/alunos');
    await tester.pumpAndSettle();
    expect(find.text('Acesso negado'), findsOneWidget);
    expect(find.text('Você não tem permissão para acessar esta página.'), findsOneWidget);
  });
}
