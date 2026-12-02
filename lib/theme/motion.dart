import 'package:material_ui/material_ui.dart';

/// Tempo e curva de todo movimento do app (princípios de animação: temporização, easing,
/// continuação). Os valores saem do APP: 0,15 s nos hovers e grupos do menu, 0,18 s nos
/// botões, 0,28 s na gaveta lateral com `cubic-bezier(.2,.7,.2,1)`.
abstract final class AppMotion {
  static const quick = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 180);
  static const drawer = Duration(milliseconds: 280);

  /// Pulso do skeleton: 1,4 s em dois degraus (`steps(2, end)`), sem gradiente.
  static const skeletonPulse = Duration(milliseconds: 1400);

  /// `cubic-bezier(.2,.7,.2,1)` da gaveta: sai rápido e assenta devagar.
  static const Curve drawerCurve = Cubic(.2, .7, .2, 1);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve inOut = Curves.easeInOutCubic;

  /// Escala ao pressionar (`.btn:active { transform: scale(.98) }`): antecipação contida.
  static const pressedScale = 0.98;

  /// "Reduzir movimento" do sistema zera as animações (`prefers-reduced-motion` no APP).
  static bool reduced(BuildContext context) => MediaQuery.disableAnimationsOf(context);

  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
}
