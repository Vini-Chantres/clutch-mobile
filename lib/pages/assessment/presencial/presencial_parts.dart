import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../assessment/assessment_models.dart';
import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import '../../../training/training_models.dart' show roundHalfAway;
import '../../../widgets/app_icon.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';

// Peças da avaliação presencial (`Components/Presencial/*`): campo numérico + teclado
// próprio, chips/segmentos/pontos/interruptor, cronômetro, boneco, régua de percentil e os
// blocos de texto do `.pa-*` do app.css. Todas leem a sessão pelo [PresencialScope].

// ───────────── Números ─────────────

/// `ToString("0.0")` / `ToString("0")` em pt-BR (meio para longe do zero, como o .NET).
String fmtDec(double v, [int decimals = 1]) => roundHalfAway(v, decimals).toStringAsFixed(decimals).replaceAll('.', ',');

/// `ToString("0.#")`.
String fmtShort(double v) => PresencialSession.format(v, 1);

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

// ───────────── Texto e blocos ─────────────

/// Cabeçalho da seção: `h1` + `.pa-lead`.
class PaHead extends StatelessWidget {
  const PaHead(this.title, this.lead, {super.key});
  final String title;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: TextStyle(color: c.text, fontSize: 25.6, fontWeight: FontWeight.w800, height: 1.2)),
        ),
        if (lead != null) ...[const SizedBox(height: 4), Text(lead!, style: TextStyle(color: c.textMuted, fontSize: 16))],
      ],
    );
  }
}

/// `.admin-card h2`.
class PaH2 extends StatelessWidget {
  const PaH2(this.text, {super.key, this.bottom = 12});
  final String text;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Semantics(
          header: true,
          child: Text(text, style: TextStyle(color: context.colors.text, fontSize: 18.4, fontWeight: FontWeight.w700)),
        ),
      );
}

/// `.pa-card-head`: título à esquerda, selo/ação à direita.
class PaCardHead extends StatelessWidget {
  const PaCardHead({super.key, required this.title, this.trailing});
  final Widget title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x1),
        child: Row(
          children: [
            Expanded(child: title),
            if (trailing != null) ...[const SizedBox(width: AppSpace.x1), trailing!],
          ],
        ),
      );
}

/// `.pa-sub`: rótulo em caixa alta entre os grupos de um card.
class PaSub extends StatelessWidget {
  const PaSub(this.text, {super.key, this.top = 16});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: AppSpace.x1),
        child: Text(text.toUpperCase(),
            style: TextStyle(color: context.colors.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .5)),
      );
}

/// `.pa-eyebrow`.
class PaEyebrow extends StatelessWidget {
  const PaEyebrow(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(color: context.colors.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .5));
}

/// `.pa-note`: texto pequeno e apagado (aceita trechos em mono).
class PaNote extends StatelessWidget {
  const PaNote(this.text, {super.key, this.color, this.top = 8}) : span = null;
  const PaNote.rich(InlineSpan this.span, {super.key, this.color, this.top = 8}) : text = null;
  final String? text;
  final InlineSpan? span;
  final Color? color;
  final double top;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: color ?? context.colors.textMuted, fontSize: 13.6, height: 1.4);
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: span == null ? Text(text!, style: style) : Text.rich(TextSpan(style: style, children: [span!])),
    );
  }
}

/// Trecho em JetBrains Mono dentro de um texto (regra 3).
TextSpan monoSpan(String text, {bool bold = false, Color? color}) => TextSpan(
    text: text, style: monoInherit.copyWith(fontWeight: bold ? FontWeight.w700 : null, color: color));

/// `.pa-tag`: selo em pílula. `rec` = contorno terracota; `last` = areia.
enum PaTagKind { plain, rec, last }

class PaTag extends StatelessWidget {
  const PaTag(this.text, {super.key, this.kind = PaTagKind.plain, this.strike = false}) : child = null;
  const PaTag.child(Widget this.child, {super.key, this.kind = PaTagKind.plain}) : text = null, strike = false;
  final String? text;
  final Widget? child;
  final PaTagKind kind;

