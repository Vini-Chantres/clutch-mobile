import 'package:material_ui/material_ui.dart';

import '../models/history_period.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'surfaces.dart';

/// `PeriodFilter`: 30 dias (padrão), 60, 90 ou um intervalo escolhido. Quem usa pede à
/// API só o período avisado em [onChange]. As datas abrem o seletor nativo (Jakob).
class PeriodFilter extends StatefulWidget {
  const PeriodFilter({super.key, required this.onChange});

  final ValueChanged<HistoryPeriod> onChange;

  @override
  State<PeriodFilter> createState() => _PeriodFilterState();
}

class _PeriodFilterState extends State<PeriodFilter> {
  int _days = HistoryPeriod.presetDays.first;
  bool _custom = false;
  DateTime _from = HistoryPeriod.defaultPeriod.from;
  DateTime _to = HistoryPeriod.today;
  String? _error;

  void _selectPreset(int days) {
    if (!_custom && _days == days) return;
    setState(() {
      _custom = false;
      _days = days;
      _error = null;
    });
    widget.onChange(HistoryPeriod.lastDays(days));
  }

  // Abre já com o período que está na tela: ajustar uma ponta é o caso comum.
  void _openCustom() {
    if (_custom) return;
    final current = HistoryPeriod.lastDays(_days);
    setState(() {
      _from = current.from;
      _to = current.to;
      _custom = true;
    });
  }

  void _apply() {
    final period = HistoryPeriod(_from, _to);
    final error = period.validate();
    setState(() => _error = error);
    if (error == null) widget.onChange(period);
  }

  Future<void> _pick({required bool from}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: from ? DateTime(2000) : _from,
      lastDate: from ? _to : HistoryPeriod.today,
    );
    if (picked != null) setState(() => from ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: 'Período',
            child: Wrap(
              spacing: AppSpace.x1,
              children: [
                for (final days in HistoryPeriod.presetDays)
                  ChipButton(
                    selected: !_custom && _days == days,
                    onPressed: () => _selectPreset(days),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '$days', style: monoInherit),
                      const TextSpan(text: ' dias'),
                    ])),
                  ),
                ChipButton(selected: _custom, onPressed: _openCustom, child: const Text('Escolher período')),
              ],
            ),
          ),
          if (_custom) ...[
            const SizedBox(height: AppSpace.x1),
            Row(
              children: [
                Expanded(child: _DateField(label: 'De', date: _from, onTap: () => _pick(from: true))),
                const SizedBox(width: AppSpace.x1),
                Expanded(child: _DateField(label: 'Até', date: _to, onTap: () => _pick(from: false))),
              ],
            ),
            const SizedBox(height: AppSpace.x1),
            AppButton.primary(label: 'Aplicar', expand: true, onPressed: _apply),
            if (_error != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_error!)],
          ],
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.label, required this.date, required this.onTap});

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    String two(int v) => v.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        // Campo de data é só o botão que abre o seletor nativo; o visual é o do .form-control.
        Semantics(
          button: true,
          label: label == 'De' ? 'Data inicial' : 'Data final',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: c.fieldBg,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text('${two(date.day)}/${two(date.month)}/${date.year}', style: mono(context, size: 16)),
            ),
          ),
        ),
      ],
    );
  }
}
