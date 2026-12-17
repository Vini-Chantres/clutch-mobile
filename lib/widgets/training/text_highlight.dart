import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../training/text_key.dart';

/// `TextHighlight.razor`: o texto com o trecho buscado marcado, ignorando acento e
/// maiúscula ("gluteo" acha "Glúteo").
class TextHighlight extends StatelessWidget {
  const TextHighlight({super.key, required this.text, this.query, this.style});

  final String text;
  final String? query;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final match = TextKey.match(text, query);
    if (match == null) return Text(text, style: style);
    final (start, length) = match;
    final c = context.colors;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: text.substring(0, start)),
        // `<mark>`: o amarelo do navegador sai da paleta; o destaque usa o terracota suave.
        TextSpan(
          text: text.substring(start, start + length),
          style: TextStyle(backgroundColor: c.accentSoft, color: c.text),
        ),
        TextSpan(text: text.substring(start + length)),
      ]),
      style: style,
    );
  }
}
