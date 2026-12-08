import 'package:material_ui/material_ui.dart';

import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import 'presencial_parts.dart';

/// Treinos dos últimos tempos (reavaliação): por semana, adesão e dias desde o último.
class AppHistoryInfo {
  const AppHistoryInfo(this.perWeek, this.adherence, this.daysSinceLast);
  final double? perWeek;
  final int? adherence, daysSinceLast;
}

/// `SecSaude.razor`: tudo começa em "Não", o profissional toca só na exceção. Na
/// reavaliação, "o que mudou" + o histórico do app no lugar das perguntas de treino.
class SecSaude extends StatelessWidget {
  const SecSaude({super.key, this.appHistory});
  final AppHistoryInfo? appHistory;

  static const _yesNo = [('nao', 'Não'), ('sim', 'Sim')];
  static final _o0 = PaSeg.same(['Nunca treinou', '< 6 meses', '6–12 meses', '1–3 anos', '+3 anos']);
  static final _o1 = PaSeg.same(['Treinando', 'Parado']);
  static final _o2 = PaSeg.same(['< 1 mês', '1–3 meses', '3–6 meses', '+6 meses']);
  static final _o3 = PaSeg.same(['Não pedi', 'Pedido', 'Recebido']);
  static final _o4 = PaSeg.same(['< 5 h', '5–6 h', '6–7 h', '7–8 h', '8 h +']);
  static final _o5 = PaSeg.same(['Sentado', 'Em pé', 'Braçal']);
  static final _o6 = PaSeg.same(['Não', 'Parou', 'Sim']);
  static final _o7 = PaSeg.same(['< 6 meses', '6–12 meses', '1–5 anos', '+5 anos']);
  static final _o8 = PaSeg.same(['1–5', '6–10', '11–20', '+20']);
  static final _o9 = PaSeg.same(['Não bebe', 'Fim de semana', '3+ vezes/sem']);
  static final _o10 = PaSeg.same(['< 1 L', '1–2 L', '2–3 L', '3 L +']);
  static final _o11 = PaSeg.same(['Regular', 'Preso', 'Solto']);

  static String _stateLabel(String? state) => switch (state) {
        'dor' => 'dor agora',
        'antiga' => 'lesão antiga',
        _ => 'sem marca',
      };

