import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../routing/route_table.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/feedback.dart';
import '../widgets/surfaces.dart';

/// Tela ainda não portada: título da página e a fase em que ela chega. Some página a
/// página, conforme cada fase do PLANO-MIGRACAO.md substitui a sua.
class PendingPage extends StatelessWidget {
  const PendingPage({super.key, required this.page});

  final AppPage page;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTitle(page.title),
        const SizedBox(height: AppSpace.x2),
        AppCard(
          child: EmptyState(
            iconName: 'clock',
            title: 'Em migração',
            description: 'Esta tela chega na fase F${page.phase} do app nativo.',
          ),
        ),
        // Só em debug, e só até a F1 trazer o login de verdade: entra com um papel para
        // navegar pelo menu e pela guarda de rotas sem API.
        if (kDebugMode && page.paths.first == '/login') const _DebugRolePicker(),
      ],
    );
    return page.layout == PageLayout.main
        ? ListView(padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4), children: [body])
        : body;
  }
}

/// `h1` das telas: Inter 800.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final onAuth = GoRouterState.of(context).uri.path;
    final isAuthLayout = kPages.any((p) => p.layout == PageLayout.auth && p.paths.contains(onAuth));
    return Semantics(
      header: true,
      child: Text(text,
          style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: isAuthLayout ? context.colors.sidebarText : context.colors.text)),
    );
  }
}

/// Mesmo texto do `NotAuthorized` do `Routes.razor` para quem está logado sem o papel.
class AccessDeniedPage extends StatelessWidget {
  const AccessDeniedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.x3),
      children: [
        const PageTitle('Acesso negado'),
        const SizedBox(height: AppSpace.x2),
        Text('Você não tem permissão para acessar esta página.', style: TextStyle(color: c.text, fontSize: 16)),
        const SizedBox(height: AppSpace.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.primary(label: 'Voltar ao início', onPressed: () => context.go('/inicio')),
        ),
      ],
    );
  }
}

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: EmptyState(
            iconName: 'info-circle',
            title: 'Página não encontrada',
            description: 'O endereço não existe no CLUTCH.',
            action: AppButton.primary(label: 'Voltar ao início', onPressed: () => context.go('/inicio')),
          ),
        ),
      );
}

class _DebugRolePicker extends StatelessWidget {
  const _DebugRolePicker();

  static const _roles = {
    Roles.student: 'aluno',
    Roles.personal: 'personal',
    Roles.nutritionist: 'nutricionista',
    Roles.manager: 'gestor',
    Roles.admin: 'admin',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AlertBox('Somente em debug (F0): entrar sem API para testar o menu e a guarda.', kind: AlertKind.info),
          for (final e in _roles.entries) ...[
            const SizedBox(height: AppSpace.x1),
            AppButton(
              label: 'Entrar como ${e.value}',
              expand: true,
              onPressed: () {
                context.read<AuthState>().setUser(
                      AuthUser(id: 'debug-${e.key}', email: '${e.key}@debug', username: e.value, role: e.key),
                    );
                final returnUrl = GoRouterState.of(context).uri.queryParameters['returnUrl'];
                context.go(returnUrl == null || returnUrl.isEmpty ? '/inicio' : '/$returnUrl');
              },
            ),
          ],
        ],
      ),
    );
  }
}
