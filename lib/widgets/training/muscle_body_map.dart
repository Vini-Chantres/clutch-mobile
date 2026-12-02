import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../training/training_models.dart';

/// Pintura de uma região, para quem escolhe a cor (mapa de dores, autoavaliação): o
/// `RegionStyleSelector` do APP devolvia CSS; aqui devolve os mesmos quatro valores.
class RegionStyle {
  const RegionStyle({this.fill, this.fillOpacity = 1, this.stroke, this.strokeWidth = 0});
  final Color? fill;
  final double fillOpacity;
  final Color? stroke;
  final double strokeWidth;

  @override
  bool operator ==(Object other) =>
      other is RegionStyle &&
      other.fill == fill &&
      other.fillOpacity == fillOpacity &&
      other.stroke == stroke &&
      other.strokeWidth == strokeWidth;

  @override
  int get hashCode => Object.hash(fill, fillOpacity, stroke, strokeWidth);
}

/// `MuscleBodyMap.razor`: o PNG do corpo (frente e costas) com as máscaras por cima. Acende
/// os grupos trabalhados; com [muscleSummary] a opacidade segue o peso de cada grupo.
/// Com [regionSelected] cada região vira botão (mapa de dores).
class MuscleBodyMap extends StatelessWidget {
  const MuscleBodyMap({
    super.key,
    this.ariaLabel = 'Mapa dos grupos musculares trabalhados',
    this.muscleGroups = const [],
    this.muscleSummary = const [],
    this.regionSelected,
    this.regionStyleSelector,
    this.regionLabelSelector,
  });

  final String ariaLabel;
  final List<String> muscleGroups;
  final List<MuscleSetSummary> muscleSummary;
  final ValueChanged<String>? regionSelected;
  final RegionStyle? Function(String regionId)? regionStyleSelector;
  final String? Function(String regionId)? regionLabelSelector;

  static const imageAsset = 'assets/images/muscle-body-map.png';
  static const imageSize = Size(1448, 1086);

  Iterable<String> get _activeGroups =>
      muscleSummary.isNotEmpty ? muscleSummary.map((m) => m.muscleGroup) : muscleGroups;

  /// Região acesa: algum grupo trabalhado contém um dos termos dela (ou é igual a um exato).
  static bool matches(String muscle, BodyRegion region) {
    final m = muscle.toLowerCase();
    return region.terms.any((t) => m.contains(t.toLowerCase())) ||
        region.exactTerms.any((t) => muscle.trim().toLowerCase() == t.toLowerCase());
  }

  bool isActive(BodyRegion region) => _activeGroups.any((g) => matches(g, region));

