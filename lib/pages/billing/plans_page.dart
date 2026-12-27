import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/billing_api.dart';
import '../../app/format.dart';
import '../../billing/billing_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../profile/profile_widgets.dart' show SectionTitle;
import '../system_pages.dart';
import 'billing_widgets.dart';
import 'clients_over_base.dart';

/// O checkout vem da nossa API, mas é um endereço de fora: só https absoluto abre.
String? safeCheckoutUrl(String? url) {
  final safe = safeHttpLink(url);
  return safe != null && Uri.parse(safe).scheme == 'https' ? safe : null;
}

/// QR do PIX: aceita o base64 puro ou o `data:image/png;base64,...` que vai no `<img src>`.
Uint8List? decodePixQr(String? value) {
  if (value == null || value.isEmpty) return null;
  final comma = value.indexOf(',');
  try {
    return base64Decode(value.startsWith('data:') && comma >= 0 ? value.substring(comma + 1) : value);
  } on FormatException {
    return null;
  }
}

/// Abre a página do gateway fora do app. Trocável nos testes.
typedef OpenCheckout = Future<bool> Function(Uri url);

Future<bool> _openExternal(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// `Plans.razor` (`/planos`). Dentro de "Minha assinatura" (aluno) entra [embedded]: sem
/// título e sem o aviso "Ver minha assinatura".
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, this.embedded = false, this.onChanged, this.openCheckout = _openExternal});

  final bool embedded;

  /// A assinatura mudou (PIX pago, upgrade): a página de fora recarrega.
  final VoidCallback? onChanged;
  final OpenCheckout openCheckout;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  static const _methods = ['card', 'pix'];

  late final _api = BillingApi(context.read<ApiClient>());
  List<BillingPlan>? _plans;
  SubscriptionStatus? _status;
  CheckoutResult? _pix;
  PendingUpgrade? _upgrade;
  String _cycle = 'monthly';
  String _method = 'card';
  String? _selectedPlan;
  bool _loading = true, _busy = false, _copied = false, _syncing = false;
  String? _error, _info;
  Timer? _polling;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _polling?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final plansF = _api.listPlans();
    final statusF = _api.getSubscription();
    final plans = await plansF;
    final status = await statusF;
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!plans.isSuccess || !status.isSuccess) {
        _error = plans.error ?? status.error;
        return;
      }
      _plans = plans.value;
      _status = status.value;
      // Com assinatura em vigor, a tela mostra o ciclo e a forma dela: o upgrade não troca nenhum dos dois.
      if (_status!.subscription case final current?) {
        _cycle = current.cycle;
        _method = current.method;
      }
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

  Future<void> _upgradeTo(BillingPlan plan, BillingPlanPrice price) async {
    final pix = _status?.subscription?.method == 'pix';
    final message = pix
        ? 'No PIX, você paga só a diferença proporcional ao que falta do período, e o plano ${plan.name} passa a valer assim que o pagamento cair.'
        : 'O plano ${plan.name} vale a partir de agora, sem cobrança extra. Na próxima cobrança, o valor passa a ser R\$ ${BillingText.amount(price.totalPriceCents)} ${BillingText.period(price.cycle)}.';
    if (!await askConfirmation(context,
        title: 'Subir de plano',
        message: message,
        confirmLabel: pix ? 'Gerar PIX' : 'Subir de plano',
        cancelLabel: 'Agora não')) {
      return;
    }
    setState(() {
      _busy = true;
      _selectedPlan = plan.code;
      _error = null;
    });
    final result = await _api.upgrade(plan.code);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    final status = result.value!;
    setState(() => _status = status);
    if (status.pendingUpgrade case final pending? when pending.pixCode != null && status.subscription != null) {
      // PIX: o plano só muda quando a diferença for paga; o QR reaproveita a tela do checkout.
      setState(() {
        _upgrade = pending;
        _pix = CheckoutResult(
          subscriptionId: status.subscription!.id,
          method: 'pix',
          pixCode: pending.pixCode,
          pixQrCodeBase64: pending.pixQrCodeBase64,
          pixExpiresAt: pending.pixExpiresAt,
        );
      });
      _startPolling();
      return;
    }
    setState(() => _info = 'Pronto! Você agora está no plano ${plan.name}.');
    widget.onChanged?.call();
  }

  Future<void> _subscribe(BillingPlan plan) async {
    setState(() {
      _busy = true;
      _selectedPlan = plan.code;
      _error = null;
    });
    final result = await _api.startCheckout(plan.code, _cycle, _method);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    final checkout = result.value!;
    if (checkout.checkoutUrl != null) {
      // Cartão: o pagamento acontece na página do gateway, fora do app. A volta do gateway
      // vai para o site; aqui o app segue para o retorno, que confere com a API.
      final url = safeCheckoutUrl(checkout.checkoutUrl);
      final opened = url != null && await widget.openCheckout(Uri.parse(url));
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _busy = false;
          _error = 'Não foi possível abrir a página de pagamento.';
        });
        return;
      }
      context.go('/assinatura/retorno');
      return;
    }
    setState(() {
      _busy = false;
      _pix = checkout;
    });
    _startPolling();
  }

  void _startPolling() {
    _polling?.cancel();
    _polling = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (_syncing) return;
      if (await _syncPix()) _polling?.cancel();
    });
  }

  Future<void> _checkPix() async {
    setState(() {
      _busy = true;
      _info = null;
    });
    final done = await _syncPix();
    if (!mounted) return;
    setState(() {
      if (!done) _info = 'Ainda não recebemos o pagamento. Se já pagou, ele costuma cair em alguns segundos.';
      _busy = false;
    });
  }

  /// Confere o PIX; devolve verdadeiro quando não há mais nada a esperar.
  Future<bool> _syncPix() async {
    _syncing = true;
    final result = await _api.sync();
    _syncing = false;
    if (!mounted) return true;
    if (!result.isSuccess) return false;
    final status = result.value!;
    _status = status;

    if (_upgrade case final upgrade?) {
      if (status.pendingUpgrade != null) return false;
      final done = status.planCode == upgrade.planCode;
      setState(() {
        _pix = null;
        _upgrade = null;
        _info = done
            ? 'Pronto! Você agora está no plano ${upgrade.planName}.'
            : 'O PIX da diferença venceu sem pagamento. Peça a troca de novo para gerar outro.';
      });
      if (done) widget.onChanged?.call();
      return true;
    }

    if (status.subscription?.id == _pix?.subscriptionId) {
      _polling?.cancel();
      // Já em /assinatura, navegar para ela não recarrega nada: quem está fora avisa.
      if (widget.embedded) {
        widget.onChanged?.call();
      } else {
        context.go('/assinatura');
      }
      return true;
    }

    if (status.pending?.id != _pix?.subscriptionId) {
      // Venceu sem pagamento: volta para a escolha, com um novo QR a um clique.
      setState(() {
        _pix = null;
        _info = 'O PIX venceu sem pagamento. Gere um novo para continuar.';
      });
      return true;
    }
    return false;
  }

  Future<void> _copyPix() async {
    final code = _pix?.pixCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) setState(() => _copied = true);
  }

  void _closePix() {
    _polling?.cancel();
    setState(() {
      _pix = null;
      _upgrade = null;
      _copied = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (!widget.embedded) ...[const PageTitle('Planos'), const SizedBox(height: AppSpace.x2)],
      if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
      if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],
      if (_loading)
        const Skeleton.cards(count: 3)
      else if (_pix != null)
        _pixCard(context, _pix!)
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

  /// PIX avulso: o QR fica na tela até o pagamento cair; a confirmação é conferida sozinha a
  /// cada poucos segundos, e o botão só antecipa a conferência.
  Widget _pixCard(BuildContext context, CheckoutResult pix) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    final qr = decodePixQr(pix.pixQrCodeBase64);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (_upgrade case final upgrade?) ...[
            const SectionTitle('Pague a diferença com PIX'),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: 'R\$ ${BillingText.amount(upgrade.amountCents)}', style: monoInherit),
                TextSpan(
                    text: ' pelo que falta do período. O plano ${upgrade.planName} passa a valer assim que o pagamento cair.'),
              ]),
              style: muted,
            ),
          ] else
            const SectionTitle('Pague com PIX'),
          Text('Escaneie o QR no app do seu banco ou use o código copia e cola.', style: muted),
          if (qr != null)
            Semantics(
              image: true,
              label: 'QR code do PIX',
              child: Image.memory(qr,
                  width: 240,
                  height: 240,
                  filterQuality: FilterQuality.none,
                  // QR ilegível não derruba a tela: o copia e cola continua logo abaixo.
                  errorBuilder: (_, _, _) => const SizedBox(width: 240, height: 240)),
            ),
          Semantics(
            label: 'Código PIX copia e cola',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: SelectableText(pix.pixCode ?? '', style: mono(context, size: 12.8)),
            ),
          ),
          if (pix.pixExpiresAt case final expires?)
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Válido até '),
                TextSpan(text: fmtTime(expires), style: monoInherit),
                const TextSpan(text: '.'),
              ]),
              style: muted,
            ),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(label: _copied ? 'Código copiado' : 'Copiar código', onPressed: _copyPix),
              ChipButton(onPressed: _busy ? null : _checkPix, child: const Text('Já paguei')),
              ChipButton(onPressed: _busy ? null : _closePix, child: const Text('Escolher outro plano')),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _choice(BuildContext context, List<BillingPlan> plans, SubscriptionStatus status) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    final hasSubscription = status.subscription != null;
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
                  TextSpan(
                      text: current.method == 'pix'
                          ? 'Pode subir para um plano maior no mesmo ciclo pagando só a diferença proporcional ao que falta do período. '
                          : 'Pode subir para um plano maior no mesmo ciclo: vale na hora, e o valor novo entra na próxima cobrança. '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Semantics(
                      link: true,
                      child: GestureDetector(
                        onTap: () => context.go('/assinatura'),
                        child: Text('Ver minha assinatura',
                            style: TextStyle(
                                color: c.successText, fontSize: 14.4, decoration: TextDecoration.underline)),
                      ),
                    ),
                  ),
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

    return [
      if (notice != null) ...[notice, const SizedBox(height: AppSpace.x2)],
      BillingCycleToggle(
        value: _cycle,
        plans: plans,
        disabled: hasSubscription,
        onChanged: (v) => setState(() => _cycle = v),
      ),
      Semantics(
        label: 'Forma de pagamento',
        child: Wrap(spacing: AppSpace.x1, children: [
          for (final method in _methods)
            ChipButton(
              selected: method == _method,
              onPressed: hasSubscription ? null : () => setState(() => _method = method),
              child: Text(BillingText.method(method)),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Text(
        _method == 'card'
            ? 'Renova sozinho no fim de cada período. Cancele quando quiser; o acesso segue até o fim do que já foi pago.'
            : 'Paga um período de uma vez, sem renovação automática. Ao vencer, é só pagar de novo.',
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
      if (status.trialAvailable && _method == 'card')
        Text(
          'No teste grátis o cartão é cadastrado, mas nada é cobrado agora. A primeira cobrança acontece no fim do teste, e você pode cancelar antes.',
          style: muted,
        ),
    ];
  }

  Widget _planCard(BillingPlan plan, SubscriptionStatus status) {
    final isCurrent = plan.code == status.planCode;
    final withTrial = !plan.isFree && plan.trialDays > 0 && _method == 'card' && status.trialAvailable;
    final busyHere = _busy && _selectedPlan == plan.code;
    return BillingPlanCard(
      plan: plan,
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
        if (status.lifetime) return null;
        if (status.subscription case final subscription?) {
          if (plan.isFree || isCurrent || price.totalPriceCents <= subscription.amountCents) return null;
          return AppButton(
            label: busyHere ? 'Trocando...' : 'Subir para este plano',
            expand: true,
            onPressed: _busy ? null : () => _upgradeTo(plan, price),
          );
        }
        if (plan.isFree || isCurrent) return null;
        return AppButton(
          label: busyHere ? 'Abrindo pagamento...' : withTrial ? 'Começar teste grátis' : 'Assinar',
          expand: true,
          onPressed: _busy ? null : () => _subscribe(plan),
        );
      },
    );
  }
}
