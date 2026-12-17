import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../endurance/endurance_connections_tab.dart';
import '../system_pages.dart';
import 'profile_widgets.dart';

/// `Watches.razor` (`/configuracoes/relogios`): relógios saíram do Endurance (17/12/2026) porque
/// conectar é configuração da conta, feita uma vez. A volta do OAuth traz `?provedor=&concluir=`.
class WatchesPage extends StatelessWidget {
  const WatchesPage({super.key, this.ticket, this.callbackError, this.provider});

  final String? ticket, callbackError, provider;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: kPagePadding,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go('/configuracoes'),
            style: TextButton.styleFrom(foregroundColor: c.textMuted, padding: EdgeInsets.zero, minimumSize: const Size(kMinTouch, kMinTouch)),
            icon: AppIcon('page-left', size: 20, color: c.textMuted),
            label: const Text('Configurações'),
          ),
        ),
        const PageTitle('Relógios'),
        const SizedBox(height: AppSpace.x2),
        EnduranceConnectionsTab(ticket: ticket, callbackError: callbackError, provider: provider),
      ],
    );
  }
}
