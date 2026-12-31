import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/finance/asaas_seal.dart';
import 'legal_content.g.dart';

enum LegalKind { h1, version, h2, p, item, seal }

/// Um bloco do texto legal gerado do APP por `tool/gen_legal.py`.
class LegalBlock {
  const LegalBlock.h1(this.text)
      : kind = LegalKind.h1,
        depth = 0;
  const LegalBlock.version(this.text)
      : kind = LegalKind.version,
        depth = 0;
  const LegalBlock.h2(this.text)
      : kind = LegalKind.h2,
        depth = 0;
  const LegalBlock.p(this.text)
      : kind = LegalKind.p,
        depth = 0;
  /// `<AsaasSeal>`: identifica quem presta o serviço financeiro.
  const LegalBlock.seal(this.text)
      : kind = LegalKind.seal,
        depth = 0;
  const LegalBlock.item(this.text, {required this.depth}) : kind = LegalKind.item;

  final LegalKind kind;
  final String text;

  /// Nível da lista (1 ou 2) para itens.
  final int depth;
}

/// `Terms.razor`, `Privacy.razor` e `DeleteAccount.razor`: `.legal-doc` com linha de 1,6.
class LegalDocument extends StatelessWidget {
  const LegalDocument.terms({super.key}) : blocks = kTermsBlocks;
  const LegalDocument.privacy({super.key}) : blocks = kPrivacyBlocks;
  const LegalDocument.deleteAccount({super.key}) : blocks = kDeleteAccountBlocks;

  final List<LegalBlock> blocks;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final body = TextStyle(color: c.text, fontSize: 16, height: 1.6);
    final children = <Widget>[];
    LegalKind? previous;
    for (final b in blocks) {
      switch (b.kind) {
        case LegalKind.h1:
          children.add(Semantics(
              header: true,
              child: Text(b.text, style: TextStyle(color: c.text, fontSize: 28, fontWeight: FontWeight.w800))));
          children.add(const SizedBox(height: AppSpace.x1));
        case LegalKind.version:
          children.add(Text.rich(parseInline(context, b.text, TextStyle(color: c.textMuted, fontSize: 13.6))));
          children.add(const SizedBox(height: AppSpace.x3));
        case LegalKind.h2:
          children.add(Padding(
            padding: const EdgeInsets.only(top: AppSpace.x4, bottom: AppSpace.x1),
            child: Semantics(
                header: true,
                child: Text(b.text, style: TextStyle(color: c.text, fontSize: 17.6, fontWeight: FontWeight.w800))),
          ));
        case LegalKind.p:
          if (previous == LegalKind.p || previous == LegalKind.item) children.add(const SizedBox(height: AppSpace.x2));
          children.add(Text.rich(parseInline(context, b.text, body)));
        case LegalKind.seal:
          children.add(Padding(padding: const EdgeInsets.only(top: AppSpace.x2), child: AsaasSeal(b.text)));
        case LegalKind.item:
          if (previous == LegalKind.item) children.add(const SizedBox(height: AppSpace.x1));
          if (previous == LegalKind.p) children.add(const SizedBox(height: AppSpace.x2));
          children.add(Padding(
            padding: EdgeInsets.only(left: AppSpace.x3 * b.depth - AppSpace.x2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: AppSpace.x2, child: Text(b.depth == 1 ? '•' : '◦', style: body)),
              Expanded(child: Text.rich(parseInline(context, b.text, body))),
            ]),
          ));
      }
      previous = b.kind;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

/// Marcação do gerador: **negrito**, `mono` e {texto|destino}. Link interno navega; `mailto:`
/// abre o app de e-mail.
TextSpan parseInline(BuildContext context, String text, TextStyle style) {
  final c = context.colors;
  final spans = <InlineSpan>[];
  final token = RegExp(r'\*\*(.+?)\*\*|`(.+?)`|\{([^|}]+)\|([^}]+)\}');
  var last = 0;
  for (final m in token.allMatches(text)) {
    if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
    if (m.group(1) != null) {
      spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
    } else if (m.group(2) != null) {
      spans.add(TextSpan(text: m.group(2), style: mono(context, size: style.fontSize, color: style.color)));
    } else {
      final href = m.group(4)!;
      spans.add(TextSpan(
        text: m.group(3),
        style: TextStyle(color: c.accent, decoration: TextDecoration.underline, decorationColor: c.accent),
        recognizer: TapGestureRecognizer()
          ..onTap = () {
            final uri = Uri.tryParse(href);
            if (href.startsWith('mailto:')) {
              if (uri != null) launchUrl(uri);
            } else {
              context.go('/$href');
            }
          },
      ));
    }
    last = m.end;
  }
  if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
  return TextSpan(style: style, children: spans);
}
