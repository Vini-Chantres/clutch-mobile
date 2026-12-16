import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app/format.dart';
import '../../endurance/endurance_format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/training/perf_parts.dart';

// Peças das telas do Endurance (`.end-*` do app.css) que só o hub e a atividade usam.

typedef Measure = ({String value, String unit});

/// `Big(...)`: número grande em mono com a unidade a 40% do corpo (regra 3).
Widget bigValue(BuildContext context, Measure v, {double size = 20, Color? color}) => Text.rich(
      TextSpan(children: [
        TextSpan(text: v.value),
        if (v.unit.isNotEmpty) TextSpan(text: ' ${v.unit}', style: mono(context, size: size * 0.4, color: context.colors.textMuted)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.fade,
      softWrap: false,
      style: mono(context, size: size, weight: FontWeight.w700, color: color),
    );

/// `.end-big3` / `.end-big6`: blocos elevados com rótulo e número.
class EndStats extends StatelessWidget {
  const EndStats(this.items, {super.key});

  final List<(String label, Widget value)> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = <List<(String, Widget)>>[
      for (var i = 0; i < items.length; i += 3) items.sublist(i, (i + 3).clamp(0, items.length)),
    ];
    return Column(
      spacing: AppSpace.x1,
      children: [
        for (final row in rows)
          Row(
            spacing: AppSpace.x1,
            children: [
              for (final (label, value) in row)
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(AppSpace.x1),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [PerfEyebrow(label), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value)],
                    ),
                  ),
                ),
              for (var i = row.length; i < 3; i++) const Expanded(child: SizedBox()),
            ],
          ),
      ],
    );
  }
}

/// Cor da faixa de cumprimento (`EnduranceFormat.Band`): abaixo / dentro / acima.
Color bandColor(BuildContext context, String band) {
  final c = context.colors;
  return switch (band) {
    'below' => c.below,
    'good' => c.good,
    'above' => c.above,
    _ => c.border,
  };
}

/// `.end-dot`: bolinha da faixa.
Widget bandDot(BuildContext context, int? percent) => Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: bandColor(context, EnduranceFormat.band(percent)), shape: BoxShape.circle),
    );

/// `.end-badge`: pílula com contorno; `completed` e `missed` ganham fundo.
class EndBadge extends StatelessWidget {
  const EndBadge({super.key, required this.child, this.status});

  final Widget child;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color? bg, Color fg) = switch (status) {
      'completed' => (c.successBg, c.successText),
      'missed' => (c.warningBg, c.warningText),
      _ => (null, c.textMuted),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: bg == null ? c.border : Colors.transparent),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [child]),
      ),
    );
  }
}

/// Selo de cumprimento: bolinha + `NN%`.
Widget complianceBadge(BuildContext context, int? percent) => EndBadge(
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
        bandDot(context, percent),
        Text('$percent%', style: mono(context, size: 12, color: context.colors.textMuted)),
      ]),
    );

/// `.end-note`: aviso de status, apagado.
Widget endNote(BuildContext context, String text) => Semantics(
      liveRegion: true,
      child: Text(text, style: TextStyle(color: context.colors.textMuted, fontSize: 14)),
    );

/// `.perf-card` do Endurance: cabeçalho opcional com linha de 1 px e corpo.
class EndCard extends StatelessWidget {
  const EndCard({super.key, this.head, required this.children, this.bodyPadding});

  final Widget? head;
  final List<Widget> children;
  final EdgeInsets? bodyPadding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (head != null)
            Container(
              padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: head,
            ),
          if (children.isNotEmpty)
            Padding(
              padding: bodyPadding ?? const EdgeInsets.all(AppSpace.x2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children),
            ),
        ],
      ),
    );
  }
}

/// Título de card (`h2`) com rótulo opcional acima e ação à direita.
Widget cardHead(BuildContext context, String title, {String? eyebrow, Widget? trailing, Widget? lead}) {
  final c = context.colors;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    spacing: 12,
    children: [
      ?lead,
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if (eyebrow != null) PerfEyebrow(eyebrow),
            Semantics(
              header: true,
              child: Text(title, style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
      if (trailing != null) Flexible(child: trailing),
    ],
  );
}

/// `.end-sp`: ícone da modalidade num bloco elevado.
Widget sportBlock(BuildContext context, String sport) => Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.colors.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: AppIcon(EnduranceFormat.sportIcon(sport), size: 20, color: context.colors.sand),
    );

/// Filtro "Todas / Corrida / Ciclismo / Natação" (`.perf-chips`).
class SportChips extends StatelessWidget {
  const SportChips({super.key, required this.sport, required this.onChanged, this.withAll = true});

  final String? sport;
  final ValueChanged<String?> onChanged;
  final bool withAll;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppSpace.x1,
        children: [
          if (withAll) ChipButton(selected: sport == null, onPressed: () => onChanged(null), child: const Text('Todas')),
          for (final s in EnduranceFormat.sports)
            ChipButton(
              selected: sport == s,
              onPressed: () => onChanged(s),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                AppIcon(EnduranceFormat.sportIcon(s), size: 16, color: sport == s ? context.colors.onAccent : context.colors.sand),
                Text(EnduranceFormat.sportName(s)),
              ]),
            ),
        ],
      );
}

