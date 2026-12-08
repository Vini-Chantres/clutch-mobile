import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../app/format.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../form.dart';
import '../surfaces.dart';
import 'finance_ui.dart';

/// `FinanceReceiverView.razor`: receber pelo Clutch. O aluno paga por PIX no app, o gateway
/// divide na hora e o profissional saca para a chave PIX do próprio CPF/CNPJ. Três estados:
/// indisponível, ativar e ativo (saldo + saques).
class FinanceReceiverView extends StatefulWidget {
  const FinanceReceiverView({
    super.key,
    required this.api,
    required this.receiver,
    this.professionalName,
    required this.onChanged,
    required this.onMessage,
  });

  final FinanceApi api;
  final FinanceReceiver receiver;
  final String? professionalName;
  final ValueChanged<FinanceReceiver> onChanged;
  final ValueChanged<String> onMessage;

  @override
  State<FinanceReceiverView> createState() => _FinanceReceiverViewState();
}

class _FinanceReceiverViewState extends State<FinanceReceiverView> {
  late final _name = TextEditingController(text: widget.professionalName ?? '');
  final _taxId = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false;
  String? _error;

  FinanceReceiver get _r => widget.receiver;

  String get _percent {
    final p = _r.commissionPercent;
    return p == null ? '—' : '${FinanceText.decimal(p, 2)}%';
  }

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void didUpdateWidget(FinanceReceiverView old) {
    super.didUpdateWidget(old);
    _prefill();
  }

  /// O valor do saque começa com todo o disponível.
  void _prefill() {
    final a = _r.availableCents;
    if (a != null && a > 0 && _amount.text.isEmpty) _amount.text = FinanceText.amount(a);
  }

