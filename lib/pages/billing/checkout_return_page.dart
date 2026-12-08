import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/billing_api.dart';
import '../../billing/billing_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';

/// `CheckoutReturn.razor` (`/assinatura/retorno`). O navegador não é prova de pagamento:
/// quem confirma é a API, consultando o gateway; a tela só pergunta até a resposta chegar.
/// No app, o gateway devolve para o site: o app vem para cá logo depois de abrir o checkout.
class CheckoutReturnPage extends StatefulWidget {
  const CheckoutReturnPage({super.key, this.interval = const Duration(seconds: 3)});

  final Duration interval;

  static const maxAttempts = 20;

  @override
  State<CheckoutReturnPage> createState() => _CheckoutReturnPageState();
}

class _CheckoutReturnPageState extends State<CheckoutReturnPage> {
  late final _api = BillingApi(context.read<ApiClient>());
  SubscriptionDetails? _confirmed;
  bool _gaveUp = false, _disposed = false;

  @override
  void initState() {
    super.initState();
    _poll();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _poll() async {
    for (var attempt = 0; attempt < CheckoutReturnPage.maxAttempts; attempt++) {
      final result = await _api.sync();
      if (_disposed) return;
      final status = result.value;
      if (result.isSuccess && status!.subscription != null && status.pending == null) {
        setState(() => _confirmed = status.subscription);
        return;
      }
      await Future<void>.delayed(widget.interval);
      if (_disposed) return;
    }
    setState(() => _gaveUp = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    Widget actions(List<Widget> children) =>
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: children);
    final subscription = _confirmed;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        AppCard(
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (subscription != null) ...[
                  PageTitle(subscription.status == 'trialing' ? 'Teste grátis iniciado' : 'Pagamento confirmado'),
                  Text.rich(subscription.status == 'trialing'
                      ? TextSpan(children: [
                          const TextSpan(text: 'Nada foi cobrado agora. A primeira cobrança de '),
                          TextSpan(text: 'R\$ ${BillingText.amount(subscription.amountCents)}', style: monoInherit),
                          const TextSpan(text: ' acontece em '),
                          TextSpan(text: BillingText.date(subscription.trialEndsAt), style: monoInherit),
                          const TextSpan(text: '.'),
                        ])
                      : TextSpan(children: [
                          const TextSpan(text: 'Seu plano '),
                          TextSpan(text: subscription.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          const TextSpan(text: ' está ativo até '),
                          TextSpan(text: BillingText.date(subscription.paidThrough), style: monoInherit),
                          const TextSpan(text: '.'),
                        ])),
                  actions([
                    AppButton(label: 'Ir para o início', onPressed: () => context.go('/inicio')),
                    ChipButton(onPressed: () => context.go('/assinatura'), child: const Text('Ver minha assinatura')),
                  ]),
                ] else if (_gaveUp) ...[
                  const PageTitle('Ainda confirmando'),
                  const Text('O pagamento ainda não foi confirmado pelo gateway. Se você concluiu o pagamento, ele costuma '
                      'aparecer em alguns minutos na sua assinatura.'),
                  actions([
                    AppButton(label: 'Ver minha assinatura', onPressed: () => context.go('/assinatura')),
                    ChipButton(onPressed: () => context.go('/planos'), child: const Text('Voltar aos planos')),
                  ]),
                ] else ...[
                  const PageTitle('Confirmando pagamento...'),
                  Text('Isso leva alguns segundos.', style: muted),
                  const Skeleton(lines: 2),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
