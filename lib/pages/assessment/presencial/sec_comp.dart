import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';

/// `SecComp.razor`: protocolo pelo público (indicado, usado na última, fora da faixa), dobras
/// em rodízio com 3ª medida só quando preciso, fita, laudo ou bioimpedância. O % ao vivo vem
/// do cálculo da API — o mesmo número que vai ser gravado.
class SecComp extends StatefulWidget {
  const SecComp({super.key});

  @override
  State<SecComp> createState() => _SecCompState();
}

class _SecCompState extends State<SecComp> {
  bool _picking = false;

  static final _densities = PaSeg.same(['Siri', 'Brozek']);
  static final _reports = PaSeg.same(['DEXA', 'Bod Pod', 'Hidrostática']);

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final protocol = PresencialCatalog.protocolByKey(d.method);
    final recommended = PresencialCatalog.protocolByApi(s.preview?.presencial?.protocoloIndicado)?.key;
    final lastMethod = PresencialCatalog.protocolByApi(s.last?.composition?.bodyFatMethod);
    final pick = protocol == null || _picking;
    final comp = s.preview?.composition;
    final lastComp = s.last?.composition;
    final kg = s.numOf('peso'), hcm = s.height;
    final imc = kg != null && hcm != null && hcm > 0 ? kg / (hcm / 100 * hcm / 100) : null;
    final ordered = [
      ...PresencialCatalog.protocols.where((p) => p.key == recommended),
      ...PresencialCatalog.protocols.where((p) => p.key != recommended),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PaHead(
          'Composição corporal',
          s.re && lastMethod != null
              ? 'Mesmo protocolo de ${s.lastDate} para comparar certo.'
              : 'Escolha o protocolo pelo público. Toque no campo e digite.',
        ),
        PaCard(children: [
          PaFgrid([
            ('Peso', const NumField('peso', label: 'Peso', unit: 'kg', showLast: true, expand: true)),
            (
              'Estatura',
              PresencialFields.heightFromProfile(s) && s.avaliado.altura != null
                  ? _StaticField(fmtDec(s.avaliado.altura!, 0), 'cm')
                  : const NumField('altura', label: 'Estatura', unit: 'cm', decimals: 0, expand: true),
            ),
          ]),
          PaNote.rich(TextSpan(children: [
            const TextSpan(text: 'IMC '),
            monoSpan(imc == null ? '—' : fmtDec(imc)),
            if (lastComp?.weight case final lw?) ...[
              const TextSpan(text: ' · última '),
              monoSpan(fmtDec(lw)),
              TextSpan(text: ' kg em ${s.lastDate}'),
            ],
          ])),
        ]),
        if (pick)
          PaCard(children: [
            PaCardHead(
              title: const PaH2('Protocolo', bottom: 0),
              trailing: protocol != null ? PaLink('Fechar', onTap: () => setState(() => _picking = false)) : null,
            ),
            const PaSub('Adipômetro', top: 0),
            for (final p in ordered.where((p) => p.kind == ProtocolKind.skinfold)) _card(context, s, p, recommended, lastMethod),
            const PaSub('Sem adipômetro'),
            for (final p in ordered.where((p) => p.kind != ProtocolKind.skinfold)) _card(context, s, p, recommended, lastMethod),
          ])
        else ...[
          PaCard(children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const PaEyebrow('Protocolo'),
                      Text(protocol.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                      Text(protocol.audience, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                    ],
                  ),
                ),
                PaLink('Trocar', onTap: () => setState(() => _picking = true)),
              ],
            ),
            if (lastMethod != null && lastMethod.key != protocol.key) ...[
              const SizedBox(height: AppSpace.x1),
              PaCallout('!', Text('Diferente de ${s.lastDate} (${lastMethod.name}). A comparação vai mostrar o aviso.'),
                  tone: PaTone.warn),
            ],
          ]),
          if (protocol.kind == ProtocolKind.skinfold) _skinfolds(context, s, protocol),
          if (protocol.kind == ProtocolKind.navy)
            PaCard(children: [
              const PaH2('Medidas da fórmula', bottom: 0),
              for (final (i, key) in PresencialFields.navyMeasures(s.sex).indexed)
                PaFrow(
                  first: i == 0,
                  label: PresencialCatalog.measures.firstWhere((m) => m.key == key).name,
                  field: NumField('m_$key',
                      label: PresencialCatalog.measures.firstWhere((m) => m.key == key).name, unit: 'cm', showLast: true),
                ),
              const PaNote('Os mesmos valores aparecem em Medidas; não precisa medir de novo.'),
            ]),
          if (protocol.kind == ProtocolKind.external)
            PaCard(children: [
              const PaH2('Resultado do laudo'),
              PaSeg(
                options: _reports,
                value: d.ext,
                onChanged: (v) => d.ext = v ?? 'DEXA',
                allowClear: false,
                full: true,
                label: 'Tipo de laudo',
              ),
              const PaFrow(
                first: true,
                label: '% gordura',
                field: NumField('ext_gc', label: '% gordura do laudo', unit: '%'),
              ),
            ]),
        ],
        if (protocol != null && protocol.kind != ProtocolKind.bio)
          PaCard(children: [
            PaToggle(
              title: 'Também tenho bioimpedância',
              detail: 'Entra como referência, ao lado do principal',
              trailing: PaSwitch(value: d.bia, onChanged: (v) => d.bia = v, label: 'Bioimpedância'),
            ),
          ]),
        if (protocol != null && (protocol.kind == ProtocolKind.bio || d.bia))
          PaCard(children: [
            PaCardHead(
              title: const PaH2('Bioimpedância', bottom: 0),
              trailing: PaTag(protocol.kind == ProtocolKind.bio ? 'principal' : 'referência'),
            ),
            if (d.hoje.any((h) => h == 'comeu' || h == 'alcool' || h == 'treinou')) ...[
              const PaCallout('!', Text('Preparo fora do padrão hoje. O número fica marcado como menos confiável.'),
                  tone: PaTone.warn),
              const SizedBox(height: 12),
            ],
            const PaFgrid([
              ('% gordura', NumField('bia_gc', label: '% gordura', unit: '%', expand: true)),
              ('Massa muscular', NumField('bia_mm', label: 'Massa muscular', unit: 'kg', expand: true)),
              ('Água', NumField('bia_agua', label: 'Água', unit: '%', expand: true)),
              ('Visceral', NumField('bia_visc', label: 'Visceral', unit: 'nível', decimals: 0, expand: true)),
              ('TMB', NumField('bia_tmb', label: 'TMB', unit: 'kcal', decimals: 0, expand: true)),
              ('Ângulo de fase', NumField('bia_af', label: 'Ângulo de fase', unit: '°', expand: true)),
            ]),
            const PaNote('Deixe em branco o que o aparelho não mostra.'),
          ]),
        if (comp?.bodyFatPercent case final fat?)
          PaCard(children: [
            PaCardHead(
              title: const PaH2('Resultado', bottom: 0),
              trailing: s.preview?.presencial?.zonaGordura == null ? null : PaEyebrow(s.preview!.presencial!.zonaGordura!),
            ),
            PaLive([
              ('% gordura', liveValue(context, fmtDec(fat)), PaDelta(fat, lastComp?.bodyFatPercent, lower: true), false),
              ('Massa gorda', liveValue(context, comp!.fatMass == null ? '—' : fmtDec(comp.fatMass!)), null, false),
              (
                'Massa magra',
                liveValue(context, comp.leanMass == null ? '—' : fmtDec(comp.leanMass!)),
                PaDelta(comp.leanMass, lastComp?.leanMass, lower: false),
                false
              ),
            ]),
          ]),
      ],
    );
  }

  Widget _skinfolds(BuildContext context, PresencialSession s, Protocol protocol) {
    final c = context.colors;
    final d = s.draft;
    final sites = protocol.sitesFor(s.sex);
    final active = s.activeKey;
    final current = active != null && active.startsWith('sf_')
        ? active.split('_')[1]
        : sites.where((x) => PresencialFields.siteValue(s, x) == null).firstOrNull ?? sites.first;
    final site = PresencialCatalog.skinfold(current);

    final dots = StringBuffer();
    for (final x in sites) {
      final info = PresencialCatalog.skinfold(x);
      final isCur = x == current;
      final done = PresencialFields.siteValue(s, x) != null;
      final color = isCur ? c.accent : done ? c.good : c.textFaint;
      // Ponto das costas sem marcação: contorno tracejado (`.pa-sfdot.back`).
      final back = info.back && !isCur && !done;
      dots.write('<circle cx="${info.x}" cy="${info.y}" r="${isCur ? 5.5 : 4}" '
          '${back ? 'fill="none" stroke="${svgColor(c.textMuted)}" stroke-dasharray="2 2"' : 'fill="${svgColor(color)}"'}/>');
    }

    TextStyle th() => TextStyle(color: c.textMuted, fontSize: 13.6, fontWeight: FontWeight.w600);
    Widget cell(Widget child) => Padding(padding: const EdgeInsets.all(4), child: child);

    return PaCard(children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BodyFigure(width: 96, height: 205, overlay: dots.toString()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PaTag('${site.direction}${site.back ? ' · costas' : ''}'),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(site.name, style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700)),
                ),
                Text(site.where, style: TextStyle(color: c.text)),
                const PaNote('Lado direito · pince 1 cm acima e leia em 2 s'),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Table(
        columnWidths: const {0: FlexColumnWidth(1.4), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth(), 4: IntrinsicColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [
            for (final h in ['Dobra (mm)', '1ª', '2ª', '3ª', 'Valor']) cell(Text(h, style: th())),
          ]),
          for (final x in sites)
            TableRow(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
              children: [
                cell(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(PresencialCatalog.skinfold(x).name,
                        style: TextStyle(
                            color: x == current ? c.accent : c.text,
                            fontWeight: x == current ? FontWeight.w700 : FontWeight.w400,
                            fontSize: 13.6)),
                    if (s.lastValue('sf_$x') case final l?) Text(fmtDec(l), style: mono(context, size: 12, color: c.textMuted)),
                  ],
                )),
                cell(NumField('sf_${x}_1', label: '${PresencialCatalog.skinfold(x).name} 1ª', small: true, expand: true)),
                cell(NumField('sf_${x}_2', label: '${PresencialCatalog.skinfold(x).name} 2ª', small: true, expand: true)),
                cell(PresencialFields.needsThird(s, x) || s.numOf('sf_${x}_3') != null
                    ? NumField('sf_${x}_3', label: '${PresencialCatalog.skinfold(x).name} 3ª', small: true, expand: true)
                    : Center(child: Text('—', style: TextStyle(color: c.textMuted)))),
                cell(Text(
                  PresencialFields.siteValue(s, x) == null ? '—' : fmtDec(PresencialFields.siteValue(s, x)!),
                  textAlign: TextAlign.right,
                  style: mono(context, size: 13.6, weight: FontWeight.w700),
                )),
              ],
            ),
        ],
      ),
      const PaNote(
          'Rodízio: o teclado passa por todos os pontos e volta para a 2ª medida. 3ª só aparece se as duas diferirem mais de 5%.'),
      if (protocol.usesDensity)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.x1),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              Text('Densidade → %', style: TextStyle(color: c.textMuted, fontSize: 13.6)),
              PaSeg(
                options: _densities,
                value: d.dens,
                onChanged: (v) => d.dens = v ?? 'Siri',
                allowClear: false,
                label: 'Fórmula de densidade',
              ),
            ],
          ),
        ),
    ]);
  }

  Widget _card(BuildContext context, PresencialSession s, Protocol p, String? recommended, Protocol? lastMethod) {
    final c = context.colors;
    final age = s.age;
    final outOfRange = age != null && (age < p.minAge || age > p.maxAge);
    final sites = p.sitesFor(s.sex).length;
    final kind = sites > 0
        ? '$sites dobras'
        : p.kind == ProtocolKind.bio
            ? 'aparelho'
            : p.kind == ProtocolKind.navy
                ? 'fita'
                : 'digitar %';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.x1),
      child: ProtocolCard(
        name: p.name,
        audience: p.audience,
        selected: s.draft.method == p.key,
        faded: outOfRange,
        onTap: () {
          s.draft.method = p.key;
          setState(() => _picking = false);
          s.edit();
        },
        meta: [
          Text.rich(TextSpan(children: [
            if (sites > 0) ...[monoSpan('$sites'), const TextSpan(text: ' dobras')] else TextSpan(text: kind),
            const TextSpan(text: ' · ~'),
            monoSpan('${p.minutes}'),
            const TextSpan(text: ' min'),
          ])),
          if (p.key == recommended) PaTag('Indicado para ${s.firstName}', kind: PaTagKind.rec),
          if (lastMethod?.key == p.key) PaTag('Usado em ${s.lastDate}', kind: PaTagKind.last),
          if (outOfRange) const PaTag('fora da faixa'),
        ],
        textColor: c.text,
      ),
    );
  }
}

/// `.pa-prot`: cartão de escolha de protocolo ou teste (selecionado = contorno terracota).
class ProtocolCard extends StatelessWidget {
  const ProtocolCard({
    super.key,
    required this.name,
    required this.audience,
    required this.selected,
    required this.onTap,
    required this.meta,
    this.faded = false,
    this.textColor,
  });
  final String name, audience;
  final bool selected, faded;
  final VoidCallback? onTap;
  final List<Widget> meta;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: faded ? .55 : 1,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(name, style: TextStyle(color: textColor ?? c.text, fontWeight: FontWeight.w700)),
                Text(audience, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                DefaultTextStyle.merge(
                  style: TextStyle(color: c.textMuted, fontSize: 12.8),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 4, children: meta),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.pa-nf.static`: estatura do perfil, fixa (fora do teclado).
class _StaticField extends StatelessWidget {
  const _StaticField(this.value, this.unit);
  final String value, unit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: kMinTouch),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
          color: c.surface2, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Text.rich(TextSpan(children: [
        TextSpan(text: value, style: mono(context, size: 17.6)),
        TextSpan(text: unit, style: mono(context, size: 11.2, color: c.textMuted)),
      ])),
    );
  }
}
