import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../app/format.dart';
import '../../auth/models.dart' show formatDateOnly;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import 'home_widgets.dart';
import 'nutritionist_panel.dart' show appointmentRow;
import '../../api/training_api.dart';
import '../../training/plan_editing.dart';
import '../plans/students_logic.dart';

/// `TrainerHomePanel`: números da carteira, agenda (dia ou semana), últimas atividades,
/// adesão por faixa, treinos por dia, avaliações a vencer e convites pendentes.
class TrainerPanel extends StatefulWidget {
  const TrainerPanel({super.key, required this.trainer});

  final TrainerDashboard trainer;

  static const dueWindow = 14;

  /// "há 5 min", "há 3 h", "ontem", "há 4 dias".
  static String ago(DateTime when, DateTime now) {
    final elapsed = now.difference(when);
    if (elapsed.inMinutes < 60) return 'há ${math.max(1, elapsed.inMinutes)} min';
    if (elapsed.inHours < 24) return 'há ${elapsed.inHours} h';
    final days = elapsed.inDays;
    return days == 1 ? 'ontem' : 'há $days dias';
  }

  @override
  State<TrainerPanel> createState() => _TrainerPanelState();
}

class _TrainerPanelState extends State<TrainerPanel> {
  List<RosterStatus> _attention = const [];
  List<Appointment> _today = const [];
  List<Appointment> _week = const [];
  bool _weekView = true;
  late final DateTime _todayDate = dayOf(DateTime.now());
  late final DateTime _weekStart = mondayOf(_todayDate);
  int? _adherence;
  List<(String, int, bool)> _buckets = const [];
  List<(StudentRosterItem, int)> _due = const [];
  List<PendingInvite> _pending = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = DashboardApi(context.read<ApiClient>());
    final end = DateTime(_weekStart.year, _weekStart.month, _weekStart.day + 7).subtract(const Duration(microseconds: 1));
    final rosterF = api.studentRoster();
    final limitsF = TrainingApi(context.read<ApiClient>()).getProfessionalPreferences();
    final scheduleF = api.schedule(_weekStart, end);
    final linksF = api.pendingLinks();
    final assistedF = api.pendingAssisted();

    final limits = (await limitsF).value ?? const ProfessionalPreferences();
    final roster = (await rosterF).value ?? const <StudentRosterItem>[];
    final today = dayOf(DateTime.now());
    final statuses = [for (final s in roster) evaluateRoster(s, limits, today)];
    final attention = statuses.where((s) => s.needsAttention).toList()
      ..sort((a, b) => b.score != a.score ? b.score.compareTo(a.score) : a.student.name.compareTo(b.student.name));

    // Semana fechada (a penúltima do quadro): a em curso ainda vai receber treino.
    final closed = [
      for (final s in roster)
        if (s.weeks.length > 1 && s.weeks[s.weeks.length - 2].target > 0) s.weeks[s.weeks.length - 2],
    ];
    int? adherence;
    var buckets = const <(String, int, bool)>[];
    if (closed.isNotEmpty) {
      final avg = closed.map((w) => math.min(1.0, w.done / w.target)).reduce((a, b) => a + b) / closed.length;
      adherence = (avg * 100).round();
      buckets = [
        ('Meta batida', closed.where((w) => w.done >= w.target).length, true),
        ('50–99%', closed.where((w) => w.done < w.target && w.done * 2 >= w.target).length, false),
        ('Abaixo de 50%', closed.where((w) => w.done > 0 && w.done * 2 < w.target).length, false),
        ('Sem treino', closed.where((w) => w.done == 0).length, false),
      ];
    }

