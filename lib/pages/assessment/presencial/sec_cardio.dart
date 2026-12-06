import 'package:material_ui/material_ui.dart';

import '../../../assessment/assessment_models.dart';
import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';
import 'sec_comp.dart' show ProtocolCard;

/// `SecCardio.Pace`: segundos por km em `m:ss`.
String paceText(int secondsPerKm) => '${secondsPerKm ~/ 60}:${(secondsPerKm % 60).toString().padLeft(2, '0')}';

/// `SecCardio.Duration`: `h:mm:ss` a partir de 1 h, senão `m:ss`.
String durationText(int seconds) => seconds >= 3600
    ? '${seconds ~/ 3600}:${(seconds % 3600 ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}'
    : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// `SecCardio.razor`: por último, para não cansar antes. Testes com público; os que usam FC
/// ficam desligados com betabloqueador. VO₂, classe, pace e zonas vêm da API.
class SecCardio extends StatelessWidget {
  const SecCardio({super.key});

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final pres = s.preview?.presencial;
    final test = PresencialCatalog.cardio.where((x) => x.key == d.cardio).firstOrNull;
    final result = test == null ? null : pres?.teste(test.api);
    final lastTest = s.last?.presencial?.testes.where((t) => PresencialCatalog.cardio.any((x) => x.api == t.tipo)).firstOrNull;

