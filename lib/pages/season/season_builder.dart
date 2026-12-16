import 'package:material_ui/material_ui.dart';

import '../../season/season_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/training/perf_parts.dart';
import '../endurance/endurance_ui.dart' show DateButton;
import 'season_ui.dart';

// Nomes que já são o próprio evento ("Temporada", "Campeonato"…); os demais viram "Prova · 10 km".
const _eventNames = {
  'Temporada',
  'Campeonato',
  'Competição',
  'Luta',
  'Torneio',
  'Hyrox',
  'Apresentação',
  'Teste de 1RM',
  'Projeto / competição',
};
const _gymFamilies = {'estet', 'forca', 'saude'};
const _firstPhase = [
  ('clutch', 'Treinos Clutch do nível', 'Prontos, com vídeo. Séries e RIR seguem a fase sozinhos.'),
  ('zero', 'Montar do zero', 'Abre o editor com a fase e as faixas já marcadas.'),
];
const _deload = [('auto', 'Pelo nível'), ('leve', 'Fixa'), ('sinal', 'Por sinal'), ('none', 'Não usar')];

String _fold(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const to = 'aaaaaeeeeiiiiooooouuuuc';
  final lower = s.toLowerCase();
  return String.fromCharCodes(
    lower.runes.map((r) {
      final i = from.indexOf(String.fromCharCode(r));
      return i < 0 ? r : to.codeUnitAt(i);
    }),
  );
}

/// Regras do construtor, puras (testáveis sem tela): cada toque devolve um rascunho novo.
abstract final class SeasonDraftRules {
  /// Objetivo que a principal não aceita vira o primeiro dela.
  static SeasonDraft fixObjective(SeasonCatalog catalog, SeasonDraft d) {
    final pm = d.principal == null ? null : catalog.find(d.principal!.id);
    if (pm == null || pm.objectives.any((o) => o.id == d.objective)) return d;
    return d.copyWith(objective: pm.objectives.first.id);
  }

  static SeasonDraft toggle(SeasonCatalog catalog, SeasonDraft d, SeasonModalityOption mod, bool newStudent) {
    if (d.modalities.any((m) => m.id == mod.id)) return remove(catalog, d, mod.id);
    if (d.modalities.length >= 4) return d;
    final first = d.modalities.isEmpty;
    final added = SeasonModality(mod.id, first, newStudent ? 'ini' : 'int', _gymFamilies.contains(mod.family) ? 2 : 3, 60);
    return fixObjective(catalog, d.copyWith(modalities: [...d.modalities, added], events: first ? const [] : d.events));
  }

  static SeasonDraft remove(SeasonCatalog catalog, SeasonDraft d, String id) {
    final removed = d.modalities.firstWhere((m) => m.id == id);
    final rest = d.modalities.where((m) => m.id != id).toList();
    if (!removed.principal || rest.isEmpty) return fixObjective(catalog, d.copyWith(modalities: rest));
    // Sem a principal, a próxima assume e as provas (que eram dela) saem.
    rest[0] = rest[0].copyWith(principal: true);
    return fixObjective(catalog, d.copyWith(modalities: rest, events: const []));
  }

  static SeasonDraft makePrincipal(SeasonCatalog catalog, SeasonDraft d, String id) {
    if (d.principal?.id == id) return d;
    final mods = [for (final m in d.modalities) m.copyWith(principal: m.id == id)]
      ..sort((a, b) => (b.principal ? 1 : 0) - (a.principal ? 1 : 0));
    return fixObjective(catalog, d.copyWith(modalities: mods, events: const []));
  }

  static SeasonDraft addEvent(SeasonDraft d, String distance, DateTime today) {
    final hasA = d.events.any((e) => e.priority == 'A');
    final date = today.add(Duration(days: hasA ? 70 : 112));
    final ev = SeasonEvent(
      _eventNames.contains(distance) ? distance : 'Prova · $distance',
      date,
      distance == 'Temporada' ? date.add(const Duration(days: 16 * 7)) : null,
      distance,
      hasA ? 'B' : 'A',
    );
    return d.copyWith(events: [...d.events, ev]);
  }
}

/// Construtor da temporada (só o personal): modalidades → objetivo → experiência e semana →
/// provas ou duração → para começar → ajustes finos.
class SeasonBuilder extends StatefulWidget {
  const SeasonBuilder({
    super.key,
    required this.catalog,
    required this.context,
    required this.draft,
    required this.onChanged,
    required this.existing,
    required this.dirty,
    required this.busy,
    required this.error,
    required this.onSave,
    required this.onEnd,
  });

