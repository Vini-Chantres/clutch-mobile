import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_state.dart';
import '../auth/local_navigation.dart';
import '../layout/auth_layout.dart';
import '../layout/legal_layout.dart';
import '../layout/main_shell.dart';
import '../pages/ai_plan/screens.dart';
import '../pages/assessment/presencial/screens.dart';
import '../pages/assessment/screens.dart';
import '../pages/assessment/self/screens.dart';
import '../pages/auth/login_page.dart';
import '../pages/billing/screens.dart';
import '../pages/auth/password_pages.dart';
import '../pages/auth/register_page.dart';
import '../pages/auth/verify_email_page.dart';
import '../pages/home/screens.dart';
import '../pages/links/screens.dart';
import '../pages/diet/screens.dart';
import '../pages/diet/template_screens.dart';
import '../pages/endurance/editor/screens.dart';
import '../pages/endurance/screens.dart';
import '../pages/finance/screens.dart';
import '../pages/news/news_pages.dart';
import '../pages/plan_builder/screens.dart';
import '../pages/plans/screens.dart';
import '../pages/progress/screens.dart';
import '../pages/train/screens.dart';
import '../pages/notifications_page.dart';
import '../pages/professionals/screens.dart';
import '../pages/profile/screens.dart';
import '../pages/requests/screens.dart';
import '../pages/schedule/screens.dart';
import '../pages/season/screens.dart';
import '../pages/legal/legal_block.dart';
import '../pages/system_pages.dart';
import '../pages/admin/catalog/screens.dart';
import '../pages/admin/commerce/screens.dart';
import '../pages/admin/system/screens.dart';
import '../pages/admin/users/screens.dart';
import 'route_table.dart';

/// Página de cada padrão de rota (`/alunos/:studentId/treinos` → Treinos do aluno).
final Map<String, AppPage> _byPattern = {
  for (final page in kPages)
    for (final path in page.paths) path: page,
};

AppPage? pageForPattern(String? pattern) => pattern == null ? null : _byPattern[pattern];

/// Telas já portadas, pelo padrão da rota. As demais mostram a [PendingPage] da fase delas.
final Map<String, Widget Function(GoRouterState state)> kScreens = {
  '/login': (s) => LoginPage(returnUrl: s.uri.queryParameters['returnUrl'], conta: s.uri.queryParameters['conta']),
  '/register': (s) => RegisterPage(invite: s.uri.queryParameters['invite']),
  '/esqueci-minha-senha': (s) => ForgotPasswordPage(email: s.uri.queryParameters['email']),
  '/reset-password': (s) => ResetPasswordPage(token: s.uri.queryParameters['token']),
  '/verify-email': (s) => VerifyEmailPage(
        email: s.uri.queryParameters['email']!,
        sent: s.uri.queryParameters['sent']?.toLowerCase() == 'true',
        code: s.uri.fragment.startsWith('code=') ? Uri.decodeComponent(s.uri.fragment.substring(5)) : null,
      ),
  '/termos': (_) => const LegalDocument.terms(),
  '/privacidade': (_) => const LegalDocument.privacy(),
  '/excluir-conta': (_) => const LegalDocument.deleteAccount(),
  '/notificacoes': (_) => const NotificationsPage(),
  '/noticias': (_) => const NewsListPage(),
  '/noticias/:id': (s) => NewsDetailPage(id: s.pathParameters['id']!),
  ...homeScreens,
  ...profileScreens,
  ...linksScreens,
  ...professionalsScreens,
  ...trainScreens,
  ...plansScreens,
  ...seasonScreens,
  ...progressScreens,
  ...planBuilderScreens,
  ...dietScreens,
  ...dietTemplateScreens,
  ...assessmentScreens,
  ...presencialScreens,
  ...selfAssessmentScreens,
  ...scheduleScreens,
  ...requestsScreens,
  ...enduranceScreens,
  ...enduranceEditorScreens,
  ...aiPlanScreens,
  ...billingScreens,
  ...financeScreens,
  ...adminUsersScreens,
  ...adminCatalogScreens,
  ...adminCommerceScreens,
  ...adminSystemScreens,
};

