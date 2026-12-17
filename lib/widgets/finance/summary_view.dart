import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../finance/finance_charts.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import 'finance_ui.dart';

/// `FinanceSummaryView.razor`: o que precisa de atenção primeiro (fila do WhatsApp), depois os
/// 4 números, o gráfico do ano e as listas. Todos os valores vêm prontos da API.
class FinanceSummaryView extends StatelessWidget {
  const FinanceSummaryView({
    super.key,
    required this.summary,
    required this.onCharge,
    required this.onPay,
    required this.onQueue,
    required this.onSeeAll,
  });

  final FinanceSummary summary;
  final ValueChanged<Charge> onCharge, onPay;
  final VoidCallback onQueue;
  final ValueChanged<String> onSeeAll;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final c = context.colors;
    final month = FinanceText.monthShort(s.today.month);
    final prev = FinanceText.monthShort(DateTime(s.today.year, s.today.month - 1).month);
    final next = FinanceText.monthShort(DateTime(s.today.year, s.today.month + 1).month);
    final expected = math.max(1, s.expectedThisMonthCents);
    final maxPlan = math.max(1, s.revenueByPlan.fold(0, (m, p) => math.max(m, p.monthlyCents)));
    final growth = s.growth.isEmpty ? 0 : s.growth.last.payingStudents - s.growth.first.payingStudents;
    final m = mono(context);

    return finColumn([
      if (s.whatsAppQueue > 0)
        FinBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text.rich(
                TextSpan(
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                  children: [
                    TextSpan(text: '${s.whatsAppQueue}', style: m),
                    TextSpan(
                      text:
                          ' ${s.whatsAppQueue == 1 ? 'mensagem de WhatsApp pronta' : 'mensagens de WhatsApp prontas'}'
                          ' para hoje',
                    ),
                  ],
                ),
              ),
              const FinNote('Da régua. App e e-mail já saíram sozinhos.'),
              const SizedBox(height: AppSpace.x1),
              AppButton.primary(label: 'Enviar no WhatsApp', onPressed: onQueue, expand: true),
            ],
          ),
        ),
      _Kpi(
        eyebrow: 'Recebido em $month',
        value: s.receivedCents,
        extra: _Progress([
          (s.receivedCents / expected, 0),
          (s.lateThisMonthCents / expected, 1),
          (s.toReceiveCents / expected, 2),
        ]),
        sub: [
          TextSpan(text: '${s.receivedCents * 100 ~/ expected}%', style: m),
          const TextSpan(text: ' de '),
          TextSpan(text: FinanceText.money(s.expectedThisMonthCents, withCents: false), style: m),
          const TextSpan(text: ' previstos'),
        ],
      ),
      _Kpi(
        eyebrow: 'A receber em $month',
        value: s.toReceiveCents,
        sub: [
          TextSpan(text: '${s.toReceiveCount}', style: m),
          TextSpan(text: ' ${s.toReceiveCount == 1 ? 'cobrança' : 'cobranças'} até o fim do mês'),
        ],
      ),
      _Kpi(
        eyebrow: 'Em atraso',
        value: s.lateCents,
        alert: s.lateCents > 0,
        sub: [
          TextSpan(text: '${s.lateStudents}', style: m),
          TextSpan(text: ' ${s.lateStudents == 1 ? 'aluno' : 'alunos'} · inadimplência '),
          TextSpan(text: '${FinanceText.decimal(s.delinquencyPercent)}%', style: m),
        ],
      ),
      _Kpi(
        eyebrow: 'Receita recorrente',
        value: s.mrrCents,
        sub: [
          TextSpan(
            text: FinanceText.percent(s.mrrGrowth12Percent),
            style: m.copyWith(color: c.good),
          ),
          const TextSpan(text: ' em 12 meses'),
        ],
      ),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: AppSpace.x1,
        crossAxisSpacing: AppSpace.x1,
        childAspectRatio: 2.4,
        children: [
          _Mini('Alunos pagantes', '${s.payingStudents}'),
          _Mini('Ticket médio', FinanceText.money(s.averageTicketCents, withCents: false)),
          _Mini('$month vs $prev', FinanceText.percent(s.vsLastMonthPercent)),
          _Mini('Previsão $next', FinanceText.money(s.nextMonthForecastCents, withCents: false)),
        ],
      ),
      FinCard(
        title: 'Faturamento mês a mês',
        subtitle: 'Últimos 12 meses, ${FinanceText.monthName(s.today.month)} em andamento e previsão dos próximos 2',
        children: [
          const Wrap(
            spacing: AppSpace.x2,
            runSpacing: 4,
            children: [_Legend(0, 'Recebido'), _Legend(1, 'Em atraso'), _Legend(2, 'A receber / previsto')],
          ),
          const SizedBox(height: AppSpace.x1),
          FinanceBarsChart(s.months),
        ],
      ),
      FinCard(
        title: 'Em atraso',
        trailing: FinLink('Ver todas', onPressed: () => onSeeAll('atrasada')),
        children: [
          if (s.late.isEmpty)
            const FinNote('Ninguém em atraso.')
          else
            for (final ch in s.late)
              _Row(
                name: ch.studentName,
                sub: '${FinanceText.statusLabel(ch, s.today)} · ${ch.description}',
                cents: ch.updatedCents,
                action: 'Cobrar',
                onAction: () => onCharge(ch),
              ),
        ],
      ),
      FinCard(
        title: 'Próximos 7 dias',
        trailing: FinPill(
          FinanceText.money(s.next7Days.fold(0, (t, ch) => t + ch.netCents), withCents: false),
          outlined: true,
        ),
        children: [
          if (s.next7Days.isEmpty)
            const FinNote('Nada vence nos próximos 7 dias.')
          else
            for (final ch in s.next7Days.take(5))
              _Row(
                name: ch.studentName,
                sub: '${FinanceText.statusLabel(ch, s.today)} · recebe por fora',
                cents: ch.netCents,
                action: 'Recebi',
                onAction: () => onPay(ch),
              ),
        ],
      ),
      FinCard(
        title: 'Receita por plano',
        trailing: const FinNote('valor mensal'),
        children: [
          if (s.revenueByPlan.isEmpty && s.oneOffThisMonthCents == 0)
            const FinNote('Nenhuma assinatura ativa ainda. Crie um plano em Planos.'),
          for (final p in s.revenueByPlan)
            _HBar(
              label: p.name,
              detail: ' · ${p.students} ${p.students == 1 ? 'aluno' : 'alunos'}',
              cents: p.monthlyCents,
              fraction: p.monthlyCents / maxPlan,
            ),
          if (s.oneOffThisMonthCents > 0)
            _HBar(
              label: 'Avulsos',
              detail: ' · em $month',
              cents: s.oneOffThisMonthCents,
              fraction: s.oneOffThisMonthCents / math.max(maxPlan, s.oneOffThisMonthCents),
            ),
        ],
      ),
      FinCard(
        title: 'Crescimento · alunos pagantes',
        trailing: Text('${growth >= 0 ? '+' : '−'}${growth.abs()} em 12 meses', style: m.copyWith(color: c.good)),
        children: [
          FinanceLineChart(s.growth),
          const SizedBox(height: AppSpace.x1),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: c.textMuted),
              children: [
                TextSpan(text: '${FinanceText.monthName(s.today.month)}: '),
                TextSpan(
                  text: '+${s.newThisMonth}',
                  style: m.copyWith(color: c.textMuted),
                ),
                TextSpan(text: ' ${s.newThisMonth == 1 ? 'novo' : 'novos'}, '),
                TextSpan(
                  text: '${s.endedThisMonth}',
                  style: m.copyWith(color: c.textMuted),
                ),
                TextSpan(text: ' ${s.endedThisMonth == 1 ? 'cancelamento' : 'cancelamentos'}'),
              ],
            ),
          ),
        ],
      ),
    ]);
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.eyebrow, required this.value, required this.sub, this.extra, this.alert = false});
  final String eyebrow;
  final int value;
  final List<InlineSpan> sub;
  final Widget? extra;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: alert ? c.danger : c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FinEyebrow(eyebrow),
          const SizedBox(height: 4),
          FinMoney(value, withCents: false, size: 28, weight: FontWeight.w700, color: alert ? c.dangerText : null),
          if (extra != null) ...[const SizedBox(height: AppSpace.x1), extra!],
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: c.textMuted),
              children: sub,
            ),
          ),
        ],
      ),
    );
  }
}

