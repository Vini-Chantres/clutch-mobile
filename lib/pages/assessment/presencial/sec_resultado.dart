import 'package:material_ui/material_ui.dart';

import '../../../app/format.dart';
import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/form.dart';
import 'presencial_parts.dart';

/// Linha do resumo (agora × antes, com Δ).
typedef SummaryRow = ({String name, double now, double? before, String unit, bool lowerIsBetter, int decimals});

/// `SecResultado.razor` (profissional): liberação, "Para você ficar de olho" (só ele vê),
/// resumo com Δ desde a última, revisar seções, metas, recado e próxima reavaliação.
class SecResultado extends StatefulWidget {
  const SecResultado({
    super.key,
    required this.photoCount,
    required this.askSaveDefault,
    required this.onOpen,
    required this.onAdd,
    required this.onSaveDefault,
    this.readOnly = false,
  });
  final int photoCount;
  final bool askSaveDefault;
  final ValueChanged<String> onOpen, onAdd;
  final VoidCallback onSaveDefault;

  /// Ver: tudo só leitura, menos o "Abrir" do Revisar seções, que precisa navegar (APP 5f872e0).
  final bool readOnly;

  /// `Alerts()`: o que o profissional precisa ver antes de entregar.
  static List<String> alerts(PresencialSession s) {
    final d = s.draft;
    final pres = s.preview?.presencial;
    final out = <String>[];
    for (final e in d.lesoes.entries.where((l) => l.value == 'dor')) {
      final e2 = d.eva[e.key];
      final eva = e2 != null && e2 > 0 ? ' · EVA $e2/10' : '';
      final obs = d.dorObs.containsKey(e.key) ? ' · ${d.dorObs[e.key]}' : '';
      out.add('Dor agora: ${PresencialCatalog.painName(e.key)}$eva$obs');
    }
    final pc = pres?.pressaoClasse;
    if (pc != null && pc != 'Normal' && pres!.pressaoSistolica != null && pres.pressaoDiastolica != null) {
      out.add('Pressão ${fmtDec(pres.pressaoSistolica!, 0)}/${fmtDec(pres.pressaoDiastolica!, 0)} · $pc');
    }
    if (s.beta) out.add('Betabloqueador: não usar FC para intensidade');
    for (final a in s.asymmetries()) {
      out.add('Lados diferentes: ${a.name} ${a.diff > 0 ? 'D' : 'E'} +${fmtDec(a.diff.abs())} cm');
    }
    final lastMethod = PresencialCatalog.protocolByApi(s.last?.composition?.bodyFatMethod);
    if (lastMethod != null && d.method != null && lastMethod.key != d.method) {
      out.add('Método diferente da última (${lastMethod.name} → ${PresencialCatalog.protocolByKey(d.method)?.name})');
    }
    for (final item in PresencialCatalog.today.where((t) => d.hoje.contains(t.key))) {
      out.add('Preparo: ${item.name.toLowerCase()} — ${item.effect}');
    }
    final big = [for (final k in d.num.keys) if (s.bigChange(k)) s.meta[k]?.label ?? k];
    if (big.isNotEmpty) out.add('Diferença grande para a última: ${big.join(', ')}');
    return out;
  }

