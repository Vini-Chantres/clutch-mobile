import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/achievement_models.dart';

/// `PlateArt.cs`: anilha e barra em SVG, portadas do protótipo. O ferro usa os
/// [AchColors] (iguais nos dois temas); só o molde e o cadeado seguem o tema.
///
/// O `flutter_svg` não lê CSS, `<pattern>` nem `<textPath>`: as classes viram atributos,
/// o serrilhado da barra vira linhas e o texto em arco é posto letra a letra. Os
/// degradês (`PlateDefs.razor`) vão dentro de cada SVG.
abstract final class PlateArt {
  /// Barra vazia; total = barra + 2 × soma das anilhas.
  static const barKg = 20.0;

  static String kg(double kg) => _groupPt(kg);

  /// Lado da anilha na grade (px), pelo peso.
  static int size(double kg) => kg >= 20
      ? 104
      : kg >= 15
          ? 98
          : kg >= 10
              ? 92
              : kg >= 5
                  ? 84
                  : kg >= 2.5
                      ? 76
                      : 70;

  static Color? _band(double kg) => kg >= 20
      ? AchColors.ferrugem
      : kg >= 15
          ? AchColors.ferrugemLuz
          : kg >= 10
              ? AchColors.cimento
              : kg >= 5
                  ? AchColors.poeira
                  : null;

  static double barTotal(Iterable<Achievement> all) =>
      barKg + 2 * all.where((a) => a.unlocked).fold<double>(0, (s, a) => s + a.weightKg);

  /// "falta 1 semana", "faltam 4 exercícios", "faltam 1.840 kg".
  static String left(Achievement a) {
    final rest = math.max(0.0, a.target - a.current);
    if (a.unit.isEmpty || a.target == 1) return 'falta 1';
    final unit = a.unit == 'kg' || a.unit == 'cm'
        ? a.unit
        : rest == 1
            ? a.unit.replaceFirst(RegExp(r's+$'), '')
            : a.unit;
    return '${rest == 1 ? 'falta' : 'faltam'} ${_groupPt(rest)} $unit';
  }

  /// "10/25", "1.840/10.000 kg", "0/1".
  static String progress(Achievement a) {
    if (a.target == 1) return a.unlocked ? '1/1' : '0/1';
    final unit = a.unit == 'kg' || a.unit == 'cm' ? ' ${a.unit}' : '';
    return '${_groupPt(a.current)}/${_groupPt(a.target)}$unit';
  }

  /// `ToString("#,0.##", pt-BR)`: milhar com ponto, até 2 casas com vírgula.
  static String _groupPt(double v) {
    final rounded = (v * 100).round() / 100;
    final neg = rounded < 0;
    final abs = rounded.abs();
    final whole = abs.truncate();
    var frac = ((abs - whole) * 100).round();
    final digits = whole.toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    var out = buf.toString();
    if (frac > 0) {
      var f = frac.toString().padLeft(2, '0');
      if (f.endsWith('0')) f = f.substring(0, 1);
      out = '$out,$f';
    }
    return neg ? '-$out' : out;
  }

  // ───────────── Cores ─────────────

  static String _hex(Color c) {
    final r = (c.r * 255).round(), g = (c.g * 255).round(), b = (c.b * 255).round();
    if (c.a >= 1) return '#${[r, g, b].map((v) => v.toRadixString(16).padLeft(2, '0')).join()}';
    return 'rgba($r,$g,$b,${c.a.toStringAsFixed(3)})';
  }

  /// Cores dos `var(--…)`: as do ferro são fixas, as do tema vêm de [c].
  static Map<String, String> palette(AppColors c) => {
        'ach-ferro': _hex(AchColors.ferro),
        'ach-ferro-luz': _hex(AchColors.ferroLuz),
        'ach-ferro-sombra': _hex(AchColors.ferroSombra),
        'ach-ferro-fundo': _hex(AchColors.ferroFundo),
        'ach-carvao': _hex(AchColors.carvao),
        'ach-cimento': _hex(AchColors.cimento),
        'ach-poeira': _hex(AchColors.poeira),
        'ach-ferrugem': _hex(AchColors.ferrugem),
        'ach-ferrugem-luz': _hex(AchColors.ferrugemLuz),
        'ach-brasa-luz': _hex(AchColors.brasaLuz),
        'ach-aco-luz': _hex(AchColors.acoLuz),
        'ach-aco': _hex(AchColors.aco),
        'ach-aco-sombra': _hex(AchColors.acoSombra),
        'ach-forja-texto': _hex(AchColors.forjaTexto),
        'raise': _hex(c.raise),
        'surface': _hex(c.surface),
        'surface-2': _hex(c.surface2),
        'border': _hex(c.border),
        'text-faint': _hex(c.textFaint),
      };

