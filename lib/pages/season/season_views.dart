import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../season/season_models.dart';
import '../../season/season_progress_models.dart';
import '../../season/season_training_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/training/perf_parts.dart';
import 'season_ui.dart';

String _int(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Macro da temporada: título, avisos, números, carga por semana com as fases embaixo,
/// detalhe da fase escolhida, marcos e a evidência por trás das regras.
class SeasonResult extends StatefulWidget {
  const SeasonResult({
    super.key,
    required this.plan,
    required this.draft,
    required this.catalog,
    required this.studentWasNew,
    required this.eyebrow,
    this.progress,
  });

  /// Feito × planejado (fase 3). Nulo na prévia: só o planejado.
  final SeasonProgress? progress;
  final SeasonPlan plan;
  final SeasonDraft draft;
  final SeasonCatalog catalog;
  final bool studentWasNew;
  final String eyebrow;

  @override
  State<SeasonResult> createState() => _SeasonResultState();
}

class _SeasonResultState extends State<SeasonResult> {
  String? _filter;
  int _selected = 0;
  bool _real = false;

  bool get _isReal => _real && widget.progress != null;

  SeasonPlan get _p => widget.plan;
  SeasonCatalog get _cat => widget.catalog;

  /// Só as fontes que valem para esta temporada (API antiga: todas do catálogo).
  List<SeasonEvidence> get _evidence => _p.evidence ?? _cat.evidence;
  List<SeasonModality> get _mods => widget.draft.modalities;

  int _load(SeasonWeek w) => _filter == null ? w.load : w.parts.where((x) => x.modalityId == _filter).fold(0, (s, x) => s + x.load);

  int _mesoOf(int week) => math.max(0, _p.mesocycles.indexWhere((m) => week >= m.from && week <= m.to));

  String get _title {
    final a = widget.draft.events.where((e) => e.priority == 'A').toList()..sort((x, y) => x.date.compareTo(y.date));
    if (_p.family == 'col' && a.isNotEmpty) {
      return 'Temporada de ${seasonDay(a.first.date)} a ${seasonDay(a.first.endDate ?? a.first.date)}';
    }
    if (a.length > 1) return '${a.length} provas principais · ${a.map((e) => seasonDay(e.date)).join(' e ')}';
    if (a.length == 1) return '${a.first.name} em ${seasonDay(a.first.date)}';
    final p = widget.draft.principal;
    final obj = p == null ? null : _cat.find(p.id)?.objectives.where((o) => o.id == widget.draft.objective).firstOrNull?.name;
    return '${obj ?? 'Temporada'} · ${_p.summary.weeks} semanas';
  }

  @override
  void didUpdateWidget(SeasonResult old) {
    super.didUpdateWidget(old);
    if (_selected >= _p.mesocycles.length) _selected = 0;
    if (_filter != null && _mods.every((m) => m.id != _filter)) _filter = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _p.summary;
    final meso = _p.mesocycles.isEmpty ? null : _p.mesocycles[math.min(_selected, _p.mesocycles.length - 1)];
    final muted = TextStyle(color: c.textMuted, fontSize: 12.5);

    final timeline = [
      for (final m in _p.marks) (m.week, markColor(c, m.kind), seasonMarkText(m, widget.studentWasNew)),
      for (final m in _p.mesocycles.skip(1)) (m.from, phaseColor(c, m.color), 'Nova fase: ${m.name} (aviso no app)'),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            PerfEyebrow(widget.eyebrow),
            Semantics(
              header: true,
              child: Text(
                _title,
                style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ),
            if (_p.weeks.isNotEmpty)
              Text('${seasonDay(_p.weeks.first.start)} → ${seasonDay(s.end)}', style: mono(context, size: 12, color: c.sand)),
          ],
        ),
        for (final w in _p.warnings) SeasonWarn(w),
        // Linhas de 2 com a altura do conteúdo: a proporção fixa estourava a nota de 2 linhas em 360 px.
        _kpiRows([
            _Kpi('Semanas', '${s.weeks}', null, '${_p.mesocycles.length} fases · fim ${seasonDay(s.end)}'),
            _Kpi(
              'Sessões/sem',
              s.averageSessions.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', ''),
              null,
              _mods.map((m) => '${_cat.name(m.id).split(' ').first} ${m.sessions}×').join(' · '),
            ),
            _Kpi('Carga média', _int(s.averageLoad), 'UA', 'pico na semana ${s.peakWeek}'),
            _Kpi(
              'Marcos',
              '${s.evaluations + s.events}',
              null,
              '${s.evaluations} avaliações · ${s.events} ${_p.family == 'col' ? 'datas de jogo' : 'provas'}',
            ),
        ]),
        PerfCard(
          eyebrow: _isReal ? 'Feito × planejado' : 'Planejado',
          title: const Text('Carga semanal da temporada'),
          trailing: widget.progress != null || _mods.length > 1
              ? Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (widget.progress != null)
                      PerfSegmented<bool>(
                        label: 'Fonte',
                        options: const [(false, 'Planejado'), (true, 'Feito × planejado')],
                        value: _isReal,
                        onChanged: (v) => setState(() => _real = v),
                      ),
                    if (_mods.length > 1 && !_isReal) ..._chips(),
                  ],
                )
              : null,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: _isReal
                  ? [_legend(context, c.accent, 'Feito'), _legend(context, Colors.transparent, 'Planejado', outline: c.textMuted)]
                  : [
                      for (final (i, m) in _mods.indexed)
                        if (_filter == null || _filter == m.id) _legend(context, modalityColor(c, i), _cat.name(m.id)),
                      _legend(context, c.accent.withValues(alpha: .45), 'Semana leve'),
                    ],
            ),
            _Chart(
              plan: _p,
              mods: _mods,
              filter: _filter,
              load: _load,
              selected: _selected,
              progress: _isReal ? widget.progress : null,
              onSelect: (w) => setState(() => _selected = _mesoOf(w)),
              onPhase: (i) => setState(() => _selected = i),
            ),
            if (_isReal) ..._realCaption(context),
            if (!_isReal)
            Text.rich(
              TextSpan(
                style: TextStyle(color: c.textMuted, fontSize: 13),
                children: [
                  TextSpan(
                    text: 'Fig. 1',
                    style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand),
                  ),
                  TextSpan(
                    text:
                        ' · Carga planejada por semana, ${_filter == null ? 'somando as modalidades' : _cat.name(_filter!).toLowerCase()}. '
                        'Carga = sessões × minutos × RPE previsto da fase (UA). Toque numa semana ou fase para ver o detalhe.',
                  ),
                ],
              ),
            ),
          ],
        ),
        if (meso != null)
          PerfCard(
            eyebrow: 'Semanas ${meso.from}–${meso.to} · ${seasonDay(meso.start)} a ${seasonDay(meso.end)}',
            title: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpace.x1,
              children: [swatch(phaseColor(c, meso.color)), Text(meso.name)],
            ),
            children: [
              Text(meso.forStudent, style: TextStyle(color: c.textMuted, fontSize: 13)),
              for (final d in meso.details)
                _Detail(
                  detail: d,
                  color: modalityColor(c, math.max(0, _mods.indexWhere((m) => m.id == d.modalityId))),
                  name: _cat.name(d.modalityId),
                ),
              for (final n in meso.notes) _why(context, n.text, n.source),
              if (_mods.length > 1)
                Text(
                  'Mesmo dia: a sessão de força fica em outro horário ou dia que a sessão de qualidade (em terracota). Massa e força máxima não sofrem com o treino combinado; potência sofre se cair na mesma sessão (Schumann 2022).',
                  style: muted,
                ),
            ],
          ),
        PerfCard(
          eyebrow: 'Linha do tempo',
          title: const Text('Pontos de contato com o aluno'),
          children: [
            for (final (week, color, text) in timeline)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.x1,
                children: [
                  SizedBox(
                    width: 56,
                    child: Text('sem $week', style: mono(context, size: 12, color: c.textMuted)),
                  ),
                  Padding(padding: const EdgeInsets.only(top: 4), child: swatch(color)),
                  Expanded(
                    child: Text(text, style: TextStyle(color: c.text, fontSize: 13.5)),
                  ),
                ],
              ),
          ],
        ),
        PerfCard(
          eyebrow: 'Acompanhamento',
          title: const Text('Como o app vai acompanhar'),
          children: [
            for (final (ok, text) in const [
              (true, 'Carga de cada sessão = RPE da sessão × minutos, em todas as modalidades. Planejado × feito por semana.'),
              (true, 'RIR em cada série de força: a carga se ajusta ao dia do aluno.'),
              (true, 'Sinal para semana leve: desempenho caiu, dor subiu ou RPE alto em 2 treinos seguidos.'),
              (false, 'Sem razão carga aguda : crônica como alerta de lesão.'),
            ])
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.x1,
                children: [
                  Text(
                    ok ? '✓' : '✕',
                    style: mono(context, size: 13, weight: FontWeight.w700, color: ok ? c.good : c.accentHover),
                  ),
                  Expanded(
                    child: Text(text, style: TextStyle(color: c.text, fontSize: 13.5)),
                  ),
                ],
              ),
          ],
        ),
        if (_evidence.isNotEmpty)
          Container(
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  title: Text(
                    'De onde vêm as regras',
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  trailing: Text('${_evidence.length}', style: mono(context, size: 12, color: c.textMuted)),
                  childrenPadding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x2),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final e in _evidence)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: c.border)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(e.finding, style: TextStyle(color: c.text, fontSize: 13)),
                            Text(e.rule, style: TextStyle(color: c.sand, fontSize: 13)),
                            Text(e.source, style: mono(context, size: 11, color: c.textMuted)),
                          ],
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

  Widget _legend(BuildContext context, Color color, String text, {Color? outline}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      outline == null
          ? swatch(color)
          : Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(border: Border.all(color: outline), borderRadius: BorderRadius.circular(2)),
            ),
      Text(text, style: TextStyle(color: context.colors.textMuted, fontSize: 12)),
    ],
  );

  List<Widget> _chips() => [
    PerfChip(label: 'Todas', selected: _filter == null, onTap: () => setState(() => _filter = null)),
    for (final m in _mods) PerfChip(label: _cat.name(m.id), selected: _filter == m.id, onTap: () => setState(() => _filter = m.id)),
  ];

  /// Legenda do feito: como se calcula e as semanas com treino sem esforço (fora da soma, não zero).
  List<Widget> _realCaption(BuildContext context) {
    final c = context.colors;
    final missing = widget.progress!.weeks.where((w) => w.withoutEffort > 0).toList();
    return [
      Text.rich(
        TextSpan(
          style: TextStyle(color: c.textMuted, fontSize: 13),
          children: [
            TextSpan(text: 'Fig. 1', style: mono(context, size: 13, weight: FontWeight.w600, color: c.sand)),
            const TextSpan(
              text: ' · Carga feita por semana, com o contorno da planejada. Feito = esforço (0–10) × minutos de cada treino '
                  'registrado, de musculação e de endurance, somados por semana.',
            ),
          ],
        ),
      ),
      if (missing.isNotEmpty)
        Text.rich(
          TextSpan(
            style: TextStyle(color: c.textMuted, fontSize: 12.5),
            children: [
              TextSpan(text: 'Sem esforço informado', style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
              const TextSpan(text: ' · fora da soma: '),
              for (final (i, w) in missing.indexed) ...[
                if (i > 0) const TextSpan(text: ' · '),
                const TextSpan(text: 'semana '),
                TextSpan(text: '${w.week}', style: mono(context, size: 12.5, color: c.textMuted)),
                const TextSpan(text: ' ('),
                TextSpan(text: '${w.withoutEffort}', style: mono(context, size: 12.5, color: c.textMuted)),
                TextSpan(text: w.withoutEffort == 1 ? ' treino)' : ' treinos)'),
              ],
            ],
          ),
        ),
    ];
  }
}