  /// `Summary()`.
  static List<SummaryRow> summary(PresencialSession s) {
    final comp = s.preview?.composition;
    final last = s.last;
    final pres = s.preview?.presencial;
    final rows = <SummaryRow>[];
    if (s.numOf('peso') case final kg?) {
      rows.add((name: 'Peso', now: kg, before: last?.composition?.weight, unit: 'kg', lowerIsBetter: s.draft.obj == 'emag', decimals: 1));
    }
    if (comp?.bodyFatPercent case final fat?) {
      rows.add((name: '% gordura', now: fat, before: last?.composition?.bodyFatPercent, unit: '%', lowerIsBetter: true, decimals: 1));
    }
    if (comp?.leanMass case final lean?) {
      rows.add((name: 'Massa magra', now: lean, before: last?.composition?.leanMass, unit: 'kg', lowerIsBetter: false, decimals: 1));
    }
    if (s.numOf('m_cintura') case final waist?) {
      rows.add((name: 'Cintura', now: waist, before: last?.composition?.waist, unit: 'cm', lowerIsBetter: true, decimals: 1));
    }
    if (s.numOf('fc') case final hr?) {
      rows.add((
        name: 'FC de repouso',
        now: hr,
        before: last?.physical?.restingHeartRate?.toDouble(),
        unit: 'bpm',
        lowerIsBetter: true,
        decimals: 0
      ));
    }
    final cardio = PresencialCatalog.cardio.where((c) => c.key == s.draft.cardio).firstOrNull;
    if (cardio != null && cardio.key != 'tc6' && pres?.teste(cardio.api)?.resultado != null) {
      rows.add((
        name: 'VO₂',
        now: pres!.teste(cardio.api)!.resultado!,
        before: last?.presencial?.teste(cardio.api)?.resultado,
        unit: '',
        lowerIsBetter: false,
        decimals: 1
      ));
    }
    if (s.numOf('sr') case final sr?) {
      rows.add((name: 'Sentar e alcançar', now: sr, before: s.lastValue('sr'), unit: 'cm', lowerIsBetter: false, decimals: 0));
    }
    return rows;
  }

  @override
  State<SecResultado> createState() => _SecResultadoState();
}

class _SecResultadoState extends State<SecResultado> {
  final _newGoal = TextEditingController();

  @override
  void dispose() {
    _newGoal.dispose();
    super.dispose();
  }

  void _addGoal(PresencialSession s) {
    final goal = _newGoal.text.trim();
    final metas = s.draft.metas;
    if (goal.isEmpty || metas.contains(goal) || metas.length >= 10) return;
    metas.add(goal.length > 120 ? goal.substring(0, 120) : goal);
    _newGoal.clear();
    setState(() {});
    s.edit();
  }

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    final d = s.draft;
    final pres = s.preview?.presencial;
    final last = s.last;
    final selected = s.selected;
    final done = selected.where((k) => k == 'fotos' ? widget.photoCount > 0 : s.hasData(k)).toList();
    final skipped = selected.where((k) => !done.contains(k)).toList();
    final missing = [for (final x in PresencialCatalog.sections) if (!selected.contains(x.key)) x.key];
    final alerts = SecResultado.alerts(s);
    final rows = SecResultado.summary(s);
    final now = DateTime.now();
    final isToday = s.date.year == now.year && s.date.month == now.month && s.date.day == now.day;
    final goals = [...PresencialCatalog.goalSuggestions(d.obj), ...d.metas.where((m) => !PresencialCatalog.goalSuggestions(d.obj).contains(m))];

