import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../assessment/assessment_models.dart';
import '../../../assessment/presencial_catalog.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import 'presencial_parts.dart';
import 'sec_cardio.dart' show paceText, durationText;
import 'sec_fotos.dart';

/// `AssessmentSlides.razor`: apresentação Antes × Depois. Só entram slides de seções com dado
/// e, dentro de cada slide, só linhas com valor. 1ª avaliação vira "Ponto de partida".
class AssessmentSlides extends StatefulWidget {
  const AssessmentSlides({super.key, required this.current, this.previous, this.fatHistory = const [], this.studentName});
  final Avaliacao current;
  final Avaliacao? previous;

  /// % de gordura das presenciais anteriores (mais antiga primeiro), para a linha de evolução.
  final List<(DateTime, double)> fatHistory;
  final String? studentName;

  @override
  State<AssessmentSlides> createState() => _AssessmentSlidesState();
}

typedef _Slide = ({String title, WidgetBuilder body});
typedef _Kpi = ({String name, double now, double? before, String unit, bool lower});

class _AssessmentSlidesState extends State<AssessmentSlides> {
  int _index = 0;
  double _drag = 0;

  Avaliacao get cur => widget.current;
  Avaliacao? get prev => widget.previous;
  PresencialView? get p => cur.presencial;
  PresencialView? get pp => prev?.presencial;
  bool get hasBefore => prev != null;

  static String _date(Avaliacao a) {
    final d = a.assessedAt.toLocal();
    return '${_pad(d.day)}/${_pad(d.month)}/${_pad(d.year % 100)}';
  }

  static String _pad(int v) => v.toString().padLeft(2, '0');
  static String _first(String name) => name.split(' ').where((x) => x.isNotEmpty).firstOrNull ?? name;
  static String _f(double? v, [int decimals = 1]) => v == null ? '' : fmtDec(v, decimals);

  List<_Slide> _slides() {
    final ph = cur.physical;
    final comp = cur.composition;
    final pres = p;
    return [
      (title: 'Capa', body: _cover),
      if (_hasHealth()) (title: 'Saúde', body: _health),
      if (ph != null && (ph.restingHeartRate != null || ph.oxygenSaturation != null || pres?.pressaoSistolica != null))
        (title: 'Coração em repouso', body: _heart),
      if (comp != null && (comp.weight != null || comp.bodyFatPercent != null)) (title: 'Composição', body: _composition),
      if (_measureRows().isNotEmpty) (title: 'Medidas', body: _measures),
      if (_photo(cur, 'Frente') != null || _photo(cur, 'Lado') != null) (title: 'Fotos', body: _photos),
      if (_hasPosture()) (title: 'Postura e mobilidade', body: _posture),
      if (_strengthRows().isNotEmpty) (title: 'Força', body: _strength),
      if (_cardioTest(cur) != null) (title: 'Cardio', body: _cardio),
      if (pres != null && (pres.metas.isNotEmpty || pres.recado != null || pres.proximaAvaliacaoEm != null))
        (title: 'Próximos passos', body: _next),
    ];
  }

  void _go(int i, int count) => setState(() => _index = i.clamp(0, math.max(0, count - 1)));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final slides = _slides();
    final index = _index.clamp(0, math.max(0, slides.length - 1)).toInt();
    if (slides.isEmpty) {
      return Text('Esta avaliação ainda não tem dados para apresentar.', style: TextStyle(color: c.textMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (e) => _drag += e.delta.dx,
          onHorizontalDragEnd: (_) {
            if (_drag < -50) _go(index + 1, slides.length);
            if (_drag > 50) _go(index - 1, slides.length);
          },
          child: Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.base),
              child: Container(
                key: ValueKey(index),
                constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * .6),
                padding: const EdgeInsets.all(AppSpace.x2),
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Builder(builder: slides[index].body),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _navButton('‹', 'Slide anterior', index == 0 ? null : () => _go(index - 1, slides.length)),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < slides.length; i++)
                    Semantics(
                      button: true,
                      label: 'Slide ${i + 1}: ${slides[i].title}',
                      selected: i == index,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _go(i, slides.length),
                        child: SizedBox(
                          width: 24,
                          height: kMinTouch,
                          child: Center(
                            child: AnimatedContainer(
                              duration: AppMotion.of(context, AppMotion.quick),
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: i == index ? c.accent : c.surface2,
                                border: Border.all(color: i == index ? c.accent : c.border),
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _navButton('›', 'Próximo slide', index == slides.length - 1 ? null : () => _go(index + 1, slides.length)),
          ],
        ),
      ],
    );
  }

