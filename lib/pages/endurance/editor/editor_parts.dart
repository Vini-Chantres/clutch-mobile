import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/training/perf_parts.dart';
import '../../home/home_widgets.dart' show unitSpan;
import '../../system_pages.dart';

// Peças de tela do editor e da execução (`.end-head`, `.end-big3`, `.end-bbar`, `.perf-card`).

/// `.end-head`: voltar (opcional), rótulo e título.
class EndHead extends StatelessWidget {
  const EndHead({super.key, this.backLabel, this.backHref, required this.eyebrow, required this.title});

  final String? backLabel, backHref;
  final String eyebrow, title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (backHref != null)
          Semantics(
            link: true,
            child: InkWell(
              onTap: () => context.go(backHref!),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    AppIcon('page-left', size: 20, color: c.textMuted),
                    Text(backLabel!, style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600, fontSize: 14)),
                  ],
                ),
              ),
            ),
          ),
        PerfEyebrow(eyebrow),
        const SizedBox(height: 4),
        PageTitle(title),
      ],
    );
  }
}

/// Um bloco do `.end-big3`: rótulo e valor grande em mono, unidade a 40%.
class Big3Tile extends StatelessWidget {
  const Big3Tile({super.key, required this.label, required this.value, this.unit = '', this.highlight = false});

  final String label, value, unit;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PerfEyebrow(label),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: value),
                if (unit.isNotEmpty) ...[const TextSpan(text: ' '), unitSpan(context, unit, 20)],
              ]),
              maxLines: 1,
              style: mono(context, size: 20, weight: FontWeight.w700, color: highlight ? c.accent : c.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.end-big3`: três blocos lado a lado.
Widget big3(List<Widget> tiles) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpace.x1,
      children: [for (final t in tiles) Expanded(child: t)],
    );

/// `.perf-card` com cabeçalho (título e nota à direita) e corpo.
class EndCard extends StatelessWidget {
  const EndCard({super.key, this.title, this.note, required this.child});

  final String? title;
  final Widget? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Container(
              padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: Wrap(
                spacing: AppSpace.x2,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title!, style: TextStyle(color: c.text, fontSize: 19, fontWeight: FontWeight.w800)),
                  ),
                  if (note != null) DefaultTextStyle.merge(style: TextStyle(color: c.textMuted, fontSize: 13), child: note!),
                ],
              ),
            ),
          Padding(padding: const EdgeInsets.all(AppSpace.x2), child: child),
        ],
      ),
    );
  }
}

/// `.end-faint`.
Widget faint(BuildContext context, String text) =>
    Text(text, style: TextStyle(color: context.colors.textFaint, fontSize: 12));

/// `.end-alert`.
Widget endAlert(BuildContext context, String text) {
  final c = context.colors;
  return Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
      decoration: BoxDecoration(color: c.dangerBg, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Text(text, style: TextStyle(color: c.dangerText)),
    ),
  );
}

/// `.end-bbar`: barra fixa no rodapé, painel com linha de 1 px em cima.
class EndBottomBar extends StatelessWidget {
  const EndBottomBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, 12, AppSpace.x2, 12),
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: AppSpace.x1,
          children: [
            for (final child in children)
              Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 280), child: child)),
          ],
        ),
      ),
    );
  }
}
