import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import 'presencial_parts.dart';

/// `SecHoje.razor`: só as exceções do preparo (cada uma marca os números que afeta), como
/// se sente, PA (2ª medida opcional → média e classe AHA), FC e SpO₂.
class SecHoje extends StatelessWidget {
  const SecHoje({super.key});

  static final _feelings = PaSeg.same(['Mal', 'Cansado', 'Normal', 'Bem', 'Ótimo']);

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final pres = s.preview?.presencial;
    final today = PresencialCatalog.today.where((t) => t.key != 'ciclo' || s.sex == 'F').toList();
    final on = today.where((t) => d.hoje.contains(t.key)).toList();
    final ls = s.lastValue('pas1'), ld = s.lastValue('pad1');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        const PaHead('Hoje e sinais vitais', 'Marque só o que fugiu do preparo. Vira nota nos números afetados.'),
        PaCard(children: [
          const PaH2('Antes de medir'),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              for (final item in today)
                ChipButton(
                  selected: d.hoje.contains(item.key),
                  onPressed: () {
                    if (!d.hoje.remove(item.key)) d.hoje.add(item.key);
                    s.edit();
                  },
                  child: Text(item.name),
                ),
            ],
          ),
          if (on.isNotEmpty)
            PaAlerts([for (final item in on) '${item.name}: ${item.effect}'])
          else ...[
            const SizedBox(height: AppSpace.x1),
            const PaCallout('✓', Text('Preparo em dia'), tone: PaTone.ok),
          ],
        ]),
        PaCard(children: [
          const PaH2('Como se sente hoje'),
          PaSeg(options: _feelings, value: d.sente, onChanged: (v) => d.sente = v, full: true, label: 'Como se sente hoje'),
        ]),
        PaCard(children: [
          PaCardHead(
            title: const PaH2('Pressão arterial', bottom: 0),
            trailing: pres?.pressaoClasse != null ? PaCls(pres!.pressaoClasse!) : const PaTag('sentado, 5 min'),
          ),
          PaFgrid([
            ('Sistólica', const NumField('pas1', label: 'Sistólica', unit: 'mmHg', decimals: 0, expand: true)),
            ('Diastólica', const NumField('pad1', label: 'Diastólica', unit: 'mmHg', decimals: 0, expand: true)),
            if (d.pa2) ...[
              ('2ª sistólica', const NumField('pas2', label: '2ª sistólica', unit: 'mmHg', decimals: 0, expand: true)),
              ('2ª diastólica', const NumField('pad2', label: '2ª diastólica', unit: 'mmHg', decimals: 0, expand: true)),
            ],
          ]),
          if (d.pa2) ...[
            if (pres?.pressaoSistolica != null && pres?.pressaoDiastolica != null)
              PaNote.rich(TextSpan(children: [
                const TextSpan(text: 'Média: '),
                monoSpan('${fmtDec(pres!.pressaoSistolica!, 0)}/${fmtDec(pres.pressaoDiastolica!, 0)}', bold: true),
              ])),
          ] else
            PaLink('+ 2ª medida (1 min depois)', onTap: () {
              d.pa2 = true;
              s.activate('pas2');
            }),
          if (pres?.pressaoClasse == 'Crise') ...[
            const SizedBox(height: AppSpace.x1),
            const PaCallout('!', Text('Não faça força nem cardio hoje. Repita em 5 min e encaminhe ao médico.'),
                tone: PaTone.bad),
          ],
          if (ls != null && ld != null)
            PaNote.rich(TextSpan(children: [
              TextSpan(text: 'Em ${s.lastDate}: '),
              monoSpan('${fmtDec(ls, 0)}/${fmtDec(ld, 0)}'),
            ])),
        ]),
        PaCard(children: [
          const PaH2('Frequência e oxigenação'),
          PaFgrid(const [
            ('FC de repouso', NumField('fc', label: 'FC de repouso', unit: 'bpm', decimals: 0, showLast: true, expand: true)),
            ('SpO₂ (opcional)', NumField('spo2', label: 'SpO₂', unit: '%', decimals: 0, expand: true)),
          ]),
          if (pres?.fcMaxima case final max?)
            PaNote.rich(TextSpan(children: [
              const TextSpan(text: 'FC máx estimada: '),
              monoSpan('$max bpm', bold: true),
              if (s.age != null) ...[const TextSpan(text: ' (Tanaka, '), monoSpan('${s.age}'), const TextSpan(text: ' anos)')],
              if (s.beta)
                TextSpan(text: ' · betabloqueador: não usar FC para zonas', style: TextStyle(color: c.above)),
            ])),
        ]),
      ],
    );
  }
}
