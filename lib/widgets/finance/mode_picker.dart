import 'package:material_ui/material_ui.dart';

import '../../finance/finance_models.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import 'finance_ui.dart';

/// `FinanceModePicker.razor`: como o aluno paga — pelo Clutch (PIX no app, baixa automática) ou
/// por fora (baixa manual). Pelo Clutch só fica liberado depois de ativar o recebimento.
class FinanceModePicker extends StatelessWidget {
  const FinanceModePicker({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.clutchActive,
    this.label = 'Como o aluno paga',
  });

  final FinanceMode mode;
  final ValueChanged<FinanceMode> onChanged;
  final bool clutchActive;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FinEyebrow(label),
      const SizedBox(height: AppSpace.x1),
      Semantics(
        label: label,
        container: true,
        child: Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            ChipButton(
              selected: mode == FinanceMode.clutch,
              onPressed: clutchActive ? () => onChanged(FinanceMode.clutch) : null,
              child: const Text('Pelo Clutch · PIX'),
            ),
            ChipButton(
              selected: mode == FinanceMode.outside,
              onPressed: () => onChanged(FinanceMode.outside),
              child: const Text('Por fora · baixa manual'),
            ),
          ],
        ),
      ),
      if (!clutchActive)
        const FinNote('Para cobrar pelo Clutch, ative o recebimento na aba Receber.')
      else if (mode == FinanceMode.clutch)
        const FinNote('O aluno paga por PIX no app e a baixa é automática.'),
    ],
  );
}
