import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../theme/tokens.dart';
import '../widgets/brand_mark.dart';

/// `LegalLayout`: página de leitura sem o menu do app, igual para quem está e quem não
/// está logado. A marca leva ao início (logado) ou ao login.
class LegalLayout extends StatelessWidget {
  const LegalLayout({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final loggedIn = context.watch<AuthState>().isAuthenticated;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
              decoration: BoxDecoration(color: c.surface, border: Border(bottom: BorderSide(color: c.border))),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpace.x2,
                runSpacing: AppSpace.x1,
                children: [
                  Semantics(
                    link: true,
                    label: 'Voltar ao CLUTCH',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.go(loggedIn ? '/inicio' : '/login'),
                      child: SizedBox(
                        height: kMinTouch,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const BrandMark(size: 28),
                          const SizedBox(width: AppSpace.x1),
                          Text('CLUTCH',
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                        ]),
                      ),
                    ),
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _DocLink('Termos de Uso', '/termos', active: location == '/termos'),
                    const SizedBox(width: AppSpace.x1),
                    _DocLink('Privacidade', '/privacidade', active: location == '/privacidade'),
                  ]),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x3, AppSpace.x2, AppSpace.x6),
                child: Center(
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 704), child: child),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocLink extends StatelessWidget {
  const _DocLink(this.label, this.href, {required this.active});

  final String label, href;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      link: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go(href),
        child: SizedBox(
          height: kMinTouch,
          child: Center(
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
              decoration: BoxDecoration(
                border: Border.all(color: active ? c.accent : c.border),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(label, style: TextStyle(color: active ? c.accent : c.text)),
            ),
          ),
        ),
      ),
    );
  }
}
