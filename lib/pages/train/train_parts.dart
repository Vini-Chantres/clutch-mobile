import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// `.effort-scale`: percepção de esforço de 0 a 10, cinco faixas de cor (`--effort-0..4`).
/// Mesma escala no fim do treino e no "sair com treino em andamento" do menu.
class EffortScale extends StatelessWidget {
  const EffortScale({super.key, required this.value, required this.onChanged, this.enabled = true});

  final int? value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  static int band(int effort) => effort <= 2
      ? 0
      : effort <= 4
      ? 1
      : effort <= 6
      ? 2
      : effort <= 8
      ? 3
      : 4;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Percepção de esforço de zero a dez',
      child: Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          for (var i = 0; i <= 10; i++)
            () {
              final b = band(i);
              final selected = value == i;
              return Semantics(
                inMutuallyExclusiveGroup: true,
                checked: selected,
                button: true,
                child: GestureDetector(
                  onTap: enabled ? () => onChanged(i) : null,
                  child: Container(
                    width: kMinTouch,
                    height: kMinTouch,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.effort[b],
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      // `outline: 2px solid var(--text)` com afastamento de 2 px.
                      border: selected ? Border.all(color: c.text, width: 2) : null,
                    ),
                    child: Text(
                      '$i',
                      style: mono(
                        context,
                        weight: FontWeight.w700,
                        color: b <= 2 ? c.effortTextOnLight : c.effortTextOnDark,
                      ),
                    ),
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// `.tr-eyebrow` / `.tr-end-eyebrow`: rótulo em mono, caixa alta.
class TrainEyebrow extends StatelessWidget {
  const TrainEyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: mono(
      context,
      size: 11.2,
      weight: FontWeight.w700,
      color: color ?? context.colors.accent,
    ).copyWith(letterSpacing: 0.7),
  );
}

/// Campo de série (`.set-input`): número em mono, centralizado, sem moldura própria.
/// Salva ao perder o foco ou no Enter (o `@onchange` do APP).
class SetInput extends StatefulWidget {
  const SetInput({
    super.key,
    required this.value,
    required this.onCommit,
    required this.label,
    this.hint = '0',
    this.decimal = false,
    this.fontSize = 18.4,
    this.height = 48,
    this.filled = false,
    this.enabled = true,
  });

  final String value;
  final ValueChanged<String> onCommit;
  final String label, hint;
  final bool decimal, filled, enabled;
  final double fontSize, height;

  @override
  State<SetInput> createState() => _SetInputState();
}

class _SetInputState extends State<SetInput> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(SetInput old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _text.text != widget.value) _text.text = widget.value;
  }

  void _commit() {
    if (_text.text != widget.value) widget.onCommit(_text.text);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Nome acessível do campo (`aria-label`).
    return Semantics(
      label: widget.label,
      child: SizedBox(
        height: widget.height,
        // Center: o campo de uma linha fica no meio dos 48; preso à altura, ia para o topo
        // (visto no emulador, 10/12).
        child: Center(
          child: TextField(
            controller: _text,
            focusNode: _focus,
            enabled: widget.enabled,
            textAlign: TextAlign.center,
            textAlignVertical: TextAlignVertical.center,
            keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
            onSubmitted: (_) => _commit(),
            style: mono(context, size: widget.fontSize),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hint,
              hintStyle: mono(context, size: widget.fontSize, color: c.textFaint),
              filled: widget.filled,
              fillColor: c.surface2,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              border: widget.filled
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: BorderSide(color: c.border),
                    )
                  : InputBorder.none,
              enabledBorder: widget.filled
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: BorderSide(color: c.border),
                    )
                  : InputBorder.none,
              focusedBorder: widget.filled
                  ? OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: BorderSide(color: c.focusRing),
                    )
                  : InputBorder.none,
            ),
          ),
        ),
      ),
    );
  }
}

/// Cartão de modal no estilo `.modal-card`, com título e ações em coluna (`.modal-actions`).
class TrainModalBody extends StatelessWidget {
  const TrainModalBody({super.key, required this.title, required this.body, this.actions = const []});

  final String title;
  final List<Widget> body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text),
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        ...body,
        if (actions.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          for (final a in actions)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: a,
            ),
        ],
      ],
    );
  }
}