    Widget review(String section, String state, Widget action, {bool off = false, bool first = false}) => Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(PresencialCatalog.sectionName(section),
                        style: TextStyle(color: off ? c.textMuted : c.text, fontWeight: FontWeight.w700)),
                    Text(state, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                  ],
                ),
              ),
              action,
            ],
          ),
        );

    TextStyle th() => TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600);
    Widget cell(Widget w, {bool left = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Align(alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: w),
        );

    final reviewCard = PaCard(children: [
      const PaH2('Revisar seções', bottom: 0),
      for (final (i, section) in selected.indexed)
        review(section, done.contains(section) ? 'feita' : 'pulada',
            ChipButton(onPressed: () => widget.onOpen(section), child: const Text('Abrir')),
            first: i == 0),
      for (final section in missing)
        review(section, 'fora desta avaliação',
            IgnorePointer(
              ignoring: widget.readOnly,
              child: ChipButton(onPressed: () => widget.onAdd(section), child: const Text('+ Fazer')),
            ),
            off: true, first: selected.isEmpty && section == missing.first),
    ]);

    final children = <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaTag.child(
              Text.rich(TextSpan(children: [const TextSpan(text: 'Avaliação presencial · '), monoSpan(fmtDayMonth(s.date))])),
              kind: PaTagKind.rec,
            ),
            const SizedBox(height: AppSpace.x1),
            PaHead(
              'Resultado',
              '${done.length} de ${selected.length} seções avaliadas'
                  '${skipped.isNotEmpty ? ' · não avaliado nesta: ${skipped.map(PresencialCatalog.sectionName).join(', ')}' : ''}.',
            ),
          ],
        ),
        if (pres?.liberacao case final lib?) PaLib(lib),
        if (alerts.isNotEmpty)
          PaCard(children: [
            const PaCardHead(title: PaH2('Para você ficar de olho', bottom: 0), trailing: PaTag('só você vê')),
            PaAlerts(alerts),
          ]),
        if (rows.isNotEmpty)
          PaCard(children: [
            const PaH2('Resumo'),
            Table(
              columnWidths: {
                0: const FlexColumnWidth(),
                if (last != null) 1: const IntrinsicColumnWidth(),
              },
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(children: [
                  const SizedBox.shrink(),
                  if (last != null) cell(Text(s.lastDate!, style: th())),
                  cell(Text(isToday ? 'Hoje' : fmtDayMonth(s.date), style: th())),
                  const SizedBox.shrink(),
                ]),
                for (final r in rows)
                  TableRow(
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                    children: [
                      cell(Text(r.name, style: TextStyle(color: c.text)), left: true),
                      if (last != null)
                        cell(Text(r.before == null ? '' : fmtDec(r.before!, r.decimals),
                            style: mono(context, color: c.textMuted))),
                      cell(Text.rich(TextSpan(children: [
                        TextSpan(text: fmtDec(r.now, r.decimals), style: mono(context, weight: FontWeight.w700)),
                        TextSpan(text: r.unit, style: mono(context, size: 11.2, color: c.textMuted)),
                      ]))),
                      cell(PaDelta(r.now, r.before, lower: r.lowerIsBetter)),
                    ],
                  ),
              ],
            ),
          ]),
        reviewCard,
        PaCard(children: [
          const PaH2('Metas até a próxima'),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              for (final goal in goals)
                ChipButton(
                  selected: d.metas.contains(goal),
                  onPressed: () {
                    if (!d.metas.remove(goal) && d.metas.length < 10) d.metas.add(goal);
                    s.edit();
                  },
                  child: Text(goal),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          Row(
            spacing: AppSpace.x1,
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: _newGoal,
                  builder: (context, _) => AppTextField(
                    controller: _newGoal,
                    hint: 'Outra meta',
                    maxLength: 120,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addGoal(s),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _newGoal,
                builder: (context, _) => ChipButton(
                  onPressed: _newGoal.text.trim().isEmpty ? null : () => _addGoal(s),
                  child: const Text('Adicionar'),
                ),
              ),
            ],
          ),
          PaSub('Recado para ${s.firstName} (opcional)'),
          PaTextInput(
            value: d.recado,
            hint: 'Ex.: ótima evolução na cintura. Próximo bloco: força de membros inferiores.',
            maxLength: 1000,
            maxLines: 3,
            onChanged: (v) {
              d.recado = v;
              s.edit();
            },
          ),
        ]),
        PaCard(children: [
          const PaH2('Próxima reavaliação'),
          PaSeg(
            options: const [('4', '4 sem'), ('6', '6 sem'), ('8', '8 sem'), ('12', '12 sem')],
            value: d.proxSemanas?.toString(),
            onChanged: (v) => d.proxSemanas = v == null ? null : int.parse(v),
            full: true,
            label: 'Próxima reavaliação',
          ),
          if (d.proxSemanas case final weeks?)
            PaNote.rich(TextSpan(children: [
              const TextSpan(text: 'Em '),
              monoSpan(fmtDate(DateTime(s.date.year, s.date.month, s.date.day + weeks * 7)), bold: true),
              TextSpan(text: '. Lembrete para você e ${s.firstName} na véspera.'),
            ])),
        ]),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.base),
          child: widget.askSaveDefault
              ? AppCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Salvar estas seções como “Meu padrão”?',
                                style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                            Text(selected.map(PresencialCatalog.sectionName).join(', '),
                                style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.x1),
                      ChipButton(onPressed: widget.onSaveDefault, child: const Text('Salvar')),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        for (final w in children)
          identical(w, reviewCard) ? w : IgnorePointer(ignoring: widget.readOnly, child: w),
      ],
    );
  }
}