  /// Estilo de cada região: o do seletor; senão, acesa a 50% (`.is-active`), e com resumo
  /// a opacidade segue o peso: 0,25 + 0,65 × séries do grupo / séries totais.
  RegionStyle? styleOf(BodyRegion region, AppColors c) {
    final custom = regionStyleSelector?.call(region.id);
    if (custom != null) return custom;
    if (!isActive(region)) return null;
    if (muscleSummary.isEmpty) return RegionStyle(fill: c.accent, fillOpacity: 0.5);
    final sets = muscleSummary.where((m) => matches(m.muscleGroup, region)).fold<double>(0, (s, m) => s + m.setCount);
    if (sets == 0) return RegionStyle(fill: c.accent, fillOpacity: 0.5);
    final total = muscleSummary.fold<double>(0, (s, m) => s + m.setCount);
    return RegionStyle(fill: c.accent, fillOpacity: 0.25 + 0.65 * (sets / (total < 1 ? 1 : total)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final interactive = regionSelected != null;
    final styles = {for (final r in bodyRegions) r.id: styleOf(r, c)};
    return Semantics(
      label: ariaLabel,
      image: !interactive,
      container: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: AspectRatio(
          aspectRatio: imageSize.width / imageSize.height,
          child: LayoutBuilder(builder: (context, box) {
            final scale = box.maxWidth / imageSize.width;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: !interactive
                  ? null
                  : (details) {
                      final id = regionAt(details.localPosition / scale);
                      if (id != null) regionSelected!(id);
                    },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(child: Image.asset(imageAsset, fit: BoxFit.fill)),
                  CustomPaint(painter: _MapPainter(styles, scale)),
                  if (interactive)
                    for (final r in bodyRegions)
                      if (regionLabelSelector?.call(r.id) case final label?)
                        _RegionSemantics(region: r, scale: scale, label: label, onTap: () => regionSelected!(r.id)),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  /// Região sob o ponto (coordenadas do PNG). A última desenhada fica por cima, como no SVG.
  static String? regionAt(Offset point) {
    for (final r in bodyRegions.reversed) {
      if (r.path.contains(point)) return r.id;
    }
    return null;
  }
}

/// Botão invisível do leitor de tela sobre cada região (o `role="button"` do path).
class _RegionSemantics extends StatelessWidget {
  const _RegionSemantics({required this.region, required this.scale, required this.label, required this.onTap});
  final BodyRegion region;
  final double scale;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = region.path.getBounds();
    return Positioned(
      left: b.left * scale,
      top: b.top * scale,
      width: b.width * scale,
      height: b.height * scale,
      child: Semantics(button: true, label: label, onTap: onTap, child: const SizedBox.expand()),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.styles, this.scale);
  final Map<String, RegionStyle?> styles;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(scale);
    for (final r in bodyRegions) {
      final s = styles[r.id];
      if (s == null) continue;
      if (s.fill != null && s.fillOpacity > 0) {
        canvas.drawPath(r.path, Paint()..color = s.fill!.withValues(alpha: s.fill!.a * s.fillOpacity));
      }
      if (s.stroke != null && s.strokeWidth > 0) {
        canvas.drawPath(
            r.path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = s.strokeWidth
              ..color = s.stroke!);
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) {
    if (old.scale != scale) return true;
    for (final e in styles.entries) {
      if (old.styles[e.key] != e.value) return true;
    }
    return false;
  }
}

/// Máscara de uma região, nas coordenadas do PNG (1448 × 1086).
class BodyRegion {
  BodyRegion(this.id, this.group, String d, this.terms, this.exactTerms) : path = parseSvgPath(d);
  final String id, group;
  final Path path;
  final List<String> terms, exactTerms;
}

/// Lê os caminhos das máscaras: só M/L/C/Z absolutos, como foram traçados no APP.
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MLCZ]|-?\d+(?:\.\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = 'M';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    final t = tokens[i];
    if (t == 'M' || t == 'L' || t == 'C' || t == 'Z') {
      cmd = t;
      i++;
      if (cmd == 'Z') {
        path.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        path.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
    }
  }
  return path;
}

// Só o lado esquerdo foi traçado; o direito é o espelho no eixo do corpo.
const double _frontAxis = 418;
const double _backAxis = 1029;

String _mirror(String d, double axis) {
  var index = 0;
  return d.replaceAllMapped(RegExp(r'-?\d+(?:\.\d+)?'), (m) {
    var v = double.parse(m.group(0)!);
    if (index++ % 2 == 0) v = 2 * axis - v;
    return v.toString();
  });
}

List<BodyRegion> _pair(String id, String group, String left, double axis, List<String> terms,
    {List<String> exact = const [], bool feminine = false}) {
  final (l, r) = feminine ? ('esquerda', 'direita') : ('esquerdo', 'direito');
  return [
    BodyRegion('$id-$l', group, left, terms, exact),
    BodyRegion('$id-$r', group, _mirror(left, axis), terms, exact),
  ];
}

BodyRegion _single(String id, String group, String d) => BodyRegion(id, group, d, const [], const []);

const shoulderTerms = ['ombro', 'shoulder', 'deltoid', 'manguito', 'escápula'];
const chestTerms = ['peito', 'chest', 'peitoral'];
const coreTerms = ['abd', 'core', 'reto abdominal'];
const forearmTerms = ['antebraço', 'forearm', 'punho', 'pegada', 'mão'];
const quadTerms = ['quadríceps', 'quadriceps', 'coxa', 'thigh', 'adutor', 'abdutor', 'virilha', 'perna'];
const calfTerms = ['panturrilha', 'calf', 'calves', 'sóleo', 'gastrocn', 'tibial', 'canela', 'tornozelo', 'pé'];
const upperBackTerms = ['costas (parte alta)', 'upper back', 'trapézio', 'trapezius', 'romboide', 'escápula'];
const hamstringTerms = ['posterior', 'hamstring', 'isquiotib'];
const armTerms = ['braço', 'arm'];

/// Todas as regiões, na ordem de desenho do APP (frente, costas, depois as sem grupo).
final List<BodyRegion> bodyRegions = [
  ..._pair('frente-deltoide', 'shoulders', 'M312 182 C288 174 264 184 256 208 C250 232 252 256 260 274 C272 262 290 248 306 236 C316 220 318 198 312 180 Z', _frontAxis, shoulderTerms),
  ..._pair('frente-peitoral', 'chest', 'M318 182 C350 172 390 174 414 180 L414 255 C395 275 360 280 335 272 C315 262 305 240 306 222 C308 205 312 192 318 182 Z', _frontAxis, chestTerms),
  ..._pair('frente-serratil', 'chest', 'M312 272 C322 276 332 280 338 284 L338 334 C330 330 322 320 316 304 C313 292 312 282 312 272 Z', _frontAxis, ['serrátil', 'serratus']),
  ..._pair('frente-obliquo', 'obliques', 'M320 308 C326 322 332 334 338 340 L338 440 L330 440 C326 410 322 372 320 340 C319 328 319 318 320 308 Z', _frontAxis, ['oblique', 'oblíquo']),
  ..._pair('frente-abdominal-superior', 'core', 'M340 276 C365 280 392 278 414 272 L414 320 L340 322 Z', _frontAxis, coreTerms),
  ..._pair('frente-abdominal-medio', 'core', 'M340 326 L414 324 L414 374 L340 376 Z', _frontAxis, coreTerms),
  ..._pair('frente-abdominal-inferior', 'core', 'M340 380 L414 378 L414 440 L340 440 Z', _frontAxis, coreTerms),
  ..._pair('frente-biceps', 'biceps', 'M256 280 C270 262 292 250 304 258 C306 290 300 330 290 360 C276 372 255 372 238 360 C238 330 244 300 256 280 Z', _frontAxis, ['bíceps', 'biceps', 'braqui', ...armTerms]),
  ..._pair('frente-antebraco', 'forearms', 'M236 364 C254 374 270 372 280 364 C272 400 255 450 205 505 C190 510 170 505 162 492 C180 450 205 400 236 364 Z', _frontAxis, forearmTerms),
  ..._pair('frente-vasto-lateral', 'quadriceps', 'M298 530 C318 540 334 560 338 590 C340 630 332 670 318 700 C302 698 290 670 288 630 C286 590 290 555 298 530 Z', _frontAxis, quadTerms),
  ..._pair('frente-reto-femoral', 'quadriceps', 'M345 540 C365 550 382 570 384 600 C384 635 372 668 360 690 C348 668 338 635 338 600 C338 575 340 555 345 540 Z', _frontAxis, quadTerms),
  ..._pair('frente-vasto-medial', 'quadriceps', 'M368 640 C385 642 394 660 392 682 C388 700 376 706 364 700 C358 682 360 660 368 640 Z', _frontAxis, quadTerms),
  ..._pair('frente-tibial-anterior', 'calves', 'M318 745 C332 748 340 760 338 780 C336 830 330 870 324 905 C318 908 312 905 312 898 C310 860 306 810 306 770 C306 755 310 747 318 745 Z', _frontAxis, calfTerms),
  ..._pair('frente-gastrocnemio', 'calves', 'M296 745 C306 748 312 762 310 790 C308 820 302 845 294 860 C286 845 282 815 282 788 C282 765 286 750 296 745 Z', _frontAxis, calfTerms),
  ..._pair('costas-deltoide', 'shoulders', 'M915 180 C890 175 865 185 858 210 C852 235 856 258 866 275 C880 262 898 250 912 238 C922 220 922 198 915 180 Z', _backAxis, shoulderTerms),
  ..._pair('costas-trapezio', 'upper-back', 'M1006 132 L1029 132 L1029 400 L1010 330 C990 290 960 250 935 222 C925 210 912 198 904 190 C935 178 975 162 1006 132 Z', _backAxis, [...upperBackTerms, 'pescoço']),
  ..._pair('costas-romboide', 'upper-back', 'M975 215 L1027 200 L1027 320 L1005 295 C995 265 985 238 975 215 Z', _backAxis, upperBackTerms),
  ..._pair('costas-latissimo', 'back', 'M918 255 C945 262 980 290 1005 320 L1027 380 L1027 425 C995 430 965 428 945 420 C934 380 924 320 918 255 Z', _backAxis, ['lat', 'dorsal', 'redondo'], exact: ['costas', 'back']),
  ..._pair('costas-eretor', 'lower-back', 'M1005 330 L1027 360 L1027 440 L1012 440 C1004 410 1002 370 1005 330 Z', _backAxis, ['lombar', 'coluna', 'eretor', 'espinha']),
  ..._pair('costas-triceps', 'triceps', 'M866 280 C882 262 900 258 910 270 C912 300 906 335 896 362 C880 375 858 372 842 358 C844 328 852 300 866 280 Z', _backAxis, ['tríceps', 'triceps', ...armTerms]),
  ..._pair('costas-antebraco', 'forearms', 'M842 362 C860 374 876 374 888 364 C880 400 862 450 815 505 C800 510 782 505 774 492 C790 450 812 400 842 362 Z', _backAxis, forearmTerms),
  ..._pair('costas-gluteo', 'glutes', 'M925 440 C960 432 1000 436 1027 452 L1027 545 C990 556 950 552 920 540 C912 510 914 470 925 440 Z', _backAxis, ['glúteo', 'glute', 'glutes']),
  ..._pair('costas-biceps-femoral', 'hamstrings', 'M908 552 C925 558 948 575 955 610 C958 645 950 680 937 700 C920 698 910 670 906 635 C903 600 903 572 908 552 Z', _backAxis, hamstringTerms),
  ..._pair('costas-semitendinoso', 'hamstrings', 'M965 552 C990 556 1012 575 1018 605 C1020 640 1010 675 995 698 C975 690 962 660 960 625 C958 595 960 570 965 552 Z', _backAxis, hamstringTerms),
  ..._pair('costas-gastrocnemio', 'calves', 'M912 745 C935 738 975 740 990 760 C994 800 986 840 968 862 L928 862 C912 840 904 800 906 770 C906 758 908 750 912 745 Z', _backAxis, calfTerms),
  ..._pair('costas-soleo', 'calves', 'M932 865 L964 865 C965 885 963 905 956 922 C948 928 942 927 938 920 C934 905 931 885 932 865 Z', _backAxis, calfTerms),
  _single('frente-cabeca', 'head', 'M418 10 C445 10 462 35 462 70 C462 105 445 125 418 125 C391 125 374 105 374 70 C374 35 391 10 418 10 Z'),
  _single('frente-pescoco', 'neck', 'M395 115 L441 115 L452 178 L384 178 Z'),
  _single('frente-pelve', 'pelvis', 'M302 440 C360 448 476 448 534 440 L546 545 C480 556 420 552 418 552 C416 552 356 556 290 545 Z'),
  ..._pair('frente-mao', 'hands', 'M160 494 C175 506 195 510 205 506 C206 530 200 560 190 590 C175 600 155 596 145 580 C138 555 140 520 160 494 Z', _frontAxis, const [], feminine: true),
  ..._pair('frente-joelho', 'knees', 'M312 690 C330 682 365 682 384 692 L380 745 C360 752 330 752 314 745 Z', _frontAxis, const []),
  ..._pair('frente-pe', 'feet', 'M262 915 C285 908 315 908 336 918 L344 1000 C330 1020 280 1024 252 1012 C244 985 248 945 262 915 Z', _frontAxis, const []),
  _single('costas-cabeca', 'head', 'M1029 10 C1056 10 1073 35 1073 70 C1073 105 1056 125 1029 125 C1002 125 985 105 985 70 C985 35 1002 10 1029 10 Z'),
  _single('costas-pescoco', 'neck', 'M1006 115 L1052 115 L1063 178 L995 178 Z'),
  _single('costas-sacro', 'pelvis', 'M995 425 C1015 428 1043 428 1063 425 L1068 470 C1050 478 1008 478 990 470 Z'),
  ..._pair('costas-mao', 'hands', 'M772 494 C787 506 807 510 817 506 C818 530 812 560 802 590 C787 600 767 596 757 580 C750 555 752 520 772 494 Z', _backAxis, const [], feminine: true),
  ..._pair('costas-joelho', 'knees', 'M922 695 C940 688 975 688 995 696 L990 745 C970 752 940 752 924 745 Z', _backAxis, const []),
  ..._pair('costas-pe', 'feet', 'M880 920 C905 912 945 912 965 922 L972 1005 C955 1022 900 1024 872 1010 C864 985 866 948 880 920 Z', _backAxis, const []),
];
