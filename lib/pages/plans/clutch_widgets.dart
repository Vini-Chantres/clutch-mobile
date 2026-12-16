import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/library_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/text_highlight.dart';
import '../home/home_widgets.dart' show unitSpan;

/// `.inline-note`: nota fixa em bloco elevado.
class InlineNote extends StatelessWidget {
  const InlineNote(this.text, {super.key, this.span, this.live = false});

  final String text;
  final InlineSpan? span;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: live,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Text.rich(span ?? TextSpan(text: text), style: TextStyle(color: c.text)),
      ),
    );
  }
}

/// Os trechos do `niveis-clutch.json` trazem só `<b>` e `<i>` (o `MarkupString` do APP).
InlineSpan markupSpan(String text) {
  final spans = <InlineSpan>[];
  var bold = false, italic = false;
  for (final part in text.split(RegExp(r'(?=<)|(?<=>)'))) {
    switch (part) {
      case '<b>' || '<strong>':
        bold = true;
      case '</b>' || '</strong>':
        bold = false;
      case '<i>' || '<em>':
        italic = true;
      case '</i>' || '</em>':
        italic = false;
      default:
        if (part.isEmpty) continue;
        spans.add(TextSpan(
          text: part,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w700 : null,
            fontStyle: italic ? FontStyle.italic : null,
          ),
        ));
    }
  }
  return TextSpan(children: spans);
}

/// `ClutchProgramMath.Guide`: o texto do painel vem do asset, lido uma vez.
abstract final class ClutchGuideAsset {
  static Future<ClutchLevelGuide>? _guide;

  static Future<ClutchLevelGuide> load() => _guide ??= rootBundle
      .loadString('assets/data/niveis-clutch.json')
      .then((raw) => ClutchLevelGuide.fromJson(jsonDecode(raw) as Map<String, dynamic>));
}

/// Chave de nível: indisponível aparece riscado e não troca.
class _LevelKey extends StatelessWidget {
  const _LevelKey({required this.program, required this.level, required this.onChoose, this.trailing});

  final ClutchProgram program;
  final String level;
  final ValueChanged<String> onChoose;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: 'Nível',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        child: Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            for (final l in ClutchLevels.all)
              Builder(builder: (context) {
                final available = program.niveis[l.key]?.disponivel ?? false;
                return ChipButton(
                  selected: l.key == level,
                  onPressed: () => onChoose(l.key),
                  child: Text(
                    l.label,
                    style: available
                        ? null
                        : TextStyle(decoration: TextDecoration.lineThrough, color: c.textFaint),
                  ),
                );
              }),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// `ClutchProgramCard.razor`: Treino Clutch fixo na Biblioteca, com a chave de nível.
class ClutchProgramCard extends StatefulWidget {
  const ClutchProgramCard({
    super.key,
    required this.program,
    required this.level,
    required this.levelChanged,
    this.highlight,
    this.canApply = false,
    required this.onView,
    required this.onApply,
    required this.onGuide,
  });

  final ClutchProgram program;
  final String level;
  final ValueChanged<String> levelChanged;
  final String? highlight;
  final bool canApply;
  final ValueChanged<String> onView, onApply, onGuide;

  @override
  State<ClutchProgramCard> createState() => _ClutchProgramCardState();
}

class _ClutchProgramCardState extends State<ClutchProgramCard> {
  String? _reason;

  void _choose(String key) {
    final level = widget.program.niveis[key];
    if (level == null || !level.disponivel) {
      setState(() => _reason = level?.motivo ?? 'Nível não indicado para esta divisão.');
      return;
    }
    setState(() => _reason = null);
    widget.levelChanged(key);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final program = widget.program;
    final level = program.niveis[widget.level];
    final stats = level == null ? null : ClutchProgramMath.stats(level);
    Widget stat(String label, InlineSpan value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(label, style: TextStyle(color: c.textMuted, fontSize: 11.2)),
            Text.rich(value, style: mono(context, size: 20, weight: FontWeight.w700, color: c.text)),
          ],
        );
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: c.accent),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text('TREINO CLUTCH',
                  style: TextStyle(color: c.accent, fontSize: 11.2, fontWeight: FontWeight.w800, letterSpacing: 0.9)),
            ),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: TextHighlight(
              text: program.nome,
              query: widget.highlight,
              style: TextStyle(color: c.text, fontSize: 17.6, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 4),
          Text(program.objetivo, style: TextStyle(color: c.textMuted)),
          _LevelKey(
            program: program,
            level: widget.level,
            onChoose: _choose,
            trailing: Semantics(
              label: 'Como definimos os níveis',
              excludeSemantics: true,
              child: Tooltip(
                message: 'Como definimos os níveis',
                child: ChipButton(
                  onPressed: () => widget.onGuide(widget.level),
                  child: const SizedBox(
                      width: 20, child: Text('i', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800))),
                ),
              ),
            ),
          ),
          if (_reason != null) InlineNote(_reason!, live: true),
          if (stats != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: stat('Dias/sem', TextSpan(text: '${stats.daysPerWeek}'))),
                Expanded(
                  child: stat(
                      'Por grupo',
                      TextSpan(children: [
                        TextSpan(text: ClutchProgramMath.number(stats.frequencyPerGroup)),
                        unitSpan(context, '×/sem', 20),
                      ])),
                ),
                Expanded(
                    child: stat('Exercícios/treino', TextSpan(text: ClutchProgramMath.number(stats.exercisesPerRoutine)))),
                Expanded(
                  child: stat(
                      'Duração',
                      TextSpan(children: [
                        TextSpan(text: stats.minutes?.toString() ?? '—'),
                        unitSpan(context, 'min', 20),
                      ])),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.x1),
            Text(level!.rotinas!.map((r) => r.nome).join(' · '), style: TextStyle(color: c.textMuted)),
            const SizedBox(height: AppSpace.x1),
          ],
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              ChipButton(onPressed: () => widget.onView(widget.level), child: const Text('Ver treino')),
              if (widget.canApply) ChipButton(onPressed: () => widget.onApply(widget.level), child: const Text('Aplicar')),
            ],
          ),
        ],
      ),
    );
  }
}

/// `ClutchProgramDetail.razor`: a gaveta "Ver treino" no nível escolhido — tabela por
/// rotina, core e cardio, nota de cardio e o volume por grupo contra a faixa do nível.
class ClutchProgramDetail extends StatelessWidget {
  const ClutchProgramDetail({
    super.key,
    required this.program,
    required this.level,
    required this.levelChanged,
    this.rules,
  });

  final ClutchProgram program;
  final String level;
  final ValueChanged<String> levelChanged;
  final Object? rules;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lv = program.niveis[level];
    final band = ClutchProgramMath.band(rules, level);
    final routines = lv?.rotinas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LevelKey(
          program: program,
          level: level,
          onChoose: (k) {
            if (program.niveis[k]?.disponivel ?? false) levelChanged(k);
          },
        ),
        if (lv == null || !lv.disponivel || routines == null)
          InlineNote(lv?.motivo ?? 'Nível não indicado para esta divisão.', live: true)
        else ...[
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${lv.treinosPorSemana}', style: mono(context, color: c.textMuted)),
              const TextSpan(text: ' treinos por semana · '),
              TextSpan(text: '${lv.duracaoEstimadaMin}', style: mono(context, color: c.textMuted)),
              TextSpan(text: ' min por sessão · objetivo: ${program.objetivo}'),
            ]),
            style: TextStyle(color: c.textMuted),
          ),
          for (final routine in routines) ...[
            const SizedBox(height: AppSpace.x2),
            Text(routine.nome, style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: AppSpace.x1),
            _RoutineTable(routine: routine),
          ],
          const SizedBox(height: AppSpace.x1),
          InlineNote(ClutchProgramMath.cardioNote(lv.cardioMinSemana)),
          if (lv.volumeSemanalPorGrupo case final volume? when volume.isNotEmpty)
            _VolumeBars(volume: volume, band: band),
        ],
      ],
    );
  }
}

/// `.clutch-table` dentro de `.table-scroll`: rola de lado no celular.
class _RoutineTable extends StatelessWidget {
  const _RoutineTable({required this.routine});

  final ClutchRoutine routine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final body = TextStyle(color: c.text, fontSize: 14.4);
    final m = mono(context, size: 14.4, color: c.text);
    Widget cell(Widget child, {Color? bg}) => Container(
          color: bg,
          padding: const EdgeInsets.all(AppSpace.x1),
          child: child,
        );
    BoxDecoration line(Color? bg) => BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: c.border)));

    final rows = <TableRow>[
      TableRow(
        decoration: line(null),
        children: [
          for (final h in ['Exercício', 'Séries × reps', 'Método', 'RIR', 'Descanso'])
            cell(Text(h, style: TextStyle(color: c.textMuted, fontSize: 12))),
        ],
      ),
    ];
    // "Próximo nível" ocupa a linha inteira no APP; aqui vai na célula do exercício, porque a
    // Table do Flutter não junta colunas.
    for (final e in routine.exercicios) {
      final groups = '${e.grupoPrincipal}${e.secundarios.isNotEmpty ? ' · ${e.secundarios.join(', ')}' : ''}';
      rows.add(TableRow(decoration: line(null), children: [
        cell(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.nome, style: body.copyWith(fontWeight: FontWeight.w700)),
          Text(groups, style: TextStyle(color: c.textMuted, fontSize: 12)),
          if (e.proximoNivel case final next?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Próximo nível: $next', style: TextStyle(color: c.textMuted, fontSize: 12.8)),
            ),
        ])),
        cell(Text('${e.series} × ${e.reps}', style: m)),
        cell(Text.rich(
          TextSpan(children: [
            TextSpan(text: ClutchProgramMath.methodSummary(e)),
            if (e.biset case final biset?)
              TextSpan(
                  text: biset.posicao == 1 ? '  Biset →' : '  ← Biset', style: TextStyle(color: c.accent, fontSize: 12)),
          ]),
          style: body,
        )),
        cell(Text(e.rir, style: m)),
        cell(Text(e.biset?.posicao == 1 ? '—' : '${e.descansoSeg} s', style: m)),
      ]));
    }
    for (final core in routine.core) {
      rows.add(TableRow(decoration: line(c.surface2), children: [
        cell(Text.rich(TextSpan(children: [
          TextSpan(text: core.nome, style: body.copyWith(fontWeight: FontWeight.w700)),
          TextSpan(text: ' Core', style: TextStyle(color: c.textMuted, fontSize: 12)),
        ]))),
        cell(Text('${core.series} × ${core.reps}', style: m)),
        cell(Text('—', style: body)),
        cell(Text(core.rir, style: m)),
        cell(Text('${core.descansoSeg} s', style: m)),
      ]));
    }
    final table = Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      columnWidths: const {0: FixedColumnWidth(200), 2: FixedColumnWidth(160)},
      children: rows,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: table),
        if (routine.cardio case final cardio?)
          Container(
            color: c.surface2,
            padding: const EdgeInsets.all(AppSpace.x1),
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Cardio', style: TextStyle(fontWeight: FontWeight.w700)),
                const TextSpan(text: ' · '),
                TextSpan(text: '${cardio.minutos}', style: mono(context, size: 14.4, color: c.text)),
                TextSpan(
                    text: ' min · ${cardio.intensidade}${cardio.observacao == null ? '' : ' · ${cardio.observacao}'}'),
              ]),
              style: body,
            ),
          ),
      ],
    );
  }
}

/// `.clutch-volume`: séries por grupo contra a faixa do nível (abaixo, dentro, acima).
class _VolumeBars extends StatelessWidget {
  const _VolumeBars({required this.volume, required this.band});

  final Map<String, double> volume;
  final (double, double)? band;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxSets = volume.values.reduce((a, b) => a > b ? a : b);
    final bandMax = band?.$2 ?? 0;
    final top = (maxSets > bandMax ? maxSets : bandMax) * 1.1;
    double pct(double v) => top <= 0 ? 0 : (v / top).clamp(0, 1).toDouble();
    final entries = volume.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Semantics(
      container: true,
      label: 'Volume semanal por grupo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpace.x1),
          Text('Volume semanal por grupo', style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 16)),
          if (band case (final min, final max))
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Faixa do nível: '),
                  TextSpan(
                      text: '${ClutchProgramMath.number(min)}–${ClutchProgramMath.number(max)}',
                      style: mono(context, color: c.textMuted)),
                  const TextSpan(text: ' séries por grupo. Secundário conta ½; aquecimento não conta.'),
                ]),
                style: TextStyle(color: c.textMuted),
              ),
            ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
              child: Row(
                children: [
                  SizedBox(width: 112, child: Text(e.key, style: TextStyle(color: c.text, fontSize: 13.6))),
                  const SizedBox(width: AppSpace.x1),
                  Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                      final w = box.maxWidth;
                      final b = band;
                      final state = b == null
                          ? c.textMuted
                          : e.value < b.$1
                              ? c.textMuted
                              : e.value > b.$2
                                  ? c.text
                                  : c.accent;
                      return SizedBox(
                        height: 12,
                        child: Stack(children: [
                          Positioned.fill(child: ColoredBox(color: c.surface2)),
                          if (b != null)
                            Positioned(
                              left: w * pct(b.$1),
                              width: w * pct(b.$2 - b.$1),
                              top: 0,
                              bottom: 0,
                              child: ColoredBox(color: c.accentSoft),
                            ),
                          Positioned(
                              left: 0, top: 3, bottom: 3, width: w * pct(e.value), child: ColoredBox(color: state)),
                        ]),
                      );
                    }),
                  ),
                  const SizedBox(width: AppSpace.x1),
                  SizedBox(
                    width: 48,
                    child: Text(ClutchProgramMath.number(e.value), style: mono(context, size: 13.6, color: c.text)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// `ClutchLevelGuideView.razor`: "Como definimos os níveis", com o nível do card em destaque.
class ClutchLevelGuideView extends StatelessWidget {
  const ClutchLevelGuideView({super.key, required this.guide, this.focus});

  final ClutchLevelGuide guide;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        for (final l in ClutchLevels.all)
          if (guide.niveis[l.key] case final level?)
            Container(
              padding: const EdgeInsets.all(AppSpace.x2),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: l.key == focus ? Border.all(color: c.accent) : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpace.x1,
                    children: [
                      Text(level.nome, style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 16)),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: level.faixa.join('–')),
                          unitSpan(context, 'séries/grupo/semana', 16),
                        ]),
                        style: mono(context, size: 16, color: c.text),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.x1),
                  Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Para quem:', style: TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: ' ${level.quem}'),
                  ]), style: TextStyle(color: c.text)),
                  const SizedBox(height: AppSpace.x1),
                  Text(level.resumo, style: TextStyle(color: c.text)),
                  for (final line in level.linhas)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.x1),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 128, child: Text(line.item, style: TextStyle(color: c.textMuted))),
                          const SizedBox(width: AppSpace.x2),
                          Expanded(child: Text.rich(markupSpan(line.texto), style: TextStyle(color: c.text))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        for (final note in guide.notas) InlineNote('', span: markupSpan(note)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Referências', style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: AppSpace.x1),
            for (final (i, reference) in guide.referencias.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 24, child: Text('${i + 1}.', style: mono(context, size: 13.6, color: c.textMuted))),
                    Expanded(
                      child: Text.rich(markupSpan(reference), style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