  Widget _navButton(String text, String label, VoidCallback? onTap) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: kMinTouch,
          height: kMinTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(text, style: TextStyle(color: onTap == null ? c.textFaint : c.text, fontSize: 22.4)),
        ),
      ),
    );
  }

  // ───────────── helpers visuais ─────────────

  Widget _h2(String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x2),
        child: Text(text, style: TextStyle(color: context.colors.text, fontSize: 22.4, fontWeight: FontWeight.w800)),
      );

  Widget _col(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: children);

  Widget _num(double v, String unit, {int decimals = 1, double size = 16, bool bold = true}) {
    final c = context.colors;
    return Text.rich(TextSpan(children: [
      TextSpan(text: _f(v, decimals), style: mono(context, size: size, weight: bold ? FontWeight.w700 : FontWeight.w400)),
      if (unit.isNotEmpty) TextSpan(text: unit, style: mono(context, size: size * .4 < 10 ? 10 : size * .4, color: c.textMuted)),
    ]));
  }

  /// `.pa-sum`: tabela Antes/Hoje (só com antes quando houver anterior).
  Widget _table(List<String> heads, List<List<Widget>> rows) {
    final c = context.colors;
    Widget cell(Widget w, int i) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Align(alignment: i == 0 ? Alignment.centerLeft : Alignment.centerRight, child: w),
        );
    return Table(
      columnWidths: const {0: FlexColumnWidth()},
      defaultColumnWidth: const IntrinsicColumnWidth(),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(children: [
          for (final (i, h) in heads.indexed)
            cell(Text(h, style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600)), i),
        ]),
        for (final r in rows)
          TableRow(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
            children: [for (final (i, w) in r.indexed) cell(w, i)],
          ),
      ],
    );
  }

  Widget _muted(String text) => Text(text, style: mono(context, color: context.colors.textMuted));

  // ───────────── 1. Capa ─────────────

  List<_Kpi> _kpis() {
    final c = cur.composition;
    final b = prev?.composition;
    final list = <_Kpi>[];
    if (c?.bodyFatPercent case final fat?) list.add((name: '% gordura', now: fat, before: b?.bodyFatPercent, unit: '%', lower: true));
    if (c?.leanMass case final lean?) list.add((name: 'Massa magra', now: lean, before: b?.leanMass, unit: 'kg', lower: false));
    if (c?.waist case final waist?) list.add((name: 'Cintura', now: waist, before: b?.waist, unit: 'cm', lower: true));
    final t = _cardioTest(cur);
    if (t?.resultado case final vo2? when t!.tipo != 'caminhada6') {
      list.add((name: 'VO₂', now: vo2, before: _cardioTest(prev)?.resultado, unit: '', lower: false));
    }
    if (list.length < 4 && c?.weight != null) list.add((name: 'Peso', now: c!.weight!, before: b?.weight, unit: 'kg', lower: true));
    return list.take(4).toList();
  }

  Widget _cover(BuildContext context) {
    final c = context.colors;
    final kpis = _kpis();
    final secoes = p?.secoes ?? const <String>[];
    final done = secoes.where((x) => !(p?.secoesPuladas.contains(x) ?? false)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x1,
      children: [
        PaEyebrow(hasBefore ? 'Antes × Depois' : 'Ponto de partida'),
        Text(widget.studentName == null ? 'Avaliação física' : _first(widget.studentName!),
            style: TextStyle(color: c.text, fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
        Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
          if (prev != null) ...[monoSpan(_date(prev!)), const TextSpan(text: ' → ')],
          monoSpan(_date(cur)),
          TextSpan(text: ' · avaliado por ${_first(cur.createdByName)}'),
        ])),
        const SizedBox(height: AppSpace.x1),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - AppSpace.x1) / 2;
          return Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              for (final k in kpis)
                Container(
                  width: w,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(k.name, style: TextStyle(color: c.textMuted, fontSize: 12)),
                      FittedBox(fit: BoxFit.scaleDown, child: _num(k.now, k.unit, size: 25.6)),
                      PaDelta(k.now, k.before, lower: k.lower),
                    ],
                  ),
                ),
            ],
          );
        }),
        if (done.isNotEmpty) PaNote(done.map(PresencialCatalog.sectionName).join(' · ')),
      ],
    );
  }

  // ───────────── 2. Saúde ─────────────

  bool _hasHealth() => p?.liberacao != null || cur.objetivo != null || cur.dores.isNotEmpty;

  Widget _health(BuildContext context) {
    final c = context.colors;
    return _col([
      _h2('Saúde'),
      if (p?.liberacao case final lib?) PaLib(lib),
      if (cur.objetivo case final goal?)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [const PaEyebrow('Objetivo'), Text(goal, style: TextStyle(color: c.text, fontWeight: FontWeight.w700))],
        ),
      if (cur.dores.isNotEmpty) ...[
        const PaEyebrow('Pontos de cuidado'),
        PaAlerts([
          for (final d in cur.dores)
            '${d.label} · ${d.antiga ? 'lesão ou cirurgia antiga' : d.intensity > 0 ? 'dor agora, EVA ${d.intensity}/10' : 'dor agora'}'
                '${d.note != null ? ' · ${d.note}' : ''}',
        ]),
      ],
    ]);
  }

  // ───────────── 3. Coração em repouso ─────────────

  Widget _heart(BuildContext context) {
    final now = cur.physical;
    final before = prev?.physical;
    final rows = <List<Widget>>[];
    if (p?.pressaoSistolica case final ps? when p!.pressaoDiastolica != null) {
      final pd = p!.pressaoDiastolica!;
      final bs = pp?.pressaoSistolica;
      final bd = pp?.pressaoDiastolica;
      rows.add([
        const Text('Pressão'),
        if (hasBefore) _muted(bs != null && bd != null ? '${_f(bs, 0)}/${_f(bd, 0)}' : ''),
        Text('${_f(ps, 0)}/${_f(pd, 0)}', style: mono(context, weight: FontWeight.w700)),
        p!.pressaoClasse == null ? const SizedBox.shrink() : PaCls(p!.pressaoClasse!),
      ]);
    }
    if (now?.restingHeartRate case final hr?) {
      rows.add([
        const Text('FC de repouso'),
        if (hasBefore) _muted(before?.restingHeartRate?.toString() ?? ''),
        _num(hr.toDouble(), 'bpm', decimals: 0),
        Text(hr < 60 ? 'boa' : hr <= 80 ? 'normal' : 'alta'),
      ]);
    }
    if (now?.oxygenSaturation case final spo2?) {
      rows.add([
        const Text('SpO₂'),
        if (hasBefore) _muted(before?.oxygenSaturation?.toString() ?? ''),
        _num(spo2.toDouble(), '%', decimals: 0),
        Text(spo2 >= 95 ? 'normal' : 'baixa'),
      ]);
    }
    return _col([
      _h2('Coração em repouso'),
      _table(['', if (hasBefore) 'Antes', 'Hoje', 'Faixa'], rows),
    ]);
  }

  // ───────────── 4. Composição ─────────────

  bool _methodChanged() {
    final before = prev?.composition?.bodyFatMethod;
    final now = cur.composition?.bodyFatMethod;
    return before != null && now != null && before != now;
  }

  static double _pos(double v, List<(double, double, String)> zones) {
    final min = zones.first.$1;
    final max = zones.last.$2;
    return ((v - min) / (max - min)).clamp(0.0, 1.0);
  }

  Widget _composition(BuildContext context) {
    final c = context.colors;
    final comp = cur.composition!;
    final b = prev?.composition;
    final female = p?.sexo == 'F';
    final zones = female
        ? const [(8.0, 14.0, 'Essencial'), (14.0, 21.0, 'Atleta'), (21.0, 25.0, 'Fitness'), (25.0, 32.0, 'Média'), (32.0, 45.0, 'Alta')]
        : const [(2.0, 6.0, 'Essencial'), (6.0, 14.0, 'Atleta'), (14.0, 18.0, 'Fitness'), (18.0, 25.0, 'Média'), (25.0, 36.0, 'Alta')];

    Widget zoneBar(double fat) => Semantics(
          label: '% de gordura ${_f(fat)}, faixa ${p?.zonaGordura ?? ''}',
          excludeSemantics: true,
          child: SizedBox(
            height: 52,
            child: LayoutBuilder(builder: (context, box) {
              Widget marker(double v, Color color) => Positioned(
                    left: _pos(v, zones) * box.maxWidth - 2,
                    top: 0,
                    child: Container(
                      width: 4,
                      height: 52,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.pill)),
                    ),
                  );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 6,
                    height: 40,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: Row(
                        children: [
                          for (final (i, z) in zones.indexed)
                            Expanded(
                              flex: ((z.$2 - z.$1) * 10).round(),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: c.surface2,
                                  border: i == 0 ? null : Border(left: BorderSide(color: c.bg)),
                                ),
                                alignment: Alignment.bottomCenter,
                                padding: const EdgeInsets.only(bottom: 2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(z.$3, style: TextStyle(color: c.textMuted, fontSize: 9.6)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (b?.bodyFatPercent case final bf?) marker(bf, c.textFaint),
                  marker(fat, c.accent),
                ],
              );
            }),
          ),
        );

    Widget stackBar(String label, double lean, double fat) {
      final total = lean + fat;
      return Row(
        spacing: AppSpace.x1,
        children: [
          SizedBox(width: 48, child: Text(label, style: TextStyle(color: c.textMuted, fontSize: 12))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: SizedBox(
                height: 32,
                child: Row(
                  children: [
                    Expanded(
                      flex: (lean / total * 1000).round(),
                      child: Container(
                        color: c.good,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.centerLeft,
                        child: Text('${_f(lean)} kg magra',
                            maxLines: 1, overflow: TextOverflow.clip, style: mono(context, size: 11.2, color: c.bg)),
                      ),
                    ),
                    Expanded(
                      flex: (fat / total * 1000).round(),
                      child: Container(
                        color: c.surface2,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.centerLeft,
                        child: Text('${_f(fat)} kg',
                            maxLines: 1, overflow: TextOverflow.clip, style: mono(context, size: 11.2, color: c.text)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    List<Widget> row(String name, double? now, double? before, String unit) => now == null
        ? const []
        : [
            Text(name, style: TextStyle(color: c.text)),
            if (hasBefore) _muted(_f(before)),
            _num(now, unit),
          ];

    final rows = [
      row('Peso', comp.weight, b?.weight, 'kg'),
      row('% gordura', comp.bodyFatPercent, b?.bodyFatPercent, '%'),
      row('Massa gorda', comp.fatMass, b?.fatMass, 'kg'),
      row('Massa magra', comp.leanMass, b?.leanMass, 'kg'),
      row('IMC', comp.imc, b?.imc, ''),
      row('Bioimpedância · % gordura', comp.scaleBodyFat, b?.scaleBodyFat, '%'),
      row('Bioimpedância · massa muscular', comp.scaleMuscleMass, b?.scaleMuscleMass, 'kg'),
    ].where((r) => r.isNotEmpty).toList();

    return _col([
      _h2('Composição'),
      if (comp.bodyFatPercent case final fat?) ...[
        zoneBar(fat),
        PaNote.rich(TextSpan(children: [
          const TextSpan(text: 'Hoje '),
          monoSpan('${_f(fat)}%', bold: true),
          TextSpan(text: ' · ${p?.zonaGordura ?? ''}'),
          if (b?.bodyFatPercent case final bfa?) ...[const TextSpan(text: ' · antes '), monoSpan('${_f(bfa)}%')],
          if (_methodChanged()) const TextSpan(text: ' · método diferente da anterior (comparação aproximada)'),
        ])),
      ],
      if (comp.leanMass != null && comp.fatMass != null)
        Column(
          spacing: AppSpace.x1,
          children: [
            if (b?.leanMass != null && b?.fatMass != null) stackBar('Antes', b!.leanMass!, b.fatMass!),
            stackBar('Hoje', comp.leanMass!, comp.fatMass!),
          ],
        ),
      if (widget.fatHistory.isNotEmpty && comp.bodyFatPercent != null)
        Semantics(
          label: 'Evolução do % de gordura',
          excludeSemantics: true,
          child: AspectRatio(
            aspectRatio: 3,
            child: CustomPaint(
              painter: _LinePainter([...widget.fatHistory.map((h) => h.$2), comp.bodyFatPercent!], c.accent),
            ),
          ),
        ),
      _table(['', if (hasBefore) 'Antes', 'Hoje'], rows),
    ]);
  }

  // ───────────── 5. Medidas ─────────────

  List<({String name, double now, double? before, bool trunk})> _measureRows() {
    final c = cur.composition;
    final b = prev?.composition;
    if (c == null) return const [];
    final all = [
      ('Pescoço', c.neck, b?.neck, true), ('Ombros', c.shoulder, b?.shoulder, true), ('Peitoral', c.chest, b?.chest, true),
      ('Cintura', c.waist, b?.waist, true), ('Abdômen', c.abdomen, b?.abdomen, true), ('Quadril', c.hip, b?.hip, true),
      ('Braço D', c.armRight, b?.armRight, false), ('Braço E', c.armLeft, b?.armLeft, false),
      ('Antebraço D', c.forearmRight, b?.forearmRight, false), ('Antebraço E', c.forearmLeft, b?.forearmLeft, false),
      ('Coxa D', c.thighRight, b?.thighRight, false), ('Coxa E', c.thighLeft, b?.thighLeft, false),
      ('Panturrilha D', c.calfRight, b?.calfRight, false), ('Panturrilha E', c.calfLeft, b?.calfLeft, false),
    ];
    return [
      for (final (name, now, before, trunk) in all)
        if (now != null) (name: name, now: now, before: before, trunk: trunk),
    ];
  }

  List<String> _asymmetries() {
    final c = cur.composition;
    if (c == null) return const [];
    final pairs = [
      ('braço', c.armRight, c.armLeft),
      ('antebraço', c.forearmRight, c.forearmLeft),
      ('coxa', c.thighRight, c.thighLeft),
      ('panturrilha', c.calfRight, c.calfLeft),
    ];
    return [
      for (final (name, d, e) in pairs)
        if (d != null && e != null && (d - e).abs() >= 1.5) '$name ${d > e ? 'D' : 'E'} +${_f((d - e).abs())} cm',
    ];
  }

  Widget _measures(BuildContext context) {
    final c = context.colors;
    final rows = _measureRows();
    final diffs = [for (final r in rows) if (r.before != null) (r.now - r.before!).abs()];
    final maxDiff = math.max(1.0, diffs.isEmpty ? 1.0 : diffs.reduce(math.max));
    final asym = _asymmetries();
    return _col([
      _h2('Medidas'),
      Column(
        spacing: 6,
        children: [
          for (final r in rows)
            Builder(builder: (context) {
              final diff = r.before == null ? null : r.now - r.before!;
              final good = diff != null && (r.trunk ? diff < 0 : diff > 0);
              return Row(
                spacing: AppSpace.x1,
                children: [
                  SizedBox(width: 96, child: Text(r.name, style: TextStyle(color: c.text, fontSize: 13.6))),
                  Expanded(
                    child: SizedBox(
                      height: 16,
                      child: LayoutBuilder(builder: (context, box) {
                        final half = box.maxWidth / 2;
                        final w = diff == null ? 0.0 : diff.abs() / maxDiff * half;
                        return Stack(
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 2,
                              height: 12,
                              child: Container(
                                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill))),
                            ),
                            Positioned(left: half, top: 0, bottom: 0, child: Container(width: 1, color: c.border)),
                            if (diff != null && diff != 0)
                              Positioned(
                                left: diff > 0 ? half : half - w,
                                top: 2,
                                width: w,
                                height: 12,
                                child: Container(
                                  decoration: BoxDecoration(
                                      color: good ? c.good : c.above, borderRadius: BorderRadius.circular(AppRadius.pill)),
                                ),
                              ),
                          ],
                        );
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 88,
                    child: Text.rich(
                      TextSpan(children: [
                        monoSpan(_f(r.now)),
                        if (diff != null && diff != 0)
                          TextSpan(
                            text: ' ${diff > 0 ? '+' : '−'}${_f(diff.abs())}',
                            style: mono(context, size: 11.2, color: good ? c.good : c.above),
                          ),
                      ]),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
      if (asym.isNotEmpty) PaNote('Lados diferentes: ${asym.join(' · ')}'),
    ]);
  }

  // ───────────── 6. Fotos ─────────────

  static AvaliacaoFoto? _photo(Avaliacao? a, String pose) =>
      a?.fotos.where((f) => f.grupo == SecFotos.poseGroup && f.legenda == pose && f.url != null).lastOrNull;

  Widget _photos(BuildContext context) {
    final c = context.colors;
    Widget figure(AvaliacaoFoto f, String caption) => Expanded(
          child: Column(
            spacing: 4,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Image.network(f.url!,
                      fit: BoxFit.cover,
                      semanticLabel: caption,
                      errorBuilder: (_, _, _) => ColoredBox(color: c.surface2)),
                ),
              ),
              Text(caption, style: TextStyle(color: c.textMuted, fontSize: 12)),
            ],
          ),
        );
    return _col([
      _h2('Fotos'),
      for (final pose in ['Frente', 'Lado'])
        if (_photo(cur, pose) case final now?)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpace.x1,
            children: [
              if (_photo(prev, pose) case final before?) figure(before, 'Antes · ${pose.toLowerCase()}'),
              figure(now, 'Hoje · ${pose.toLowerCase()}'),
            ],
          ),
    ]);
  }

  // ───────────── 7. Postura e mobilidade ─────────────

  static Map<String, String> _mobility(Avaliacao? a) {
    final doc = a?.presencial?.dadosClinicos;
    if (doc is! Map || doc['mobilidade'] is! Map) return const {};
    return {
      for (final e in (doc['mobilidade'] as Map).entries)
        if (e.value is String) e.key.toString(): e.value as String,
    };
  }

  List<String> _findings(Avaliacao? a) => [
        ...clinicalList(a?.presencial?.dadosClinicos, 'postura'),
        ...clinicalList(a?.presencial?.dadosClinicos, 'agachamento'),
      ];

  bool _hasPosture() =>
      p?.teste('sentarAlcancar') != null || p?.teste('tornozelo') != null || _mobility(cur).isNotEmpty || _findings(cur).isNotEmpty;

  static String _tri(String? state) => switch (state) { 'ok' => 'Normal', 'lim' => 'Limitado', 'dor' => 'Dor', _ => '' };

  Widget _bar(String label, double value, double max, String unit, bool now) {
    final c = context.colors;
    return Row(
      spacing: AppSpace.x1,
      children: [
        SizedBox(width: 48, child: Text(label, style: TextStyle(color: c.textMuted, fontSize: 12))),
        Expanded(
          child: Container(
            height: 14,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: FractionallySizedBox(
              widthFactor: max == 0 ? 0 : (value / max).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                    color: now ? c.accent : c.textFaint, borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
            ),
          ),
        ),
        _num(value, unit, decimals: value == value.roundToDouble() ? 0 : 1),
      ],
    );
  }

  Widget _posture(BuildContext context) {
    final sr = p?.teste('sentarAlcancar');
    final mob = _mobility(cur);
    final findings = _findings(cur);
    final fixed = _findings(prev).where((f) => !findings.contains(f)).toList();
    final ankle = p?.teste('tornozelo');
    final cm = sr?.valor('cm');
    final before = pp?.teste('sentarAlcancar')?.valor('cm');

    final mobRows = <List<Widget>>[
      for (final (name, d, e) in [('Ombro', mob['ombro_d'], mob['ombro_e']), ('Quadril', mob['quad_d'], mob['quad_e'])])
        if (d != null || e != null) [Text(name), Text(_tri(d)), Text(_tri(e))],
      if (ankle != null && (ankle.valor('d') != null || ankle.valor('e') != null))
        [
          const Text('Tornozelo'),
          Text(ankle.valor('d') == null ? '' : '${_f(ankle.valor('d'))} cm', style: mono(context)),
          Text(ankle.valor('e') == null ? '' : '${_f(ankle.valor('e'))} cm', style: mono(context)),
        ],
    ];

    return _col([
      _h2('Postura e mobilidade'),
      if (cm != null) ...[
        Column(
          spacing: AppSpace.x1,
          children: [
            if (before != null) _bar('Antes', before, math.max(before, cm), 'cm', false),
            _bar('Hoje', cm, math.max(before ?? cm, cm), 'cm', true),
          ],
        ),
        if (sr?.classificacao case final cls?)
          Row(spacing: AppSpace.x1, children: [const Text('Sentar e alcançar:'), PaCls(cls)]),
      ],
      if (mobRows.isNotEmpty) _table(['', 'Direito', 'Esquerdo'], mobRows),
      if (findings.isNotEmpty || fixed.isNotEmpty)
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            for (final f in findings) PaTag(f),
            for (final f in fixed) PaTag(f, strike: true),
          ],
        ),
    ]);
  }

  // ───────────── 8. Força ─────────────

  List<({String name, double now, double? before, String unit, String? cls})> _strengthRows() {
    final ph = cur.physical;
    final bph = prev?.physical;
    final out = <({String name, double now, double? before, String unit, String? cls})>[];
    if (ph?.gripRight case final gr?) out.add((name: 'Preensão D', now: gr, before: bph?.gripRight, unit: 'kg', cls: null));
    if (ph?.gripLeft case final gl?) out.add((name: 'Preensão E', now: gl, before: bph?.gripLeft, unit: 'kg', cls: null));
    const tests = [
      ('flexao', 'reps', 'Flexões', ''),
      ('abdominal', 'reps', 'Abdominal 1 min', ''),
      ('prancha', 'segundos', 'Prancha', 's'),
      ('salto', 'cm', 'Salto vertical', 'cm'),
      ('sentarLevantar', 'reps', 'Sentar e levantar', ''),
    ];
    for (final (tipo, key, name, unit) in tests) {
      final test = p?.teste(tipo);
      if (test?.valor(key) case final v?) {
        out.add((name: name, now: v, before: pp?.teste(tipo)?.valor(key), unit: unit, cls: test!.classificacao));
      }
    }
    final rm = p?.teste('rm');
    if (rm?.resultado case final r?) {
      out.add((name: '1RM ${rm!.texto?.toLowerCase() ?? ''}'.trim(), now: r, before: pp?.teste('rm')?.resultado, unit: 'kg', cls: null));
    }
    return out;
  }

  Widget _strength(BuildContext context) {
    final c = context.colors;
    final rows = _strengthRows();
    final gains = [for (final r in rows) if ((r.before ?? 0) > 0) (r.now - r.before!) / r.before! * 100];
    final avg = gains.isEmpty ? 0.0 : gains.reduce((a, b) => a + b) / gains.length;
    return _col([
      _h2('Força'),
      if (gains.isNotEmpty)
        Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 16), children: [
          const TextSpan(text: 'Melhora média '),
          monoSpan('${avg > 0 ? '+' : ''}${_f(avg, 0)}%', bold: true, color: c.text),
        ])),
      for (final r in rows)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(spacing: AppSpace.x1, children: [
              Flexible(child: Text(r.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w600))),
              if (r.cls != null) PaCls(r.cls!),
            ]),
            if (r.before != null) _bar('Antes', r.before!, math.max(r.now, r.before!), r.unit, false),
            _bar('Hoje', r.now, math.max(r.now, r.before ?? 0), r.unit, true),
          ],
        ),
    ]);
  }

  // ───────────── 9. Cardio ─────────────

  static TesteView? _cardioTest(Avaliacao? a) => a?.presencial?.testes
      .where((t) => PresencialCatalog.cardio.any((c) => c.api == t.tipo) && (t.resultado != null || t.tipo == 'corrida3000'))
      .firstOrNull;

  Widget _cardio(BuildContext context) {
    final c = context.colors;
    final test = _cardioTest(cur)!;
    final before = _cardioTest(prev);
    final name = PresencialCatalog.cardio.firstWhere((x) => x.api == test.tipo).name;
    const cuts = ['Muito fraca', 'Fraca', 'Regular', 'Boa', 'Excelente'];
    final at = cuts.indexOf(test.classificacao ?? '');
    final run = p?.corrida3000;
    final zones = p?.zonasFc ?? const <FaixaFcView>[];
    final prevPct = before?.percentil;
    return _col([
      _h2('Cardio'),
      Text('$name${before != null && before.tipo != test.tipo ? ' · teste diferente da anterior: comparação aproximada' : ''}',
          style: TextStyle(color: c.textMuted, fontSize: 16)),
      if (test.tipo == 'caminhada6' && test.resultado != null)
        Text.rich(TextSpan(children: [
          TextSpan(text: '${_f(test.resultado, 0)}%', style: mono(context, size: 32, weight: FontWeight.w700)),
          TextSpan(text: ' do previsto para a idade', style: TextStyle(color: c.text)),
        ]))
      else if (test.resultado case final vo2?) ...[
        Semantics(
          label: 'VO₂ ${_f(vo2)}, ${test.classificacao ?? ''}',
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Row(
              spacing: 2,
              children: [
                for (final (i, cut) in cuts.indexed)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                      color: i == at ? c.accent : c.surface2,
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(cut,
                            style: TextStyle(
                                fontSize: 11.2,
                                color: i == at ? c.onAccent : c.textMuted,
                                fontWeight: i == at ? FontWeight.w700 : FontWeight.w400)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x1,
          children: [
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'VO₂ '),
              monoSpan(_f(vo2), bold: true),
              TextSpan(text: ' ml/kg/min', style: mono(context, size: 11.2, color: c.textMuted)),
            ])),
            PaDelta(vo2, before?.tipo == test.tipo ? before?.resultado : null, lower: false),
          ],
        ),
        // Antes só conta com a mesma fonte: percentil de referências diferentes não se compara.
        if (test.percentil case final pct?)
          PercentileRuler(current: pct, previous: prevPct != null && prevPct.fonte == pct.fonte ? prevPct : null),
      ],
      if (run != null) ...[
        const PaSub('Paces de treino (min/km)', top: 0),
        PaZones([for (final x in run.paces) (x.name, '${paceText(x.fastSecondsPerKm)}–${paceText(x.slowSecondsPerKm)}')]),
        const PaSub('Previsão de prova', top: 0),
        PaZones([for (final x in run.previsoes) (x.name, '${durationText(x.seconds)} · ${paceText(x.paceSecondsPerKm)}/km')]),
      ],
      if (zones.isNotEmpty && !(p?.betabloqueador ?? false)) ...[
        const PaSub('Zonas de FC', top: 0),
        PaZones([for (final (i, z) in zones.indexed) ('Zona ${i + 1}', '${z.de}–${z.ate} bpm')]),
      ],
    ]);
  }

  // ───────────── 10. Próximos passos ─────────────

  Widget _next(BuildContext context) {
    final c = context.colors;
    final pres = p!;
    return _col([
      _h2('Próximos passos'),
      if (pres.proximaAvaliacaoEm case final next?)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PaEyebrow('Próxima avaliação'),
            Text('${_pad(next.day)}/${_pad(next.month)}/${next.year}', style: mono(context, size: 32, weight: FontWeight.w700)),
          ],
        ),
      if (pres.metas.isNotEmpty) ...[const PaEyebrow('Metas'), PaAlerts(pres.metas)],
      if (pres.recado case final note?)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border(left: BorderSide(color: c.accent, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('“$note”', style: TextStyle(color: c.text, fontSize: 16.8)),
              Text('— ${_first(cur.createdByName)}', style: TextStyle(color: c.textMuted, fontSize: 12)),
            ],
          ),
        ),
    ]);
  }
}

/// `.pa-line`: polilinha terracota do % de gordura (viewBox 300×100 do APP).
class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.color);
  final List<double> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300;
    final sy = size.height / 100;
    final min = points.reduce(math.min);
    final max = points.reduce(math.max);
    final range = max - min == 0 ? 1 : max - min;
    Offset at(int i) => Offset(
          (20 + i * (260 / math.max(1, points.length - 1))) * sx,
          (15 + (max - points[i]) / range * 70) * sy,
        );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(at(i), 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points || old.color != color;
}
