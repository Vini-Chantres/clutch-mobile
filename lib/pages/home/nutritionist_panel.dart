import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'home_widgets.dart';

/// `NutritionistHomePanel`: números dos pacientes, quem precisa de atenção, agenda de hoje,
/// refeições por dia, meta de kcal e variação de peso. As regras vêm prontas da API.
class NutritionistPanel extends StatefulWidget {
  const NutritionistPanel({super.key, required this.nutri});

  final NutritionistDashboard nutri;

  /// Texto do motivo, se é vermelho e o atalho. Todos levam à dieta do paciente.
  static (String, bool, String) describe(PatientAlert alert) => switch (alert.kind) {
        'nodiet' => ('Sem dieta prescrita', false, 'Prescrever'),
        'nolog' => (
            alert.value != null
                ? 'Sem registrar refeição há ${alert.value} ${alert.value == 1 ? 'dia' : 'dias'}'
                : 'Sem registrar refeição nos últimos 30 dias',
            true,
            'Ver dieta'
          ),
        'above' => ('Acima da meta em ${alert.value ?? ''} de 7 dias', false, 'Ver dieta'),
        'stale' => ('Dieta sem revisão há ${alert.value ?? ''} semanas', false, 'Revisar dieta'),
        _ => ('Precisa de atenção', false, 'Ver dieta'),
      };

  @override
  State<NutritionistPanel> createState() => _NutritionistPanelState();
}