    final due = [
      for (final s in statuses)
        if (s.assessmentAgeDays != null &&
            limits.alertAssessmentDays - s.assessmentAgeDays! >= 0 &&
            limits.alertAssessmentDays - s.assessmentAgeDays! <= TrainerPanel.dueWindow)
          (s.student, limits.alertAssessmentDays - s.assessmentAgeDays!),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    final week = ((await scheduleF).value ?? const <Appointment>[]).where((a) => a.isOpen).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final pending = [...?(await linksF).value, ...?(await assistedF).value];

    if (!mounted) return;
    setState(() {
      _attention = attention;
      _adherence = adherence;
      _buckets = buckets;
      _due = due.take(4).toList();
      _week = week;
      _today = week.where((a) => a.day == today).toList();
      _pending = pending;
    });
  }

  /// Segunda a sábado; o domingo só entra quando tem consulta.
  List<DateTime> _weekDays() {
    final days = [for (var i = 0; i < 6; i++) DateTime(_weekStart.year, _weekStart.month, _weekStart.day + i)];
    final sunday = DateTime(_weekStart.year, _weekStart.month, _weekStart.day + 6);
    if (_week.any((a) => a.day == sunday)) days.add(sunday);
    return days;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trainer;
    final now = DateTime.now();
    final next = _today.where((a) => a.startsAt.isAfter(now)).firstOrNull;
    const gap = SizedBox(height: AppSpace.x2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeCard(
          semantics: 'Resumo dos alunos',
          children: [
            AutoGrid(minWidth: 160, children: [
              Kpi(label: const TextSpan(text: 'Alunos'), value: TextSpan(text: '${t.activeStudents}')),
              Kpi(label: const TextSpan(text: 'Precisam de atenção'), value: TextSpan(text: '${_attention.length}')),
              Kpi(label: const TextSpan(text: 'Treinos dos alunos na semana'), value: TextSpan(text: '${t.sessionsThisWeek}')),
              if (_adherence != null)
                Kpi(
                  label: const TextSpan(text: 'Adesão da última semana'),
                  value: TextSpan(children: [TextSpan(text: '$_adherence'), unitSpan(context, '%', 28)]),
                ),
              Kpi(
                label: const TextSpan(text: 'Hoje na agenda'),
                value: TextSpan(text: '${_today.length}'),
                note: next == null
                    ? null
                    : TextSpan(children: [const TextSpan(text: 'próxima '), monoSpan(context, fmtTime(next.startsAt))]),
              ),
            ]),
          ],
        ),
        gap,
        HomeCard(
          title: _weekView ? 'Agenda da semana' : 'Agenda de hoje',
          trailing: Semantics(
            label: 'Período da agenda',
            child: Wrap(spacing: AppSpace.x1, children: [
              ChipButton(selected: !_weekView, onPressed: () => setState(() => _weekView = false), child: const Text('Dia')),
              ChipButton(selected: _weekView, onPressed: () => setState(() => _weekView = true), child: const Text('Semana')),
              const LinkChip('Mês', '/agenda'),
            ]),
          ),
          children: [
            if (!_weekView)
              _today.isEmpty
                  ? Text('Nenhuma consulta hoje.', style: muted(context))
                  : HomeList(rows: [for (final a in _today) appointmentRow(context, a)])
            else if (_week.isEmpty)
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Nenhuma consulta nesta semana. '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GestureDetector(
                      onTap: () => context.go('/agenda'),
                      child: Text('Marcar consulta',
                          style: TextStyle(color: context.colors.accent, decoration: TextDecoration.underline)),
                    ),
                  ),
                ]),
                style: muted(context),
              )
            else ...[
              _WeekGrid(days: _weekDays(), week: _week, today: _todayDate),
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x2),
                child: Text('Cheio: confirmada · contorno: aguardando confirmação.', style: muted(context, 12.8)),
              ),
            ],
          ],
        ),
        gap,
        HomeCard(
          title: 'Últimas atividades',
          trailing: const LinkChip('Meus alunos', '/alunos'),
          children: [
            if (t.recentActivity.isEmpty)
              Text(
                  t.activeStudents == 0
                      ? 'Nenhum aluno vinculado ainda.'
                      : 'Nenhum treino concluído pelos alunos nos últimos 14 dias.',
                  style: muted(context))
            else
              for (final (i, item) in t.recentActivity.indexed) _feedItem(context, item, first: i == 0, now: now),
          ],
        ),
        if (_buckets.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Adesão da última semana',
            children: [
              for (final (i, (label, count, hit)) in _buckets.indexed) ...[
                if (i > 0) const SizedBox(height: AppSpace.x1),
                BarRow(
                  label: label,
                  value: TextSpan(text: '$count'),
                  fraction: frac(count, _buckets.fold(0, (s, b) => s + b.$2)),
                  hit: hit,
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x2),
                child: Text('Alunos com plano, pela semana fechada.', style: muted(context, 12.8)),
              ),
            ],
          ),
        ],
        if (t.dailySessions.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Treinos concluídos pelos alunos',
            trailing: Text.rich(
              TextSpan(children: [const TextSpan(text: 'por dia · últimos '), monoSpan(context, '${t.dailySessions.length}')]),
              style: muted(context),
            ),
            children: [
              DailyColumns(
                dates: [for (final d in t.dailySessions) d.date],
                counts: [for (final d in t.dailySessions) d.count],
                semantics:
                    '${t.dailySessions.fold(0, (s, d) => s + d.count)} treinos concluídos nos últimos ${t.dailySessions.length} dias',
              ),
            ],
          ),
        ],
        if (_due.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Avaliações a vencer',
            trailing: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'próximos '),
                monoSpan(context, '${TrainerPanel.dueWindow}'),
                const TextSpan(text: ' dias'),
              ]),
              style: muted(context),
            ),
            children: [
              HomeList(rows: [
                for (final (student, days) in _due)
                  HomeListRow(
                    title: student.name,
                    detail: Text.rich(TextSpan(children: [
                      const TextSpan(text: 'vence em '),
                      monoSpan(context, '$days', size: 12.8, color: context.colors.textMuted),
                      TextSpan(text: days == 1 ? ' dia' : ' dias'),
                    ])),
                    trailing: LinkChip('Agendar', '/agenda?aluno=${student.studentId}&tipo=avaliacao'),
                  ),
              ]),
            ],
          ),
        ],
        if (_pending.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Convites',
            trailing: Text.rich(
              TextSpan(children: [
                monoSpan(context, '${_pending.length}'),
                TextSpan(text: _pending.length == 1 ? ' pendente' : ' pendentes'),
              ]),
              style: muted(context),
            ),
            children: [
              HomeList(rows: [
                for (final invite in _pending.take(4))
                  HomeListRow(title: invite.name, detail: Text(invite.detail), trailing: const LinkChip('Ver', '/alunos')),
              ]),
            ],
          ),
        ],
      ],
    );
  }

  Widget _feedItem(BuildContext context, StudentActivity item, {required bool first, required DateTime now}) {
    final c = context.colors;
    return Semantics(
      link: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.go('/alunos/${item.studentId}/historico'),
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(item.studentName, style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
                  const SizedBox(width: AppSpace.x1),
                  Text(TrainerPanel.ago(item.endedAt, now), style: mono(context, size: 12, color: c.textMuted)),
                ],
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${item.routineName} · '),
                  monoSpan(context, '${item.exercises}', color: c.textMuted),
                  TextSpan(text: item.exercises == 1 ? ' exercício · ' : ' exercícios · '),
                  monoSpan(context, '${item.sets}', color: c.textMuted),
                  TextSpan(text: item.sets == 1 ? ' série' : ' séries'),
                ]),
                style: muted(context),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: AppSpace.x2,
                runSpacing: 4,
                children: [
                  if (item.volume > 0)
                    Text.rich(TextSpan(children: [
                      monoSpan(context, fmtNum(item.volume, decimals: 0, group: true), weight: FontWeight.w700),
                      unitSpan(context, 'kg', 14),
                      TextSpan(text: ' volume', style: muted(context, 12.8)),
                    ])),
                  if (item.perceivedEffort != null)
                    Text.rich(TextSpan(children: [
                      TextSpan(text: 'PSE ', style: muted(context, 12.8)),
                      monoSpan(context, '${item.perceivedEffort}', weight: FontWeight.w700),
                    ])),
                  if (item.records.isNotEmpty)
                    Text.rich(
                      TextSpan(children: [
                        monoSpan(context, '${item.records.length}', color: c.accent, weight: FontWeight.w700),
                        TextSpan(text: item.records.length == 1 ? ' recorde' : ' recordes'),
                      ]),
                      style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
              if (item.records.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(item.records.join(' · '), style: muted(context, 12.8)),
              ],
              if ((item.observation ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('“${item.observation}”', style: muted(context, 12.8).copyWith(fontStyle: FontStyle.italic)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// `.week-grid`: hora × dia, rolando de lado no celular (mínimo de 512 de largura).
class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.days, required this.week, required this.today});

  final List<DateTime> days;
  final List<Appointment> week;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hours = {for (final a in week) a.startsAt.hour}.toList()..sort();
    return LayoutBuilder(builder: (context, box) {
      const hourCol = 56.0;
      final dayCol = math.max(96.0, (math.max(box.maxWidth, 512) - hourCol - 2) / days.length);
      Widget cell(Widget child, {double? width, Color? color}) =>
          Container(width: width, color: color ?? c.surface, child: child);

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          decoration: BoxDecoration(color: c.border, border: Border.all(color: c.border)),
          child: Table(
            defaultColumnWidth: FixedColumnWidth(dayCol),
            columnWidths: const {0: FixedColumnWidth(hourCol)},
            border: TableBorder.symmetric(inside: BorderSide(color: c.border)),
            children: [
              TableRow(
                decoration: BoxDecoration(color: c.surface),
                children: [
                  cell(const SizedBox.shrink()),
                  for (final d in days)
                    cell(Padding(
                      padding: const EdgeInsets.all(AppSpace.x1),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_capitalize(kWeekdayAbbrPt[d.weekday - 1].replaceAll('.', '')),
                              style: TextStyle(fontSize: 12, color: c.textMuted)),
                          Text(d.day.toString().padLeft(2, '0'),
                              style: mono(context, size: 16, weight: FontWeight.w700, color: d == today ? c.accent : c.text)),
                        ],
                      ),
                    )),
                ],
              ),
              for (final hour in hours)
                TableRow(
                  decoration: BoxDecoration(color: c.surface),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.x1),
                      child: Text('${hour.toString().padLeft(2, '0')}:00', style: mono(context, size: 12, color: c.textFaint)),
                    ),
                    for (final d in days) _slot(context, d, hour),
                  ],
                ),
            ],
          ),
        ),
      );
    });
  }

  Widget _slot(BuildContext context, DateTime day, int hour) {
    final c = context.colors;
    final slot = week.where((a) => a.day == day && a.startsAt.hour == hour).toList();
    final hh = hour.toString().padLeft(2, '0');
    if (slot.isEmpty) {
      // Horário vazio numa linha que já existe: abre "Marcar consulta" no dia e hora.
      return Semantics(
        button: true,
        label: 'Marcar consulta em ${fmtDayMonth(day)} às $hh:00',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go('/agenda?quando=${formatDateOnly(day)}T$hh:00'),
          child: const SizedBox(height: kMinTouch),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, a) in slot.indexed) ...[
            if (i > 0) const SizedBox(height: 4),
            Semantics(
              link: true,
              hint: a.status == 'proposed' ? 'Aguardando confirmação' : 'Confirmada',
              child: GestureDetector(
                onTap: () => context.go('/agenda'),
                child: CustomPaint(
                  painter: a.status == 'proposed' ? DashedBorderPainter(color: c.textFaint, radius: AppRadius.md) : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 4),
                    decoration: a.status == 'proposed'
                        ? null
                        : BoxDecoration(
                            color: c.raise,
                            border: Border.all(color: c.border),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(fmtTime(a.startsAt), style: mono(context, size: 12, color: a.status == 'proposed' ? c.textMuted : c.text)),
                        Text(a.studentName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: a.status == 'proposed' ? c.textMuted : c.text)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
