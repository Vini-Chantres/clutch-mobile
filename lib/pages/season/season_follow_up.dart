import 'package:material_ui/material_ui.dart';

import '../../season/season_progress_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/training/perf_parts.dart';
import '../../season/season_models.dart' show seasonDay;

String _num(double v) => (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)).replaceAll('.', ',');

/// `SeasonFollowUp.razor`: para o personal, o sinal de semana leve (aceitar ou recusar) e, nas
/// 2 últimas semanas, a proposta da próxima temporada com o antes × depois.
class SeasonFollowUp extends StatelessWidget {
  const SeasonFollowUp({
    super.key,
    required this.progress,
    required this.busy,
    required this.onDecide,
    required this.onStartNext,
    this.newRules = false,
  });

  final SeasonProgress progress;
  final bool busy;

  /// Temporada das regras novas: a semana leve corta 40 % do volume.
  final bool newRules;
  final ValueChanged<bool> onDecide;
  final ValueChanged<SeasonNextProposal> onStartNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, fontSize: 13);
    final signal = progress.signal, next = progress.next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        if (signal != null)
          PerfCard(
            eyebrow: 'Sinal de semana leve',
            title: Text.rich(TextSpan(children: [
              const TextSpan(text: 'Deixar a semana '),
              TextSpan(text: '${signal.week}', style: mono(context, size: 19, weight: FontWeight.w800, color: c.text)),
              const TextSpan(text: ' mais leve?'),
            ])),
            children: [
              for (final r in signal.reasons) Text('• $r', style: TextStyle(color: c.text, fontSize: 14)),
              Text(
                'A semana ${signal.week} (a partir de ${seasonDay(signal.start)}) fica com cerca de ${newRules ? 40 : 30} % menos carga, '
                '1 série a menos e RIR +2. O que ainda não foi feito é trocado para o aluno.',
                style: muted,
              ),
              Wrap(
                spacing: AppSpace.x1,
                runSpacing: AppSpace.x1,
                children: [
                  AppButton(label: 'Manter normal', onPressed: busy ? null : () => onDecide(false)),
                  AppButton.primary(label: 'Deixar leve', onPressed: busy ? null : () => onDecide(true)),
                ],
              ),
            ],
          ),
        if (next != null)
          PerfCard(
            eyebrow: 'Fim da temporada',
            title: const Text('Proposta da próxima temporada'),
            children: [
              Text(
                '${next.plan.summary.weeks} semanas, de ${seasonDay(next.draft.startDate)} a ${seasonDay(next.plan.summary.end)}, '
                'com as mesmas modalidades: ${next.plan.mesocycles.map((m) => m.name).join(' → ')}.',
                style: muted,
              ),
              if (next.compare.isEmpty)
                Text('Sem duas avaliações para o antes × depois. Agende a avaliação de fim de temporada.', style: muted)
              else ...[
                Text(
                  'Antes × depois · avaliações de ${seasonDay(next.beforeAt!)} e ${seasonDay(next.afterAt!)}',
                  style: TextStyle(color: c.textMuted, fontSize: 12.5),
                ),
                Table(
                  columnWidths: const {0: FlexColumnWidth(1.3)},
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                      children: [
                        for (final (i, h) in const ['Medida', 'Antes', 'Depois', 'Diferença'].indexed)
                          _cell(Text(h, textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                              style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600))),
                      ],
                    ),
                    for (final item in next.compare)
                      TableRow(
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                        children: [
                          _cell(Text(item.label, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600))),
                          _cell(_value(context, item.before, item.unit)),
                          _cell(_value(context, item.after, item.unit)),
                          _cell(_value(
                            context,
                            item.before == null || item.after == null ? null : item.after! - item.before!,
                            item.unit,
                            signed: true,
                          )),
                        ],
                      ),
                  ],
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.primary(label: 'Começar a próxima temporada', onPressed: busy ? null : () => onStartNext(next)),
              ),
            ],
          ),
      ],
    );
  }

  static Widget _cell(Widget child) => Padding(padding: const EdgeInsets.symmetric(vertical: AppSpace.x1), child: child);

  static Widget _value(BuildContext context, double? v, String unit, {bool signed = false}) {
    final c = context.colors;
    if (v == null) return Text('—', textAlign: TextAlign.right, style: mono(context, size: 14, color: c.textMuted));
    final text = signed ? '${v >= 0 ? '+' : '−'}${_num(v.abs())}' : _num(v);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: text, style: mono(context, size: 14, color: c.text)),
        TextSpan(text: ' $unit', style: mono(context, size: 9.5, color: c.textMuted)),
      ]),
      textAlign: TextAlign.right,
    );
  }
}
