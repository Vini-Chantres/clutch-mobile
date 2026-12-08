import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';

/// `SecMedidas.razor`: 14 perímetros, D e E (ou só D). O teclado avança sozinho; o boneco
/// marca a medida atual; lados com 1,5 cm ou mais de diferença viram aviso.
class SecMedidas extends StatelessWidget {
  const SecMedidas({super.key});

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final measures = PresencialCatalog.measures.where((m) => d.lados || !m.isLeft).toList();
    final active = s.activeKey;
    final current = active != null && active.startsWith('m_')
        ? active.substring(2)
        : (measures.where((m) => s.numOf('m_${m.key}') == null).firstOrNull ?? measures.first).key;
    final asym = s.asymmetries();

    final lines = StringBuffer();
    for (final m in measures) {
      final isCur = m.key == current;
      final color = isCur ? c.accent : s.numOf('m_${m.key}') != null ? c.good : c.textFaint;
      lines.write('<line x1="${m.x1}" x2="${m.x2}" y1="${m.y}" y2="${m.y}" stroke="${svgColor(color)}" '
          'stroke-width="${isCur ? 3 : 2}"/>');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        const PaHead('Medidas', 'Toque no primeiro campo e vá ditando. O teclado avança sozinho.'),
        PaCard(children: [
          PaToggle(
            title: 'Medir os dois lados',
            detail: d.lados ? 'Braço, antebraço, coxa e panturrilha: D e E' : 'Só o lado direito (2 min a menos)',
            trailing: PaSwitch(value: d.lados, onChanged: (v) => d.lados = v, label: 'Dois lados'),
          ),
        ]),
        PaCard(children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BodyFigure(width: 84, height: 180, overlay: lines.toString()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    for (var i = 0; i < measures.length; i++)
                      PaFrow(
                        first: i == 0,
                        label: measures[i].name,
                        detail: switch (s.lastValue('m_${measures[i].key}')) {
                          final l? => Text('${fmtDec(l)} em ${s.lastDate}', style: monoInherit),
                          null => null,
                        },
                        field: NumField('m_${measures[i].key}', label: measures[i].name, unit: 'cm', small: true),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ]),
        if (asym.isNotEmpty)
          PaCallout(
            '↔',
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Lados diferentes: '),
              for (var i = 0; i < asym.length; i++) ...[
                if (i > 0) const TextSpan(text: ' · '),
                TextSpan(text: '${asym[i].name} ${asym[i].diff > 0 ? 'D' : 'E'} '),
                monoSpan('+${fmtDec(asym[i].diff.abs())} cm'),
              ],
            ])),
          ),
      ],
    );
  }
}