  /// `.ic.on` / `.ic.off`: as quatro tintas do desenho gravado.
  static Map<String, String> _iconInks(bool on) => on
      ? {'i1': 'var(--ach-ferrugem-luz)', 'i2': 'var(--ach-cimento)', 'i3': 'var(--ach-poeira)', 'ink': 'var(--ach-carvao)'}
      : {'i1': 'var(--raise)', 'i2': 'var(--raise)', 'i3': 'var(--surface-2)', 'ink': 'var(--text-faint)'};

  // `PlateDefs.razor`: degradês e recorte, dentro de cada SVG.
  static const _defs = '<defs>'
      '<linearGradient id="achIronG" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="var(--ach-ferro-luz)"/><stop offset=".45" stop-color="var(--ach-ferro-sombra)"/><stop offset="1" stop-color="var(--ach-ferro)"/></linearGradient>'
      '<radialGradient id="achIronFace" cx="45%" cy="40%" r="65%"><stop offset="0" stop-color="var(--ach-ferro)"/><stop offset="1" stop-color="var(--ach-ferro-fundo)"/></radialGradient>'
      '<linearGradient id="achIronSide" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="var(--ach-ferro-luz)"/><stop offset=".5" stop-color="var(--ach-ferro-sombra)"/><stop offset="1" stop-color="var(--ach-ferro)"/></linearGradient>'
      '<linearGradient id="achSteel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="var(--ach-aco-luz)"/><stop offset=".5" stop-color="var(--ach-aco)"/><stop offset="1" stop-color="var(--ach-aco-sombra)"/></linearGradient>'
      '<linearGradient id="achMoltenG" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="var(--ach-ferrugem-luz)"/><stop offset=".5" stop-color="var(--ach-brasa-luz)"/><stop offset="1" stop-color="var(--ach-ferrugem-luz)"/></linearGradient>'
      '<clipPath id="achPlateClip"><circle cx="50" cy="50" r="48"/></clipPath>'
      '</defs>';

  // ───────────── Classes do app.css → atributos ─────────────

  static const _mono = 'JetBrainsMono';

  /// Propriedades de cada classe, na ordem da especificidade do CSS (a classe vence o
  /// atributo; o `style` vence a classe).
  static Map<String, String> _classProps(Set<String> cls) {
    final p = <String, String>{};
    if (cls.contains('f1')) p['fill'] = 'var(--i1)';
    if (cls.contains('f2')) p['fill'] = 'var(--i2)';
    if (cls.contains('f3')) p['fill'] = 'var(--i3)';
    if (cls.contains('o')) {
      p.addAll({'stroke': 'var(--ink)', 'stroke-width': '2.2', 'stroke-linejoin': 'round'});
    }
    if (cls.contains('s')) {
      p.addAll({
        'fill': 'none',
        'stroke': 'var(--ink)',
        'stroke-width': '2.4',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round'
      });
    }
    if (cls.contains('s1')) {
      p.addAll({
        'fill': 'none',
        'stroke': 'var(--i1)',
        'stroke-width': '3.6',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round'
      });
    }
    if (cls.contains('t')) {
      p.addAll({
        'fill': 'var(--ink)',
        'font-family': _mono,
        'font-weight': '800',
        'font-size': '13',
        'text-anchor': 'middle'
      });
      if (cls.contains('lt')) p['fill'] = 'var(--i3)';
    }
    if (cls.contains('emb')) {
      p.addAll({'font-family': _mono, 'font-weight': '800', 'text-anchor': 'middle'});
      if (cls.contains('hi')) p['fill'] = 'var(--ach-poeira)';
      if (cls.contains('lo')) p['fill'] = 'var(--ach-carvao)';
      if (cls.contains('mold-t')) p['fill'] = 'var(--text-faint)';
    }
    if (cls.contains('mold')) {
      p.addAll({'fill': 'var(--raise)', 'stroke': 'var(--text-faint)', 'stroke-width': '1.4', 'stroke-dasharray': '3 3'});
    }
    if (cls.contains('mold-in')) {
      p.addAll({'fill': 'none', 'stroke': 'var(--border)', 'stroke-width': '1', 'stroke-dasharray': '2 3'});
    }
    return p;
  }