Widget _why(BuildContext context, String text, String source) {
  final c = context.colors;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
    decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(text, style: TextStyle(color: c.sand, fontSize: 13)),
        Text(source, style: mono(context, size: 11, color: c.textMuted)),
      ],
    ),
  );
}

Widget _kpiRows(List<Widget> kpis) => Column(
      spacing: 12,
      children: [
        for (var i = 0; i < kpis.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(child: kpis[i]),
                Expanded(child: i + 1 < kpis.length ? kpis[i + 1] : const SizedBox()),
              ],
            ),
          ),
      ],
    );

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.unit, this.note);
  final String label, value;
  final String? unit;
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          PerfEyebrow(label),
          Text.rich(
            TextSpan(
              style: mono(context, size: 24, weight: FontWeight.w600),
              children: [
                TextSpan(text: value),
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
              ],
            ),
          ),
          Text(
            note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Barras empilhadas por modalidade (44 de largura por semana, com rolagem lateral) e a faixa das fases.
class _Chart extends StatelessWidget {
  const _Chart({
    required this.plan,
    required this.mods,
    required this.filter,
    required this.load,
    required this.selected,
    required this.onSelect,
    required this.onPhase,
    this.progress,
  });
  final SeasonPlan plan;
  final List<SeasonModality> mods;
  final String? filter;
  final int Function(SeasonWeek) load;
  final int selected;

  /// Com progresso, desenha a feita sólida dentro do contorno da planejada.
  final SeasonProgress? progress;
  final ValueChanged<int> onSelect, onPhase;

  static const _w = 44.0, _h = 200.0;

  String _label(SeasonWeek w, SeasonWeekProgress? p) {
    if (progress == null) return 'Semana ${w.index}: ${load(w)} UA';
    if (p?.done == null) return 'Semana ${w.index}: planejado ${p?.planned ?? w.load} UA, ainda não começou';
    return 'Semana ${w.index}: feito ${p!.done} de ${p.planned} UA${p.withoutEffort > 0 ? ', ${p.withoutEffort} sem esforço' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final real = progress;
    SeasonWeekProgress? done(int week) => real?.weeks.where((x) => x.week == week).firstOrNull;
    final peak = real != null
        ? real.weeks.fold(0, (m, w) => math.max(m, math.max(w.planned, w.done ?? 0)))
        : plan.weeks.fold(0, (m, w) => math.max(m, load(w)));
    final step = [100, 200, 250, 500, 1000, 2000, 2500, 5000].firstWhere((s) => s * 4 >= peak, orElse: () => 10000);
    final max = step * 4;
    final sel = plan.mesocycles.isEmpty ? null : plan.mesocycles[math.min(selected, plan.mesocycles.length - 1)];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _h + 24,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final w in plan.weeks)
                  Semantics(
                    button: true,
                    label: _label(w, done(w.index)),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(w.index),
                      child: SizedBox(
                        width: _w,
                        child: Opacity(
                          opacity: sel != null && w.index >= sel.from && w.index <= sel.to ? 1 : .5,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (plan.marks.where((m) => m.week == w.index && m.kind != 'aval').firstOrNull case final flag?)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: flag.kind == 'prova' ? c.accent : c.text,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    flag.kind == 'prova' ? '★' : 'T',
                                    style: mono(
                                      context,
                                      size: 10,
                                      weight: FontWeight.w700,
                                      color: flag.kind == 'prova' ? c.onAccent : c.bg,
                                    ),
                                  ),
                                ),
                              Text(
                                real == null ? _int(load(w)) : done(w.index)?.done == null ? '—' : _int(done(w.index)!.done!),
                                style: mono(context, size: 9.5, weight: FontWeight.w600, color: c.textMuted),
                              ),
                              const SizedBox(height: 3),
                              if (real != null)
                                _RealBar(
                                  planned: max == 0 ? 0 : (done(w.index)?.planned ?? 0) * _h / max,
                                  done: max == 0 ? 0 : (done(w.index)?.done ?? 0) * _h / max,
                                )
                              else
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                child: Column(
                                  children: [
                                    for (final (i, part) in w.parts.indexed.toList().reversed)
                                      if (filter == null || filter == part.modalityId)
                                        Container(
                                          width: 26,
                                          height: max == 0 ? 0 : part.load * _h / max,
                                          color: modalityColor(c, i).withValues(alpha: w.isLight ? .45 : 1),
                                        ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, width: plan.weeks.length * _w, color: c.textMuted),
          Row(
            children: [
              for (final w in plan.weeks)
                SizedBox(
                  width: _w,
                  child: Text(
                    '${w.index}',
                    textAlign: TextAlign.center,
                    style: mono(context, size: 11, color: c.textMuted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          Row(
            children: [
              for (final (i, m) in plan.mesocycles.indexed)
                Semantics(
                  button: true,
                  selected: i == selected,
                  label: m.name,
                  child: GestureDetector(
                    onTap: () => onPhase(i),
                    child: Container(
                      width: m.weeks * _w - 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.all(AppSpace.x1),
                      decoration: BoxDecoration(
                        color: phaseColor(c, m.color).withValues(alpha: i == selected ? 1 : .55),
                        border: i == selected ? Border.all(color: c.text, width: 2) : null,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: m.color == 'raise' ? c.text : c.bg, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          Text('${m.weeks} sem', style: mono(context, size: 10.5, color: m.color == 'raise' ? c.text : c.bg)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.detail, required this.color, required this.name});
  final SeasonPhaseDetail detail;
  final Color color;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final key = TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600);
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Row(
            spacing: AppSpace.x1,
            children: [
              swatch(color),
              Flexible(
                child: Text(
                  name,
                  style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                detail.principal ? 'principal' : detail.phaseName,
                style: mono(context, size: 11, weight: FontWeight.w600, color: c.textFaint),
              ),
            ],
          ),
          Text('Parâmetros', style: key),
          Text(detail.parameters, style: TextStyle(color: c.text, fontSize: 13.5)),
          Text('Semana típica', style: key),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final s in detail.typicalWeek)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 4),
                  decoration: BoxDecoration(color: s.quality ? c.accentSoft : c.raise, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Text(
                    s.name,
                    style: TextStyle(color: s.quality ? c.accentHover : c.text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          _why(context, detail.why, detail.source),
        ],
      ),
    );
  }
}

/// A temporada como o aluno vê: quanto falta, em que fase está, o que vem depois.
class SeasonStudentView extends StatelessWidget {
  const SeasonStudentView({
    super.key,
    required this.plan,
    required this.draft,
    required this.catalog,
    required this.week,
    this.today,
    this.applied = false,
    this.thisWeek,
    this.freeSession,
  });

  final SeasonPlan plan;
  final SeasonDraft draft;
  final SeasonCatalog catalog;

  /// 0 = ainda não começou; além do fim = encerrada.
  final int week;
  final DateTime? today;

  /// Treinos gerados (fase 2): mostra "Esta semana" com o que o personal liberou.
  final bool applied;
  final SeasonTrainingWeek? thisWeek;

  /// Sessão livre (CA4.1), só para o próprio aluno: aparece quando a temporada tem coletivo, luta,
  /// raquete, misto ou saúde (a sessão dessas modalidades é registrada com minutos + esforço).
  final Widget? freeSession;

  bool get _hasFreeModality =>
      draft.modalities.any((m) => !const {null, 'end', 'estet', 'forca'}.contains(catalog.find(m.id)?.family));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateUtils.dateOnly(today ?? DateTime.now());
    final n = plan.weeks.length;
    final cw = n == 0 ? 1 : week.clamp(1, n);
    final current = plan.mesocycles.where((m) => cw >= m.from && cw <= m.to).firstOrNull;
    final next = current == null ? null : plan.mesocycles.where((m) => m.from > current.to).firstOrNull;
    final marks = plan.marks.where((m) => m.week >= cw).toList()..sort((a, b) => a.week.compareTo(b.week));
    final mark = marks.firstOrNull;
    final events = draft.events.where((e) => e.priority == 'A' && !e.date.isBefore(now)).toList()..sort((a, b) => a.date.compareTo(b.date));
    final main = events.firstOrNull;
    final w = n == 0 ? null : plan.weeks[cw - 1];
    final small = TextStyle(color: c.textMuted, fontSize: 12);
    final h3 = TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w800);
    final objective = draft.principal == null
        ? null
        : catalog.find(draft.principal!.id)?.objectives.where((o) => o.id == draft.objective).firstOrNull?.name;

    Widget hero(List<Widget> children) => Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: children),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        hero([
          Text.rich(
            TextSpan(
              style: small,
              children: [
                TextSpan(text: main != null ? '${main.name} · ' : objective ?? 'Temporada'),
                if (main != null) TextSpan(text: seasonDay(main.date), style: monoInherit),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: AppSpace.x1,
            children: [
              Text(
                main != null ? '${math.max(0, main.date.difference(now).inDays)}' : '${math.max(0, n - week)}',
                key: const ValueKey('season-count'),
                style: mono(context, size: 44, weight: FontWeight.w700),
              ),
              Flexible(
                child: Text(main != null ? 'dias' : 'semanas para fechar o ciclo', style: TextStyle(color: c.textMuted)),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.x2),
          LayoutBuilder(
            builder: (context, box) {
              final total = n == 0 ? 1 : n;
              return SizedBox(
                height: 44,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 6,
                      child: Row(
                        spacing: 4,
                        children: [
                          for (final m in plan.mesocycles)
                            Expanded(
                              flex: m.weeks,
                              child: Container(
                                height: 12,
                                decoration: BoxDecoration(
                                  color: phaseColor(c, m.color).withValues(alpha: m.to < week ? .45 : 1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (week >= 1 && week <= n)
                      Positioned(
                        left: (week - .5) / total * box.maxWidth - 14,
                        top: 0,
                        child: Column(
                          children: [
                            Container(
                              width: 3,
                              height: 24,
                              decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(2)),
                            ),
                            Text('você', style: mono(context, size: 10, weight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ]),
        if (current != null && w != null)
          hero([
            Text.rich(
              TextSpan(
                style: small,
                children: [
                  TextSpan(text: week < 1 ? 'Começa · semana ' : 'Agora · semana '),
                  TextSpan(text: '${w.index}', style: monoInherit),
                  const TextSpan(text: ' de '),
                  TextSpan(text: '$n', style: monoInherit),
                ],
              ),
            ),
            Row(
              spacing: AppSpace.x1,
              children: [
                swatch(phaseColor(c, current.color)),
                Flexible(child: Text('${current.name}${w.isLight ? ' · semana leve' : ''}', style: h3)),
              ],
            ),
            Text(current.forStudent, style: small),
            if (w.isLight)
              seasonCallout(context, 'Semana mais leve de propósito: menos volume para você recuperar e render mais na próxima.')
            else if (current.phase == 'taper')
              seasonCallout(context, 'Menos volume de propósito: você chega descansado na prova.'),
            for (final (i, m) in draft.modalities.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpace.x1,
                  children: [
                    Padding(padding: const EdgeInsets.only(top: 4), child: swatch(modalityColor(c, i))),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            catalog.name(m.id),
                            style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            m.principal
                                ? current.name
                                : current.details.where((d) => d.modalityId == m.id).firstOrNull?.phaseName ?? current.name,
                            style: small,
                          ),
                        ],
                      ),
                    ),
                    Text('${w.parts.where((p) => p.modalityId == m.id).firstOrNull?.sessions ?? 0}×', style: mono(context, size: 13)),
                  ],
                ),
              ),
          ]),
        if (applied)
          hero([
            Text('Esta semana', style: h3),
            if (thisWeek == null || thisWeek!.sessions.isEmpty)
              Text('Os treinos aparecem aqui quando seu personal aprovar.', style: small)
            else
              for (final s in thisWeek!.sessions)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.x1,
                    children: [
                      Padding(padding: const EdgeInsets.only(top: 4), child: swatch(modalityColor(c, s.modalityIndex))),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${seasonWeekDays[s.day % 7]} · ${s.title}',
                                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w700)),
                            Text(s.released ? seasonSummary(s.exercises, s.blocks) : 'seu personal está ajustando', style: small),
                            if (s.released && s.note != null) Text('“${s.note}”', style: small),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
                        decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.pill)),
                        child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                          Container(width: 6, height: 6, decoration: BoxDecoration(color: s.released ? c.good : c.above, shape: BoxShape.circle)),
                          Text(s.released ? 'PRONTO' : 'EM PREPARO', style: mono(context, size: 10, weight: FontWeight.w600, color: c.sand)),
                        ]),
                      ),
                    ],
                  ),
                ),
            if (freeSession != null && _hasFreeModality) ...[
              Text('Jogo, luta ou aula fora do plano? Registre os minutos e o esforço: conta na carga da semana.', style: small),
              freeSession!,
            ],
          ]),
        if (next != null)
          hero([
            Text.rich(
              TextSpan(
                style: small,
                children: [
                  const TextSpan(text: 'Próxima fase · em '),
                  TextSpan(text: '${math.max(0, next.start.difference(now).inDays)}', style: monoInherit),
                  const TextSpan(text: ' dias'),
                ],
              ),
            ),
            Text(next.name, style: h3),
            Text(next.forStudent, style: small),
          ]),
        if (mark != null)
          hero([
            Text.rich(
              TextSpan(
                style: small,
                children: [
                  const TextSpan(text: 'Próximo marco · semana '),
                  TextSpan(text: '${mark.week}', style: monoInherit),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    mark.kind == 'aval'
                        ? 'Avaliação com o personal'
                        : mark.kind == 'prova'
                        ? seasonEventText(mark.label)
                        : mark.label,
                    style: h3,
                  ),
                ),
                if (mark.week <= n) Text(seasonDay(plan.weeks[mark.week - 1].start), style: mono(context, size: 11, color: c.sand)),
              ],
            ),
          ]),
        hero([
          Text('Linha do tempo', style: h3),
          for (final m in plan.mesocycles)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpace.x1,
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(seasonDay(m.start), style: mono(context, size: 12, color: c.textMuted)),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Opacity(opacity: m.to < week ? .45 : 1, child: swatch(phaseColor(c, m.color))),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(color: m.to < week ? c.textMuted : c.text, fontSize: 13.5),
                        children: [
                          if (m.to < week) const TextSpan(text: '✓ '),
                          TextSpan(
                            text: m.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' · '),
                          TextSpan(text: '${m.weeks}', style: monoInherit),
                          const TextSpan(text: ' sem'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ]),
      ],
    );
  }
}

/// Barra do feito (terracota) dentro do contorno da planejada.
class _RealBar extends StatelessWidget {
  const _RealBar({required this.planned, required this.done});
  final double planned, done;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 26,
      height: math.max(planned, done),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            height: planned,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: c.textMuted),
                left: BorderSide(color: c.textMuted),
                right: BorderSide(color: c.textMuted),
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
          ),
          Container(
            width: 16,
            height: done,
            decoration: BoxDecoration(color: c.accent, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
          ),
        ],
      ),
    );
  }
}