  /// `.pa-fixed`: achado que melhorou (riscado, verde).
  final bool strike;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, line) = switch (kind) {
      PaTagKind.rec => (Colors.transparent, c.accent, c.accent),
      PaTagKind.last => (c.surface2, c.sand, c.border),
      PaTagKind.plain => (c.surface2, strike ? c.good : c.textMuted, c.border),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, border: Border.all(color: line), borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: DefaultTextStyle.merge(
        style: TextStyle(
            color: fg, fontSize: 12, decoration: strike ? TextDecoration.lineThrough : null, decorationColor: fg),
        child: child ?? Text(text!),
      ),
    );
  }
}

/// `SecHoje.ClassTone`: g (verde), a (âmbar), r (terracota).
String classTone(String cls) => switch (cls) {
      'Normal' || 'Boa' || 'Excelente' || 'Muito bom' || 'Bom' || 'Adequada' => 'g',
      'Elevada' || 'Estágio 1' || 'Regular' || 'Limitado' => 'a',
      _ => 'r',
    };

/// `.pa-cls`: classificação em pílula cheia.
class PaCls extends StatelessWidget {
  const PaCls(this.text, {super.key, this.tone});
  final String text;

  /// Força o tom ('g', 'a', 'r'); nulo = [classTone].
  final String? tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg) = switch (tone ?? classTone(text)) {
      'g' => (c.good, c.bg),
      'a' => (c.above, c.bg),
      _ => (c.accent, c.onAccent),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// `.pa-callout`: aviso em bloco com o ícone redondo. ok/warn/bad pintam o ícone e a linha.
enum PaTone { plain, ok, warn, bad }

class PaCallout extends StatelessWidget {
  const PaCallout(this.icon, this.child, {super.key, this.tone = PaTone.plain});
  final String icon;
  final Widget child;
  final PaTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (line, dot) = switch (tone) {
      PaTone.ok => (c.border, c.good),
      PaTone.warn => (c.above, c.above),
      PaTone.bad => (c.accent, c.accent),
      PaTone.plain => (c.border, c.sand),
    };
    return Semantics(
      liveRegion: tone != PaTone.plain,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: c.surface2, border: Border.all(color: line), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaIc(icon, color: dot),
            const SizedBox(width: 12),
            Expanded(child: DefaultTextStyle.merge(style: TextStyle(color: c.text), child: child)),
          ],
        ),
      ),
    );
  }
}

/// `.pa-ic`: o ✓ / ! redondo.
class PaIc extends StatelessWidget {
  const PaIc(this.text, {super.key, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.pill)),
          child: Text(text, style: TextStyle(color: context.colors.bg, fontWeight: FontWeight.w800, fontSize: 14)),
        ),
      );
}

