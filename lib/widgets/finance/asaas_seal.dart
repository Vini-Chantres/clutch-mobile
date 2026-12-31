import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'finance_ui.dart';

/// `AsaasSeal.razor`: quem presta o serviço financeiro (exigência do Banco Central), no cadastro
/// da conta e onde o dinheiro anda. Por ora em texto: a imagem oficial vem por um link com o
/// nosso id, enviado pelo Asaas.
class AsaasSeal extends StatelessWidget {
  const AsaasSeal(this.text, {super.key, this.support = false});
  final String text;

  /// Mostra o atendimento do Asaas embaixo do texto.
  final bool support;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mark = Container(
      constraints: const BoxConstraints(minHeight: kMinTouch),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Serviços financeiros', style: TextStyle(fontSize: 11, color: c.textMuted)),
          Text(
            'Asaas',
            style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
          ),
        ],
      ),
    );
    if (!support) {
      return Row(
        children: [mark, const SizedBox(width: 12), Expanded(child: FinNote(text))],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        mark,
        const SizedBox(height: AppSpace.x1),
        Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.4),
            children: [
              TextSpan(text: '$text Dúvidas: '),
              const TextSpan(text: '0800 009 0037', style: monoInherit),
              const TextSpan(text: ' (só mensagens) ou contato@asaas.com.br.'),
            ],
          ),
        ),
      ],
    );
  }
}