  static final _element = RegExp(r'<([a-zA-Z]+)((?:\s+[\w:-]+="[^"]*")*)\s*(/?)>');
  static final _attr = RegExp(r'([\w:-]+)="([^"]*)"');
  static final _var = RegExp(r'var\(--([\w-]+)\)');

  /// Troca `class` e `style` por atributos e resolve os `var(--…)` com [vars].
  static String _resolve(String svg, Map<String, String> vars) {
    final withAttrs = svg.replaceAllMapped(_element, (m) {
      final attrs = <String, String>{for (final a in _attr.allMatches(m.group(2)!)) a.group(1)!: a.group(2)!};
      final cls = attrs.remove('class');
      final style = attrs.remove('style');
      if (cls != null) attrs.addAll(_classProps(cls.split(RegExp(r'\s+')).toSet()));
      if (style != null) {
        for (final decl in style.split(';')) {
          final i = decl.indexOf(':');
          if (i < 0) continue;
          final key = decl.substring(0, i).trim();
          if (key.startsWith('animation') || key.startsWith('--') || key == 'transform') continue;
          attrs[key] = decl.substring(i + 1).trim().replaceAll('px', '');
        }
      }
      final body = attrs.entries.map((e) => ' ${e.key}="${e.value}"').join();
      return '<${m.group(1)}$body${m.group(3)}>';
    });
    // Duas passadas: `--i1` aponta para `var(--ach-…)`. O que não está em [vars] fica para
    // a passada do SVG inteiro (o desenho gravado é resolvido antes, só com as tintas).
    var out = withAttrs;
    for (var pass = 0; pass < 2; pass++) {
      out = out.replaceAllMapped(_var, (m) => vars[m.group(1)] ?? m.group(0)!);
    }
    // `.09` → `0.09`: o leitor de cor não aceita o zero omitido.
    return out.replaceAllMapped(RegExp(r'([,(])\.(\d)'), (m) => '${m.group(1)}0.${m.group(2)}');
  }

  // ───────────── Texto em arco (o `<textPath>`) ─────────────

  static String _d(num v) {
    final s = (v * 100).round() / 100;
    return s == s.truncate() ? s.truncate().toString() : s.toString();
  }

