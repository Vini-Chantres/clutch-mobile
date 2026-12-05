import 'package:material_ui/material_ui.dart';

import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';

/// Tela de fase futura embutida (Endurance F7, dieta F4, avaliação F5): o mesmo cartão
/// "Em migração" das rotas pendentes.
class FuturePhaseEmbed extends StatelessWidget {
  const FuturePhaseEmbed(this.phase, {super.key});

  final int phase;

  @override
  Widget build(BuildContext context) => AppCard(
        outlined: true,
        child: EmptyState(
          iconName: 'clock',
          title: 'Em migração',
          description: 'Esta parte chega na fase F$phase.',
        ),
      );
}
