import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/effort_levels.dart';
import '../../widgets/buttons.dart';

/// PSE do fim do treino (espelha `EffortPicker.razor`): 11 números com as barras de zona,
/// "Como escolher" antes de escolher e o cartão do número depois. Textos em [EffortLevels].
/// Mesma escala no fim do treino e no "sair com treino em andamento" do menu.
class EffortScale extends StatefulWidget {
  const EffortScale({super.key, required this.value, required this.onChanged, this.enabled = true, this.workSets = 0});

  final int? value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  /// Séries de trabalho registradas (sem aquecimento): liga o aviso do 0–1.
  final int workSets;

  static int band(int effort) => EffortLevels.zone(effort);

  @override
  State<EffortScale> createState() => _EffortScaleState();
}

class _EffortScaleState extends State<EffortScale> {
  bool _listOpen = false;

  void _pick(int v) {
    if (widget.enabled) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = widget.value;
    final zone = v == null ? null : c.effort[EffortLevels.zone(v)];
    final small = TextStyle(fontSize: 12, color: c.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Quão pesado foi o treino?', style: TextStyle(fontSize: 16.8, fontWeight: FontWeight.w800, color: c.text)),
                  Text.rich(
                    TextSpan(
                      style: small,
                      children: const [
                        TextSpan(text: 'PSE · de '),
                        TextSpan(text: '0', style: monoInherit),
                        TextSpan(text: ' a '),
                        TextSpan(text: '10', style: monoInherit),
                        TextSpan(text: ' · o treino inteiro'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.x2),
            ExcludeSemantics(
              child: Text(v?.toString() ?? '–', style: mono(context, size: 40, weight: FontWeight.w700, color: zone ?? c.textMuted)),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        Row(
          children: [
            for (var i = 0; i <= 10; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: _number(context, i)),
            ],
          ],
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (from, to, name) in EffortLevels.zones)
                Expanded(
                  flex: to - from + 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Container(
                          height: 4,
                          decoration: BoxDecoration(color: c.effort[EffortLevels.zone(from)], borderRadius: BorderRadius.circular(AppRadius.pill)),
                        ),
                        const SizedBox(height: 4),
                        Text(name, textAlign: TextAlign.center, style: TextStyle(fontSize: 10.4, height: 1.2, color: c.textMuted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        if (v == null) _help(context) else _card(context, v, zone!),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            expanded: _listOpen,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _listOpen = !_listOpen),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Text(
                    'O que cada número quer dizer ${_listOpen ? '▴' : '▾'}',
                    style: TextStyle(fontSize: 14.4, color: c.text, decoration: TextDecoration.underline),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_listOpen)
          for (final level in EffortLevels.all) ...[
            _row(context, level),
            const SizedBox(height: 4),
          ],
      ],
    );
  }

  Widget _number(BuildContext context, int i) {
    final c = context.colors;
    final b = EffortLevels.zone(i);
    final selected = widget.value == i;
    return Semantics(
      button: true,
      toggled: selected,
      label: '$i: ${EffortLevels.name(i)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.enabled ? () => _pick(i) : null,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.quick),
          height: kMinTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.effort[b] : c.surface2,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: selected ? c.effort[b] : c.border),
          ),
          child: Text(
            '$i',
            style: mono(context, weight: FontWeight.w700, color: selected ? (b <= 2 ? c.effortTextOnLight : c.effortTextOnDark) : c.text),
          ),
        ),
      ),
    );
  }

  Widget _help(BuildContext context) {
    final c = context.colors;
    final body = TextStyle(fontSize: 14.4, color: c.text);
    const steps = [
      'Pense no treino inteiro, não só na série mais pesada ou no último exercício.',
      'Lembre como terminou as séries: quantas reps ainda dava para fazer?',
      'E o fôlego: dava para conversar?',
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Como escolher', style: body.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpace.x1),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.x1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 24, child: Text('${i + 1}.', style: body.merge(monoInherit))),
                  Expanded(child: Text(steps[i], style: body)),
                ],
              ),
            ),
          Text('Toque num número para ver o que ele quer dizer.', style: TextStyle(fontSize: 12, color: c.textMuted)),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, int v, Color zone) {
    final c = context.colors;
    final level = EffortLevels.all[v];
    final body = TextStyle(fontSize: 14.4, color: c.text);
    final warning = EffortLevels.realismWarning(v, widget.workSets);
    Widget line(String k, String value) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 88, child: Text(k, style: body.copyWith(color: c.textMuted))),
          Expanded(child: Text(value, style: body)),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          color: zone.withValues(alpha: .12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Faixa de 4 px como bloco de cor (a marca só aceita linha de 1 px como borda).
                Container(width: 4, color: zone),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.x2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: zone),
                            children: [TextSpan(text: '$v', style: monoInherit), TextSpan(text: ' · ${level.name}')],
                          ),
                        ),
                        const SizedBox(height: AppSpace.x1),
                        Text(level.feels, style: body),
                        const SizedBox(height: 4),
                        line('Nas séries', level.sets),
                        line('Fôlego', level.breath),
                        if (warning != null) ...[
                          const SizedBox(height: AppSpace.x1),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpace.x1),
                            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(AppRadius.md)),
                            child: Text(warning, style: TextStyle(fontSize: 13.6, color: c.warningText)),
                          ),
                        ],
                        const SizedBox(height: AppSpace.x1),
                        // Wrap: no celular os dois atalhos não cabem lado a lado e descem para a linha de baixo.
                        Wrap(
                          spacing: AppSpace.x1,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            if (v > 0) ChipButton(onPressed: widget.enabled ? () => _pick(v - 1) : null, child: Text('← ${EffortLevels.label(v - 1)}')),
                            if (v < 10) ChipButton(onPressed: widget.enabled ? () => _pick(v + 1) : null, child: Text('${EffortLevels.label(v + 1)} →')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, EffortLevel level) {
    final c = context.colors;
    final zone = c.effort[EffortLevels.zone(level.value)];
    final selected = widget.value == level.value;
    return Semantics(
      button: true,
      toggled: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pick(level.value),
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: selected ? zone : Colors.transparent),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.only(top: 2, right: 12),
                decoration: BoxDecoration(color: zone, borderRadius: BorderRadius.circular(4)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                        children: [TextSpan(text: '${level.value}', style: monoInherit), TextSpan(text: ' · ${level.name}')],
                      ),
                    ),
                    Text(level.feels, style: TextStyle(fontSize: 12.8, color: c.textMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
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
