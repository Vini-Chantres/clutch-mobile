import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_state.dart';
import '../layout/auth_layout.dart';
import '../layout/legal_layout.dart';
import '../layout/main_shell.dart';
import '../pages/system_pages.dart';
import 'route_table.dart';

/// Página de cada padrão de rota (`/alunos/:studentId/treinos` → Treinos do aluno).
final Map<String, AppPage> _byPattern = {
  for (final page in kPages)
    for (final path in page.paths) path: page,
};

AppPage? pageForPattern(String? pattern) => pattern == null ? null : _byPattern[pattern];

/// Guarda de rota do `Routes.razor` + `RedirectToLogin`:
/// - página sem `[Authorize]` abre para todos;
/// - sem login, vai para `/login?returnUrl=<rota pretendida, sem a barra>`;
/// - logado sem o papel, a própria página vira "Acesso negado" (não redireciona).
/// `/` abre o início, como o `StartPath="/inicio"` do MAUI.
String? guard(AuthState auth, {required String location, required String? pattern}) {
  if (location == '/' || location.isEmpty) return '/inicio';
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
          final Widget body = page.allows(role) ? PendingPage(page: page) : const AccessDeniedPage();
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

  return GoRouter(
    initialLocation: '/inicio',
    refreshListenable: auth,
    redirect: (context, state) =>
        guard(auth, location: state.uri.toString(), pattern: state.fullPath),
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/inicio'),
      ShellRoute(
        builder: (context, state, child) => MainShell(location: state.uri.path, child: child),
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
