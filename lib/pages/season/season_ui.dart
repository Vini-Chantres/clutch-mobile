import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// Cor da fase: o catálogo manda o nome do token (good, sand, tc, cool, raise, above).
Color phaseColor(AppColors c, String token) => switch (token) {
  'good' => c.good,
  'sand' => c.sand,
  'tc' => c.accent,
  'cool' => c.cool,
  'above' => c.above,
  _ => c.raise,
};

/// Cor da modalidade pela posição: principal terracota, depois areia, azul e verde.
Color modalityColor(AppColors c, int index) => [c.accent, c.sand, c.cool, c.good][index % 4];

Color markColor(AppColors c, String kind) => switch (kind) {
  'prova' => c.accent,
  'teste' => c.above,
  _ => c.good,
};

/// Quadrado de cor das legendas.
Widget swatch(Color color, {double size = 10}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
);

/// `.ssn-callout`: explicação dentro da tela, sem alerta.
Widget seasonCallout(BuildContext context, String text) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
  decoration: BoxDecoration(color: context.colors.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
  child: Text(text, style: TextStyle(color: context.colors.sand, fontSize: 13)),
);

/// `.ssn-ask`: pergunta dentro da tela (arquivar o plano, aplicar nas próximas semanas, copiar).
class SeasonAsk extends StatelessWidget {
  const SeasonAsk({super.key, required this.title, required this.text, required this.children});
  final InlineSpan title;
  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.accent),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x1,
          children: [
            Text.rich(title, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700)),
            Text(text, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// `.ssn-warn`: aviso com o selo "!".
class SeasonWarn extends StatelessWidget {
  const SeasonWarn(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(
          spacing: AppSpace.x1,
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.above, shape: BoxShape.circle),
              child: Text(
                '!',
                style: TextStyle(color: c.bg, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
            Expanded(
              child: Text(text, style: TextStyle(color: c.text, fontSize: 13)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
