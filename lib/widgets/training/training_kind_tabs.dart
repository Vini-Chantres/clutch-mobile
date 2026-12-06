import 'package:material_ui/material_ui.dart';

import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';

/// `TrainingKindTabs.razor`: Musculação | Endurance, a primeira decisão da tela de treinos.
class TrainingKindTabs extends StatelessWidget {
  const TrainingKindTabs({super.key, required this.endurance, required this.enduranceChanged});

  final bool endurance;
  final ValueChanged<bool> enduranceChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget tab(bool value, String icon, String label) {
      final selected = endurance == value;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: selected ? null : () => enduranceChanged(value),
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.quick),
              curve: AppMotion.standard,
              constraints: const BoxConstraints(minHeight: kMinTouch),
              decoration: BoxDecoration(
                color: selected ? c.raise : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(icon, size: 20, color: selected ? c.accent : c.textMuted),
                  const SizedBox(width: AppSpace.x1),
                  // Tela de 360 com fonte grande do sistema: encurta em vez de estourar.
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, color: selected ? c.text : c.textMuted)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // `.train-kind`: bloco de 4 px de respiro, linha de 1 px, raio 12, até 420 de largura.
    return Semantics(
      label: 'Tipo de treino',
      container: true,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: AppSpace.x2),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              tab(false, 'gym', 'Musculação'),
              const SizedBox(width: 4),
              tab(true, 'running', 'Endurance'),
            ]),
          ),
        ),
      ),
    );
  }
}
