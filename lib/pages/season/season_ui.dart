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
