import 'package:material_ui/material_ui.dart';

import '../../app/format.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';

// Peças comuns do financeiro (as classes `.fin-*` do app.css).

/// `.fin-eyebrow`: rótulo pequeno em caixa alta.
class FinEyebrow extends StatelessWidget {
  const FinEyebrow(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: mono(
      context,
      size: 11,
      weight: FontWeight.w600,
      color: context.colors.textFaint,
    ).copyWith(letterSpacing: .8),
  );
}

/// `.fin-note` / `small.muted`.
class FinNote extends StatelessWidget {
  const FinNote(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 13, color: color ?? context.colors.textMuted, height: 1.4));
}

/// Valor em dinheiro (regra 3).
class FinMoney extends StatelessWidget {
  const FinMoney(
    this.cents, {
    super.key,
    this.withCents = true,
    this.size = 15,
    this.weight = FontWeight.w600,
    this.color,
  });
  final int cents;
  final bool withCents;
  final double size;
  final FontWeight weight;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    FinanceText.money(cents, withCents: withCents),
    style: mono(context, size: size, weight: weight, color: color),
  );
}

/// `.fin-pill` do status da cobrança.
class FinStatusPill extends StatelessWidget {
  const FinStatusPill(this.charge, this.today, {super.key});
  final Charge charge;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (charge.status) {
      'paga' => (c.successBg, c.successText),
      'atrasada' => (c.dangerBg, c.dangerText),
      'hoje' => (c.warningBg, c.warningText),
      'cancelada' => (c.surface2, c.textFaint),
      _ => (c.surface2, c.textMuted),
    };
    return FinPill(FinanceText.statusLabel(charge, today), bg: bg, fg: fg);
  }
}

/// Selo em pílula (status, `.fin-tag`).
class FinPill extends StatelessWidget {
  const FinPill(this.text, {super.key, this.bg, this.fg, this.outlined = false});
  final String text;
  final Color? bg, fg;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: outlined ? null : bg ?? c.surface2,
        border: outlined ? Border.all(color: c.border) : null,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg ?? c.textMuted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// `.mya-avatar`: iniciais num círculo.
class FinAvatar extends StatelessWidget {
  const FinAvatar(this.name, {super.key, this.size = 36});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surface2,
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
        child: Text(
          FinanceText.initials(name),
          style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w700, color: c.sand),
        ),
      ),
    );
  }
}

/// `.fin-box`: bloco elevado, raio 16.
class FinBox extends StatelessWidget {
  const FinBox({super.key, required this.child, this.padding = const EdgeInsets.all(AppSpace.x2)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: context.colors.surface2,
      border: Border.all(color: context.colors.border),
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: child,
  );
}

/// `.fin-callout`: aviso com número (ou ícone) num círculo terracota.
class FinCallout extends StatelessWidget {
  const FinCallout({super.key, required this.child, this.warn = false, this.badge});
  final Widget child;
  final bool warn;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: warn ? c.warningBg : c.accentSoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) ...[
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
              child: Text(
                badge!,
                style: mono(context, size: 13, weight: FontWeight.w700, color: c.onAccent),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(color: warn ? c.warningText : c.text, fontSize: 14, height: 1.4),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// `.fin-switch`: liga/desliga em pílula, com a área de toque mínima.
class FinSwitch extends StatelessWidget {
  const FinSwitch({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : .5,
          child: SizedBox(
            height: kMinTouch,
            width: kMinTouch,
            child: Center(
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.quick),
                width: 44,
                height: 26,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: value ? c.accent : c.surface2,
                  border: Border.all(color: value ? c.accent : c.border),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: AnimatedAlign(
                  duration: AppMotion.of(context, AppMotion.quick),
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(color: value ? c.onAccent : c.textMuted, shape: BoxShape.circle),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Linha com texto à esquerda e o liga/desliga à direita.
class FinSwitchRow extends StatelessWidget {
  const FinSwitchRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w600, color: context.colors.text),
            ),
            if (subtitle != null) FinNote(subtitle!),
          ],
        ),
      ),
      FinSwitch(value: value, onChanged: onChanged, label: title),
    ],
  );
}

/// Campo de data (`<input type="date">`) com limites. Sem valor, abre escolhendo o ano.
class FinDateField extends StatelessWidget {
  const FinDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first, last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textMuted),
        ),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () async {
              final lo = first ?? DateTime(2000);
              final hi = last ?? DateTime(2100);
              final v = value ?? hi;
              final init = v.isBefore(lo)
                  ? lo
                  : v.isAfter(hi)
                  ? hi
                  : v;
              final picked = await showDatePicker(
                context: context,
                initialDate: init,
                firstDate: lo,
                lastDate: hi,
                initialDatePickerMode: value == null ? DatePickerMode.year : DatePickerMode.day,
              );
              if (picked != null) onChanged(DateTime(picked.year, picked.month, picked.day));
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: c.fieldBg,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value == null ? 'dd/mm/aaaa' : fmtDate(value!),
                      style: mono(context, size: 15, color: value == null ? c.textFaint : null),
                    ),
                  ),
                  AppIcon('calendar', size: 18, color: c.textMuted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Uma linha da lista de saques.
class FinPayoutRow extends StatelessWidget {
  const FinPayoutRow(this.p, {super.key});
  final FinancePayout p;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (label, bg, fg) = switch (p.status) {
      FinancePayoutStatus.completed => ('Concluído', c.successBg, c.successText),
      FinancePayoutStatus.failed => ('Falhou', c.dangerBg, c.dangerText),
      FinancePayoutStatus.pending => ('Em andamento', c.surface2, c.textMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(fmtDayMonthTime(p.createdAt), style: mono(context, size: 14, weight: FontWeight.w600)),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (p.feeCents != null)
                      Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                          children: [
                            const TextSpan(text: 'taxa '),
                            TextSpan(text: FinanceText.money(p.feeCents!), style: monoInherit),
                          ],
                        ),
                      ),
                    if (p.receiptUrl != null) FinLink('comprovante', onPressed: () => openHttps(p.receiptUrl)),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FinMoney(p.amountCents, size: 14),
              const SizedBox(height: 4),
              FinPill(label, bg: bg, fg: fg),
            ],
          ),
        ],
      ),
    );
  }
}