/// `.end-li`: linha de lista com a data (dia da semana + dd/MM) à esquerda.
class EndListRow extends StatelessWidget {
  const EndListRow({super.key, this.date, this.lead, required this.title, this.meta, this.trailing, this.onTap, this.first = false});

  final DateTime? date;
  final Widget? lead;
  final Widget title;
  final Widget? meta;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = date;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
        child: Row(
          spacing: 12,
          children: [
            if (d != null)
              SizedBox(
                width: 44,
                child: Column(children: [
                  Text(weekdayPt(d).substring(0, 3), style: mono(context, size: 11, color: c.textMuted)),
                  Text(fmtDayMonth(d), style: mono(context, size: 14, weight: FontWeight.w700)),
                ]),
              ),
            ?lead,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  DefaultTextStyle.merge(style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700), child: title),
                  if (meta != null) DefaultTextStyle.merge(style: mono(context, size: 12, color: c.textMuted), child: meta!),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Nome com o ícone da modalidade (`.n` com `<Icon>`).
Widget sportTitle(BuildContext context, String sport, String name, {Widget? after}) => Row(
      spacing: AppSpace.x1,
      children: [
        AppIcon(EnduranceFormat.sportIcon(sport), size: 20, color: context.colors.sand),
        Flexible(child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis)),
        ?after,
      ],
    );

/// Métricas separadas por espaço (`.m` / `.end-wk-meta`).
Widget metaRow(BuildContext context, List<InlineSpan> parts, {double size = 12, Color? color}) => Wrap(
      spacing: 12,
      children: [for (final p in parts) Text.rich(p, style: mono(context, size: size, color: color ?? context.colors.textMuted))],
    );

/// "123 carga" com a unidade a 40%.
InlineSpan loadSpan(BuildContext context, double load, double size) => TextSpan(children: [
      TextSpan(text: '${roundHalfEven(load)}'),
      TextSpan(text: ' carga', style: mono(context, size: size * 0.75, color: context.colors.textFaint)),
    ]);

/// `<input type="date">`: bloco elevado com a data em mono que abre o seletor do sistema.
class DateButton extends StatelessWidget {
  const DateButton({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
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
          child: Row(mainAxisSize: MainAxisSize.min, spacing: AppSpace.x1, children: [
            AppIcon('calendar', size: 20, color: c.textMuted),
            Text(fmtDate(value), style: mono(context, size: 15)),
          ]),
        ),
      ),
    );
  }
}

/// `.end-btn-icon`: só o ícone, 48 de toque.
class EndIconButton extends StatelessWidget {
  const EndIconButton({super.key, required this.icon, required this.label, required this.onTap});

  final String icon, label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onTap,
        constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
        icon: AppIcon(icon, size: 20, color: context.colors.textMuted),
      );
}

// ── Desenho dos caminhos SVG (`seriesPath` / `trackPath`) ──

/// Lê só o que os caminhos do Endurance usam: M, L e Z com coordenadas absolutas.
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLZ]|-?\d+(?:\.\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  var cmd = 'M';
  for (var i = 0; i < tokens.length;) {
    final t = tokens[i];
    if (t == 'M' || t == 'L' || t == 'Z') {
      cmd = t;
      i++;
      if (t == 'Z') path.close();
      continue;
    }
    if (i + 1 >= tokens.length) break;
    final x = double.parse(tokens[i]), y = double.parse(tokens[i + 1]);
    cmd == 'M' ? path.moveTo(x, y) : path.lineTo(x, y);
    i += 2;
  }
  return path;
}

/// Uma camada do gráfico: caminho na viewBox, com traço (linha) ou preenchimento (área).
typedef SvgLayer = ({Path path, Color color, double? stroke});

/// Pinta camadas de uma viewBox [vw]×[vh] esticadas no tamanho (como `preserveAspectRatio`
/// none) ou proporcionais ([uniform]); o traço não escala (`vector-effect: non-scaling-stroke`).
class SvgLayersPainter extends CustomPainter {
  SvgLayersPainter(this.layers, {required this.vw, required this.vh, this.uniform = false, this.cursorX, this.cursorColor});

  final List<SvgLayer> layers;
  final double vw, vh;
  final bool uniform;
  final double? cursorX;
  final Color? cursorColor;

  @override
  void paint(Canvas canvas, Size size) {
    var sx = size.width / vw, sy = size.height / vh;
    if (uniform) sx = sy = sx < sy ? sx : sy;
    final m = Float64List.fromList([sx, 0, 0, 0, 0, sy, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
    for (final l in layers) {
      final p = l.path.transform(m);
      final paint = Paint()
        ..color = l.color
        ..isAntiAlias = true;
      if (l.stroke != null) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.stroke!
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      canvas.drawPath(p, paint);
    }
    if (cursorX != null) {
      final x = cursorX! * sx;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = cursorColor ?? const Color(0x00000000));
    }
  }

  @override
  bool shouldRepaint(SvgLayersPainter old) => true;
}