  /// Letras de [text] centradas no topo (de cima, lendo da esquerda) ou na base do
  /// círculo de raio [r], com a classe e o deslocamento `dy` do original.
  static String _arcText(String text, double r, double fontSize, double letterSpacing,
      {required bool top, required String cls, double dy = 0}) {
    final advance = 0.6 * fontSize + letterSpacing;
    final total = text.length * advance;
    final buf = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final s = -total / 2 + i * advance + 0.3 * fontSize;
      final theta = top ? -math.pi / 2 + s / r : math.pi / 2 - s / r;
      final x = 50 + r * math.cos(theta), y = 50 + r * math.sin(theta);
      final deg = (top ? theta + math.pi / 2 : theta - math.pi / 2) * 180 / math.pi;
      final ch = text[i] == ' ' ? '' : _esc(text[i]);
      if (ch.isEmpty) continue;
      buf.write('<g transform="translate(${_d(x)} ${_d(y)}) rotate(${_d(deg)})">'
          '<text class="$cls" x="0" y="${_d(dy)}" font-size="${_d(fontSize)}">$ch</text></g>');
    }
    return buf.toString();
  }

  static String _esc(String t) =>
      t.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  // ───────────── Anilha de frente ─────────────

  static String _iron(double kg, String inner) {
    final band = _band(kg);
    final label = '${PlateArt.kg(kg)} KG';
    return '<circle cx="50" cy="50" r="48" fill="url(#achIronG)" stroke="var(--ach-carvao)" stroke-width="1"/>'
        '<circle cx="50" cy="50" r="46.6" fill="none" stroke="rgba(255,255,255,.09)" stroke-width="1"/>'
        '${_arcText('CLUTCH', 41.5, 5.6, 2.2, top: true, cls: 'emb lo', dy: .6)}'
        '${_arcText('CLUTCH', 41.5, 5.6, 2.2, top: true, cls: 'emb hi')}'
        '${_arcText(label, 44.6, 6.4, 1.2, top: false, cls: 'emb lo', dy: .6)}'
        '${_arcText(label, 44.6, 6.4, 1.2, top: false, cls: 'emb hi')}'
        '${band == null ? '' : '<circle cx="50" cy="50" r="37.6" fill="none" stroke="${_hex(band)}" stroke-width="2.4"/>'}'
        '<circle cx="50" cy="50" r="36" fill="url(#achIronFace)"/>'
        '$inner';
  }

  static String _art(String code, bool on) =>
      '<g transform="translate(27 27) scale(.72)">${_resolve(_icon(code), _iconInks(on))}</g>';

  /// A anilha em SVG: conquistada (ferro com desenho), no molde (o ferro sobe até
  /// [progress]) ou o verso gravado ([back]: nome, data, conquista).
  static String plateSvg(
    String code,
    double kg,
    double progress,
    bool earned,
    AppColors colors, {
    int? size,
    ({String name, DateTime date, String title})? back,
  }) {
    final px = size ?? PlateArt.size(kg);
    final String body;
    if (back != null) {
      final d = back.date;
      String two(int v) => v.toString().padLeft(2, '0');
      body = _iron(kg,
          '<circle cx="50" cy="50" r="9" fill="url(#achIronG)" stroke="var(--ach-carvao)" stroke-width=".8"/><circle cx="50" cy="50" r="4.6" fill="var(--ach-carvao)"/>'
          '<text class="emb hi" x="50" y="30" font-size="6">${_esc(_firstName(back.name).toUpperCase())}</text>'
          '<text class="emb hi" x="50" y="74" font-size="8">${two(d.day)}·${two(d.month)}·${two(d.year % 100)}</text>'
          '<text class="emb hi" x="50" y="83" font-size="4.2">${_esc(back.title.toUpperCase())}</text>');
    } else if (earned) {
      // O brilho que passa (`.live .shine`) fica fora: parado, ele está fora da anilha.
      body = _iron(kg, _art(code, true));
    } else {
      final y = 2 + 96 * (1 - progress.clamp(0, 1));
      final sb = StringBuffer()
        ..write('<circle class="mold" cx="50" cy="50" r="47"/><circle class="mold-in" cx="50" cy="50" r="36"/>')
        ..write(_art(code, false))
        ..write(_arcText('${PlateArt.kg(kg)} KG', 44.6, 6.4, 1.2, top: false, cls: 'emb mold-t'))
        ..write('<clipPath id="fill"><rect x="0" y="${_d(y)}" width="100" height="100"/></clipPath>')
        ..write('<g clip-path="url(#fill)">${_iron(kg, _art(code, true))}</g>');
      if (progress > 0) {
        sb.write('<g clip-path="url(#achPlateClip)"><g transform="translate(0 ${_d(y)})">'
            '<rect x="0" y="-1.3" width="100" height="2.6" fill="url(#achMoltenG)"/></g></g>');
      } else {
        sb.write('<g transform="translate(80 80)"><circle r="10" fill="var(--surface)"/>'
            '<rect x="-4.5" y="-1.5" width="9" height="7" rx="1.4" fill="var(--text-faint)"/>'
            '<path d="M-2.7 -1.5 v-2.2 a2.7 2.7 0 0 1 5.4 0 v2.2" fill="none" stroke="var(--text-faint)" stroke-width="1.6"/></g>');
      }
      body = sb.toString();
    }
    return _resolve(
        '<svg xmlns="http://www.w3.org/2000/svg" width="$px" height="$px" viewBox="0 0 100 100">$_defs$body</svg>',
        palette(colors));
  }

  // ───────────── Barra de lado ─────────────

  static int _ph(double kg) => kg >= 20
      ? 140
      : kg >= 15
          ? 128
          : kg >= 10
              ? 116
              : kg >= 5
                  ? 90
                  : kg >= 2.5
                      ? 66
                      : 52;

  static int _pt(double kg) => kg >= 20
      ? 21
      : kg >= 15
          ? 18
          : kg >= 10
              ? 16
              : kg >= 5
                  ? 12
                  : kg >= 2.5
                      ? 9
                      : 8;

  /// Ordem da academia: a mais pesada junto da trava; pesos iguais na ordem de conquista.
  static List<Achievement> loaded(Iterable<Achievement> all) {
    final list = all.where((a) => a.unlocked).toList();
    final indexed = list.indexed.toList()
      ..sort((a, b) {
        final w = b.$2.weightKg.compareTo(a.$2.weightKg);
        if (w != 0) return w;
        final ad = a.$2.unlockedAt, bd = b.$2.unlockedAt;
        final d = ad == null || bd == null ? 0 : ad.compareTo(bd);
        return d != 0 ? d : a.$1.compareTo(b.$1);
      });
    return [for (final (_, a) in indexed) a];
  }

  /// x de cada anilha (e da trava, "clip"), da trava para a ponta.
  static Map<String, double> positions(List<Achievement> list) {
    var off = 0.0;
    final pos = <String, double>{};
    for (final a in list) {
      pos[a.code] = 258 - off - _pt(a.weightKg);
      off += _pt(a.weightKg) + 1.5;
    }
    pos['clip'] = 258 - off - 7;
    return pos;
  }

  /// A barra com as anilhas conquistadas. Com [entering], essa entra pela ponta e as
  /// outras saem da posição antiga; [t] (0 → 1, já com a curva) leva cada uma à final.
  static String barbellSvg(List<Achievement> all, AppColors colors, {String? entering, double t = 1}) {
    final list = loaded(all);
    final pos = positions(list);
    final before = entering == null ? pos : positions(list.where((a) => a.code != entering).toList());
    double start(String key) => key == entering ? -60 : (before[key] ?? pos[key]!);
    double x(String key) => start(key) + (pos[key]! - start(key)) * t;

    final side = StringBuffer();
    for (final a in list) {
      final h = _ph(a.weightKg), w = _pt(a.weightKg);
      final band = _band(a.weightKg);
      final y0 = 80 - h / 2;
      side
        ..write('<g transform="translate(${_d(x(a.code))} 0)">')
        ..write('<rect x="0" y="${_d(y0)}" width="$w" height="$h" rx="2.5" fill="url(#achIronSide)" stroke="var(--ach-carvao)"/>')
        ..write('<rect x="1.2" y="${_d(y0 + 3)}" width="1.2" height="${h - 6}" fill="rgba(255,255,255,.18)"/>');
      if (band != null) {
        side.write('<rect x="0" y="${_d(y0 + 8)}" width="$w" height="3" fill="${_hex(band)}"/>'
            '<rect x="0" y="${_d(80 + h / 2 - 11)}" width="$w" height="3" fill="${_hex(band)}"/>');
      }
      side.write('</g>');
    }
    side.write('<g transform="translate(${_d(x('clip'))} 0)"><rect x="0" y="66" width="7" height="28" rx="2" fill="url(#achSteel)" '
        'stroke="var(--ach-ferro)" stroke-width=".8"/><rect x="2" y="60" width="3" height="8" rx="1" fill="var(--ach-aco)"/></g>');

    // Serrilhado (`achKnurl`): listras a 45° no meio da barra.
    final knurl = StringBuffer('<clipPath id="knurl"><rect x="280" y="76" width="80" height="8"/></clipPath>'
        '<g clip-path="url(#knurl)"><rect x="280" y="76" width="80" height="8" fill="var(--ach-aco)"/>');
    for (var k = 270.0; k < 372; k += 4 * math.sqrt2) {
      knurl.write('<line x1="${_d(k)}" y1="76" x2="${_d(k + 8)}" y2="84" stroke="var(--ach-aco-sombra)" stroke-width="1.6"/>');
    }
    knurl.write('</g>');

    return _resolve(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 4 640 152">$_defs<g>'
        '<rect x="6" y="76" width="628" height="8" rx="3" fill="url(#achSteel)"/>'
        '$knurl'
        '<rect x="6" y="72.5" width="262" height="15" rx="3" fill="url(#achSteel)"/><rect x="372" y="72.5" width="262" height="15" rx="3" fill="url(#achSteel)"/>'
        '<rect x="258" y="63" width="10" height="34" rx="2.5" fill="url(#achSteel)" stroke="var(--ach-ferro)" stroke-width=".8"/>'
        '<rect x="372" y="63" width="10" height="34" rx="2.5" fill="url(#achSteel)" stroke="var(--ach-ferro)" stroke-width=".8"/>'
        '<g>$side</g><g transform="translate(640 0) scale(-1 1)">$side</g>'
        '</g></svg>',
        palette(colors));
  }

  // ───────────── Desenhos gravados (grade 64) ─────────────

  static String _laurel() {
    final leaves = StringBuffer();
    for (var i = 0; i < 6; i++) {
      final th = 125 + i * 23;
      final r = th * math.pi / 180;
      final x = (32 + 22 * math.cos(r)).toStringAsFixed(1);
      final y = (34 - 22 * math.sin(r)).toStringAsFixed(1);
      leaves.write('<ellipse class="f2 o" cx="$x" cy="$y" rx="5.2" ry="2.6" transform="rotate(${-(th + 90) + 25} $x $y)" stroke-width="1.6"/>');
    }
    return '<g>$leaves</g><g transform="translate(64 0) scale(-1 1)">$leaves</g>';
  }

  static String _each(List<num> items, String Function(num v, int i) f) =>
      [for (var i = 0; i < items.length; i++) f(items[i], i)].join();

  static String _icon(String code) => switch (code) {
        'sessions-1' =>
          '<path class="f2 o" d="M4 56 L22 30 L30 40 L40 24 L60 56Z"/><path class="f3" d="M40 25 L45.5 33 L41 31 L36.5 34Z"/><line class="s" x1="40" y1="24" x2="40" y2="6"/><path class="f1 o a-wave" d="M40 7 L56 11.5 L40 17Z"/>',
        'sessions-10' =>
          '<rect class="f3 o" x="6" y="14" width="52" height="36" rx="8"/><polyline class="s1 a-draw" points="10,34 20,34 24,38 28,28 33,44 38,18 42,34 54,34"/>',
        'sessions-25' =>
          '<rect class="f3 o" x="8" y="12" width="48" height="44" rx="6"/><path class="f1 o" d="M8 18a6 6 0 0 1 6-6h36a6 6 0 0 1 6 6v6H8z"/><line class="s" x1="20" y1="7" x2="20" y2="16"/><line class="s" x1="44" y1="7" x2="44" y2="16"/>'
              '${_each([18, 28, 38, 48], (x, i) => '<circle class="f1 a-pop" cx="$x" cy="33" r="3.2"/><circle class="f2" cx="$x" cy="45" r="3.2"/>')}',
        'sessions-50' =>
          '${_laurel()}<text class="t" x="32" y="39" style="font-size:16px">50</text><circle class="f1 a-twinkle" cx="32" cy="12" r="3"/>',
        'streak-4' =>
          '<g class="a-flame"><path class="f1 o" d="M32 5 C40 17 50 23 50 38 A18 18 0 0 1 14 38 C14 29 19 24 22 16 C25 22 27 24 29.5 24.5 C29 18 29.5 11 32 5Z"/><path class="f3" d="M32 30 C36 35 40 38 40 44 A8 8 0 0 1 24 44 C24 39 28 36 32 30Z"/></g><text class="t" x="32" y="49" style="font-size:11px">4</text>',
        'week-goal-1' => '<rect class="f3 o" x="5" y="16" width="54" height="34" rx="7"/>'
            '${_each([0, 1, 2, 3, 4, 5, 6], (v, i) => '<circle class="f1 a-pop" cx="${_d(12 + i * 6.67)}" cy="26" r="2.8"/>')}'
            '<path class="s1" d="M21 38 l7 6 l15 -11"/>',
        'pr-1' =>
          '<rect class="f2 o" x="8" y="40" width="12" height="16" rx="2"/><rect class="f2 o" x="23" y="31" width="12" height="25" rx="2"/><g class="a-rise"><path class="f1 o" d="M43 56 V26 H37 L48.5 10 L60 26 H54 V56Z"/></g><path class="f3 o a-twinkle" stroke-width="1.4" d="M17 10 l2.2 5 5 2.2 -5 2.2 -2.2 5 -2.2 -5 -5 -2.2 5 -2.2z"/>',
        'lift-100' =>
          '<g class="a-lift"><rect class="f2 o" x="2" y="28" width="60" height="5" rx="2.5"/><rect class="f1 o" x="7" y="16" width="7" height="29" rx="2"/><rect class="f1 o" x="14" y="20" width="5" height="21" rx="2"/><rect class="f1 o" x="50" y="16" width="7" height="29" rx="2"/><rect class="f1 o" x="45" y="20" width="5" height="21" rx="2"/></g><text class="t" x="32" y="58">100</text>',
        'volume-10t' =>
          '<path class="s" style="stroke-width:5" d="M23 27 V20 a9 9 0 0 1 18 0 V27"/><circle class="f1 o" cx="32" cy="40" r="17"/><path class="f3" opacity=".5" d="M21 34 a12 12 0 0 1 8 -7" stroke="var(--i3)" stroke-width="2.5" fill="none" stroke-linecap="round"/><text class="t lt" x="32" y="46" style="font-size:14px">10t</text>',
        'pr-5' =>
          '<path class="f1 o" d="M20 8 H44 V24 A12 12 0 0 1 20 24Z"/><path class="s" d="M20 13 H12 V17 A8 8 0 0 0 20 25 M44 13 H52 V17 A8 8 0 0 1 44 25"/><rect class="f2 o" x="28" y="36" width="8" height="8"/><rect class="f2 o" x="19" y="44" width="26" height="9" rx="2"/><path class="f3 a-twinkle" d="M32 13 l1.8 4 4 1.8 -4 1.8 -1.8 4 -1.8 -4 -4 -1.8 4 -1.8z"/><text class="t" x="32" y="51.5" style="font-size:7px">×5</text>',
        'exercises-5' =>
          '<g transform="rotate(-30 32 32)"><g class="a-tilt"><rect class="f2 o" x="17" y="29" width="30" height="6" rx="3"/><rect class="f1 o" x="8" y="19" width="11" height="26" rx="3"/><rect class="f1 o" x="45" y="19" width="11" height="26" rx="3"/></g></g>',
        'exercises-15' =>
          '<g transform="rotate(-16 32 54)"><rect class="f2 o" x="18" y="12" width="28" height="40" rx="4"/></g><g transform="rotate(16 32 54)"><rect class="f2 o" x="18" y="12" width="28" height="40" rx="4"/></g><g class="a-bob"><rect class="f3 o" x="18" y="9" width="28" height="42" rx="4"/><path class="s" style="stroke-width:5" d="M27 22 V18 a5 5 0 0 1 10 0 V22"/><circle class="f1 o" cx="32" cy="30" r="9"/><text class="t" x="32" y="47" style="font-size:9px">15</text></g>',
        'groups-5' =>
          '<circle class="f3 o" cx="32" cy="10" r="6"/><path class="f2 o" d="M21 19 H43 Q47 19 48 23 L52 38 H46 L42 28 V56 H34 V40 H30 V56 H22 V28 L18 38 H12 L16 23 Q17 19 21 19Z"/><ellipse class="f1 a-pulse" cx="27" cy="25" rx="4.2" ry="3"/><ellipse class="f1 a-pulse" cx="37" cy="25" rx="4.2" ry="3"/><rect class="f1 a-pulse" x="28.5" y="30" width="7" height="8" rx="2"/><ellipse class="f1 a-pulse" cx="26" cy="47" rx="2.6" ry="5"/><ellipse class="f1 a-pulse" cx="38" cy="47" rx="2.6" ry="5"/>',
        'assessment-1' =>
          '<rect class="f3 o" x="13" y="9" width="38" height="49" rx="4"/><rect class="f1 o" x="23" y="5" width="18" height="9" rx="2.5"/>'
              '${_each([23, 33, 43], (y, i) => '<circle class="f1 a-pop" cx="21" cy="$y" r="2.6"/><line class="s" x1="27" y1="$y" x2="44" y2="$y"/>')}',
        'assessment-2' =>
          '<line class="s" x1="5" y1="56" x2="59" y2="56"/><rect class="f2 o" x="12" y="32" width="15" height="24" rx="2"/><rect class="f1 o a-grow" x="36" y="18" width="15" height="38" rx="2"/><path class="s" d="M14 25 C16 12 30 6 42 10"/><path class="s" d="M42 10 l-6.5 -2.5 M42 10 l-2.5 6"/>',
        'vo2-up' =>
          '<line class="s" x1="32" y1="6" x2="32" y2="28"/><path class="s" d="M32 24 L26 30 M32 24 L38 30"/><g class="a-breathe"><path class="f1 o" d="M27 21 C19 17 9 25 9 42 C9 52 15 55 21 53 C26 51 27 47 27 41Z"/><path class="f1 o" d="M37 21 C45 17 55 25 55 42 C55 52 49 55 43 53 C38 51 37 47 37 41Z"/><path class="s" style="stroke:var(--i3);stroke-width:1.8" d="M15 40 Q19 36 23 38 M49 40 Q45 36 41 38"/></g>',
        'waist-2cm' => '<g class="a-pull"><rect class="f2 o" x="24" y="40" width="36" height="9" rx="1.5"/>'
            '${_each([32, 37, 42, 47, 52, 57], (x, i) => '<line class="s" style="stroke-width:1.6" x1="$x" y1="40" x2="$x" y2="${i % 2 == 1 ? 43 : 45}"/>')}'
            '</g><circle class="f1 o" cx="24" cy="32" r="17"/><g class="a-spin"><circle class="f3 o" cx="24" cy="32" r="6"/><line class="s" x1="24" y1="26" x2="24" y2="29"/></g>',
        // Conquista que o app ainda não conhece: um disco liso.
        _ => '<circle class="f2 o" cx="32" cy="32" r="14"/>',
      };

  static String _firstName(String name) => name.split(' ').where((p) => p.isNotEmpty).firstOrNull ?? name;
}

