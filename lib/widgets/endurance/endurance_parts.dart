import 'package:material_ui/material_ui.dart';

import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_logic.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

// Peças do Endurance que mais de uma tela usa (calendário, biblioteca, editor, execução).

/// Cor da zona 1–5 (`.end-z1..5` = rampa `--effort-0..4`).
Color zoneColor(BuildContext context, int zone) => context.colors.effort[zone.clamp(1, 5) - 1];

/// `EnduranceProfile.razor`: perfil de intensidade — largura = duração, altura = intensidade,
/// cor = zona. Vem pronto da API (dispensa o app de expandir repetições).
class EnduranceProfile extends StatelessWidget {
  const EnduranceProfile({super.key, required this.bars, this.large = false, this.height});

  final List<EnduranceProfileBar> bars;

  /// `.end-prof.lg`: 88 px com a linha de base.
  final bool large;

  /// Altura fora do padrão (24 / 88), como o `.end-lit .end-prof` da biblioteca (20).
  final double? height;

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final total = bars.fold<int>(0, (s, b) => s + b.seconds).clamp(1, 1 << 31);
    final top = bars.map((b) => b.intensity).fold<double>(1, (a, b) => b > a ? b : a);
    return ExcludeSemantics(
      child: Container(
        height: height ?? (large ? 88 : 24),
        decoration: large ? BoxDecoration(border: Border(bottom: BorderSide(color: c.border))) : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 1,
          children: [
            for (final bar in bars)
              Expanded(
                // `flex: segundos / total` — em milésimos para o Flex inteiro.
                flex: (bar.seconds * 1000 / total).round().clamp(1, 1000),
                child: FractionallySizedBox(
                  heightFactor: ((bar.intensity / top * 100).round().clamp(12, 100)) / 100,
                  alignment: Alignment.bottomCenter,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: zoneColor(context, bar.zone),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `EnduranceSteps.razor`: estrutura do treino só para leitura — passos e repetições (linha à
/// esquerda), duração em mono.
class EnduranceSteps extends StatelessWidget {
  const EnduranceSteps({super.key, required this.sport, required this.items});

  final String sport;
  final List<EnduranceWorkoutItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x1,
      children: [
        for (final item in items)
          if (item.isRepeat) ...[
            Padding(
              padding: const EdgeInsets.only(left: AppSpace.x1),
              child: Text('${item.count}×', style: mono(context, size: 14, weight: FontWeight.w700, color: c.sand)),
            ),
            Container(
              margin: const EdgeInsets.only(left: AppSpace.x1),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: c.border))),
              child: EnduranceSteps(sport: sport, items: item.items ?? const []),
            ),
          ] else
            EnduranceStepRow(sport: sport, step: item),
      ],
    );
  }
}

/// `.end-step`: faixa da zona, tipo e alvo, duração à direita. [trailing] = ações do editor.
class EnduranceStepRow extends StatelessWidget {
  const EnduranceStepRow({super.key, required this.sport, required this.step, this.zone, this.onTap, this.trailing});

  final String sport;
  final EnduranceWorkoutItem step;

  /// Zona da faixa; nulo = a regra do `EnduranceSteps` ([stepZone]).
  final int? zone;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final notes = step.notes;
    final main = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Text(EnduranceFormat.kindName(step.kind), style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700)),
          Text(
            '${EnduranceFormat.targetText(sport, step.target)}${notes == null || notes.trim().isEmpty ? '' : ' · $notes'}',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        ],
      ),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: zoneColor(context, zone ?? stepZone(step))),
            const SizedBox(width: 12),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: onTap == null ? main : InkWell(onTap: onTap, child: SizedBox(width: double.infinity, child: main)),
              ),
            ),
            Center(
              child: Padding(
                padding: EdgeInsets.only(left: 12, right: trailing == null ? 12 : 0),
                child: Text(EnduranceFormat.durationText(step.duration),
                    style: mono(context, size: 15, weight: FontWeight.w700, color: c.text)),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
