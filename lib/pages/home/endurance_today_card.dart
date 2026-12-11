import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/dashboard_api.dart';
import '../../endurance/endurance_format.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/training/perf_parts.dart';
import '../endurance/endurance_ui.dart';

/// Endurance de hoje no início (`.home-endurance` do APP), para qualquer papel. A API manda só o
/// primeiro pendente do dia; feito, a próxima carga do início já traz o seguinte.
class EnduranceTodayCard extends StatelessWidget {
  const EnduranceTodayCard({super.key, required this.workout});

  final NextEnduranceWorkout workout;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = workout;
    final eyebrow = [
      'Endurance de hoje',
      EnduranceFormat.sportName(w.sport),
      if (w.plannedStartTime != null) w.plannedStartTime!,
      if (w.totalToday > 1) '${w.position} de ${w.totalToday}',
    ].join(' · ');
    return EndCard(
      head: Row(spacing: 12, children: [
        sportBlock(context, w.sport),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            PerfEyebrow(eyebrow),
            Text(w.name, style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w800)),
          ]),
        ),
      ]),
      children: [
        EndStats([
          ('Duração', bigValue(context, EnduranceFormat.duration(w.estimatedDurationSeconds))),
          ('Distância', bigValue(context, EnduranceFormat.distance(w.estimatedDistanceMeters?.toDouble()))),
        ]),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          if (w.hasStructure)
            AppButton.primary(
                label: 'Iniciar no app',
                icon: const AppIcon('play', size: 20),
                onPressed: () => context.go('/endurance/executar/${w.id}')),
          AppButton(label: 'Ver no calendário', onPressed: () => context.go('/treinos/endurance')),
        ]),
      ],
    );
  }
}
