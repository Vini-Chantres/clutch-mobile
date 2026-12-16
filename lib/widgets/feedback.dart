import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';

/// `EmptyState`: ícone, título, descrição e ação opcional — "nunca telas em branco".
/// `compact` é o aviso discreto dentro de uma seção menor.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.description,
    this.title,
    this.iconName = 'task-square',
    this.compact = false,
    this.action,
  });

  final String description;
  final String? title;
  final String iconName;
  final bool compact;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = Opacity(opacity: 0.55, child: AppIcon(iconName, size: compact ? 20 : 32, color: c.textMuted));

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 10),
            Expanded(child: Text(description, style: TextStyle(color: c.textMuted, fontSize: 13.6))),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: AppSpace.x3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(height: 10),
          if (title != null && title!.trim().isNotEmpty) ...[
            Text(title!,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text, fontSize: 16.8, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 416),
            child: Text(description, textAlign: TextAlign.center, style: TextStyle(color: c.textMuted, fontSize: 14.4)),
          ),
          if (action != null) ...[const SizedBox(height: AppSpace.x1), action!],
        ],
      ),
    );
  }
}

/// `Skeleton`: placeholder de carga. Sem gradiente (regra 4): o bloco pulsa entre o
/// elevado e a linha em dois degraus, a cada 1,4 s (Doherty: a tela responde na hora).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.lines = 3}) : card = false, count = 0;

  const Skeleton.cards({super.key, this.count = 3}) : card = true, lines = 0;

  final bool card;
  final int lines;
  final int count;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _ticker = AnimationController(vsync: this, duration: AppMotion.skeletonPulse);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppMotion.reduced(context) ? _ticker.stop() : _ticker.repeat();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Carregando',
      child: AnimatedBuilder(
        animation: _ticker,
        builder: (context, _) {
          // steps(2, end): metade do ciclo em cada cor, sem interpolar.
          final color = _ticker.value < 0.5 ? c.surface2 : c.border;
          Widget block({double? width, required double height, double bottom = 0, double top = 0}) => Container(
                width: width,
                height: height,
                margin: EdgeInsets.only(top: top, bottom: bottom),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.md)),
              );

          if (widget.card) {
            return Column(
              children: [for (var i = 0; i < widget.count; i++) block(height: 68, bottom: 12)],
            );
          }
          return LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < widget.lines; i++)
                  block(
                    width: i == widget.lines - 1 && widget.lines > 1 ? box.maxWidth * 0.55 : box.maxWidth,
                    height: 14,
                    top: 6,
                    bottom: 6,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