/// Uma anilha (`PlateArt.Plate`): conquistada, no molde ou o verso gravado.
class Plate extends StatelessWidget {
  const Plate({
    super.key,
    required this.code,
    required this.kg,
    required this.progress,
    required this.earned,
    this.size,
    this.back,
  });

  final String code;
  final double kg, progress;
  final bool earned;
  final int? size;
  final ({String name, DateTime date, String title})? back;

  @override
  Widget build(BuildContext context) {
    final px = (size ?? PlateArt.size(kg)).toDouble();
    return ExcludeSemantics(
      child: SvgPicture.string(
        PlateArt.plateSvg(code, kg, progress, earned, context.colors, size: size, back: back),
        width: px,
        height: px,
      ),
    );
  }
}

/// `BarCard.razor`: a barra com as anilhas conquistadas, o total em kg e "N de M".
/// Com [entering], a anilha nova entra pela ponta (0,8 s) e o total conta de [fromKg]
/// até o novo (0,9 s, depois de 0,55 s), com um toque de vibração — o `achBar.settle`.
class BarCard extends StatefulWidget {
  const BarCard({super.key, required this.achievements, this.entering, this.fromKg, this.small = false});

  final List<Achievement> achievements;
  final String? entering;
  final double? fromKg;
  final bool small;