/// Caixa de marcar com o texto ao lado; a linha toda é tocável.
class FinCheck extends StatelessWidget {
  const FinCheck({super.key, required this.value, required this.text, required this.onChanged});
  final bool value;
  final String text;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: () => onChanged(!value),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            height: kMinTouch,
            child: Checkbox(
              value: value,
              activeColor: context.colors.accent,
              onChanged: (v) => onChanged(v ?? false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13),
              child: Text(text, style: TextStyle(fontSize: 14, color: context.colors.text, height: 1.4)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// `.fin-link`: botão de texto (Ver todas, Editar texto).
class FinLink extends StatelessWidget {
  const FinLink(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouch, minWidth: kMinTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.colors.sand),
            ),
          ),
        ),
      ),
    ),
  );
}

/// `.fin-card` com cabeçalho (título + algo à direita).
class FinCard extends StatelessWidget {
  const FinCard({super.key, this.title, this.trailing, this.subtitle, required this.children});
  final String? title, subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title!,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text),
                    ),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: AppSpace.x1), Flexible(child: trailing!)],
              ],
            ),
            if (subtitle != null) FinNote(subtitle!),
            const SizedBox(height: AppSpace.x1),
          ],
          ...children,
        ],
      ),
    );
  }
}

/// Lista de ítens com espaço de 8 entre eles.
Widget finColumn(List<Widget> children, {double gap = AppSpace.x2}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, w) in children.indexed) ...[if (i > 0) SizedBox(height: gap), w],
  ],
);

/// O que uma janela do financeiro pede à página quando fecha: abrir "Cobrar" ([charge]), abrir
/// "Recebi" ([pay]) ou mostrar uma mensagem e recarregar ([message]).
class SheetOutcome {
  const SheetOutcome({this.message, this.charge, this.pay});
  final String? message;
  final Charge? charge, pay;
}

/// Link de pagamento ou WhatsApp: só https, fora do app.
Future<bool> openHttps(String? url) =>
    Uri.tryParse(url ?? '')?.scheme == 'https' ? openExternal(url) : Future.value(false);

/// Rótulo à esquerda e valor encostado à direita; se não couberem juntos, o valor desce.
class FinBetween extends StatelessWidget {
  const FinBetween(this.label, this.value, {super.key});
  final Widget label, value;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      runAlignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.x1,
      children: [label, value],
    ),
  );
}

/// Linha chave–valor do `.fin-box` (`.fin-kv`).
class FinKv extends StatelessWidget {
  const FinKv(this.label, this.value, {super.key, this.strong = false, this.valueMono = true});
  final String label, value;
  final bool strong, valueMono;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final weight = strong ? FontWeight.w700 : FontWeight.w400;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: FinBetween(
        Text(
          label,
          style: TextStyle(fontSize: 14, fontWeight: weight, color: strong ? c.text : c.textMuted),
        ),
        Text(
          value,
          style: valueMono
              ? mono(context, size: 14, weight: weight)
              : TextStyle(fontSize: 14, fontWeight: weight, color: c.text),
        ),
      ),
    );
  }
}

/// `.fin-hist`: histórico da cobrança.
class FinHistory extends StatelessWidget {
  const FinHistory(this.events, {super.key});
  final List<ChargeEvent> events;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const FinEyebrow('Histórico'),
      const SizedBox(height: AppSpace.x1),
      for (final e in events)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 56,
                child: Text(fmtDayMonth(e.at), style: mono(context, size: 13, color: context.colors.textMuted)),
              ),
              Expanded(
                child: Text(FinanceText.describe(e), style: TextStyle(fontSize: 14, color: context.colors.text)),
              ),
            ],
          ),
        ),
    ],
  );
}
