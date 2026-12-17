import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'inline_icons.g.dart';

/// Ícone Iconoir do `<Icon>` do APP: traço 1,5 em `currentColor`, recolorido pela cor
/// recebida (nunca cor fixa). Tamanhos do APP: 16/18/20/24/28/32.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 24, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final path = kInlineIcons[name];
    assert(path != null, 'Ícone "$name" não existe no Icon.razor do APP.');
    final svg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" '
        'xmlns="http://www.w3.org/2000/svg">${path ?? ''}</svg>';
    return ExcludeSemantics(
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        theme: SvgTheme(currentColor: color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color!),
      ),
    );
  }
}

/// Ícones de arquivo (`wwwroot/icons/white/*.svg`), usados no menu. Vêm pintados de areia;
/// o `srcIn` aplica a cor do lugar onde aparecem.
class AssetIcon extends StatelessWidget {
  const AssetIcon(this.name, {super.key, this.size = 20, this.color});

  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SvgPicture.asset(
          'assets/icons/$name.svg',
          width: size,
          height: size,
          colorFilter: color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
        ),
      );
}
