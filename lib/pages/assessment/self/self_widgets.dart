import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import '../../home/home_widgets.dart' show fmtNum;

// Peças do `.sa-*` (autoavaliação), celular primeiro: a coluna do APP tem 480 px no máximo.

/// `Fmt(v, d)` do APP: `ToString("N" + d)` em pt-BR (milhar com ponto, casas fixas).
String saFmt(num? v, int decimals) =>
    v == null ? '' : fmtNum(v, decimals: decimals, minDecimals: decimals, group: true);

/// `.sa-card`: bloco do painel com linha de 1 px, raio 16.
class SaCard extends StatelessWidget {
  const SaCard({super.key, required this.children});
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: children),
    );
  }
}

TextStyle saH1(BuildContext context) =>
    TextStyle(color: context.colors.text, fontSize: 24, height: 1.2, fontWeight: FontWeight.w800);
TextStyle saH2(BuildContext context) => TextStyle(color: context.colors.text, fontSize: 16, fontWeight: FontWeight.w800);
TextStyle saLead(BuildContext context) => TextStyle(color: context.colors.textMuted, fontSize: 14);
TextStyle saSmall(BuildContext context) => TextStyle(color: context.colors.textMuted, fontSize: 12);

/// `.sa-eyebrow`: rótulo em mono, caixa alta.
Widget saEyebrow(BuildContext context, String text, {Color? color}) => Text(text.toUpperCase(),
    style: mono(context, size: 11, weight: FontWeight.w700, color: color ?? context.colors.textMuted)
        .copyWith(letterSpacing: 0.66));

/// `.sa-card-head`: título à esquerda, detalhe à direita.
Widget saCardHead(BuildContext context, String title, Widget trailing) => Row(
      children: [
        Expanded(child: Text(title, style: saH2(context))),
        const SizedBox(width: AppSpace.x1),
        trailing,
      ],
    );

/// `.unit` dentro da autoavaliação: mono, apagada, 40% do número (regra 3).
TextSpan saUnit(BuildContext context, String text, double numberSize) => TextSpan(
    text: ' $text', style: mono(context, size: numberSize * 0.4, color: context.colors.textMuted));

/// `.sa-seg`: pílula com opções; a marcada é terracota (decide a resposta).
class SaSeg<T> extends StatelessWidget {
  const SaSeg({super.key, required this.label, required this.options, required this.value, required this.onChanged, this.full = false});
  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget option((T, String) o) {
      final on = o.$1 == value;
      final child = Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(o.$1),
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minWidth: 52, minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(o.$2,
                style: TextStyle(color: on ? c.onAccent : c.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ),
      );
      return full ? Expanded(child: child) : child;
    }

    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
        child: Row(mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min, spacing: 2, children: [
          for (final o in options) option(o),
        ]),
      ),
    );
  }
}