  @override
  void dispose() {
    _name.dispose();
    _taxId.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final error = _name.text.trim().isEmpty
        ? 'Informe o nome do titular.'
        : _taxId.text.trim().isEmpty
        ? 'Informe o CPF ou CNPJ.'
        : null;
    setState(() => _error = error);
    if (error != null) return;

    setState(() => _busy = true);
    final result = await widget.api.activateReceiver(ActivateReceiverRequest(_name.text.trim(), _taxId.text.trim()));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
    });
    if (!result.isSuccess) return;
    widget.onChanged(result.value!);
    widget.onMessage(
      'Recebimento pelo Clutch ativado. Agora dá para escolher "Pelo Clutch" nos planos e nas cobranças.',
    );
  }

  Future<void> _withdraw() async {
    final cents = FinanceText.parseCents(_amount.text);
    if (cents == null) {
      setState(() => _error = 'Informe o valor do saque.');
      return;
    }
    if (cents > (_r.availableCents ?? 0)) {
      setState(() => _error = 'O disponível é ${FinanceText.money(_r.availableCents ?? 0)}.');
      return;
    }
    final ok = await askConfirmation(
      context,
      title: 'Sacar',
      message: 'Sacar ${FinanceText.money(cents)} para a chave PIX do CPF/CNPJ ${_r.taxIdMasked}?',
      confirmLabel: 'Sacar',
      cancelLabel: 'Voltar',
    );
    if (!ok || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.withdraw(cents);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    _amount.clear();
    final reloaded = await widget.api.receiver();
    if (!mounted) return;
    setState(() => _busy = false);
    if (reloaded.isSuccess) widget.onChanged(reloaded.value!);
    widget.onMessage(switch (result.value!.status) {
      FinancePayoutStatus.failed =>
        'O saque falhou e o valor voltou para o saldo. Confira a chave PIX do seu CPF/CNPJ.',
      FinancePayoutStatus.pending =>
        'Saque de ${FinanceText.money(cents)} em andamento. Se não for concluído, avisamos no sino.',
      FinancePayoutStatus.completed => 'Saque de ${FinanceText.money(cents)} enviado.',
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_r.available && !_r.active) {
      return const FinCard(
        title: 'Receber pelo Clutch',
        children: [FinNote('Ainda não está liberado. Enquanto isso, cobre por fora e dê baixa em Recebi.')],
      );
    }
    if (!_r.active) return _activation();
    return _active();
  }

  Widget _activation() => FinCard(
    title: 'Receba pelo app',
    children: [
      finColumn([
        _step('1', const Text('O aluno paga por PIX dentro do Clutch.')),
        _step('2', const Text('A baixa é automática e o recibo sai sozinho.')),
        _step(
          '3',
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'O valor cai no seu saldo já sem a comissão de '),
                TextSpan(text: _percent, style: monoInherit),
                const TextSpan(text: ' e você saca quando quiser.'),
              ],
            ),
          ),
        ),
        AppTextField(
          label: 'Nome do titular',
          controller: _name,
          maxLength: 100,
          autofillHints: const [AutofillHints.name],
        ),
        AppTextField(
          label: 'CPF ou CNPJ',
          controller: _taxId,
          maxLength: 18,
          hint: '000.000.000-00',
          monoText: true,
          keyboardType: TextInputType.number,
        ),
        const FinNote(
          'O saque sempre vai para a chave PIX deste CPF/CNPJ. Confira se ela está cadastrada no seu '
          'banco. Para trocar o documento depois, fale com o suporte.',
        ),
        if (_error != null) AlertBox(_error!),
        AppButton.primary(label: 'Ativar recebimento', onPressed: _busy ? null : _activate, expand: true),
      ]),
    ],
  );

  Widget _step(String n, Widget text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: context.colors.accent, shape: BoxShape.circle),
        child: Text(
          n,
          style: mono(context, size: 13, weight: FontWeight.w700, color: context.colors.onAccent),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 14, color: context.colors.text),
          child: text,
        ),
      ),
    ],
  );

  Widget _active() {
    final c = context.colors;
    final available = _r.availableCents;
    return finColumn([
      _Kpi(
        'Disponível para saque',
        available == null ? '—' : FinanceText.money(available),
        available == null ? 'Saldo indisponível agora. Tente de novo em instantes.' : null,
      ),
      _Kpi(
        'Bloqueado',
        _r.blockedCents == null ? '—' : FinanceText.money(_r.blockedCents!),
        'Retido pelo banco até liberar',
      ),
      _Kpi('Comissão Clutch', _percent, 'Por PIX pago, com a taxa do banco incluída'),
      if (_r.debtCents > 0)
        FinCallout(
          warn: true,
          badge: '!',
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: FinanceText.money(_r.debtCents),
                  style: monoInherit.copyWith(fontWeight: FontWeight.w700),
                ),
                const TextSpan(
                  text: ' de estorno ou contestação de PIX serão descontados dos seus próximos recebimentos.',
                ),
              ],
            ),
          ),
        ),
      FinCard(
        title: 'Sacar',
        children: [
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: c.textMuted),
              children: [
                TextSpan(text: '${_r.name} · '),
                TextSpan(text: _r.taxIdMasked ?? '', style: monoInherit),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          AppTextField(label: 'Valor', controller: _amount, hint: 'R\$ 0,00', decimal: true),
          const SizedBox(height: AppSpace.x1),
          AppButton.primary(label: 'Sacar', expand: true, onPressed: _busy || (available ?? 0) <= 0 ? null : _withdraw),
          const SizedBox(height: AppSpace.x1),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: c.textMuted),
              children: const [
                TextSpan(text: 'Vai por PIX para a chave do seu CPF/CNPJ. Mínimo de '),
                TextSpan(text: 'R\$ 1,00', style: monoInherit),
                TextSpan(text: '; a taxa do banco sai do valor sacado.'),
              ],
            ),
          ),
          if (_error != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_error!)],
        ],
      ),
      FinCard(
        title: 'Saques',
        children: [
          if (_r.payouts.isEmpty) const FinNote('Nenhum saque ainda.') else for (final p in _r.payouts) _payout(p),
        ],
      ),
    ]);
  }

  Widget _payout(FinancePayout p) {
    final c = context.colors;
    final (label, bg, fg) = switch (p.status) {
      FinancePayoutStatus.completed => ('Concluído', c.successBg, c.successText),
      FinancePayoutStatus.failed => ('Falhou', c.dangerBg, c.dangerText),
      FinancePayoutStatus.pending => ('Em andamento', c.surface2, c.textMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fmtDayMonthTime(p.createdAt), style: mono(context, size: 14, weight: FontWeight.w600)),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (p.feeCents != null)
                      Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                          children: [
                            const TextSpan(text: 'taxa '),
                            TextSpan(text: FinanceText.money(p.feeCents!), style: monoInherit),
                          ],
                        ),
                      ),
                    if (p.receiptUrl != null) FinLink('comprovante', onPressed: () => openHttps(p.receiptUrl)),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FinMoney(p.amountCents, size: 14),
              const SizedBox(height: 4),
              FinPill(label, bg: bg, fg: fg),
            ],
          ),
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.eyebrow, this.value, this.sub);
  final String eyebrow, value;
  final String? sub;

  @override
  Widget build(BuildContext context) => FinCard(
    children: [
      FinEyebrow(eyebrow),
      const SizedBox(height: 4),
      Text(value, style: mono(context, size: 26, weight: FontWeight.w700)),
      if (sub != null) FinNote(sub!),
    ],
  );
}