/// `.pa-lib`: liberação para o exercício (liberado / atenção / bloqueio), num card.
class PaLib extends StatelessWidget {
  const PaLib(this.lib, {super.key});
  final LiberacaoView lib;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (lib.nivel) {
      'liberado' => c.good,
      'atencao' => c.above,
      'bloqueio' => c.accent,
      _ => c.sand,
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
        decoration: BoxDecoration(
            color: c.surface, border: Border.all(color: color), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(
          children: [
            PaIc(lib.nivel == 'liberado' ? '✓' : '!', color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lib.titulo, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                  Text(lib.detalhe, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.pa-alerts`: lista de avisos em blocos com a borda esquerda âmbar.
class PaAlerts extends StatelessWidget {
  const PaAlerts(this.items, {super.key});
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          for (final item in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border(
                  left: BorderSide(color: c.above, width: 2),
                  top: BorderSide(color: c.border),
                  right: BorderSide(color: c.border),
                  bottom: BorderSide(color: c.border),
                ),
              ),
              child: Text(item, style: TextStyle(color: c.text, fontSize: 14.4)),
            ),
        ],
      ),
    );
  }
}

/// `SecComp.Delta`: Δ desde a última, verde quando foi na direção boa.
class PaDelta extends StatelessWidget {
  const PaDelta(this.now, this.before, {super.key, required this.lower});
  final double? now, before;
  final bool lower;

  @override
  Widget build(BuildContext context) {
    final n = now, b = before;
    if (n == null || b == null || n == b) return const SizedBox.shrink();
    final diff = n - b;
    final good = lower ? diff < 0 : diff > 0;
    return Text('${diff > 0 ? '+' : '−'}${fmtDec(diff.abs())}',
        style: mono(context, size: 12, weight: FontWeight.w700, color: good ? context.colors.good : context.colors.above));
  }
}

/// `.pa-link`: ação em texto sublinhado terracota.
class PaLink extends StatelessWidget {
  const PaLink(this.text, {super.key, required this.onTap, this.muted = false});
  final String text;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = muted ? context.colors.textMuted : context.colors.accent;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Text(text,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: color)),
          ),
        ),
      ),
    );
  }
}

/// `.pa-toggle`: título + explicação à esquerda, interruptor à direita.
class PaToggle extends StatelessWidget {
  const PaToggle({super.key, required this.title, required this.detail, required this.trailing});
  final String title, detail;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
              Text(detail, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.x2),
        trailing,
      ],
    );
  }
}

/// `.pa-frow`: rótulo à esquerda, campo à direita, linha de 1 px entre as linhas.
class PaFrow extends StatelessWidget {
  const PaFrow({super.key, required this.label, this.detail, required this.field, this.first = false});
  final String label;
  final Widget? detail;
  final Widget field;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: c.text)),
                if (detail != null) DefaultTextStyle.merge(style: TextStyle(color: c.textMuted, fontSize: 12), child: detail!),
              ],
            ),
          ),
          const SizedBox(width: 12),
          field,
        ],
      ),
    );
  }
}

/// `.pa-fgrid` + `.pa-fcell`: campos em 2 colunas com o rótulo em cima.
class PaFgrid extends StatelessWidget {
  const PaFgrid(this.cells, {super.key});
  final List<(String, Widget)> cells;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (label, field) in cells)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(label, style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                  const SizedBox(height: 4),
                  field,
                ],
              ),
            ),
        ],
      );
    });
  }
}

/// `.pa-live`: números ao vivo em blocos (2 colunas até 400 px, 3 acima).
class PaLive extends StatelessWidget {
  const PaLive(this.cells, {super.key});

  /// (rótulo, valor, extra ao lado do valor, ocupa 2 colunas).
  final List<(String, Widget, Widget?, bool)> cells;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x1),
      child: LayoutBuilder(builder: (context, box) {
        final cols = MediaQuery.sizeOf(context).width <= 400 ? 2 : 3;
        final w = (box.maxWidth - AppSpace.x1 * (cols - 1)) / cols;
        return Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            for (final (label, value, extra, span2) in cells)
              Container(
                width: span2 ? w * 2 + AppSpace.x1 : w,
                padding: const EdgeInsets.all(AppSpace.x1),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(label, style: TextStyle(color: c.textMuted, fontSize: 11.2)),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [value, ?extra],
                    ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }
}

/// Valor grande de um bloco ao vivo (`.pa-live b`).
Widget liveValue(BuildContext context, String text) => Text(text, style: mono(context, size: 20.8, weight: FontWeight.w700));

/// `.pa-zones`: linhas nome × valor (zonas, paces, previsões).
class PaZones extends StatelessWidget {
  const PaZones(this.rows, {super.key});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      spacing: 4,
      children: [
        for (final (name, value) in rows)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Row(
              children: [
                Expanded(child: Text(name, style: TextStyle(color: c.text, fontSize: 13.6))),
                Text(value, style: mono(context, size: 13.6)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Bloco do `.pa-stack`: card do APP (raio 16, sem linha).
class PaCard extends StatelessWidget {
  const PaCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// `<input class="form-control">` ligado a um texto do rascunho: guarda o controlador para
/// o rascunho não reescrever o que se digita; cada mudança grava e chama `Session.Edit()`.
class PaTextInput extends StatefulWidget {
  const PaTextInput({super.key, this.value, this.hint, this.maxLength, this.maxLines = 1, required this.onChanged});
  final String? value, hint;
  final int? maxLength;
  final int maxLines;
  final ValueChanged<String> onChanged;

  @override
  State<PaTextInput> createState() => _PaTextInputState();
}

class _PaTextInputState extends State<PaTextInput> {
  late final _controller = TextEditingController(text: widget.value ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.x1),
        child: AppTextField(
          controller: _controller,
          hint: widget.hint,
          maxLength: widget.maxLength,
          maxLines: widget.maxLines,
          minLines: widget.maxLines > 1 ? widget.maxLines : null,
          onChanged: widget.onChanged,
        ),
      );
}

// ───────────── Campo numérico e teclado ─────────────

/// `NumField.razor`: não abre o teclado do sistema. Tocar ativa o campo no teclado próprio;
/// mostra a última (opcional) e um "!" âmbar quando a diferença para a última é grande.
class NumField extends StatefulWidget {
  const NumField(this.field,
      {super.key, this.label = '', this.unit = '', this.decimals = 1, this.small = false, this.showLast = false, this.expand = false});
  final String field, label, unit;
  final int decimals;
  final bool small, showLast;

  /// Ocupa a largura da célula (tabela de dobras, grade de campos).
  final bool expand;

  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  bool _wasActive = false;

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    s.meta[widget.field] = FieldMeta(widget.label, widget.unit, widget.decimals);
    final value = s.numOf(widget.field);
    final active = s.activeKey == widget.field;
    final last = s.lastValue(widget.field);
    final big = s.bigChange(widget.field);

    // O teclado ocupa a parte de baixo: o campo ativo vem para o meio da tela (`paScrollField`).
    if (active && !_wasActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Scrollable.ensureVisible(context, alignment: .4, duration: AppMotion.of(context, AppMotion.base));
        }
      });
    }
    _wasActive = active;

    final text = active ? s.buffer : value == null ? '' : PresencialSession.format(value, widget.decimals);
    final aria = value != null
        ? '${widget.label}: ${PresencialSession.format(value, widget.decimals)} ${widget.unit}'.trim()
        : '${widget.label}, vazio';

    final box = Semantics(
      button: true,
      label: aria,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => s.activate(widget.field),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.quick),
              constraints: BoxConstraints(minWidth: widget.expand ? 0 : (widget.small ? 72 : 104), minHeight: kMinTouch),
              padding: EdgeInsets.symmetric(horizontal: widget.small ? 8 : 12, vertical: AppSpace.x1),
              decoration: BoxDecoration(
                color: c.fieldBg,
                border: Border.all(
                    color: active ? c.accent : big ? c.above : c.border, width: active ? 2 : 1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(text,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: mono(context, size: widget.small ? 16 : 17.6)),
                  ),
                  if (active) const _Caret(),
                  if (widget.unit.isNotEmpty) ...[
                    const SizedBox(width: 2),
                    Text(widget.unit, style: mono(context, size: 11.2, color: c.textMuted)),
                  ],
                ],
              ),
            ),
            if (big)
              Positioned(
                top: -8,
                right: -8,
                child: Tooltip(
                  message: 'Diferença grande para a última',
                  child: Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.above, borderRadius: BorderRadius.circular(AppRadius.pill)),
                    child: Text('!', style: TextStyle(color: c.bg, fontSize: 11.2, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!widget.showLast || last == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        box,
        Text(PresencialSession.format(last, widget.decimals), style: mono(context, size: 12, color: c.textFaint)),
      ],
    );
  }
}

/// `.pa-caret`: cursor piscando (sem animação com "reduzir movimento").
class _Caret extends StatefulWidget {
  const _Caret();

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _blink.stop();
      _blink.value = 0;
    } else if (!_blink.isAnimating) {
      _blink.repeat();
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _blink,
        builder: (context, _) => Opacity(
          opacity: _blink.value < .5 ? 1 : 0,
          child: Container(width: 2, height: 18, margin: const EdgeInsets.only(left: 1), color: context.colors.accent),
        ),
      );
}

/// `NumPad.razor`: teclado numérico próprio. OK grava e pula para o próximo vazio; campos de
/// 1 casa avançam sozinhos ao digitar a decimal.
class NumPad extends StatelessWidget {
  const NumPad({super.key});

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final meta = s.activeMeta;
    if (meta == null) return const SizedBox.shrink();
    final c = context.colors;
    final last = s.lastValue(s.activeKey!);

    Widget key(String label, VoidCallback? onTap, {String? semantics, bool primary = false, bool isMono = true, double size = 20}) =>
        Semantics(
          button: true,
          label: semantics,
          excludeSemantics: semantics != null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Opacity(
              opacity: onTap == null ? .65 : 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: primary ? c.accent : c.surface2,
                  border: Border.all(color: primary ? c.accent : c.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(label,
                    style: isMono
                        ? mono(context, size: size, color: primary ? c.onAccent : c.text)
                        : TextStyle(fontSize: size, color: primary ? c.onAccent : c.text, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        );

    Widget row(List<Widget> keys, [List<int>? flex]) => Row(
          spacing: AppSpace.x1,
          children: [for (var i = 0; i < keys.length; i++) Expanded(flex: flex?[i] ?? 1, child: keys[i])],
        );

    return Semantics(
      container: true,
      label: 'Teclado numérico',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x1, AppSpace.x2, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpace.x1,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text.rich(TextSpan(style: TextStyle(color: c.text, fontSize: 13.6), children: [
                    TextSpan(text: meta.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (meta.unit.isNotEmpty) TextSpan(text: ' · ${meta.unit}'),
                  ])),
                ),
                if (last != null)
                  Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 13.6), children: [
                    const TextSpan(text: 'última '),
                    monoSpan(PresencialSession.format(last, meta.decimals)),
                  ])),
              ],
            ),
            for (final r in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
              row([for (final d in r) key(d, () => s.key(d))]),
            row([
              key(',', meta.decimals == 0 ? null : () => s.key(','), semantics: 'Vírgula'),
              key('0', () => s.key('0')),
              key('⌫', () => s.key('⌫'), semantics: 'Apagar', isMono: false),
            ]),
            row([
              key('Fechar', () => s.key('X'), isMono: false, size: 15.2),
              key('Limpar', () => s.key('C'), isMono: false, size: 15.2),
              key('OK ›', () => s.key('OK'), primary: true, isMono: false, size: 15.2),
            ], const [10, 10, 14]),
          ],
        ),
      ),
    );
  }
}

// ───────────── Escolhas ─────────────

/// `PaChips.razor`: chips de escolha (vários ou um). [exclusive] desmarca os outros.
class PaChips extends StatelessWidget {
  const PaChips({super.key, required this.options, required this.selected, this.multi = true, this.exclusive, this.onChange});
  final List<String> options;
  final List<String> selected;
  final bool multi;
  final String? exclusive;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    return Wrap(
      spacing: AppSpace.x1,
      children: [
        for (final option in options)
          ChipButton(
            selected: selected.contains(option),
            onPressed: () {
              if (!selected.remove(option)) {
                if (!multi || option == exclusive) {
                  selected.clear();
                } else if (exclusive != null) {
                  selected.remove(exclusive);
                }
                selected.add(option);
              }
              onChange?.call();
              s.edit();
            },
            child: Text(option),
          ),
      ],
    );
  }
}

/// `PaSeg.razor`: escolha única em segmentos; tocar de novo no marcado desmarca.
class PaSeg extends StatelessWidget {
  const PaSeg({super.key, required this.options, required this.value, required this.onChanged, this.full = false, this.allowClear = true, this.label});
  final List<(String, String)> options;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool full, allowClear;
  final String? label;

  /// `PaSeg.Same`: opções em que o valor é o próprio rótulo.
  static List<(String, String)> same(List<String> values) => [for (final v in values) (v, v)];

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    Widget button((String, String) o) {
      final on = value == o.$1;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            onChanged(on && allowClear ? null : o.$1);
            s.edit();
          },
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: on ? c.accent : Colors.transparent, borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: Text(o.$2,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? c.onAccent : c.textMuted)),
          ),
        ),
      );
    }

    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            color: c.surface2, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: full
            ? Row(children: [for (final o in options) Expanded(child: button(o))])
            : Wrap(children: [for (final o in options) button(o)]),
      ),
    );
  }
}

/// `PaDots.razor`: escala de toque (0–7 por semana, estresse 1–5, EVA 0–10).
class PaDots extends StatelessWidget {
  const PaDots({super.key, this.from = 1, this.count = 5, required this.value, required this.onChanged, this.color, this.label});
  final int from, count;
  final int? value;
  final ValueChanged<int?> onChanged;

  /// Cor do marcado por valor (EVA); nulo = terracota.
  final Color Function(int)? color;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    return Semantics(
      label: label,
      container: true,
      child: Wrap(
        children: [
          for (var n = from; n < from + count; n++)
            Semantics(
              inMutuallyExclusiveGroup: true,
              checked: value == n,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  onChanged(value == n ? null : n);
                  s.edit();
                },
                child: SizedBox(
                  width: kMinTouch,
                  height: kMinTouch,
                  child: Center(
                    child: AnimatedContainer(
                      duration: AppMotion.of(context, AppMotion.quick),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: value == n ? (color?.call(n) ?? c.accent) : c.surface2,
                        border: Border.all(color: value == n ? (color?.call(n) ?? c.accent) : c.border),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text('$n',
                          style: mono(context,
                              size: 15, color: value == n ? (color == null ? c.onAccent : c.bg) : c.text)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// `PaSwitch.razor`.
class PaSwitch extends StatelessWidget {
  const PaSwitch({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final c = context.colors;
    return Semantics(
      toggled: value,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          onChanged(!value);
          s.edit();
        },
        child: SizedBox(
          height: kMinTouch,
          child: Center(
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.quick),
              width: 48,
              height: 28,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? c.accent : c.surface2,
                border: Border.all(color: value ? c.accent : c.border),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: AnimatedAlign(
                duration: AppMotion.of(context, AppMotion.quick),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                      color: value ? c.onAccent : c.textMuted, borderRadius: BorderRadius.circular(AppRadius.pill)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `PaTimer.razor`: regressivo ([seconds] > 0) vibra e abre o campo no fim; progressivo
/// (0) grava o tempo ao parar ("s", "min" com 1 casa ou "ms" = minutos + segundos).
class PaTimer extends StatefulWidget {
  const PaTimer({super.key, this.seconds = 0, required this.field, this.write = 's', this.fieldSeconds});
  final int seconds;
  final String field, write;
  final String? fieldSeconds;

  @override
  State<PaTimer> createState() => _PaTimerState();
}

class _PaTimerState extends State<PaTimer> {
  Timer? _timer;
  DateTime _start = DateTime.now();

  int get _elapsed => DateTime.now().difference(_start).inSeconds;
  bool get _running => _timer != null;

  static String _time(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  void _toggle() {
    if (_running) {
      _stop(manual: true);
      return;
    }
    _start = DateTime.now();
    setState(() => _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick()));
  }

  void _tick() {
    if (!mounted || !_running) return;
    if (widget.seconds > 0 && _elapsed >= widget.seconds) {
      _stop(manual: false);
      return;
    }
    setState(() {});
  }

  void _stop({required bool manual}) {
    final elapsed = _elapsed;
    _timer?.cancel();
    setState(() => _timer = null);
    final s = PresencialScope.of(context);
    if (widget.seconds == 0) {
      if (widget.write == 'ms' && widget.fieldSeconds != null) {
        s.setNum(widget.field, (elapsed ~/ 60).toDouble());
        s.setNum(widget.fieldSeconds!, (elapsed % 60).toDouble());
      } else {
        s.setNum(widget.field, widget.write == 'min' ? roundHalfAway(elapsed / 60, 1) : elapsed.toDouble());
      }
      s.edit();
    } else if (!manual) {
      HapticFeedback.vibrate();
      s.activate(widget.field);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.seconds > 0 ? (widget.seconds - _elapsed).clamp(0, widget.seconds) : _elapsed;
    return Semantics(
      liveRegion: true,
      child: ChipButton(
        selected: _running,
        onPressed: _toggle,
        child: _running
            ? Text.rich(TextSpan(children: [monoSpan(_time(shown)), const TextSpan(text: ' · parar')]))
            : Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  const AppIcon('clock', size: 16),
                  widget.seconds > 0 ? Text(_time(widget.seconds), style: monoInherit) : const Text('Cronômetro'),
                ],
              ),
      ),
    );
  }
}

// ───────────── Boneco e régua ─────────────

/// `BodyFigure.razor`: o boneco do protótipo (viewBox 120×256), com o que a seção desenha
/// por cima ([overlay], marcação SVG já com as cores) e alvos de toque ([taps], em
/// coordenadas do boneco).
class BodyFigure extends StatelessWidget {
  const BodyFigure({super.key, this.width = 96, this.height = 205, this.overlay = '', this.taps = const [], this.label});
  final double width, height;
  final String overlay;
  final List<BodyTap> taps;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = ' fill="${_hex(c.surface2)}" stroke="${_hex(c.border)}" stroke-width="1"';
    final svg = '<svg viewBox="0 0 120 256" xmlns="http://www.w3.org/2000/svg">'
        '${PresencialCatalog.bodyPaths.replaceAll(' class="shape"', shape)}$overlay</svg>';
    final scale = width / 120;
    final figure = SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          ExcludeSemantics(child: SvgPicture.string(svg, width: width, height: height)),
          for (final t in taps)
            Positioned(
              left: t.x * scale - t.r * scale,
              top: t.y * (height / 256) - t.r * scale,
              width: t.r * 2 * scale,
              height: t.r * 2 * scale,
              child: Semantics(
                button: true,
                label: t.label,
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: t.onTap),
              ),
            ),
        ],
      ),
    );
    return label == null ? figure : Semantics(container: true, label: label, child: figure);
  }
}

/// Alvo de toque no boneco (o `<g role="button">` do mapa de dor).
class BodyTap {
  const BodyTap(this.x, this.y, this.r, this.label, this.onTap);
  final double x, y, r;
  final String label;
  final VoidCallback onTap;
}

/// Cor de token para marcação SVG.
String svgColor(Color c) => _hex(c);

/// Silhueta-guia da foto (`.pa-ghost`): só o contorno em areia.
class PoseGhost extends StatelessWidget {
  const PoseGhost({super.key, required this.side, required this.faded});
  final bool side, faded;

  @override
  Widget build(BuildContext context) {
    final paths = side ? PresencialCatalog.sidePaths : PresencialCatalog.bodyPaths.replaceAll(' class="shape"', '');
    final svg = '<svg viewBox="0 0 120 256" xmlns="http://www.w3.org/2000/svg" fill="none" '
        'stroke="${_hex(context.colors.sand)}" stroke-width="1.2">$paths</svg>';
    return Opacity(opacity: faded ? .35 : .6, child: SvgPicture.string(svg));
  }
}

/// `PercentileRuler.razor`: onde a medida cai na população do mesmo sexo e idade.
class PercentileRuler extends StatelessWidget {
  const PercentileRuler({super.key, required this.current, this.previous});
  final PercentilView current;
  final PercentilView? previous;

  /// Fora dos pontos publicados ("< 20", "> 90") o ponto fica no meio do trecho até a borda.
  static double position(PercentilView p) {
    if (p.valor != null) return p.valor!;
    final edge = double.tryParse(p.rotulo.replaceFirst(RegExp(r'^[<> ]+'), '').replaceAll(',', '.')) ?? 50;
    return p.rotulo.startsWith('<') ? edge / 2 : (edge + 100) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prev = previous;
    final aria = prev == null ? 'Percentil ${current.rotulo}' : 'Percentil ${current.rotulo}; antes ${prev.rotulo}';
    double clamp(double v) => v.clamp(0, 100) / 100;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpace.x1,
            children: [
              Text(current.rotulo, style: mono(context, size: 32, weight: FontWeight.w700)),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('percentil · ${current.populacao}', style: TextStyle(color: c.textMuted, fontSize: 12.8)),
              ),
            ],
          ),
          Semantics(
            label: aria,
            image: true,
            child: SizedBox(
              height: 24,
              child: LayoutBuilder(builder: (context, box) {
                final w = box.maxWidth;
                final now = clamp(position(current));
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 8,
                      height: 8,
                      child: Container(
                          decoration:
                              BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill))),
                    ),
                    for (final q in const [25, 50, 75])
                      Positioned(left: w * q / 100, top: 4, width: 1, height: 16, child: ColoredBox(color: c.border)),
                    if (prev != null) ...[
                      Positioned(
                        left: w * (now < clamp(position(prev)) ? now : clamp(position(prev))),
                        width: w * (now - clamp(position(prev))).abs(),
                        top: 8,
                        height: 8,
                        child: Container(
                            decoration:
                                BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill))),
                      ),
                      _dot(c, w * clamp(position(prev)), before: true),
                    ],
                    _dot(c, w * now),
                  ],
                );
              }),
            ),
          ),
          DefaultTextStyle.merge(
            style: mono(context, size: 11.2, color: c.textFaint),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('0'), Text('25'), Text('50'), Text('75'), Text('100')],
            ),
          ),
          Text('Fonte: ${current.fonte}', style: TextStyle(color: c.textMuted, fontSize: 11.2)),
        ],
      ),
    );
  }

  Widget _dot(AppColors c, double x, {bool before = false}) => Positioned(
        left: x - 8,
        top: 4,
        width: 16,
        height: 16,
        child: Container(
          decoration: BoxDecoration(
            color: before ? c.surface : c.accent,
            border: Border.all(color: before ? c.accent : c.surface, width: 2),
            shape: BoxShape.circle,
          ),
        ),
      );
}

/// Lista de textos do documento clínico (`DadosClinicos.postura`, `.agachamento`).
List<String> clinicalList(Object? doc, String property) => switch (doc) {
      final Map<String, dynamic> m when m[property] is List => [for (final x in m[property] as List) if (x is String) x],
      _ => const [],
    };
