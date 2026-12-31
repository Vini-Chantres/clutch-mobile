import 'package:material_ui/material_ui.dart';

import '../../api/api_result.dart';
import '../../api/finance_api.dart';
import '../../app/format.dart';
import '../../finance/finance_models.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../form.dart';
import '../surfaces.dart';
import 'charge_payments.dart';
import 'finance_ui.dart';

/// `FinanceChargeDetail.razor`: detalhe da cobrança (o "⋯"): dados, histórico e as ações que
/// mudam a cobrança. Fecha com um [SheetOutcome] (cobrar, registrar pagamento ou mensagem).
class FinanceChargeDetailView extends StatefulWidget {
  const FinanceChargeDetailView({super.key, required this.api, required this.detail, required this.today});

  final FinanceApi api;
  final ChargeDetail detail;
  final DateTime today;

  @override
  State<FinanceChargeDetailView> createState() => _FinanceChargeDetailViewState();
}

class _FinanceChargeDetailViewState extends State<FinanceChargeDetailView> {
  String? _mode;
  late DateTime _due = widget.detail.charge.dueDate;
  final _discount = TextEditingController();
  bool _busy = false;
  String? _error;

  List<ProfessionalPayment> _payments = const [];

  Charge get _c => widget.detail.charge;

  @override
  void initState() {
    super.initState();
    if (_c.mode == FinanceMode.clutch) _loadPayments();
  }

  /// Cancelado é o aluno trocando de forma: não interessa ao profissional.
  Future<void> _loadPayments() async {
    final list = (await widget.api.chargePayments(_c.id)).value;
    if (!mounted || list == null) return;
    setState(() => _payments = [for (final p in list) if (p.status != ChargePaymentStatus.canceled) p]);
  }

  @override
  void dispose() {
    _discount.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ApiResult<Charge>> Function() action, String message) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action();
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    Navigator.pop(context, SheetOutcome(message: message));
  }

  void _saveDiscount() {
    final cents = FinanceText.parseCents(_discount.text);
    if (cents == null) {
      setState(() => _error = 'Informe o valor do desconto.');
      return;
    }
    _run(() => widget.api.discount(_c.id, cents), 'Desconto aplicado.');
  }

  Future<void> _cancel() async {
    final ok = await askConfirmation(
      context,
      title: 'Cancelar cobrança',
      message: 'Cancelar ${_c.description} de ${_c.studentName}? A régua para e ela sai das listas.',
      confirmLabel: 'Cancelar cobrança',
      cancelLabel: 'Voltar',
    );
    if (ok) await _run(() => widget.api.cancel(_c.id), 'Cobrança cancelada.');
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final colors = context.colors;
    return finColumn([
      FinBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              c.studentName,
              style: TextStyle(fontWeight: FontWeight.w700, color: colors.text),
            ),
            Text(c.description, style: TextStyle(fontSize: 13, color: colors.textMuted)),
            const SizedBox(height: AppSpace.x1),
            Align(alignment: Alignment.centerLeft, child: FinStatusPill(c, widget.today)),
            const SizedBox(height: AppSpace.x1),
            FinKv('Vencimento', fmtDate(c.dueDate)),
            FinKv('Valor', FinanceText.money(c.amountCents)),
            if (c.discountCents > 0) FinKv('Desconto', '−${FinanceText.money(c.discountCents)}'),
            if (c.isLate) ...[
              FinKv('Multa e juros', FinanceText.money(c.fineCents + c.interestCents)),
              FinKv('Valor atualizado', FinanceText.money(c.updatedCents), strong: true),
            ],
            if (c.isPaid) ...[
              FinKv('Pago em', '${FinanceText.day(c.paidOn!)} · ${FinanceText.method(c.method)}'),
              FinKv(
                'Valor pago',
                '${FinanceText.money(c.paidCents ?? c.netCents)}${c.paidWithCharges ? ' (com encargos)' : ''}',
              ),
              if (c.paidByClutch && _payments.isEmpty && c.professionalShareCents != null)
                FinKv('Sua parte (no saldo)', FinanceText.money(c.professionalShareCents!), strong: true),
            ],
            FinKv('Como paga', FinanceText.howPays(c.mode, c.method), valueMono: false),
          ],
        ),
      ),
      if (_payments.isNotEmpty)
        ChargePaymentsView(
          api: widget.api,
          payments: _payments,
          onRefunded: (m) => Navigator.pop(context, SheetOutcome(message: m)),
        ),
      if (widget.detail.events.isNotEmpty) FinHistory(widget.detail.events),
      if (_mode == 'vencimento') ...[
        FinDateField(label: 'Novo vencimento', value: _due, onChanged: (d) => setState(() => _due = d)),
        AppButton.primary(
          label: 'Salvar',
          onPressed: _busy ? null : () => _run(() => widget.api.changeDue(c.id, _due), 'Vencimento alterado.'),
        ),
        const FinNote('A régua recomeça a partir da nova data.'),
      ] else if (_mode == 'desconto') ...[
        AppTextField(label: 'Desconto', controller: _discount, hint: 'R\$ 0,00', decimal: true),
        AppButton.primary(label: 'Salvar', onPressed: _busy ? null : _saveDiscount),
      ],
      if (_error != null) AlertBox(_error!),
      if (c.isPaid && _payments.isNotEmpty)
        const SizedBox.shrink()
      else if (c.isPaid && c.paidByClutch)
        const FinNote(
          'Pago pelo app: o valor já foi dividido e a baixa não se desfaz aqui. '
          'Se precisar devolver, fale com o suporte.',
        )
      else if (c.isPaid)
        AppButton(
          label: 'Desfazer baixa',
          expand: true,
          onPressed: _busy ? null : () => _run(() => widget.api.undo(c.id), 'Baixa desfeita.'),
        )
      else
        finColumn(gap: AppSpace.x1, [
          AppButton.primary(
            label: 'Cobrar',
            expand: true,
            onPressed: () => Navigator.pop(context, SheetOutcome(charge: c)),
          ),
          AppButton(label: 'Mudar vencimento', expand: true, onPressed: () => setState(() => _mode = 'vencimento')),
          AppButton(label: 'Dar desconto', expand: true, onPressed: () => setState(() => _mode = 'desconto')),
          AppButton(
            label: 'Registrar pagamento',
            expand: true,
            onPressed: () => Navigator.pop(context, SheetOutcome(pay: c)),
          ),
          AppButton.danger(label: 'Cancelar cobrança', expand: true, onPressed: _busy ? null : _cancel),
        ]),
    ]);
  }
}