/// Guarda de rota do `Routes.razor` + `RedirectToLogin`:
/// - página sem `[Authorize]` abre para todos;
/// - sem login, vai para `/login?returnUrl=<rota pretendida, sem a barra>`;
/// - logado sem o papel, a própria página vira "Acesso negado" (não redireciona).
/// `/` abre o início, como o `StartPath="/inicio"` do MAUI.
String? guard(AuthState auth, {required String location, required String? pattern}) {
  if (location == '/' || location.isEmpty) return '/inicio';
  final query = Uri.parse(location).queryParameters;
  switch (pattern) {
    // Quem já tem sessão (voltou ao login pelo menu) vai direto ao destino.
    case '/login' when auth.isAuthenticated:
      return localDestination(query['returnUrl']);
    case '/register' when auth.isAuthenticated:
      return '/inicio';
    // Sem e-mail no contexto não há o que verificar; volta ao cadastro.
    case '/verify-email' when (query['email'] ?? '').trim().isEmpty:
      return '/register';
    // Link curto do convite: só leva ao cadastro com o convite aplicado.
    case '/c/:code':
      final code = Uri.parse(location).pathSegments.last;
      return Uri(path: '/register', queryParameters: {'invite': Uri.decodeComponent(code)}).toString();
    // Relógios saíram do Endurance para Configurações (17/12/2026): links antigos seguem valendo.
    case '/endurance/:tab' || '/treinos/endurance/:enduranceTab' when Uri.parse(location).pathSegments.last == 'conexoes':
      final old = Uri.parse(location);
      return Uri(path: '/configuracoes/relogios', query: old.query.isEmpty ? null : old.query).toString();
    // Login social não existe no app nativo (igual ao MAUI): o retorno cai no login.
    case '/auth/external-callback':
      return '/login';
  }
  final page = pageForPattern(pattern);
  if (page == null || page.anonymous || auth.isAuthenticated) return null;
  final returnUrl = location.startsWith('/') ? location.substring(1) : location;
  return returnUrl.isEmpty ? '/login' : '/login?returnUrl=${Uri.encodeComponent(returnUrl)}';
}

GoRouter buildRouter(AuthState auth) {
  GoRoute route(String path, AppPage page) => GoRoute(
        path: path,
        pageBuilder: (context, state) {
          final role = auth.currentUser?.role;
          final screen = kScreens[path];
          final Widget body = !page.allows(role)
              ? const AccessDeniedPage()
              : screen != null
                  ? screen(state)
                  : PendingPage(page: page);
          final Widget child = switch (page.layout) {
            PageLayout.main => body,
            PageLayout.auth => AuthLayout(child: body),
            PageLayout.legal => LegalLayout(location: state.uri.path, child: body),
          };
          return _fadeThrough(state, child);
        },
      );

  final mainRoutes = <RouteBase>[];
  final otherRoutes = <RouteBase>[];
  for (final page in kPages) {
    for (final path in page.paths) {
      (page.layout == PageLayout.main ? mainRoutes : otherRoutes).add(route(path, page));
    }
  }

  // O navegador das telas do menu: o voltar do Android consulta a tela de cima dele.
  final shellNavigator = GlobalKey<NavigatorState>();

  return GoRouter(
    initialLocation: '/inicio',
    refreshListenable: auth,
    redirect: (context, state) =>
        guard(auth, location: state.uri.toString(), pattern: state.fullPath),
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/inicio'),
      ShellRoute(
        navigatorKey: shellNavigator,
        builder: (context, state, child) => MainShell(
            location: state.uri.path, href: state.uri.toString(), navigatorKey: shellNavigator, child: child),
        routes: mainRoutes,
      ),
      ...otherRoutes,
    ],
  );
}

/// Troca de tela: esmaece e sobe 8 px em 180 ms (continuação suave, sem exagero).
CustomTransitionPage<void> _fadeThrough(GoRouterState state, Widget child) => CustomTransitionPage(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (context, animation, _, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );
