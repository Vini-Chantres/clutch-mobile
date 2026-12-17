import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'buttons.dart';
import 'form.dart';

/// `AtendimentoModes`: atendimento do vínculo personal–aluno (PROMPT 13), valor da API e rótulo.
const atendimentoModes = [('Presencial', 'Presencial'), ('Online', 'Online'), ('Hibrido', 'Híbrido')];

String? atendimentoLabel(String? value) =>
    atendimentoModes.where((m) => m.$1.toLowerCase() == value?.toLowerCase()).firstOrNull?.$2;

/// `AtendimentoPicker.razor`: presencial, online ou híbrido. Opcional: tocar de novo no escolhido
/// limpa. Mesmo bloco no Cadastrar aluno, no convite e na ficha.
class AtendimentoPicker extends StatelessWidget {
  const AtendimentoPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.disabled = false,
    this.label = 'Atendimento (opcional)',
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final bool disabled;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(label),
          const SizedBox(height: 6),
          Semantics(
            label: label,
            child: Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                for (final (v, text) in atendimentoModes)
                  ChipButton(
                    selected: atendimentoLabel(value) == text,
                    onPressed: disabled ? null : () => onChanged(atendimentoLabel(value) == text ? null : v),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 64, minHeight: 28),
                      child: Center(widthFactor: 1, child: Text(text, textAlign: TextAlign.center)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
}
