import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../surfaces.dart';
import 'asaas_seal.dart';
import 'finance_ui.dart';

/// `ChargePaymentsView.razor`: pagamentos do aluno pelo app nesta cobrança. Valor, parcelas que já
/// caíram, contestação e estorno.
class ChargePaymentsView extends StatefulWidget {
  const ChargePaymentsView({super.key, required this.api, required this.payments, required this.onRefunded});

  final FinanceApi api;
  final List<ProfessionalPayment> payments;
  final ValueChanged<String> onRefunded;

  @override
  State<ChargePaymentsView> createState() => _ChargePaymentsViewState();
}

class _ChargePaymentsViewState extends State<ChargePaymentsView> {
  bool _busy = false;
  String? _error;

  Future<void> _refund(ProfessionalPayment p) async {
    final ok = await askConfirmation(
      context,
      title: 'Estornar pagamento',
      message:
          'Devolver ${FinanceText.money(p.totalCents)} ao aluno? A cobrança volta a ficar em aberto e isso não se desfaz.',
      confirmLabel: 'Estornar',
      cancelLabel: 'Voltar',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.refundPayment(p.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
    });
    if (!result.isSuccess) return;
    widget.onRefunded(
      result.value!.status == ChargePaymentStatus.refunded
          ? 'Pagamento devolvido ao aluno.'
          : 'Estorno pedido. A cobrança muda quando o Asaas concluir.',
    );
  }

  @override
  Widget build(BuildContext context) => finColumn([
    for (final p in widget.payments) _payment(p),
    if (_error != null) AlertBox(_error!),
    const AsaasSeal('Pagamento processado pelo Asaas.'),
  ]);

  Widget _payment(ProfessionalPayment p) {
    final c = context.colors;
    final (label, bg, fg) = switch (p.status) {
      ChargePaymentStatus.analyzing => ('Em análise', c.surface2, c.textMuted),
      ChargePaymentStatus.paid || ChargePaymentStatus.received => ('Pago', c.successBg, c.successText),
      ChargePaymentStatus.disputed => ('Contestado', c.dangerBg, c.dangerText),
      ChargePaymentStatus.refunded => ('Devolvido', c.surface2, c.textFaint),
      ChargePaymentStatus.canceled => ('Cancelado', c.surface2, c.textFaint),
      _ => ('Aguardando', c.surface2, c.textMuted),
    };
    return FinBox(
      child: finColumn(gap: AppSpace.x1, [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                  children: [
                    TextSpan(text: FinanceText.method(p.method)),
                    if (p.installments > 1) TextSpan(text: ' ${p.installments}x', style: monoInherit),
                  ],
                ),
              ),
            ),
            FinPill(label, bg: bg, fg: fg),
          ],
        ),
        FinKv(p.paidAt == null ? 'Aluno paga' : 'Aluno pagou', FinanceText.money(p.totalCents)),
        FinKv('Tarifa do Asaas', FinanceText.money(p.feeCents)),
        FinKv('Taxa de serviço do Clutch', FinanceText.money(p.commissionCents)),
        FinKv('Sua parte', FinanceText.money(p.professionalCents)),
        if (p.paidAt != null && p.status != ChargePaymentStatus.refunded)
          p.status == ChargePaymentStatus.received
              ? const FinKv('Já caiu', 'tudo', valueMono: false)
              : FinKv('Parcelas que já caíram', '${p.receivedInstallments}/${p.installments}'),
        if (p.status == ChargePaymentStatus.disputed)
          FinCallout(
            warn: true,
            badge: '!',
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'O cartão foi contestado. '),
                  if (p.disputeDeadline != null) ...[
                    const TextSpan(text: 'O prazo para responder é '),
                    TextSpan(text: FinanceText.day(p.disputeDeadline!), style: monoInherit),
                    const TextSpan(text: '. '),
                  ],
                  const TextSpan(text: 'Fale com o suporte do Clutch para enviar as provas do serviço.'),
                ],
              ),
            ),
          ),
        if (p.canRefund) AppButton(label: 'Estornar', expand: true, onPressed: _busy ? null : () => _refund(p)),
      ]),
    );
  }
}