/// `.sa-toggle` + `.sa-sw`: linha inteira é o botão, o interruptor à direita.
class SaToggle extends StatelessWidget {
  const SaToggle({super.key, required this.title, this.titleExtra, required this.subtitle, required this.value, required this.onTap});
  final String title, subtitle;
  final Widget? titleExtra;
  final bool value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      toggled: value,
      enabled: onTap != null,
      label: title,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.65 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(title, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                        ?titleExtra,
                      ]),
                      Text(subtitle, style: saSmall(context)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: AppMotion.of(context, AppMotion.quick),
                  width: 46,
                  height: 28,
                  padding: const EdgeInsets.all(3),
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: value ? c.accent : c.raise,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: value ? c.onAccent : c.text,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.sa-callout`: aviso curto com selo redondo. [kind]: null, 'warn' ou 'ok'.
class SaCallout extends StatelessWidget {
  const SaCallout({super.key, required this.icon, required this.child, this.kind, this.sandIcon = false});
  final String icon;
  final Widget child;
  final String? kind;
  final bool sandIcon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = switch (kind) { 'warn' => c.warningBg, 'ok' => c.successBg, _ => c.surface2 };
    final ic = kind == 'ok' ? c.good : sandIcon ? c.sand : c.above;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.x1,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: ic, borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: Text(icon, style: mono(context, size: 12, weight: FontWeight.w700, color: c.onAccent)),
          ),
          Expanded(child: DefaultTextStyle.merge(style: TextStyle(color: c.text, fontSize: 13), child: child)),
        ],
      ),
    );
  }
}

/// `Delta`: pílula com a diferença; verde quando melhora, terracota quando piora.
Widget saDelta(BuildContext context, double d, int decimals, {required bool lowerIsBetter}) {
  final c = context.colors;
  final rounded = double.parse(d.toStringAsFixed(decimals));
  final zero = rounded == 0;
  final good = (d < 0) == lowerIsBetter;
  final text = zero ? '±0' : '${d > 0 ? '+' : '−'}${saFmt(d.abs(), decimals)}';
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
    decoration: BoxDecoration(
      color: zero ? c.surface2 : good ? c.successBg : c.accentSoft,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(text,
        style: mono(context, size: 13, weight: FontWeight.w700, color: zero ? c.text : good ? c.good : c.accentHover)),
  );
}

/// Desenho de traço (`stroke: currentColor`) dos ícones do protótipo.
Widget saStroke(String inner, {required double size, required Color color, String viewBox = '0 0 24 24', double width = 1.6}) =>
    ExcludeSemantics(
      child: SvgPicture.string(
        '<svg viewBox="$viewBox" xmlns="http://www.w3.org/2000/svg" fill="none" stroke="currentColor" '
        'stroke-width="$width" stroke-linecap="round" stroke-linejoin="round">$inner</svg>',
        width: size,
        height: size,
        theme: SvgTheme(currentColor: color),
      ),
    );

/// `.sa-zbar`: barra de faixas com marcadores sobre ela. [segments] em proporção (somam 1);
/// marcadores em posição 0–1.
class SaZoneBar extends StatelessWidget {
  const SaZoneBar({
    super.key,
    required this.segments,
    this.labels,
    required this.main,
    this.mainLabel = '',
    this.prev,
    this.others = const [],
    this.range,
    this.short = false,
  });

  final List<({double width, Color color, double opacity})> segments;
  final List<String>? labels;
  final double main;
  final String mainLabel;
  final double? prev;
  final List<({double pos, String text, int level})> others;
  final ({double from, double to})? range;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasOthers = others.isNotEmpty;
    final top = short ? AppSpace.x2 : AppSpace.x4;
    final bottom = short ? AppSpace.x1 : (hasOthers && others.any((o) => o.level == 2) ? 72.0 : AppSpace.x6);
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: SizedBox(
                    height: 12,
                    child: Row(spacing: 2, children: [
                      for (final s in segments)
                        Expanded(
                          flex: (s.width * 1000).round().clamp(1, 1000),
                          child: Opacity(opacity: s.opacity, child: ColoredBox(color: s.color)),
                        ),
                    ]),
                  ),
                ),
                if (labels != null) ...[
                  const SizedBox(height: AppSpace.x1),
                  Row(children: [
                    for (var i = 0; i < labels!.length; i++)
                      Expanded(
                        flex: (segments[i].width * 1000).round().clamp(1, 1000),
                        child: Text(labels![i],
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textMuted, fontSize: 10)),
                      ),
                  ]),
                ],
              ],
            ),
            if (range case final r?)
              Positioned(
                left: w * r.from,
                top: 0,
                width: (w * (r.to - r.from)).clamp(0, w),
                height: 12,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.warningBg,
                    border: Border.all(color: c.above),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            for (final o in others)
              Positioned(
                left: w * o.pos - 11,
                top: o.level == 2 ? 40 : 18,
                child: Column(children: [
                  Container(width: 1, height: 8, color: c.textMuted),
                  Container(
                    width: 22,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.sm)),
                    child: Text(o.text, style: mono(context, size: 10, weight: FontWeight.w700)),
                  ),
                ]),
              ),
            if (prev case final p?)
              Positioned(
                left: w * p - 7,
                top: -1,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: c.bg,
                    border: Border.all(color: c.textMuted, width: 3),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            Positioned(
              left: w * main - 12,
              top: -6,
              child: Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c.bg,
                      border: Border.all(color: c.text, width: 2),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Container(
                      decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(AppRadius.pill)),
                    ),
                  ),
                ],
              ),
            ),
            if (mainLabel.isNotEmpty)
              Positioned(
                left: (w * main - 40).clamp(-8, w - 72),
                top: -30,
                width: 80,
                child: Text(mainLabel,
                    textAlign: TextAlign.center,
                    style: mono(context, size: 12, weight: FontWeight.w700)),
              ),
          ],
        );
      }),
    );
  }
}

/// Chip de escolha da autoavaliação e do plano com IA: pílula, terracota quando marcado.
class SaChip extends StatelessWidget {
  const SaChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accent : c.surface2,
        shape: StadiumBorder(side: BorderSide(color: selected ? c.accent : c.border)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: TextStyle(color: selected ? c.onAccent : c.text, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }
}
