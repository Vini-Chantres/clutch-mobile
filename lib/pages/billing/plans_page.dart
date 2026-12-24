import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/billing_api.dart';
import '../../auth/auth_state.dart';
import '../../billing/billing_models.dart';
import '../../billing/store.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';
import 'billing_widgets.dart';
import 'clients_over_base.dart';

/// `/planos`. Diferente do site, que cobra pela AbacatePay, aqui a compra é a da loja do
/// aparelho: Apple e Google exigem o sistema delas para assinatura vendida dentro do app.
/// Dentro de "Minha assinatura" (aluno) entra [embedded]: sem título e sem o aviso
/// "Ver minha assinatura".
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, this.embedded = false, this.onChanged});

  final bool embedded;

  /// A assinatura mudou: a página de fora recarrega.
  final VoidCallback? onChanged;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  late final _api = BillingApi(context.read<ApiClient>());
  late final _purchases = context.read<StorePurchases>();
  List<BillingPlan>? _plans;
  SubscriptionStatus? _status;
  Map<String, StoreOffer> _offers = const {};
  String _cycle = 'monthly';
  String? _selectedPlan, _error, _info;
  bool _loading = true;

  /// Nada do que uma compra anterior deixou aparece ao abrir a tela.
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    _purchases.addListener(_onStore);
    _load();
  }

  @override
  void dispose() {
    _purchases.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    if (!mounted) return;
    final confirmed = _purchases.confirmed;
    setState(() {
      _touched = true;
      if (confirmed != null) _status = confirmed;
    });
    if (confirmed == null) return;
    // Já em /assinatura, navegar para ela não recarrega nada: quem está fora avisa.
    if (widget.embedded) {
      widget.onChanged?.call();
    } else {
      context.go('/assinatura');
    }
  }

  Future<void> _load() async {
    final plansF = _api.listPlans();
    final statusF = _api.getSubscription();
    final plans = await plansF;
    final status = await statusF;
    if (!mounted) return;
    if (!plans.isSuccess || !status.isSuccess) {
      setState(() {
        _loading = false;
        _error = plans.error ?? status.error;
      });
      return;
    }

    final store = _purchases.store;
    var offers = const <String, StoreOffer>{};
    // A API só confirma compras das lojas que ela tem configuradas: sem isso, não vende.
    if (store != null && status.value!.stores.contains(store.id)) {
      try {
        offers = await store.offers({
          for (final plan in plans.value!)
            for (final price in plan.prices) ?price.storeProductId,
        }, trial: status.value!.trialAvailable && status.value!.subscription == null);
      } catch (_) {
        // Loja fora do ar: os planos aparecem, sem o botão de compra.
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _plans = plans.value;
      _status = status.value;
      _offers = offers;
      // Com assinatura em vigor, a tela mostra o ciclo dela: a troca de plano não muda o ciclo.
      if (_status!.subscription case final current?) _cycle = current.cycle;
    });
  }

  /// Encerrou um acompanhamento: se já couber no Base, o acesso volta na hora.
  Future<void> _clientsChanged() async {
    final result = await _api.getSubscription();
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _status = result.value;
      if (_status!.hasAccess) _info = 'Pronto! Você está no plano ${_status!.planName}.';
    });
  }

  Future<void> _buy(BillingPlan plan, StoreOffer offer, {bool upgrade = false}) async {
    if (upgrade &&
        !await askConfirmation(context,
            title: 'Subir de plano',
            message: 'O plano ${plan.name} passa a valer agora. A loja mostra o valor antes de você confirmar.',
            confirmLabel: 'Continuar',
            cancelLabel: 'Agora não')) {
      return;
    }
    if (!mounted) return;
    setState(() => _selectedPlan = plan.code);
    await _purchases.buy(offer, userId: context.read<AuthState>().currentUser!.id, upgrade: upgrade);
  }

  @override
  Widget build(BuildContext context) {
    final error = _error ?? (_touched ? _purchases.error : null);
    final info = _info ?? (_touched ? _purchases.info : null);
    final children = <Widget>[
      if (!widget.embedded) ...[const PageTitle('Planos'), const SizedBox(height: AppSpace.x2)],
      if (error != null) ...[AlertBox(error), const SizedBox(height: AppSpace.x2)],
      if (info != null) ...[AlertBox(info, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],
      if (_loading)
        const Skeleton.cards(count: 3)
      else if (_plans != null && _status != null)
        ..._choice(context, _plans!, _status!),
    ];
    if (widget.embedded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: children,
    );
  }

  List<Widget> _choice(BuildContext context, List<BillingPlan> plans, SubscriptionStatus status) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    final current = status.subscription;

    final Widget? notice = status.lifetime
        ? AlertBox.rich(
            status.grantEndsAt != null
                ? TextSpan(children: [
                    const TextSpan(text: 'Você está no período gratuito do plano '),
                    TextSpan(text: status.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const TextSpan(text: ' até '),
                    TextSpan(text: BillingText.date(status.grantEndsAt), style: monoInherit),
                    const TextSpan(text: '. Depois disso, assine para continuar.'),
                  ])
                : TextSpan(children: [
                    const TextSpan(text: 'Você tem acesso vitalício ao plano '),
                    TextSpan(text: status.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const TextSpan(text: '. Não há nada a assinar.'),
                  ]),
            kind: AlertKind.info,
          )
        : current != null && !widget.embedded
            ? AlertBox.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Você assina '),
                  TextSpan(text: current.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' (${BillingText.status(current.status).toLowerCase()}). '),
                  _link('Ver minha assinatura', '/assinatura'),
                ]),
                kind: AlertKind.info,
              )
            : !status.hasAccess
                ? switch (status.clientsOverFreePlan) {
                    final clients? => AlertBox.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'Você atende '),
                          TextSpan(text: '$clients', style: monoInherit),
                          const TextSpan(
                              text: ' alunos ou pacientes, mais do que o plano gratuito permite. '
                                  'Escolha um plano para continuar com todos.'),
                        ]),
                        kind: AlertKind.info,
                      ),
                    _ => const AlertBox('Escolha um plano para continuar usando o CLUTCH.', kind: AlertKind.info),
                  }
                : null;

    final selling = _offers.isNotEmpty && !status.lifetime;
    return [
      if (notice != null) ...[notice, const SizedBox(height: AppSpace.x2)],
      BillingCycleToggle(
        value: _cycle,
        plans: plans,
        disabled: current != null,
        onChanged: (v) => setState(() => _cycle = v),
      ),
      const SizedBox(height: 4),
      Text(
        current != null && !current.isStore
            ? 'Esta assinatura não foi feita pelo app, então a troca de plano também não é feita por aqui.'
            : selling
                ? 'Renova sozinho no fim de cada período. Cancele quando quiser nas assinaturas da loja; o acesso segue até o fim do que já foi pago.'
                : status.lifetime
                    ? 'Os planos do CLUTCH, para quando você quiser assinar.'
                    : 'A compra pelo app não está disponível agora.',
        style: muted,
      ),
      const SizedBox(height: AppSpace.x2),
      for (final plan in plans) ...[
        _planCard(plan, status),
        const SizedBox(height: AppSpace.x2),
      ],
      if (status.clientsOverFreePlan != null) ...[
        ClientsOverBase(onChanged: _clientsChanged),
        const SizedBox(height: AppSpace.x2),
      ],
      if (selling && status.trialAvailable && current == null) ...[
        Text(
          'No teste grátis nada é cobrado agora. A primeira cobrança acontece no fim do teste, e você pode cancelar antes. A loja confirma se o teste vale para a sua conta.',
          style: muted,
        ),
        const SizedBox(height: AppSpace.x2),
      ],
      Text.rich(
        TextSpan(style: muted, children: [
          const TextSpan(text: 'Ao assinar, você concorda com os '),
          _link('Termos de Uso', '/termos'),
          const TextSpan(text: ' e a '),
          _link('Política de Privacidade', '/privacidade'),
          const TextSpan(text: '.'),
        ]),
      ),
      if (_purchases.store != null) ...[
        const SizedBox(height: AppSpace.x1),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(
            onPressed: _purchases.busy ? null : _purchases.restore,
            child: const Text('Restaurar compras'),
          ),
        ),
      ],
    ];
  }

  InlineSpan _link(String text, String route) => WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Semantics(
          link: true,
          child: GestureDetector(
            onTap: () => context.go(route),
            child: Text(text,
                style: TextStyle(
                    color: context.colors.successText, fontSize: 14.4, decoration: TextDecoration.underline)),
          ),
        ),
      );

  Widget _planCard(BillingPlan plan, SubscriptionStatus status) {
    final isCurrent = plan.code == status.planCode;
    final offer = _offers[plan.priceFor(_cycle)?.storeProductId];
    final current = status.subscription;
    // Na App Store a oferta não diz se há teste; vale o que o plano promete a quem nunca testou.
    final withTrial = offer != null && current == null && !status.lifetime && plan.trialDays > 0 &&
        status.trialAvailable && (offer.trial || _purchases.store!.id == 'appstore');
    final busyHere = _purchases.busy && _selectedPlan == plan.code;
    return BillingPlanCard(
      // O preço mostrado é o que a loja cobra, mesmo que o do site mude antes.
      plan: offer == null ? plan : plan.withPrice(_cycle, offer.priceCents),
      cycle: _cycle,
      isCurrent: isCurrent,
      badge: isCurrent
          ? BillingBadge.text('Plano atual')
          : withTrial
              ? BillingBadge(
                  TextSpan(children: [
                    TextSpan(text: '${plan.trialDays}', style: monoInherit),
                    const TextSpan(text: ' dias grátis'),
                  ]),
                  pending: true)
              : null,
      action: (price) {
        if (status.lifetime || offer == null || plan.isFree) return null;
        if (current != null) {
          // Cancelada, mas ainda no período pago: a loja reativa a mesma assinatura.
          final canUpgrade = current.isStore && _purchases.store!.id == current.method && current.status != 'canceled' &&
              !isCurrent && price.totalPriceCents > current.amountCents;
          if (!canUpgrade) return null;
          return AppButton(
            label: busyHere ? 'Trocando...' : 'Subir para este plano',
            expand: true,
            onPressed: _purchases.busy ? null : () => _buy(plan, offer, upgrade: true),
          );
        }
        if (isCurrent) return null;
        return AppButton(
          label: busyHere ? 'Confirmando...' : withTrial ? 'Começar teste grátis' : 'Assinar',
          expand: true,
          onPressed: _purchases.busy ? null : () => _buy(plan, offer),
        );
      },
    );
  }
}