  @override
  State<BarCard> createState() => _BarCardState();
}

class _BarCardState extends State<BarCard> with TickerProviderStateMixin {
  // `.bp { transition: transform .8s cubic-bezier(.3, 1.35, .5, 1) }`: passa um pouco e volta.
  static const _settleCurve = Cubic(.3, 1.35, .5, 1);
  late final _plates = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  late final _count = AnimationController(vsync: this, duration: const Duration(milliseconds: 1450));
  String? _settled;

  double get _total => PlateArt.barTotal(widget.achievements);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settle();
  }

  @override
  void didUpdateWidget(BarCard old) {
    super.didUpdateWidget(old);
    _settle();
  }

  /// Uma vez por entrada.
  void _settle() {
    final entering = widget.entering;
    if (entering == null || _settled == entering) {
      if (entering == null) {
        _plates.value = 1;
        _count.value = 1;
      }
      return;
    }
    _settled = entering;
    if (AppMotion.reduced(context)) {
      _plates.value = 1;
      _count.value = 1;
      return;
    }
    _plates.forward(from: 0);
    _count.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) HapticFeedback.lightImpact();
    });
  }

  @override
  void dispose() {
    _plates.dispose();
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final unlocked = widget.achievements.where((a) => a.unlocked).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Semantics(
            image: true,
            label: 'Sua barra com ${PlateArt.loaded(widget.achievements).length} pares de anilhas',
            child: AspectRatio(
              aspectRatio: 640 / 152,
              child: AnimatedBuilder(
                animation: _plates,
                builder: (context, _) => SvgPicture.string(
                  PlateArt.barbellSvg(widget.achievements, c,
                      entering: widget.entering, t: _settleCurve.transform(_plates.value)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.x1),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: _count,
                builder: (context, _) {
                  final from = widget.entering == null ? _total : widget.fromKg ?? _total;
                  // 0,55 s parado, depois 0,9 s de contagem com saída suave, de 0,25 em 0,25.
                  final k = ((_count.value * 1450 - 550) / 900).clamp(0.0, 1.0);
                  final e = 1 - math.pow(1 - k, 3);
                  final shown = ((from + (_total - from) * e) * 4).round() / 4;
                  final size = widget.small ? 30.0 : 40.0;
                  return Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: PlateArt.kg(shown),
                          style: mono(context, size: size, weight: FontWeight.w800, color: c.text)
                              .copyWith(height: 1, letterSpacing: -0.02 * size)),
                      TextSpan(text: ' kg na barra', style: TextStyle(fontSize: 16, color: c.textMuted)),
                    ]),
                  );
                },
              ),
            ),
            const SizedBox(width: AppSpace.x1),
            Text('$unlocked de ${widget.achievements.length}\nanilhas',
                textAlign: TextAlign.right, style: mono(context, size: 12, color: c.textMuted)),
          ],
        ),
      ],
    );
  }
}
