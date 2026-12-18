import 'package:material_ui/material_ui.dart';

/// Tokens do `app.css` do APP (`:root` = claro, `[data-theme="dark"]` = escuro).
/// Única fonte de cor do app: nenhuma tela usa hex solto.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.raise,
    required this.modalSurface,
    required this.fieldBg,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.sand,
    required this.border,
    required this.grid,
    required this.accent,
    required this.accentHover,
    required this.accentSoft,
    required this.band,
    required this.bandLine,
    required this.onAccent,
    required this.below,
    required this.above,
    required this.good,
    required this.cool,
    required this.sidebarBg,
    required this.sidebarText,
    required this.topbarBg,
    required this.focusRing,
    required this.danger,
    required this.dangerBg,
    required this.dangerText,
    required this.successBg,
    required this.successText,
    required this.warningBg,
    required this.warningText,
    required this.pain,
    required this.effort,
    required this.effortTextOnLight,
    required this.effortTextOnDark,
  });

  final Color bg, surface, surface2, raise, modalSurface, fieldBg;
  final Color text, textMuted, textFaint, sand, border, grid;
  final Color accent, accentHover, accentSoft, band, bandLine, onAccent;
  final Color below, above, good;

  /// `--cool`: fase de polimento e 3ª modalidade da temporada.
  final Color cool;
  final Color sidebarBg, sidebarText, topbarBg, focusRing;
  final Color danger, dangerBg, dangerText, successBg, successText, warningBg, warningText;

  /// Mapa de dores EVA 0–10 em 5 degraus (`--pain-0..4`).
  final List<Color> pain;

  /// Esforço em 5 degraus (`--effort-0..4`).
  final List<Color> effort;
  final Color effortTextOnLight, effortTextOnDark;

  /// `--brand-line`: a mesma nos dois temas.
  Color get brandLine => const Color(0xFFC9B8A5);

  /// `--brand-peak`: o pico do símbolo é a terracota do tema.
  Color get brandPeak => accent;

  static const light = AppColors(
    bg: Color(0xFFE6DDD1),
    surface: Color(0xFFFBF8F4),
    surface2: Color(0xFFEFE8DF),
    raise: Color(0xFFE3D8CA),
    modalSurface: Color(0xFFFBF8F4),
    fieldBg: Color(0xFFF5F0EA),
    text: Color(0xFF2A2320),
    textMuted: Color(0xFF6B5E54),
    textFaint: Color(0xFF8E8074),
    sand: Color(0xFF8A6A55),
    border: Color(0xFFD3C5B5),
    grid: Color(0xFFE2D8CB),
    accent: Color(0xFFB5532F),
    accentHover: Color(0xFFC0603D),
    accentSoft: Color(0x1FB5532F), // rgba(181,83,47,.12)
    band: Color(0x148A6A55), // rgba(138,106,85,.08)
    bandLine: Color(0x4D8A6A55), // rgba(138,106,85,.3)
    onAccent: Color(0xFFFFFFFF),
    below: Color(0xFFA8998A),
    above: Color(0xFFB9773F),
    good: Color(0xFF4F7D3C),
    cool: Color(0xFF4D7F96),
    sidebarBg: Color(0xFF2F2926),
    sidebarText: Color(0xFFECE2D6),
    topbarBg: Color(0xFF262120),
    focusRing: Color(0xFF2A2320),
    danger: Color(0xFF9A4A1F),
    dangerBg: Color(0x1AB5532F), // rgba(181,83,47,.10)
    dangerText: Color(0xFF9A4A1F),
    successBg: Color(0x1F4F7D3C), // rgba(79,125,60,.12)
    successText: Color(0xFF4F7D3C),
    warningBg: Color(0x24B9773F), // rgba(185,119,63,.14)
    warningText: Color(0xFF8A5A2E),
    pain: [Color(0xFFEFE8DF), Color(0xFFA8998A), Color(0xFFB9773F), Color(0xFFB5532F), Color(0xFF7A3A20)],
    effort: [Color(0xFF4F7D3C), Color(0xFF8A6A55), Color(0xFFB9773F), Color(0xFFB5532F), Color(0xFF7A2E17)],
    // Número da PSE escolhido: escuro nas zonas 1–3, branco nas 4–5 (nos dois temas).
    effortTextOnLight: Color(0xFF1D1917),
    effortTextOnDark: Color(0xFFFFFFFF),
  );

  static const dark = AppColors(
    bg: Color(0xFF262120),
    surface: Color(0xFF2F2926),
    surface2: Color(0xFF383130),
    raise: Color(0xFF423936),
    modalSurface: Color(0xFF2F2926),
    fieldBg: Color(0xFF262120),
    text: Color(0xFFECE2D6),
    textMuted: Color(0xFFA8998A),
    textFaint: Color(0xFF7A6D62),
    sand: Color(0xFFC9B8A5),
    border: Color(0xFF463D38),
    grid: Color(0xFF41382F),
    accent: Color(0xFFC0603D),
    accentHover: Color(0xFFD9774F),
    accentSoft: Color(0x2EC0603D), // rgba(192,96,61,.18)
    band: Color(0x14C9B8A5), // rgba(201,184,165,.08)
    bandLine: Color(0x4DC9B8A5), // rgba(201,184,165,.3)
    onAccent: Color(0xFFFFFFFF),
    below: Color(0xFF6F625A),
    above: Color(0xFFD9A67A),
    good: Color(0xFF8FB07A),
    cool: Color(0xFF8FB3C4),
    sidebarBg: Color(0xFF2F2926),
    sidebarText: Color(0xFFECE2D6),
    topbarBg: Color(0xFF262120),
    focusRing: Color(0xFFC9B8A5),
    danger: Color(0xFFD9A67A),
    dangerBg: Color(0x1FD9A67A), // rgba(217,166,122,.12)
    dangerText: Color(0xFFD9A67A),
    successBg: Color(0x248FB07A), // rgba(143,176,122,.14)
    successText: Color(0xFF8FB07A),
    warningBg: Color(0x24D9A67A), // rgba(217,166,122,.14)
    warningText: Color(0xFFD9A67A),
    pain: [Color(0xFF383130), Color(0xFF6F625A), Color(0xFFA8998A), Color(0xFFD9A67A), Color(0xFFC0603D)],
    effort: [Color(0xFF8FB07A), Color(0xFFC9B8A5), Color(0xFFD9A67A), Color(0xFFC0603D), Color(0xFF8F3A22)],
    // Número da PSE escolhido: escuro nas zonas 1–3, branco nas 4–5 (nos dois temas).
    effortTextOnLight: Color(0xFF1D1917),
    effortTextOnDark: Color(0xFFFFFFFF),
  );

  /// Troca de tema é instantânea no APP (atributo no `html`); aqui também não interpola.
  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Formas (regra 1): botão e campo 8, card e modal 16, chip e selo em pílula.