    Widget frow(String label, Widget field, {Widget? detail, bool first = false}) =>
        PaFrow(first: first, label: label, detail: detail, field: field);
    Widget inline(List<Widget> children) =>
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: children);

    List<Widget> fields(CardioTest t) => switch (t.key) {
          'cooper' => [
              frow('Distância em 12 min',
                  inline(const [PaTimer(seconds: 720, field: 'cooper'), NumField('cooper', label: 'Distância Cooper', unit: 'm', decimals: 0)]),
                  first: true),
            ],
          'tc6' => [
              frow('Distância em 6 min',
                  inline(const [PaTimer(seconds: 360, field: 'tc6'), NumField('tc6', label: 'Distância 6 min', unit: 'm', decimals: 0)]),
                  first: true),
              frow('FC no fim', const NumField('tc6_fc', label: 'FC final', unit: 'bpm', decimals: 0)),
            ],
          'rock' => [
              frow('Tempo da milha',
                  inline(const [PaTimer(field: 'rock_t', write: 'min'), NumField('rock_t', label: 'Tempo', unit: 'min')]),
                  first: true),
              frow('FC no fim', const NumField('rock_fc', label: 'FC final', unit: 'bpm', decimals: 0)),
            ],
          'banco' => [
              PaFrow(
                first: true,
                label: 'Cadência',
                detail: Text.rich(TextSpan(children: [
                  monoSpan(s.sex == 'M' ? '24' : '22'),
                  const TextSpan(text: ' subidas/min · banco '),
                  monoSpan('41 cm'),
                ])),
                field: const PaTimer(seconds: 180, field: 'banco_fc'),
              ),
              frow('FC de 5 a 20 s após', const NumField('banco_fc', label: 'FC de recuperação', unit: 'bpm', decimals: 0),
                  detail: const Text('contar 15 s × 4')),
            ],
          'c3k' => [
              frow('Tempo dos 3.000 m', const PaTimer(field: 't3k_min', write: 'ms', fieldSeconds: 't3k_s'),
                  detail: const Text('pista de 400 m = 7,5 voltas'), first: true),
              const SizedBox(height: AppSpace.x1),
              const PaFgrid([
                ('Minutos', NumField('t3k_min', label: 'Minutos', unit: 'min', decimals: 0, expand: true)),
                ('Segundos', NumField('t3k_s', label: 'Segundos', unit: 's', decimals: 0, expand: true)),
              ]),
              const SizedBox(height: AppSpace.x1),
              frow('FC no fim (opcional)', const NumField('t3k_fc', label: 'FC final', unit: 'bpm', decimals: 0)),
            ],
          'erg' => [
              const PaFgrid([
                ('VO₂máx', NumField('erg_vo2', label: 'VO₂máx', unit: 'ml/kg/min', expand: true)),
                ('FC máx', NumField('erg_fcmax', label: 'FC máx', unit: 'bpm', decimals: 0, expand: true)),
                ('LV1 · FC', NumField('erg_lv1fc', label: 'LV1 · FC', unit: 'bpm', decimals: 0, expand: true)),
                ('LV1 · vel.', NumField('erg_lv1v', label: 'LV1 · vel.', unit: 'km/h', expand: true)),
                ('LV2 · FC', NumField('erg_lv2fc', label: 'LV2 · FC', unit: 'bpm', decimals: 0, expand: true)),
                ('LV2 · vel.', NumField('erg_lv2v', label: 'LV2 · vel.', unit: 'km/h', expand: true)),
              ]),
              const PaNote('O laudo em PDF pode ir como foto extra; a leitura automática do PDF fica para depois.'),
            ],
          _ => const [],
        };

    Widget percentile(PercentilView p) => PaNote.rich(TextSpan(children: [
          const TextSpan(text: 'Percentil '),
          monoSpan(p.rotulo, bold: true),
          TextSpan(text: ' entre ${p.populacao} (${p.fonte}).'),
        ]));

    List<Widget> results(CardioTest t) {
      final run = pres?.corrida3000;
      if (t.key == 'c3k' && run != null) {
        return [
          PaLive([
            (
              'Pace médio',
              Text.rich(TextSpan(children: [
                TextSpan(text: paceText(run.paceSegundosKm), style: mono(context, size: 20.8, weight: FontWeight.w700)),
                TextSpan(text: '/km', style: mono(context, size: 11.2, color: c.textMuted)),
              ])),
              null,
              false
            ),
            ('VO₂ (VDOT)', liveValue(context, fmtDec(run.vo2)), null, false),
            ('Classe', result?.classificacao == null ? const SizedBox.shrink() : PaCls(result!.classificacao!), null, false),
          ]),
          if (result?.percentil case final p?) percentile(p),
          const PaSub('Paces de treino (min/km)'),
          PaZones([for (final p in run.paces) (p.name, '${paceText(p.fastSecondsPerKm)}–${paceText(p.slowSecondsPerKm)}')]),
          const PaSub('Previsão de prova'),
          PaZones([for (final p in run.previsoes) (p.name, '${durationText(p.seconds)} · ${paceText(p.paceSecondsPerKm)}/km')]),
        ];
      }
      if (t.key == 'tc6' && result?.resultado != null) {
        final dist = s.numOf('tc6');
        return [
          PaLive([
            ('Distância', liveValue(context, dist == null ? '—' : fmtDec(dist, 0)), null, false),
            ('% do previsto', liveValue(context, '${fmtDec(result!.resultado!, 0)}%'), null, false),
          ]),
        ];
      }
      if (result?.resultado case final vo2?) {
        final lastVo2 = lastTest?.tipo == t.api ? lastTest!.resultado : null;
        return [
          PaLive([
            ('VO₂ estimado', liveValue(context, fmtDec(vo2)), PaDelta(vo2, lastVo2, lower: false), false),
            (
              'Classificação (AHA${s.age == null ? '' : ', ${s.age} anos'})',
              result!.classificacao == null ? const SizedBox.shrink() : PaCls(result.classificacao!),
              null,
              true
            ),
          ]),
          if (result.percentil case final p?) percentile(p),
        ];
      }
      return const [];
    }

    final zones = pres?.zonasFc ?? const <FaixaFcView>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        const PaHead('Cardio e VO₂', 'Por último, para não cansar antes dos outros testes.'),
        if (pres?.pressaoClasse == 'Crise')
          const PaCallout('!', Text('Pressão de crise hoje. Pule esta seção.'), tone: PaTone.bad),
        if (d.hoje.contains('doente'))
          const PaCallout('!', Text('Aluno doente hoje. Melhor remarcar o teste.'), tone: PaTone.warn),
        PaCard(children: [
          const PaH2('Teste'),
          for (final item in PresencialCatalog.cardio)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.x1),
              child: ProtocolCard(
                name: item.name,
                audience: item.audience,
                selected: d.cardio == item.key,
                faded: item.usesHeartRate && s.beta,
                onTap: item.usesHeartRate && s.beta
                    ? null
                    : () {
                        d.cardio = d.cardio == item.key ? null : item.key;
                        s.edit();
                      },
                meta: [
                  Text.rich(TextSpan(children: [const TextSpan(text: '~'), monoSpan('${item.minutes}'), const TextSpan(text: ' min')])),
                  if (lastTest?.tipo == item.api) PaTag('Usado em ${s.lastDate}', kind: PaTagKind.last),
                  if (item.usesHeartRate && s.beta) const PaTag('usa FC · betabloqueador'),
                ],
              ),
            ),
        ]),
        if (test != null)
          PaCard(children: [
            PaH2(test.name),
            ...fields(test),
            ...results(test),
            if (zones.isNotEmpty && !s.beta) ...[
              const PaSub('Zonas de FC (Karvonen)'),
              PaZones([for (final (i, z) in zones.indexed) ('Zona ${i + 1}', '${z.de}–${z.ate} bpm')]),
            ],
          ]),
      ],
    );
  }
}
