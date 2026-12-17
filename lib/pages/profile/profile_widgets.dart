import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/surfaces.dart';

/// UFs do `<select>` de endereço e do perfil público, na ordem do APP.
const kStates = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG',
  'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO',
];

final kStateOptions = [('', 'Selecione'), for (final s in kStates) (s, s)];

/// Iniciais no lugar da foto: primeira e última palavra do nome.
String initialsOf(String? username) {
  final parts = (username ?? '').split(' ').where((p) => p.isNotEmpty).toList();
  return switch (parts.length) {
    0 => '?',
    1 => parts[0].substring(0, 1).toUpperCase(),
    _ => '${parts.first[0]}${parts.last[0]}'.toUpperCase(),
  };
}

/// `FormatPostalCode`: 8 dígitos viram `00000-000`; o resto sai como veio.
String formatPostalCode(String value) =>
    value.length == 8 ? '${value.substring(0, 5)}-${value.substring(5)}' : value;

/// `.admin-card`: bloco do perfil/configurações, com linha de 1 px e 16 abaixo.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x2),
        child: AppCard(
          outlined: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// `h2` dentro do card (1,15rem, Inter 800).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: context.colors.text)),
      );
}

/// Texto apagado pequeno (`.settings-scope`, `.settings-hint`, `.professional-field-hint`).
class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key, this.size = 13.6});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: size, color: context.colors.textMuted));
}

/// `.icon-btn` com o lápis de editar: bloco elevado quadrado de 48 com linha de 1 px.
class EditIconButton extends StatelessWidget {
  const EditIconButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            width: kMinTouch,
            height: kMinTouch,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: AppIcon('edit-pencil', size: 24, color: c.text),
          ),
        ),
      ),
    );
  }
}

/// `.page-head`: título à esquerda, ação à direita.
class PageHead extends StatelessWidget {
  const PageHead({super.key, required this.title, this.trailing});

  final Widget title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [Expanded(child: title), if (trailing != null) ...[const SizedBox(width: AppSpace.x2), trailing!]],
      );
}

/// `dl.profile-facts`: rótulo em caixa alta apagado, valor embaixo. `mono` = dado.
class FactList extends StatelessWidget {
  const FactList(this.facts, {super.key});

  final List<(String label, Widget value)> facts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (label, value)) in facts.indexed) ...[
          SizedBox(height: i == 0 ? AppSpace.x1 : AppSpace.x2),
          Text(label.toUpperCase(),
              style: TextStyle(fontSize: 11.5, letterSpacing: 0.7, color: c.textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          DefaultTextStyle.merge(style: TextStyle(fontSize: 16, color: c.text), child: value),
        ],
      ],
    );
  }
}

/// Valor de [FactList] que é dado (data, telefone, CEP): JetBrains Mono (regra 3).
Widget monoFact(BuildContext context, String text) => Text(text, style: mono(context, size: 16, color: context.colors.text));

/// `.checkbox-label`: caixa e rótulo juntos, o toque em qualquer um alterna (alvo de 48).
class CheckboxRow extends StatelessWidget {
  const CheckboxRow({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      checked: value,
      enabled: onChanged != null,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: value,
                  onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
                  activeColor: c.accent,
                  checkColor: c.onAccent,
                  side: BorderSide(color: c.textMuted),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: AppSpace.x1),
              Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: c.text))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aviso de sucesso/erro no topo do bloco (`.auth-info` / `.auth-error`), com o 8 abaixo.
List<Widget> statusBoxes({String? error, String? info}) => [
      if (error != null) ...[AlertBox(error), const SizedBox(height: AppSpace.x1)],
      if (info != null) ...[AlertBox(info, kind: AlertKind.info), const SizedBox(height: AppSpace.x1)],
    ];

/// Padding das telas do shell (o mesmo da `PendingPage`).
const kPagePadding = EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4);