  final SeasonCatalog catalog;
  final SeasonCurrent context;
  final SeasonDraft draft;
  final ValueChanged<SeasonDraft> onChanged;
  final bool existing, dirty, busy;
  final String? error;
  final VoidCallback onSave, onEnd;

  @override
  State<SeasonBuilder> createState() => _SeasonBuilderState();
}

class _SeasonBuilderState extends State<SeasonBuilder> {
  String _query = '';
  String? _category;

  SeasonCatalog get _cat => widget.catalog;
  SeasonDraft get _d => widget.draft;
  SeasonModalityOption? get _pm => _d.principal == null ? null : _cat.find(_d.principal!.id);
  bool get _needsEvent => _pm != null && _cat.needsEvent(_pm!.family, _d.objective);
  bool get _collective => _pm?.family == 'col';

  void _set(SeasonDraft d) => widget.onChanged(SeasonDraftRules.fixObjective(_cat, d));

  void _change(String id, SeasonModality Function(SeasonModality) f) =>
      _set(_d.copyWith(modalities: [for (final m in _d.modalities) m.id == id ? f(m) : m]));

  void _event(int i, SeasonEvent Function(SeasonEvent) f) =>
      _set(_d.copyWith(events: [for (var j = 0; j < _d.events.length; j++) j == i ? f(_d.events[j]) : _d.events[j]]));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ctx = widget.context;
    final pm = _pm;
    final q = _fold(_query.trim());
    final visible = _cat.modalities.where(
      (m) => (_category == null || m.category == _category) && (q.isEmpty || _fold(m.name).contains(q)),
    );
    final label = TextStyle(color: c.textMuted, fontSize: 12);

    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    PerfEyebrow(widget.existing ? 'Temporada' : 'Nova temporada'),
                    Text(
                      ctx.ownerName,
                      style: TextStyle(color: c.text, fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                    Text.rich(
                      TextSpan(
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                        children: [
                          if (ctx.ownerAge != null) ...[
                            TextSpan(text: '${ctx.ownerAge}', style: monoInherit),
                            const TextSpan(text: ' anos · '),
                          ],
                          TextSpan(text: ctx.isNewStudent ? 'primeira vez no Clutch' : ctx.currentPlanName ?? 'sem plano ativo'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (ctx.isNewStudent && !widget.existing) ...[
            const SizedBox(height: AppSpace.x1),
            const SeasonWarn('Sem plano e sem avaliação ainda. A temporada já sai com a avaliação inicial na semana 1.'),
          ],

          // 1 · Modalidades
          _Step(
            n: 1,
            done: _d.modalities.isNotEmpty,
            title: 'Modalidades',
            hint: 'uma principal e quantas complementares precisar',
            children: [
              AppTextField(hint: 'Buscar: natação, corrida, musculação…', onChanged: (v) => setState(() => _query = v)),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 4,
                  children: [
                    _Tab(label: 'Todas', selected: _category == null, onTap: () => setState(() => _category = null)),
                    for (final cat in _cat.categories)
                      _Tab(label: cat.name, selected: _category == cat.id, onTap: () => setState(() => _category = cat.id)),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in visible)
                    Opacity(
                      opacity: m.available ? 1 : .45,
                      child: PerfChip(
                        label: m.available ? m.name : '${m.name} · em breve',
                        selected: _d.modalities.any((x) => x.id == m.id),
                        onTap: m.available ? () => _set(SeasonDraftRules.toggle(_cat, _d, m, ctx.isNewStudent)) : () {},
                      ),
                    ),
                ],
              ),
              for (final (i, m) in _d.modalities.indexed)
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Row(
                    spacing: AppSpace.x1,
                    children: [
                      swatch(modalityColor(c, i)),
                      Expanded(
                        child: Text(_cat.name(m.id), style: TextStyle(color: c.text, fontSize: 13)),
                      ),
                      Semantics(
                        button: true,
                        label: m.principal ? 'Principal' : 'Tornar principal',
                        child: InkWell(
                          onTap: () => _set(SeasonDraftRules.makePrincipal(_cat, _d, m.id)),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 32),
                            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: m.principal ? c.accentSoft : c.bg,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Text(
                              m.principal ? '★ Principal' : 'Complementar',
                              style: mono(context, size: 11, weight: FontWeight.w600, color: m.principal ? c.accentHover : c.textMuted),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tirar ${_cat.name(m.id)}',
                        onPressed: () => _set(SeasonDraftRules.remove(_cat, _d, m.id)),
                        icon: AppIcon('xmark', size: 16, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              if (_d.modalities.isNotEmpty)
                Text('A principal define as fases e as provas. As complementares seguem as fases dela.', style: label),
            ],
          ),

          if (pm != null) ...[
            // 2 · Objetivo
            _Step(
              n: 2,
              done: true,
              title: 'Objetivo · ${pm.name}',
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final o in pm.objectives)
                      PerfChip(
                        label: o.name,
                        selected: _d.objective == o.id,
                        onTap: () => _set(_d.copyWith(objective: o.id)),
                      ),
                  ],
                ),
              ],
            ),

            // 3 · Experiência e semana
            _Step(
              n: 3,
              done: true,
              title: 'Experiência e semana',
              children: [
                for (final (i, m) in _d.modalities.indexed)
                  Container(
                    padding: const EdgeInsets.all(AppSpace.x1),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpace.x1,
                      children: [
                        Row(
                          spacing: AppSpace.x1,
                          children: [
                            swatch(modalityColor(c, i)),
                            Expanded(
                              child: Text(
                                _cat.name(m.id),
                                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text('${m.sessions}× · ${m.minutes} min', style: mono(context, size: 12, color: c.textMuted)),
                          ],
                        ),
                        PerfSegmented<String>(
                          label: 'Experiência em ${_cat.name(m.id)}',
                          options: [for (final e in _cat.experiences) (e.id, e.name)],
                          value: m.experience,
                          onChanged: (v) => _change(m.id, (x) => x.copyWith(experience: v)),
                        ),
                        Text('Sessões por semana', style: label),
                        PerfSegmented<int>(
                          label: 'Sessões por semana',
                          options: [for (final n in _cat.sessions) (n, '$n')],
                          value: m.sessions,
                          onChanged: (v) => _change(m.id, (x) => x.copyWith(sessions: v)),
                        ),
                        Text('Minutos por sessão', style: label),
                        PerfSegmented<int>(
                          label: 'Minutos por sessão',
                          options: [for (final n in _cat.minutes) (n, '$n')],
                          value: m.minutes,
                          onChanged: (v) => _change(m.id, (x) => x.copyWith(minutes: v)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            // 4 · Provas ou duração
            _Step(
              n: 4,
              done: !_needsEvent || _d.events.any((e) => e.priority == 'A'),
              title: _needsEvent ? (_collective ? 'Temporada' : 'Provas e competições') : 'Duração',
              children: _needsEvent
                  ? [
                      for (final (i, e) in _d.events.indexed)
                        _EventRow(
                          key: ValueKey('ev$i-${e.distance}'),
                          event: e,
                          collective: _collective,
                          distances: pm.events,
                          onChanged: (v) => _event(i, (_) => v),
                          onRemove: () => _set(
                            _d.copyWith(
                              events: [
                                for (var j = 0; j < _d.events.length; j++)
                                  if (j != i) _d.events[j],
                              ],
                            ),
                          ),
                        ),
                      if (!_collective || _d.events.isEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final dist in pm.events)
                              PerfChip(
                                label: '+ $dist',
                                selected: false,
                                onTap: () {
                                  if (_d.events.length < 10) _set(SeasonDraftRules.addEvent(_d, dist, DateUtils.dateOnly(DateTime.now())));
                                },
                              ),
                          ],
                        ),
                      Text(
                        _collective ? 'Início e fim do campeonato. A pré-temporada é contada de trás para frente.' : 'A = principal: pode haver mais de uma, e cada A ganha o próprio ciclo (base → específico → polimento). B = semana mais leve, sem ciclo próprio.',
                        style: label,
                      ),
                    ]
                  : [
                      PerfSegmented<int>(
                        label: 'Duração',
                        options: [for (final w in _cat.durations) (w, '$w sem')],
                        value: _d.durationWeeks,
                        onChanged: (v) => _set(_d.copyWith(durationWeeks: v)),
                      ),
                      Text('12 semanas casa com o plano trimestral.', style: label),
                    ],
            ),

            if (ctx.isNewStudent)
              // 5 · Para começar (decisão D5: sem a opção de IA na 1ª entrega)
              _Step(
                n: 5,
                done: true,
                title: 'Para começar',
                children: [
                  for (final (key, title, text) in _firstPhase)
                    Semantics(
                      button: true,
                      selected: _d.firstPhaseSource == key,
                      child: InkWell(
                        onTap: () => _set(_d.copyWith(firstPhaseSource: key)),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: kMinTouch),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
                          decoration: BoxDecoration(
                            color: _d.firstPhaseSource == key ? c.accentSoft : c.surface2,
                            border: Border.all(color: _d.firstPhaseSource == key ? c.accent : c.border),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                title,
                                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              Text(text, style: TextStyle(color: c.textMuted, fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Text('Avaliação inicial na semana 1. Os treinos de cada fase chegam na próxima etapa da periodização.', style: label),
                ],
              ),
          ],

          // Ajustes finos
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: AppSpace.x2),
                  title: Text(
                    'Ajustes finos',
                    style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Começa em', style: label),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DateButton(
                        label: 'Começa em',
                        value: _d.startDate,
                        onChanged: (v) => _set(_d.copyWith(startDate: v)),
                      ),
                    ),
                    const SizedBox(height: AppSpace.x1),
                    Text('Semana leve', style: label),
                    const SizedBox(height: 4),
                    PerfSegmented<String>(
                      label: 'Semana leve',
                      options: _deload,
                      value: _d.deloadMode,
                      onChanged: (v) => _set(_d.copyWith(deloadMode: v)),
                    ),
                    if (pm?.family == 'end') ...[
                      const SizedBox(height: AppSpace.x1),
                      Text('Distribuição de intensidade', style: label),
                      const SizedBox(height: 4),
                      PerfSegmented<String>(
                        label: 'Distribuição de intensidade',
                        options: const [('pol', 'Polarizada'), ('pir', 'Piramidal')],
                        value: _d.distribution,
                        onChanged: (v) => _set(_d.copyWith(distribution: v)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          if (widget.error != null) ...[SeasonWarn(widget.error!), const SizedBox(height: AppSpace.x1)],
          AppButton.primary(
            expand: true,
            label: pm == null
                ? 'Escolha a modalidade principal'
                : widget.busy
                ? 'Salvando…'
                : widget.existing
                ? (widget.dirty ? 'Salvar alterações' : 'Temporada salva')
                : 'Criar temporada',
            onPressed: pm == null || widget.busy || (widget.existing && !widget.dirty) ? null : widget.onSave,
          ),
          if (widget.existing) ...[
            const SizedBox(height: AppSpace.x1),
            AppButton(expand: true, label: 'Encerrar temporada', onPressed: widget.busy ? null : widget.onEnd),
          ],
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.done, required this.title, this.hint, required this.children});
  final int n;
  final bool done;
  final String title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.x2),
      padding: const EdgeInsets.only(top: AppSpace.x2),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.x1,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: done ? c.good : c.raise, shape: BoxShape.circle),
            child: Text(
              '$n',
              style: mono(context, size: 12, weight: FontWeight.w700, color: done ? c.bg : c.sand),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                if (hint != null) Text(hint!, style: TextStyle(color: c.textMuted, fontSize: 12)),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? c.surface2 : null, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Text(
            label,
            style: TextStyle(color: selected ? c.text : c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// Uma prova: nome, prioridade, data e distância (ou início e fim, no esporte coletivo).
class _EventRow extends StatefulWidget {
  const _EventRow({
    super.key,
    required this.event,
    required this.collective,
    required this.distances,
    required this.onChanged,
    required this.onRemove,
  });
  final SeasonEvent event;
  final bool collective;
  final List<String> distances;
  final ValueChanged<SeasonEvent> onChanged;
  final VoidCallback onRemove;

  @override
  State<_EventRow> createState() => _EventRowState();
}

class _EventRowState extends State<_EventRow> {
  late final _name = TextEditingController(text: widget.event.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = widget.event;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Row(
            spacing: 4,
            children: [
              Expanded(
                child: AppTextField(
                  controller: _name,
                  maxLength: 120,
                  onChanged: (v) {
                    if (v.trim().isNotEmpty) widget.onChanged(e.copyWith(name: v.trim()));
                  },
                ),
              ),
              if (!widget.collective)
                PerfSegmented<String>(
                  label: 'Prioridade',
                  options: const [('A', 'A'), ('B', 'B')],
                  value: e.priority,
                  onChanged: (v) => widget.onChanged(e.copyWith(priority: v)),
                ),
              IconButton(
                tooltip: 'Tirar ${e.name}',
                onPressed: widget.onRemove,
                icon: AppIcon('xmark', size: 16, color: c.textMuted),
              ),
            ],
          ),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DateButton(
                label: widget.collective ? 'Início da temporada' : 'Data',
                value: e.date,
                onChanged: (v) => widget.onChanged(e.copyWith(date: v)),
              ),
              if (widget.collective)
                DateButton(
                  label: 'Fim da temporada',
                  value: e.endDate ?? e.date,
                  onChanged: (v) => widget.onChanged(e.copyWith(endDate: v)),
                )
              else
                SizedBox(
                  width: 140,
                  child: AppSelect<String>(
                    value: widget.distances.contains(e.distance) ? e.distance : widget.distances.first,
                    options: [for (final d in widget.distances) (d, d)],
                    onChanged: (v) => widget.onChanged(e.copyWith(distance: v)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