  static List<bool>? _lastParq(PresencialSession s) => switch (s.last?.presencial?.dadosClinicos) {
        final Map<String, dynamic> doc when doc['parq'] is List => [for (final x in doc['parq'] as List) x == true],
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final pres = s.preview?.presencial;
    final auto = pres?.riscosAutomaticos ?? const <String>[];
    final lp = s.re ? _lastParq(s) : null;
    final lastParqAllNo = lp != null && lp.every((x) => !x);
    final showConditions = !s.re || d.mudou.any((x) => x == 'Remédio novo' || x == 'Doença nova' || x == 'Gestação');

    void set(VoidCallback change) {
      change();
      s.edit();
    }

    void toggleIn(List<String> list, String item) {
      if (!list.remove(item)) list.add(item);
      s.edit();
    }

    void cyclePain(String key) {
      switch (d.lesoes[key]) {
        case null:
          d.lesoes[key] = 'dor';
        case 'dor':
          d.lesoes[key] = 'antiga';
          d.eva.remove(key);
        default:
          d.lesoes.remove(key);
          d.dorObs.remove(key);
      }
      s.edit();
    }

    Color evaColor(int v) => v >= 7 ? c.accent : v >= 4 ? c.above : c.good;

    final dotFill = svgColor(c.textFaint), dor = svgColor(c.accent), antiga = svgColor(c.above);
    final painOverlay = StringBuffer();
    for (final p in PresencialCatalog.painPoints) {
      final state = d.lesoes[p.key];
      final fill = state == 'dor' ? dor : state == 'antiga' ? antiga : dotFill;
      painOverlay.write('<circle cx="${p.x}" cy="${p.y}" r="${state == null ? 5 : 6.5}" fill="$fill"/>');
    }

    final narrow = MediaQuery.sizeOf(context).width <= 400;
    final painFigure = BodyFigure(
      width: 132,
      height: 282,
      label: 'Mapa do corpo',
      overlay: painOverlay.toString(),
      taps: [
        for (final p in PresencialCatalog.painPoints)
          BodyTap(p.x.toDouble(), p.y.toDouble(), 11, '${p.name}: ${_stateLabel(d.lesoes[p.key])}', () => cyclePain(p.key)),
      ],
    );
    final painSide = Column(
      crossAxisAlignment: narrow ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            if (d.lesoes.isEmpty) Text('Nada marcado', style: TextStyle(color: c.textMuted, fontSize: 13.6)),
            for (final e in d.lesoes.entries)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: e.value == 'dor' ? c.accent : c.above, borderRadius: BorderRadius.circular(AppRadius.pill)),
                child: Text(PresencialCatalog.painName(e.key),
                    style: TextStyle(color: e.value == 'dor' ? c.onAccent : c.bg, fontSize: 12.8)),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.x2,
          children: [
            for (final (label, color) in [('Dor agora', c.accent), ('Antiga', c.above)])
              Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.pill))),
                Text(label, style: TextStyle(color: c.textMuted, fontSize: 12.8)),
              ]),
          ],
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PaHead(
          s.re ? 'O que mudou desde ${s.lastDate}?' : 'Saúde e histórico',
          s.re ? 'Só toque no que mudou. O resto vem da última avaliação.' : 'Tudo começa em “Não”. Toque só na exceção.',
        ),
        PaCard(children: [
          const PaH2('Objetivo'),
          LayoutBuilder(builder: (context, box) {
            final cols = (box.maxWidth / 148).floor().clamp(1, 6);
            final w = (box.maxWidth - AppSpace.x1 * (cols - 1)) / cols;
            return Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                for (final goal in PresencialCatalog.goals)
                  SizedBox(
                    width: w,
                    child: _Goal(
                      label: goal.name,
                      on: d.obj == goal.key,
                      onTap: () => set(() => d.obj = d.obj == goal.key ? null : goal.key),
                    ),
                  ),
              ],
            );
          }),
          if (d.obj == 'outro')
            PaTextInput(
              value: d.objOutro,
              hint: 'Qual objetivo? Ex.: correr 10 km em março',
              maxLength: 80,
              onChanged: (v) => set(() => d.objOutro = v),
            ),
        ]),
        if (s.re) ...[
          PaCard(children: [
            PaH2('Desde ${s.lastDate}'),
            PaChips(
              options: const ['Nada mudou', 'Lesão ou dor nova', 'Remédio novo', 'Cirurgia', 'Doença nova', 'Gestação'],
              selected: d.mudou,
              exclusive: 'Nada mudou',
            ),
          ]),
          if (appHistory case final h?)
            PaCard(children: [
              const PaCardHead(title: PaH2('Histórico pelo app', bottom: 0), trailing: PaTag('últimas 8 semanas')),
              PaLive([
                ('Treinos/sem', liveValue(context, h.perWeek == null ? '—' : fmtShort(h.perWeek!)), null, false),
                ('Adesão', liveValue(context, h.adherence == null ? '—' : '${h.adherence}%'), null, false),
                (
                  'Último treino',
                  liveValue(context, h.daysSinceLast == null ? '—' : h.daysSinceLast == 0 ? 'hoje' : '${h.daysSinceLast} d'),
                  null,
                  false
                ),
              ]),
              const PaNote('Vem dos treinos concluídos. Substitui as perguntas de frequência e rotina.'),
            ]),
        ] else
          PaCard(children: [
            const PaH2('Histórico de treino', bottom: 0),
            const PaSub('Treina há'),
            PaSeg(options: _o0, value: d.treino, onChanged: (v) => d.treino = v, label: 'Treina há'),
            const PaSub('Hoje está'),
            PaSeg(options: _o1, value: d.status, onChanged: (v) => d.status = v, label: 'Hoje está'),
            if (d.status == 'Parado') ...[
              const PaSub('Parado há'),
              PaSeg(options: _o2, value: d.parado, onChanged: (v) => d.parado = v, label: 'Parado há'),
            ],
            const PaSub('Vezes por semana'),
            PaDots(from: 0, count: 8, value: d.freq, onChanged: (v) => d.freq = v, label: 'Vezes por semana'),
            const PaSub('Pratica'),
            PaChips(options: const [
              'Musculação', 'Corrida', 'Bike', 'Natação', 'Funcional ou cross', 'Lutas', 'Esporte coletivo',
              'Pilates ou yoga', 'Outra',
            ], selected: d.modal),
            if (d.modal.contains('Outra'))
              PaTextInput(
                value: d.modalOutra,
                hint: 'Qual? Ex.: beach tennis, dança',
                maxLength: 60,
                onChanged: (v) => set(() => d.modalOutra = v),
              ),
          ]),
        PaCard(children: [
          const PaCardHead(title: PaH2('Prontidão · PAR-Q+', bottom: 0), trailing: PaTag('vida toda')),
          if (lastParqAllNo && !d.parqOpen)
            PaCallout(
              '✓',
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Em '),
                    monoSpan(s.lastDate!),
                    const TextSpan(text: ': todas “Não”.'),
                  ])),
                  PaLink('Alguma mudou?', onTap: () => set(() => d.parqOpen = true)),
                ],
              ),
              tone: PaTone.ok,
            )
          else
            for (var i = 0; i < PresencialCatalog.parq.length; i++)
              _question(
                context,
                PresencialCatalog.parq[i],
                PaSeg(
                  options: _yesNo,
                  value: d.parq[i] ? 'sim' : 'nao',
                  onChanged: (v) => d.parq[i] = v == 'sim',
                  allowClear: false,
                  label: PresencialCatalog.parq[i],
                ),
                first: i == 0,
              ),
          if (d.parq.any((x) => x))
            _question(context, 'Atestado médico',
                PaSeg(options: _o3, value: d.atestado, onChanged: (v) => d.atestado = v, label: 'Atestado médico')),
        ]),
        PaCard(children: [
          PaCardHead(
            title: const PaH2('Fatores de risco', bottom: 0),
            trailing: PaTag.child(Text.rich(TextSpan(children: [monoSpan('${auto.length + d.risk.length}'), const TextSpan(text: ' marcados')]))),
          ),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              for (final risk in auto) _AutoChip('$risk · auto'),
              for (final risk in PresencialCatalog.risks.where((r) => !auto.contains(r)))
                ChipButton(selected: d.risk.contains(risk), onPressed: () => toggleIn(d.risk, risk), child: Text(risk)),
            ],
          ),
          if (d.risk.contains('Infarto ou morte súbita na família')) ...[
            const PaSub('Quem e com que idade'),
            PaChips(options: PresencialCatalog.riskFamily, selected: d.riskFam),
          ],
          if (d.risk.contains('Outros'))
            PaTextInput(
              value: d.riskOutro,
              hint: 'Qual fator? Ex.: apneia do sono, triglicerídeos altos',
              maxLength: 80,
              onChanged: (v) => set(() => d.riskOutro = v),
            ),
          const PaNote('Os marcados como “auto” vêm sozinhos de idade, histórico, PA, IMC, cintura e fumo.'),
        ]),
        if (showConditions)
          PaCard(children: [
            const PaH2('Condições e remédios'),
            PaChips(options: PresencialCatalog.conditions, selected: d.conds),
            if (d.conds.contains('Outra'))
              PaTextInput(
                value: d.condOutra,
                hint: 'Qual condição?',
                maxLength: 80,
                onChanged: (v) => set(() => d.condOutra = v),
              ),
            const PaSub('Remédio contínuo'),
            PaChips(options: [for (final m in PresencialCatalog.medicines) m.name], selected: d.meds),
            for (final med in d.meds)
              Padding(
                key: ValueKey('med-$med'),
                padding: const EdgeInsets.only(top: AppSpace.x1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(med, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                    PaTextInput(
                      value: d.medNome[med],
                      hint:
                          'Nome e dose, ex.: ${PresencialCatalog.medicines.where((m) => m.name == med).firstOrNull?.example ?? ''}',
                      maxLength: 100,
                      onChanged: (v) => set(() => d.medNome[med] = v.trim()),
                    ),
                  ],
                ),
              ),
            if (s.beta) ...[
              const SizedBox(height: AppSpace.x1),
              const PaCallout(
                '!',
                Text('Betabloqueador: a FC não serve para medir esforço. Use a escala de percepção (Borg). Testes por FC ficam desligados.'),
                tone: PaTone.warn,
              ),
            ],
          ]),
        PaCard(children: [
          const PaH2('Lesões e dores', bottom: 0),
          const PaNote('1 toque = dor agora · 2 = lesão ou cirurgia antiga · 3 = limpa', top: 0),
          const SizedBox(height: AppSpace.x1),
          if (narrow)
            Column(children: [painFigure, const SizedBox(height: AppSpace.x2), painSide])
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [painFigure, const SizedBox(width: AppSpace.x2), Expanded(child: painSide)],
            ),
          for (final e in d.lesoes.entries.toList())
            Container(
              key: ValueKey('eva-${e.key}'),
              padding: const EdgeInsets.symmetric(vertical: 12),
              margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.x1,
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(PresencialCatalog.painName(e.key),
                              style: TextStyle(color: c.text, fontWeight: FontWeight.w700))),
                      e.value == 'dor'
                          ? Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
                              const TextSpan(text: 'EVA '),
                              monoSpan('${d.eva[e.key]?.toString() ?? '—'}/10'),
                            ]))
                          : Text('lesão ou cirurgia antiga', style: TextStyle(color: c.textMuted)),
                    ],
                  ),
                  if (e.value == 'dor') ...[
                    PaDots(
                      from: 0,
                      count: 11,
                      value: d.eva[e.key],
                      onChanged: (v) => v == null ? d.eva.remove(e.key) : d.eva[e.key] = v,
                      color: evaColor,
                      label: 'EVA de ${PresencialCatalog.painName(e.key)}',
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('sem dor', style: TextStyle(color: c.textMuted, fontSize: 12)),
                        Text('pior dor possível', style: TextStyle(color: c.textMuted, fontSize: 12)),
                      ],
                    ),
                  ],
                  PaTextInput(
                    value: d.dorObs[e.key],
                    hint: e.value == 'dor'
                        ? '+ Observação · ex.: piora ao agachar, desde março'
                        : '+ Observação · ex.: LCA operado em 2021, liberado',
                    maxLength: 300,
                    onChanged: (v) => set(() => v.trim().isEmpty ? d.dorObs.remove(e.key) : d.dorObs[e.key] = v.trim()),
                  ),
                ],
              ),
            ),
        ]),
        if (!s.re)
          PaCard(children: [
            const PaH2('Rotina', bottom: 0),
            const PaSub('Sono por noite'),
            PaSeg(options: _o4, value: d.sono, onChanged: (v) => d.sono = v, label: 'Sono por noite'),
            const PaSub('Estresse'),
            PaDots(value: d.estresse, onChanged: (v) => d.estresse = v, label: 'Estresse'),
            const PaSub('Trabalho'),
            PaSeg(options: _o5, value: d.trab, onChanged: (v) => d.trab = v, label: 'Trabalho'),
            const PaSub('Fuma'),
            PaSeg(options: _o6, value: d.fuma, onChanged: (v) => d.fuma = v, label: 'Fuma'),
            if (d.fuma == 'Parou') ...[
              const PaSub('Parou há'),
              PaSeg(options: _o7, value: d.fumaHa, onChanged: (v) => d.fumaHa = v, label: 'Parou há'),
            ],
            if (d.fuma == 'Sim') ...[
              const PaSub('Cigarros por dia'),
              PaSeg(options: _o8, value: d.fumaQt, onChanged: (v) => d.fumaQt = v, label: 'Cigarros por dia'),
            ],
            const PaSub('Álcool'),
            PaSeg(options: _o9, value: d.alcool, onChanged: (v) => d.alcool = v, label: 'Álcool'),
          ]),
        PaCard(children: [
          PaToggle(
            title: 'Alimentação',
            detail: s.role == 'nutritionist' ? 'Aberto por padrão para nutri' : 'Opcional para o personal',
            trailing: PaSwitch(value: d.alimOpen, onChanged: (v) => d.alimOpen = v, label: 'Alimentação'),
          ),
          if (d.alimOpen) ...[
            const PaSub('Refeições por dia'),
            PaDots(count: 7, value: d.alimRef, onChanged: (v) => d.alimRef = v, label: 'Refeições por dia'),
            const PaSub('Água por dia'),
            PaSeg(options: _o10, value: d.alimAgua, onChanged: (v) => d.alimAgua = v, label: 'Água por dia'),
            const PaSub('Restrições'),
            PaChips(options: const ['Lactose', 'Glúten', 'Vegetariano', 'Vegano', 'Alergia'], selected: d.alimRestr),
            const PaSub('Suplementos'),
            PaChips(options: const ['Whey', 'Creatina', 'Cafeína', 'Multivitamínico', 'Outro'], selected: d.alimSup),
            const PaSub('Intestino'),
            PaSeg(options: _o11, value: d.alimIntest, onChanged: (v) => d.alimIntest = v, label: 'Intestino'),
          ],
        ]),
        if (pres?.liberacao case final lib?) PaLib(lib),
      ],
    );
  }

  Widget _question(BuildContext context, String text, Widget answer, {bool first = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: context.colors.border))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.x1,
          children: [Text(text, style: TextStyle(color: context.colors.text)), answer],
        ),
      );
}

/// `.pa-goal`: bloco elevado; marcado ganha o contorno terracota.
class _Goal extends StatelessWidget {
  const _Goal({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: on ? c.accent : c.border, width: on ? 2 : 1),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(label, style: TextStyle(color: c.text)),
        ),
      ),
    );
  }
}

/// `.pa-auto`: risco calculado pela API; marcado e sem toque.
class _AutoChip extends StatelessWidget {
  const _AutoChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => ChipButton(selected: true, onPressed: null, child: Text(text));
}
