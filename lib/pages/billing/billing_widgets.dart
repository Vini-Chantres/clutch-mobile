import 'package:material_ui/material_ui.dart';

import '../../billing/billing_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart' show unitSpan;
import '../profile/profile_widgets.dart' show SectionTitle;

/// `BillingCycleToggle.razor`: mensal / anual, com o maior desconto do ciclo ao lado.
class BillingCycleToggle extends StatelessWidget {
  const BillingCycleToggle({super.key, required this.value, required this.onChanged, required this.plans, this.disabled = false});

  final String value;
  final ValueChanged<String> onChanged;
  final List<BillingPlan> plans;
  final bool disabled;

  /// "-17%", ou "até -40%" quando os planos têm descontos diferentes.
  String? _discountFor(String cycle) {
    final all = {
      for (final plan in plans)
        for (final p in plan.prices)
          if (p.cycle == cycle) p.discountPercent
    };
    final max = all.fold(0, (a, b) => a > b ? a : b);
    return max == 0 ? null : '${all.length > 1 ? 'até ' : ''}-$max%';
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Ciclo de cobrança',
        child: Wrap(
          spacing: AppSpace.x1,
          children: [
            for (final cycle in BillingText.cycles)
              ChipButton(
                selected: cycle == value,
                onPressed: disabled ? null : () => onChanged(cycle),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(BillingText.cycle(cycle)),
                  if (_discountFor(cycle) case final d?) ...[
                    const SizedBox(width: AppSpace.x1),
                    Text(d, style: monoInherit.copyWith(fontSize: 12)),
                  ],
                ]),
              ),
          ],
        ),
      );
}

/// `BillingPlanCard.razor`: card de um plano no ciclo escolhido. Selo e ações ficam com quem
/// usa, porque dependem de quem vê.
class BillingPlanCard extends StatelessWidget {
  const BillingPlanCard({super.key, required this.plan, required this.cycle, this.isCurrent = false, this.badge, this.action});

  final BillingPlan plan;
  final String cycle;
  final bool isCurrent;
  final Widget? badge;

  /// Ações do card; recebe o preço do ciclo em exibição.
  final Widget? Function(BillingPlanPrice price)? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final price = plan.priceFor(cycle);
    final muted = TextStyle(color: c.textMuted);
    final button = price == null ? null : action?.call(price);
    return AppCard(
      // `.billing-plan.is-current`: linha de 1 px.
      outlined: isCurrent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [SectionTitle(plan.name), ?badge],
          ),
          if (plan.description.isNotEmpty) Text(plan.description, style: muted),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpace.x1,
            runSpacing: 4,
            children: [
              if (price?.compareAtCents case final compareAt?)
                SizedBox(
                  width: double.infinity,
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'de '),
                      TextSpan(
                          text: 'R\$ ${BillingText.amount(compareAt)}',
                          style: monoInherit.copyWith(decoration: TextDecoration.lineThrough)),
                      const TextSpan(text: ' por'),
                    ]),
                    style: muted.copyWith(fontSize: 14),
                  ),
                ),
              Text.rich(TextSpan(children: [
                unitSpan(context, 'R\$', 32),
                TextSpan(
                    text: plan.isFree || price == null ? '0' : BillingText.amount(price.totalPriceCents),
                    style: mono(context, size: 32, weight: FontWeight.w700)),
              ])),
              if (!plan.isFree && price != null) ...[
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(BillingText.period(price.cycle), style: muted)),
                if (price.months > 1)
                  SizedBox(
                    width: double.infinity,
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'equivale a '),
                        TextSpan(
                            text: 'R\$ ${BillingText.amount((price.totalPriceCents / price.months).round())}', style: monoInherit),
                        const TextSpan(text: '/mês'),
                      ]),
                      style: muted.copyWith(fontSize: 14),
                    ),
                  ),
                if (price.compareAtCents case final compareAt?)
                  SizedBox(
                    width: double.infinity,
                    child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'economize '),
                        TextSpan(
                            text: 'R\$ ${BillingText.amount(compareAt - price.totalPriceCents)}', style: monoInherit),
                        const TextSpan(text: ' por mês'),
                      ]),
                      style: muted.copyWith(fontSize: 14),
                    ),
                  ),
              ],
            ],
          ),
          for (final feature in BillingText.features(plan))
            Row(children: [
              AppIcon('check', size: 20, color: c.text),
              const SizedBox(width: AppSpace.x1),
              Expanded(child: Text(feature, style: TextStyle(color: c.text))),
            ]),
          ?button,
        ],
      ),
    );
  }
}

/// `.badge-status` (e `.pending`): selo em pílula. Aceita trecho em mono (o "30" de "30 dias grátis").
class BillingBadge extends StatelessWidget {
  const BillingBadge(this.span, {super.key, this.pending = false});

  BillingBadge.text(String text, {Key? key, bool pending = false}) : this(TextSpan(text: text), key: key, pending: pending);

  final InlineSpan span;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      decoration: BoxDecoration(
          color: pending ? c.warningBg : c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text.rich(span, style: TextStyle(fontSize: 14, color: pending ? c.warningText : c.text)),
    );
  }
}