/// `.fin-prog`: barra empilhada recebido / em atraso / a receber.
class _Progress extends StatelessWidget {
  const _Progress(this.parts);
  final List<(double, int)> parts;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 8,
        color: context.colors.surface2,
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              for (final (f, kind) in parts)
                SizedBox(width: box.maxWidth * f.clamp(0, 1), child: _Swatch(kind, height: 8)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Cor da série: 0 recebido (terracota), 1 em atraso (areia), 2 a receber (listrado).
class _Swatch extends StatelessWidget {
  const _Swatch(this.kind, {this.height = 10, this.width});
  final int kind;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: switch (kind) {
          0 => c.accent,
          1 => c.sand,
          _ => c.accentSoft,
        },
        border: kind == 2 ? Border.all(color: c.accent) : null,
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.kind, this.label);
  final int kind;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _Swatch(kind, width: 10),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
    ],
  );
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => FinBox(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(value, style: mono(context, size: 16, weight: FontWeight.w700)),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.sub,
    required this.cents,
    required this.action,
    required this.onAction,
  });
  final String name, sub, action;
  final int cents;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          FinAvatar(name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  sub,
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                FinMoney(cents, size: 14),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.x1),
          AppButton(label: action, onPressed: onAction),
        ],
      ),
    );
  }
}

class _HBar extends StatelessWidget {
  const _HBar({required this.label, required this.detail, required this.cents, required this.fraction});
  final String label, detail;
  final int cents;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 14, color: c.text),
                    children: [
                      TextSpan(text: label),
                      TextSpan(
                        text: detail,
                        style: TextStyle(color: c.textMuted),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              FinMoney(cents, withCents: false, size: 14),
            ],
          ),
          const SizedBox(height: 6),
          FractionallySizedBox(
            widthFactor: math.max(.02, fraction).clamp(0, 1).toDouble(),
            alignment: Alignment.centerLeft,
            child: Container(
              height: 8,
              decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
            ),
          ),
        ],
      ),
    );
  }
}
