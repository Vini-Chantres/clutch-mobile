import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../form.dart';
import '../surfaces.dart';
import 'finance_ui.dart';

/// `FinancePaySheet.razor`: "Recebi", a baixa manual. Uma atrasada escolhe com ou sem multa e
/// juros; em lote, vai sem encargos e com a data de hoje. Fecha com a mensagem do resultado.
class FinancePaySheet extends StatefulWidget {
  const FinancePaySheet({super.key, required this.api, required this.charges, this.settings, required this.today});

  final FinanceApi api;
  final List<Charge> charges;
  final FinanceSettings? settings;
  final DateTime today;

  static String title(int count) => count > 1 ? 'Marcar $count como pagas' : 'Registrar pagamento';

  @override
  State<FinancePaySheet> createState() => _FinancePaySheetState();
}

class _FinancePaySheetState extends State<FinancePaySheet> {
  late DateTime _paidOn = widget.today;
  late FinanceMethod _method = widget.charges.isEmpty ? FinanceMethod.pix : widget.charges.first.method;
  bool _withCharges = true;
  bool _busy = false;
  String? _error;

  bool get _single => widget.charges.length == 1;

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final String message;
    if (_single) {
      final c = widget.charges.first;
      final paid = await widget.api.pay(c.id, PayChargeRequest(_paidOn, c.isLate && _withCharges, _method));
      if (!mounted) return;
      if (!paid.isSuccess) {
        setState(() {
          _busy = false;
          _error = paid.error;
        });
        return;
      }
      message =
          'Pagamento de ${FinanceText.firstName(c.studentName)} registrado: '
          '${FinanceText.money(paid.value!.paidCents ?? c.netCents)}.';
    } else {
      final batch = await widget.api.payBatch([for (final c in widget.charges) c.id]);
      if (!mounted) return;
      if (!batch.isSuccess) {
        setState(() {
          _busy = false;
          _error = batch.error;
        });
        return;
      }
      final n = batch.value!;
      message = '$n ${n == 1 ? 'cobrança marcada' : 'cobranças marcadas'} como paga${n == 1 ? '' : 's'}.';
    }
    Navigator.pop(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final charges = widget.charges;
    return finColumn([
      FinBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final ch in charges)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 14, color: c.text),
                          children: [
                            TextSpan(text: ch.studentName),
                            TextSpan(
                              text: ' · ${ch.description}',
                              style: TextStyle(color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    FinMoney(
                      _single && _withCharges ? ch.updatedCents : ch.netCents,
                      size: 14,
                      weight: FontWeight.w400,
                    ),
                  ],
                ),
              ),
            if (charges.length > 1)
              FinKv('Total', FinanceText.money(charges.fold(0, (t, ch) => t + ch.netCents)), strong: true),
          ],
        ),
      ),
      if (_single) ...[
        FinDateField(
          label: 'Data do pagamento',
          value: _paidOn,
          last: widget.today,
          onChanged: (d) => setState(() => _paidOn = d),
        ),
        AppSelect<FinanceMethod>(
          label: 'Forma',
          value: _method,
          options: [for (final m in FinanceMethod.values) (m, FinanceText.method(m))],
          onChanged: (m) => setState(() => _method = m),
        ),
        if (charges.first.isLate)
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              ChipButton(
                selected: _withCharges,
                onPressed: () => setState(() => _withCharges = true),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Com multa e juros · '),
                      TextSpan(text: FinanceText.money(charges.first.updatedCents), style: monoInherit),
                    ],
                  ),
                ),
              ),
              ChipButton(
                selected: !_withCharges,
                onPressed: () => setState(() => _withCharges = false),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Sem encargos · '),
                      TextSpan(text: FinanceText.money(charges.first.netCents), style: monoInherit),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ] else
        const FinNote(
          'Em lote, a baixa vai com a data de hoje e sem multa e juros. Para cobrar encargos, dê baixa uma a uma.',
        ),
      if (widget.settings?.autoReceipt != false)
        const FinNote('O recibo sai no app do aluno (Régua › Regras para desligar).'),
      if (_error != null) AlertBox(_error!),
      AppButton.primary(label: 'Confirmar recebimento', onPressed: _busy ? null : _confirm, expand: true),
    ]);
  }
}
