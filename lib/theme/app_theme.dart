import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Tema Material montado só a partir dos tokens. Cada componente base (botão, campo, chip)
/// tem widget próprio em `lib/widgets`; o tema cobre o que o Material desenha sozinho
/// (seleção de texto, rolagem, diálogos do sistema).
ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.sand,
    onSecondary: c.bg,
    error: c.dangerText,
    onError: c.onAccent,
    surface: c.surface,
    onSurface: c.text,
    outline: c.border,
  );

  final text = ThemeData(brightness: brightness, fontFamily: AppFonts.sans)
      .textTheme
      .apply(bodyColor: c.text, displayColor: c.text);

  // Títulos: Inter 800 com o leve aperto do protótipo (letter-spacing -.01em).
  TextStyle? title(TextStyle? s) => s?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    fontFamily: AppFonts.sans,
    textTheme: text.copyWith(
      headlineLarge: title(text.headlineLarge),
      headlineMedium: title(text.headlineMedium),
      headlineSmall: title(text.headlineSmall),
      titleLarge: title(text.titleLarge),
    ),
    dividerColor: c.border,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.text,
      selectionColor: c.accentSoft,
      selectionHandleColor: c.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent),
    extensions: [c],
  );
}

/// Regra 3 dentro de um texto que já tem cor e tamanho (ex.: o "30" de "30 dias" num chip).
const TextStyle monoInherit = TextStyle(fontFamily: AppFonts.mono, fontFeatures: [FontFeature.tabularFigures()]);

/// Regra 3: todo número, unidade, data e ID em JetBrains Mono, com algarismos tabulares.
TextStyle mono(BuildContext context, {double? size, FontWeight? weight, Color? color}) => TextStyle(
      fontFamily: AppFonts.mono,
      fontFeatures: const [FontFeature.tabularFigures()],
      fontSize: size,
      fontWeight: weight,
      color: color ?? context.colors.text,
    );
