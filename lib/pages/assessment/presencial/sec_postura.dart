import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';
import 'sec_fotos.dart';

/// `SecPostura.razor`: sentar e alcançar (CSEP), ombro/quadril em três estados, tornozelo
/// joelho-parede, agachamento com braços acima e postura por vista (com a foto de lado e o
/// fio de prumo). Na reavaliação os achados da última já vêm marcados.
class SecPostura extends StatelessWidget {
  const SecPostura({super.key, this.sidePhotoUrl});
  final String? sidePhotoUrl;

  static const _triLabel = {'': '—', 'ok': 'Normal', 'lim': 'Limitado', 'dor': 'Dor'};
  static const _triNext = {'': 'ok', 'ok': 'lim', 'lim': 'dor', 'dor': ''};

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final sr = s.preview?.presencial?.teste('sentarAlcancar')?.classificacao;
    final doc = s.last?.presencial?.dadosClinicos;
    final lastSquat = clinicalList(doc, 'agachamento');
    final lastPost = clinicalList(doc, 'postura');
    final betterSquat = lastSquat.where((x) => !d.squat.contains(x)).toList();
    final betterPost = lastPost.where((x) => !d.post.contains(x)).toList();
    final lastSr = s.lastValue('sr');

    Widget tri(String key) {
      final state = d.mob[key] ?? '';
      final color = switch (state) { 'ok' => c.good, 'lim' => c.above, 'dor' => c.accent, _ => c.textMuted };
      return Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final next = _triNext[state]!;
            if (next.isEmpty) {
              d.mob.remove(key);
            } else {
              d.mob[key] = next;
            }
            s.edit();
          },
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minWidth: 88, minHeight: kMinTouch),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: state.isEmpty ? c.border : color),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(_triLabel[state]!, style: TextStyle(color: color)),
          ),
        ),
      );
    }

    Widget mob(String key, String cmKey, String label) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.x1,
          children: [tri(key), NumField(cmKey, label: '$label (cm)', unit: 'cm', small: true)],
        );

    Widget ankle(String key) {
      final cm = s.numOf(key);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          NumField(key, label: key == 'ktw_d' ? 'Tornozelo D' : 'Tornozelo E', small: true),
          if (cm != null) PaCls(cm < 10 ? 'Limitado' : 'Normal', tone: cm < 10 ? 'a' : 'g'),
        ],
      );
    }

    Widget rowName(String name, String detail) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: TextStyle(color: c.text)),
            Text(detail, style: TextStyle(color: c.textMuted, fontSize: 12)),
          ],
        );

    TableRow line(List<Widget> cells) => TableRow(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          children: [for (final w in cells) Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: w)],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PaHead('Postura e mobilidade',
            s.re ? 'Achados de ${s.lastDate} já vêm marcados. Desmarque o que melhorou.' : 'Um toque por achado.'),
        PaCard(children: [
          PaCardHead(title: const PaH2('Sentar e alcançar', bottom: 0), trailing: sr == null ? null : PaCls(sr)),
          PaFrow(
            first: true,
            label: 'Melhor de 3 tentativas',
            detail: Text.rich(TextSpan(children: [
              const TextSpan(text: 'Banco de Wells · pés no '),
              monoSpan('26 cm'),
              if (lastSr != null) ...[const TextSpan(text: ' · '), monoSpan('${fmtDec(lastSr, 0)} cm'), TextSpan(text: ' em ${s.lastDate}')],
            ])),
            field: const NumField('sr', label: 'Sentar e alcançar', unit: 'cm'),
          ),
        ]),
        PaCard(children: [
          const PaH2('Mobilidade articular', bottom: 0),
          const PaNote('Toque para alternar: Normal → Limitado → Dor · medida em cm opcional', top: 0),
          const SizedBox(height: AppSpace.x1),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.1), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
            children: [
              TableRow(children: [
                const SizedBox.shrink(),
                for (final h in ['Direito', 'Esquerdo'])
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(h, style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                  ),
              ]),
              line([rowName('Ombro', 'mãos nas costas'), mob('ombro_d', 'ombro_cm_d', 'Ombro D'), mob('ombro_e', 'ombro_cm_e', 'Ombro E')]),
              line([rowName('Quadril', 'teste de Thomas'), mob('quad_d', 'quad_cm_d', 'Quadril D'), mob('quad_e', 'quad_cm_e', 'Quadril E')]),
              line([rowName('Tornozelo', 'joelho à parede, cm'), ankle('ktw_d'), ankle('ktw_e')]),
            ],
          ),
        ]),
        PaCard(children: [
          const PaH2('Agachamento com braços acima'),
          PaChips(options: PresencialCatalog.squat, selected: d.squat),
          if (betterSquat.isNotEmpty)
            PaNote('Melhorou desde ${s.lastDate}: ${betterSquat.join(', ')}', color: c.good),
        ]),
        PaCard(children: [
          const PaH2('Postura', bottom: 0),
          if (sidePhotoUrl case final url?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.x1),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: SizedBox(
                      width: 96,
                      height: 128,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(url, fit: BoxFit.cover, semanticLabel: 'Foto de lado',
                              errorBuilder: (_, _, _) => ColoredBox(color: c.surface2)),
                          CustomPaint(painter: PhotoGridPainter(c.grid, plumb: c.accent)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PaNote('Foto de lado com fio de prumo. Compare com ${s.re ? s.lastDate : 'as próximas'}.', top: 0),
                  ),
                ],
              ),
            ),
          for (final group in PresencialCatalog.posture) ...[
            PaSub(group.view),
            PaChips(options: group.items, selected: d.post),
          ],
          if (betterPost.isNotEmpty) PaNote('Melhorou desde ${s.lastDate}: ${betterPost.join(', ')}', color: c.good),
        ]),
      ],
    );
  }
}