abstract final class AppRadius {
  static const sm = 6.0;
  static const md = 8.0;
  static const lg = 16.0;
  static const pill = 999.0;
}

/// Espaçamentos múltiplos de 8 (CLAUDE.md).
abstract final class AppSpace {
  static const x1 = 8.0;
  static const x2 = 16.0;
  static const x3 = 24.0;
  static const x4 = 32.0;
  static const x5 = 40.0;
  static const x6 = 48.0;
}

/// Alvo de toque (Fitts). O APP usa 44 px; no nativo vale o mínimo de 48 dp da plataforma.
const double kMinTouch = 48;

/// Famílias registradas no pubspec.
abstract final class AppFonts {
  static const sans = 'Inter';
  static const mono = 'JetBrainsMono';
}

extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// `--ach-*` do app.css: o ferro das anilhas e da barra é um objeto, com as mesmas cores
/// nos dois temas (o degradê é material do objeto, não fundo de tela).
abstract final class AchColors {
  static const ferro = Color(0xFF3A332E);
  static const ferroLuz = Color(0xFF564C45);
  static const ferroSombra = Color(0xFF2B2420);
  static const ferroFundo = Color(0xFF231D1A);
  static const carvao = Color(0xFF15110F);
  static const cimento = Color(0xFFB3A392);
  static const poeira = Color(0xFFC9B8A5);
  static const ferrugem = Color(0xFFAB4726);
  static const ferrugemLuz = Color(0xFFC45A34);
  static const brasa = Color(0xFFFF9A4D);
  static const brasaLuz = Color(0xFFFFD29A);
  static const acoLuz = Color(0xFFDDD5CB);
  static const aco = Color(0xFF8D847B);
  static const acoSombra = Color(0xFF5E5650);
  static const forja = Color(0xFF17110E);
  static const forjaLuz = Color(0xFF3A2016);
  static const forjaTexto = Color(0xFFFFF6EA);
  static const forjaSub = Color(0xFFE6D6C3);
}