class _NutritionistPanelState extends State<NutritionistPanel> {
  List<Appointment> _today = const [];
  int _weekCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final today = dayOf(now);
    final start = mondayOf(now);
    final end = DateTime(start.year, start.month, start.day + 7).subtract(const Duration(microseconds: 1));
    final week = ((await DashboardApi(context.read<ApiClient>()).schedule(start, end)).value ?? const <Appointment>[])
        .where((a) => a.isOpen)
        .toList();
    if (!mounted) return;
    setState(() {
      _weekCount = week.length;
      _today = week.where((a) => a.day == today).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nutri;
    final now = DateTime.now();
    final next = _today.where((a) => a.startsAt.isAfter(now)).firstOrNull;
    final kcalRows = [
      ('Na meta (±10%)', n.kcal.onTarget, true),
      ('Acima', n.kcal.above, false),
      ('Abaixo', n.kcal.below, false),
      ('Sem registro', n.kcal.noLog, false),
    ];
    final kcalTotal = kcalRows.fold(0, (s, r) => s + r.$2);
    const gap = SizedBox(height: AppSpace.x2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeCard(
          semantics: 'Resumo dos pacientes',
          children: [
            AutoGrid(minWidth: 160, children: [
              Kpi(label: const TextSpan(text: 'Pacientes'), value: TextSpan(text: '${n.patients}')),
              Kpi(
                label: const TextSpan(text: 'Registraram refeição hoje'),
                value: TextSpan(children: [TextSpan(text: '${n.loggedToday}'), unitSpan(context, '/${n.patients}', 28)]),
                note: TextSpan(children: [const TextSpan(text: 'ontem '), monoSpan(context, '${n.loggedYesterday}')]),
              ),
              if (n.onTargetPercent != null)
                Kpi(
                  label: const TextSpan(text: 'Dentro da meta de kcal (7 d)'),
                  value: TextSpan(children: [TextSpan(text: '${n.onTargetPercent}'), unitSpan(context, '%', 28)]),
                ),
              Kpi(
                label: TextSpan(children: [const TextSpan(text: 'Sem registro há '), monoSpan(context, '3'), const TextSpan(text: '+ dias')]),
                value: TextSpan(text: '${n.withoutLog}'),
              ),
              Kpi(
                label: const TextSpan(text: 'Consultas na semana'),
                value: TextSpan(text: '$_weekCount'),
                note: next == null
                    ? null
                    : TextSpan(children: [const TextSpan(text: 'próxima '), monoSpan(context, fmtTime(next.startsAt))]),
              ),
            ]),
          ],
        ),
        gap,
        HomeCard(
          title: 'Precisam de atenção',
          trailing: const LinkChip('Ver pacientes', '/pacientes'),
          children: [
            if (n.alerts.isEmpty)
              Text(n.patients == 0 ? 'Nenhum paciente vinculado ainda.' : 'Ninguém precisando de atenção agora. Bom sinal.',
                  style: muted(context))
            else ...[
              HomeList(rows: [
                for (final alert in n.alerts.take(5))
                  () {
                    final (text, bad, action) = NutritionistPanel.describe(alert);
                    return HomeListRow(
                      title: alert.name,
                      detail: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Wrap(children: [AlertBadge(text, bad: bad)]),
                      ),
                      trailing: LinkChip(action, '/pacientes/${alert.patientId}/dieta'),
                    );
                  }(),
              ]),
              if (n.alerts.length > 5)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.x2),
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'e mais '),
                      monoSpan(context, '${n.alerts.length - 5}'),
                      const TextSpan(text: ' em Pacientes'),
                    ]),
                    style: muted(context, 12.8),
                  ),
                ),
            ],
          ],
        ),
        gap,
        HomeCard(
          title: 'Agenda de hoje',
          trailing: const LinkChip('Agenda', '/agenda'),
          children: [
            if (_today.isEmpty)
              Text('Nenhuma consulta hoje.', style: muted(context))
            else
              HomeList(rows: [for (final a in _today) appointmentRow(context, a)]),
          ],
        ),
        if (n.dailyMeals.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Refeições registradas por dia',
            trailing: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'todos os pacientes · últimos '),
                monoSpan(context, '${n.dailyMeals.length}'),
              ]),
              style: muted(context),
            ),
            children: [
              DailyColumns(
                dates: [for (final d in n.dailyMeals) d.date],
                counts: [for (final d in n.dailyMeals) d.count],
                semantics:
                    '${n.dailyMeals.fold(0, (s, d) => s + d.count)} refeições registradas nos últimos ${n.dailyMeals.length} dias',
              ),
            ],
          ),
        ],
        if (kcalTotal > 0) ...[
          gap,
          HomeCard(
            title: 'Meta de kcal nos últimos 7 dias',
            children: [
              for (final (i, (label, count, hit)) in kcalRows.indexed) ...[
                if (i > 0) const SizedBox(height: AppSpace.x1),
                BarRow(label: label, value: TextSpan(text: '$count'), fraction: frac(count, kcalTotal), hit: hit),
              ],
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x2),
                child: Text('Pacientes com dieta, pela média dos dias registrados.', style: muted(context, 12.8)),
              ),
            ],
          ),
        ],
        if (n.weights.isNotEmpty) ...[
          gap,
          HomeCard(
            title: 'Evolução de peso dos pacientes',
            trailing: Text.rich(
              TextSpan(children: [const TextSpan(text: 'da primeira à última medida · '), monoSpan(context, 'kg')]),
              style: muted(context),
            ),
            children: [
              () {
                final max = math.max(1.0, n.weights.map((w) => w.deltaKg.abs()).reduce(math.max));
                return Column(
                  children: [
                    for (final (i, w) in n.weights.indexed) ...[
                      if (i > 0) const SizedBox(height: AppSpace.x1),
                      () {
                        final lost = w.deltaKg < 0;
                        // Zero no meio: perder peso cresce para a esquerda, ganhar para a direita.
                        final half = w.deltaKg.abs() / max * 0.5;
                        return BarRow(
                          label: w.name,
                          value: TextSpan(children: [TextSpan(text: _signed(w.deltaKg)), unitSpan(context, 'kg', 13.6)]),
                          fraction: half,
                          left: lost ? 0.5 - half : 0.5,
                          hit: lost,
                          diverging: true,
                        );
                      }(),
                    ],
                  ],
                );
              }(),
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x2),
                child: Text('Terracota perdeu peso, areia ganhou.', style: muted(context, 12.8)),
              ),
            ],
          ),
        ],
      ],
    );
  }

  static String _signed(double kg) => (kg > 0 ? '+' : '') + fmtNum(kg, decimals: 1, minDecimals: 1);
}

/// Consulta do dia (`.home-list`): título ou "Consulta", aluno e "aguardando confirmação".
Widget appointmentRow(BuildContext context, Appointment a) => HomeListRow(
      title: (a.notes ?? '').trim().isEmpty ? 'Consulta' : a.notes!,
      detail: Text('${a.studentName}${a.status == 'proposed' ? ' · aguardando confirmação' : ''}'),
      trailing: Text(fmtTime(a.startsAt), style: mono(context)),
    );
