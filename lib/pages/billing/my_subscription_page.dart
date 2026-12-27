import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/billing_api.dart';
import '../../api/finance_api.dart';
import '../../api/links_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../billing/billing_models.dart';
import '../../billing/store.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../profile/profile_widgets.dart' show FactList, SectionTitle, monoFact;
import '../system_pages.dart';
import 'billing_widgets.dart';
import 'plans_page.dart';

/// `MySubscription.razor` (`/assinatura`).
class MySubscriptionPage extends StatefulWidget {
  const MySubscriptionPage({super.key});

  @override
  State<MySubscriptionPage> createState() => _MySubscriptionPageState();
}

class _MySubscriptionPageState extends State<MySubscriptionPage> {
  late final _client = context.read<ApiClient>();
  late final _api = BillingApi(_client);
  late final _isStudent = context.read<AuthState>().currentUser?.role == 'student';
  SubscriptionStatus? _status;

  /// Muda a cada troca na assinatura: os planos embutidos recarregam junto.
  int _version = 0;
  bool _loading = true, _busy = false;
  String? _error, _info;
  MyProfessional? _trainer;
  StudentFinance? _finance;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_isStudent) {
      _trainer = (await LinksApi(_client).myTrainer()).value;
      final trainer = _trainer;
      if (trainer != null) _finance = (await FinanceApi(_client).mineFor(trainer.id)).value;
    }
    await _reload();
  }

  Future<void> _reload() async {
    var result = await _api.getSubscription();
    // Renovou na loja e o aviso não chegou: confere antes de mostrar um período vencido.
    if (result.value?.subscription case final current?
        when current.isStore && (current.paidThrough?.isBefore(DateTime.now()) ?? false)) {
      result = await _api.sync();
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _status = result.value;
      } else {
        _error = result.error;
      }
      _version++;
    });
  }

  Future<void> _sync() async {
    setState(() => _busy = true);
    final result = await _api.sync();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _info = result.value!.pending == null ? null : 'O pagamento ainda não foi confirmado.';
      _status = result.value;
    });
  }

  Future<void> _cancel() async {
    final current = _status?.subscription;
    if (current == null) return;
    final until = BillingText.date(current.status == 'trialing' ? current.trialEndsAt : current.paidThrough);
    if (!await askConfirmation(context,
        title: 'Cancelar assinatura',
        message: 'A renovação será interrompida e nada mais será cobrado. Você mantém o acesso até $until.')) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _api.cancel();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _status = result.value;
      _version++;
      _info = 'Assinatura cancelada. Seu acesso continua até $until.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Minha assinatura'),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],
        if (_loading)
          const Skeleton.cards(count: 1)
        else if (status != null)
          ..._content(context, status),
      ],
    );
  }

  List<Widget> _content(BuildContext context, SubscriptionStatus status) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    Widget head(String title, Widget badge) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [SectionTitle(title), badge],
        );
    Widget gap = const SizedBox(height: AppSpace.x2);

    final summary = <Widget>[
      if (status.lifetime)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            head(status.planName ?? '',
                BillingBadge.text(status.grantEndsAt == null ? 'Acesso vitalício' : 'Período gratuito')),
            if (status.grantEndsAt != null)
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Seu plano foi liberado sem cobrança até '),
                  TextSpan(text: BillingText.date(status.grantEndsAt), style: monoInherit),
                  const TextSpan(text: '. Depois disso, assine para continuar usando.'),
                ]),
                style: muted,
              )
            else
              Text('Seu plano foi liberado sem cobrança e sem prazo de validade.', style: muted),
          ]),
        )
      else if (status.subscription case final current?)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            head(current.planName,
                BillingBadge.text(BillingText.status(current.status), pending: current.status == 'canceled')),
            FactList([
              (
                'Valor',
                Text.rich(TextSpan(children: [
                  TextSpan(text: 'R\$ ${BillingText.amount(current.amountCents)}', style: monoInherit),
                  TextSpan(text: ' · ${BillingText.cycle(current.cycle)}'),
                ])),
              ),
              ('Forma de pagamento', Text(BillingText.method(current.method))),
              if (current.status == 'trialing')
                ('Teste grátis até · primeira cobrança', monoFact(context, BillingText.date(current.trialEndsAt)))
              else
                (
                  current.status == 'canceled' || current.method == 'pix' ? 'Acesso até' : 'Próxima cobrança',
                  monoFact(context, BillingText.date(current.paidThrough)),
                ),
            ]),
            if (current.status == 'canceled')
              Text('A renovação foi cancelada. Você continua com acesso até o fim do período pago.', style: muted)
            else if (current.method == 'pix')
              Text('PIX não renova sozinho: no fim do período, assine de novo para continuar.', style: muted),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (!_isStudent) AppButton(label: 'Ver planos', onPressed: () => context.go('/planos')),
              if (current.method == 'card' && (current.status == 'active' || current.status == 'trialing'))
                ChipButton(
                  onPressed: _busy ? null : _cancel,
                  child: Text(_busy ? 'Cancelando...' : 'Cancelar assinatura'),
                ),
              if (current.isStore)
                ChipButton(
                  onPressed: () => openExternal(manageStoreUrl(current.method)),
                  child: Text(current.method == 'googleplay' ? 'Gerenciar no Google Play' : 'Gerenciar na App Store'),
                ),
            ]),
          ]),
        )
      else if (!_isStudent)
        AppCard(
          child: EmptyState(
            iconName: 'clipboard-check',
            title: status.planName != null ? 'Plano ${status.planName}' : 'Nenhuma assinatura',
            description: status.hasAccess
                ? 'Você atende 1 aluno ou paciente de graça. Assine para atender mais e usar Temporada e Endurance.'
                : 'Escolha um plano para continuar usando o CLUTCH.',
            action: AppButton(label: 'Ver planos', onPressed: () => context.go('/planos')),
          ),
        ),
    ];

    final pending = status.pending;
    return [
      for (final w in summary) ...[w, gap],
      if (pending != null) ...[
        AlertBox.rich(
          TextSpan(children: [
            const TextSpan(text: 'Há um pagamento de '),
            TextSpan(text: pending.planName, style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' (${BillingText.method(pending.method)}) aguardando confirmação. '),
          ]),
          kind: AlertKind.info,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: _busy ? null : _sync, child: const Text('Verificar agora')),
        ),
        gap,
      ],
      // Aluno com personal (PROMPT 11): quem cuida do treino é o personal, então a tela mostra
      // o acompanhamento dele e NÃO oferece os planos de IA do Clutch.
      if (_isStudent && _trainer != null)
        _coaching(context, _trainer!)
      else if (_isStudent) ...[
        // Aluno (2026-11-26): a assinatura é a porta do Plano com IA.
        if (status.lifetime || status.subscription != null) ...[
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
              const SectionTitle('Plano com IA'),
              Text('Responda algumas perguntas sobre objetivo, rotina e alimentação e receba uma sugestão de treino e dieta.',
                  style: muted),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.primary(label: 'Montar meu plano', onPressed: () => context.go('/plano-ia')),
              ),
            ]),
          ),
          gap,
        ],
        Semantics(
          header: true,
          child: Text('Planos', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.text)),
        ),
        gap,
        PlansPage(key: ValueKey(_version), embedded: true, onChanged: _reload),
      ],
    ];
  }

  Widget _coaching(BuildContext context, MyProfessional trainer) {
    final whatsapp = safeHttpLink(trainer.whatsappUrl);
    final plan = _finance?.plan;
    final due = ([...?_finance?.charges.where((c) => !c.isPaid)]..sort((a, b) => a.dueDate.compareTo(b.dueDate))).firstOrNull;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        SectionTitle('Acompanhamento com ${trainer.name}'),
        if (plan != null)
          FactList([
            (
              'Plano',
              Text.rich(TextSpan(style: TextStyle(color: context.colors.text), children: [
                TextSpan(text: '${plan.name} · '),
                TextSpan(text: FinanceText.money(plan.priceCents), style: mono(context, size: 16, color: context.colors.text)),
                TextSpan(text: '/${FinanceText.period(plan.period)}'),
              ])),
            ),
            ('Próximo vencimento', monoFact(context, due == null ? '—' : FinanceText.day(due.dueDate))),
          ]),
        Text('Combinar pagamento com seu personal.', style: TextStyle(color: context.colors.textMuted)),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          if (_finance != null) AppButton(label: 'Ver cobranças', onPressed: () => context.go('/financeiro/meu')),
          if (whatsapp != null) AppButton(label: 'WhatsApp', onPressed: () => openExternal(whatsapp)),
        ]),
      ]),
    );
  }
}
