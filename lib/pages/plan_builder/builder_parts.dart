import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/circuit_layout.dart';
import '../../training/plan_editing.dart';
import '../../training/set_types.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/training/exercise_instructions.dart';

// Peças pequenas do montador e da leitura do plano: campo `.mini`, botão de ícone, selo
// de IA, capa do exercício, o "Visão do aluno" e o histórico de pedidos da IA.

int? parseIntOrNull(String raw) => int.tryParse(raw.trim());

/// Número no campo: inteiro sem casas, decimal com vírgula.
String numText(num? v) => v == null ? '' : formatDecimalPt(v.toDouble());

enum MiniState { normal, linked, edited }

/// `input.mini`: campo estreito das séries. [commitOnBlur] = o `@onchange` do APP (vale
/// ao sair do campo ou no "OK" do teclado); sem ele, cada tecla já vale (`@bind`).
class MiniField extends StatefulWidget {
  const MiniField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.hint,
    this.width = 80,
    this.numeric = true,
    this.decimal = false,
    this.maxLength,
    this.commitOnBlur = false,
    this.state = MiniState.normal,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String? hint;
  final double width;
  final bool numeric, decimal, commitOnBlur;
  final int? maxLength;
  final MiniState state;

  @override
  State<MiniField> createState() => _MiniFieldState();
}

class _MiniFieldState extends State<MiniField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && widget.commitOnBlur && _text.text != widget.value) widget.onChanged(_text.text);
    });
  }

  @override
  void didUpdateWidget(MiniField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _text.text != widget.value) _text.text = widget.value;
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
    final line = switch (widget.state) {
      MiniState.edited => c.accent,
      MiniState.linked => c.textFaint,
      MiniState.normal => c.border,
    };
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: color),
    );
    return SizedBox(
      width: widget.width,
      child: Semantics(
        label: widget.label,
        textField: true,
        child: TextField(
          controller: _text,
          focusNode: _focus,
          maxLength: widget.maxLength,
          keyboardType: widget.numeric ? TextInputType.numberWithOptions(decimal: widget.decimal) : TextInputType.text,
          inputFormatters: [
            if (widget.numeric) FilteringTextInputFormatter.allow(RegExp(widget.decimal ? r'[0-9.,]' : r'[0-9-]')),
            if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength),
          ],
          style: widget.numeric ? mono(context, size: 15) : TextStyle(fontSize: 15, color: c.text),
          textInputAction: TextInputAction.done,
          onChanged: widget.commitOnBlur ? null : widget.onChanged,
          onSubmitted: widget.commitOnBlur ? widget.onChanged : null,
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            hintText: widget.hint,
            hintStyle: TextStyle(color: c.textFaint, fontSize: 14),
            filled: true,
            fillColor: c.fieldBg,
            constraints: const BoxConstraints(minHeight: kMinTouch),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            border: border(line),
            enabledBorder: border(line),
            focusedBorder: border(c.sand),
          ),
        ),
      ),
    );
  }
}

/// `.form-select-inline`: lista curta dentro da linha (método, posição, combinação).
class InlineSelect<T> extends StatelessWidget {
  const InlineSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.label,
  });

  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasValue = options.any((o) => o.$1 == value);
    // Num Wrap/Column (largura finita) o rótulo longo corta com reticências em até 240 px;
    // numa Row (largura livre) fica do tamanho do maior item, como o <select> do APP.
    return LayoutBuilder(
      builder: (context, box) {
        final bounded = box.maxWidth.isFinite;
        return Semantics(
          label: label,
          child: Container(
            constraints: BoxConstraints(
              minHeight: kMinTouch,
              maxWidth: bounded ? (box.maxWidth < 240 ? box.maxWidth : 240) : double.infinity,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: c.fieldBg,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: hasValue ? value : null,
                isDense: true,
                dropdownColor: c.surface2,
                borderRadius: BorderRadius.circular(AppRadius.md),
                style: TextStyle(fontSize: 15, color: c.text, fontFamily: AppFonts.sans),
                iconEnabledColor: c.text,
                isExpanded: bounded,
                items: [
                  for (final (v, text) in options)
                    DropdownMenuItem(
                      value: v,
                      child: Text(text, overflow: TextOverflow.ellipsis, maxLines: 1),
                    ),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// `.builder-icon-btn`: ícone sem bloco atrás, alvo de 48 (44 no APP celular).
class BuilderIconBtn extends StatelessWidget {
  const BuilderIconBtn({super.key, required this.icon, required this.label, required this.onPressed, this.on = false});

  final String icon, label;
  final VoidCallback? onPressed;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      selected: on,
      enabled: onPressed != null,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Opacity(
            opacity: onPressed == null ? 0.4 : 1,
            child: Container(
              width: kMinTouch,
              height: kMinTouch,
              alignment: Alignment.center,
              decoration: on
                  ? BoxDecoration(
                      color: c.surface2,
                      border: Border.all(color: c.text, width: 2),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    )
                  : null,
              child: AppIcon(icon, size: 20, color: c.text),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão de texto com seta (↑ ↓) do controle de ordem.
class BuilderArrowBtn extends StatelessWidget {
  const BuilderArrowBtn({super.key, required this.text, required this.label, required this.onPressed});
  final String text, label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    enabled: onPressed != null,
    excludeSemantics: true,
    child: InkWell(
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.4 : 1,
        child: SizedBox(
          width: kMinTouch,
          height: kMinTouch,
          child: Center(
            child: Text(text, style: TextStyle(fontSize: 18, color: context.colors.text)),
          ),
        ),
      ),
    ),
  );
}

/// `.builder-icon-action`: ícone + texto ("Adicionar série", "Adicionar rotina").
class BuilderIconAction extends StatelessWidget {
  const BuilderIconAction({super.key, required this.icon, required this.text, required this.onPressed});
  final String icon, text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 20, color: c.text),
              const SizedBox(width: AppSpace.x1),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 14.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Caixa de marcar com o texto ao lado, linha inteira tocável (sem ListTile: o painel tem
/// fundo próprio e o ListTile pinta no Material de baixo).
class BuilderCheck extends StatelessWidget {
  const BuilderCheck({super.key, required this.text, required this.value, required this.onChanged});
  final String text;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: () => onChanged(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            child: Row(children: [
              Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
              Expanded(child: Text(text, style: TextStyle(color: context.colors.text))),
            ]),
          ),
        ),
      );
}

/// Chip de expandir/recolher com a seta (page-right / page-down).
class ExpandChip extends StatelessWidget {
  const ExpandChip({super.key, required this.expanded, required this.name, required this.onPressed});
  final bool expanded;
  final String name;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      expanded: expanded,
      label: expanded ? 'Minimizar $name' : 'Expandir $name',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: SizedBox(
          width: kMinTouch,
          height: kMinTouch,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: AppIcon(expanded ? 'page-down' : 'page-right', size: 20, color: c.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// `AiBadge.razor`: selo "IA" de contorno, sem terracota (é informação, não ação).
class AiBadge extends StatelessWidget {
  const AiBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Gerado por IA',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(left: AppSpace.x1),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          'IA',
          style: mono(context, size: 11, weight: FontWeight.w700, color: c.sand).copyWith(letterSpacing: 0.9),
        ),
      ),
    );
  }
}

/// Capa do exercício (56 px). Com instruções, vira botão que abre vídeo e instruções.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exercise, required this.name});

  final Exercise? exercise;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ex = exercise;
    Widget empty() => Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
      ),
      child: AppIcon('activity', size: 24, color: c.textMuted),
    );
    if (ex == null || !ex.temInstrucoes) {
      return Semantics(image: true, label: 'Imagem padrão de $name', excludeSemantics: true, child: empty());
    }
    final capa = ex.capa;
    return Semantics(
      button: true,
      label: 'Ver vídeo e instruções de $name',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showExerciseInstructions(context, ex),
        child: capa == null
            ? empty()
            : Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.border),
                ),
                child: Image.network(capa, fit: BoxFit.cover, errorBuilder: (_, _, _) => empty()),
              ),
      ),
    );
  }
}

/// `.builder-similar` / `.builder-suggestion` / `.builder-copy`: bloco elevado com linha.
class BuilderPanel extends StatelessWidget {
  const BuilderPanel({super.key, required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: label,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        padding: const EdgeInsets.all(AppSpace.x2),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: children),
      ),
    );
  }
}

/// `.builder-suggestion-preview`: prévia em mono sobre o fundo do campo.
class PreviewBox extends StatelessWidget {
  const PreviewBox(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
    decoration: BoxDecoration(color: context.colors.fieldBg, borderRadius: BorderRadius.circular(AppRadius.md)),
    child: Text(text, style: mono(context, size: 12.8)),
  );
}

/// Texto secundário (`.muted`).
class Muted extends StatelessWidget {
  const Muted(this.text, {super.key, this.size});
  final String text;
  final double? size;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: context.colors.textMuted, fontSize: size),
  );
}

/// `RoutinePreview.razor` ("Visão do aluno"): a rotina aberta no editor como o aluno vê no
/// celular, ao vivo. Combinados numa moldura com "→ próximo" no lugar do descanso.
class RoutinePreview extends StatelessWidget {
  const RoutinePreview({
    super.key,
    this.name,
    this.notes,
    required this.exercises,
    required this.catalog,
    this.customMethods = const [],
  });

  final String? name, notes;
  final List<PlanExerciseDraft> exercises;
  final List<Exercise> catalog;
  final List<TrainingMethodView> customMethods;

  (String, String)? _methodText(String? key, {required bool exercise}) {
    if (key == null || key.trim().isEmpty) return null;
    if (key.startsWith('meu:')) {
      final custom = customMethods.where((m) => m.key == key).firstOrNull;
      return custom == null ? null : (custom.name, custom.instruction ?? '');
    }
    final def = exercise ? TrainingMethods.exerciseMethod(key) : TrainingMethods.setMethod(key);
    return def == null || def.key == 'retas' ? null : (def.label, def.studentText);
  }

  static String _reps(PlanSetDraft set) {
    final seconds = set.targetDurationSeconds;
    if (seconds != null) return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final min = set.targetReps, max = set.targetRepsMax;
    if (min != null && max != null && max != min) return '$min–$max reps';
    if (min != null) return '$min reps';
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final slots = CircuitLayout.forItems(exercises, (x) => x.circuitId, (x) => x.sets.length);
    final small = TextStyle(color: c.textMuted, fontSize: 12.8);
    return Semantics(
      container: true,
      label: 'Visão do aluno',
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 352),
          padding: const EdgeInsets.all(AppSpace.x2),
          decoration: BoxDecoration(
            color: c.bg,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.x1,
            children: [
              Text(
                (name ?? '').trim().isEmpty ? 'Rotina sem nome' : name!,
                style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
              ),
              if ((notes ?? '').trim().isNotEmpty) Text(notes!, style: TextStyle(color: c.textMuted)),
              if (exercises.isEmpty)
                Text('Adicione exercícios para ver a prévia.', style: TextStyle(color: c.textMuted)),
              for (final (i, ex) in exercises.indexed) _exercise(context, ex, slots[i], small),
            ],
          ),
        ),
      ),
    );
  }

  Widget _exercise(BuildContext context, PlanExerciseDraft ex, CircuitSlot? slot, TextStyle small) {
    final c = context.colors;
    final catalogEx = catalog.where((x) => x.id == ex.exerciseId).firstOrNull;
    final exerciseMethod = _methodText(ex.exerciseMethod, exercise: true);
    final combination = slot != null && slot.isFirst
        ? TrainingMethods.combination(ex.combinationType ?? TrainingMethods.defaultCombination(slot.count))
        : null;
    final rest = TrainingMethods.matrix(ex)?.restSeconds;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
      decoration: BoxDecoration(
        color: c.surface,
        border: slot == null ? null : Border(left: BorderSide(color: c.accent)),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (slot != null && slot.isFirst) ...[
            Text.rich(
              TextSpan(
                style: small.copyWith(color: c.text),
                children: [
                  TextSpan(
                    text: combination?.label ?? slot.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' · '),
                  TextSpan(text: slot.roundsText, style: mono(context, size: 12.8)),
                ],
              ),
            ),
            if (combination != null) Text(combination.studentText, style: small),
            const SizedBox(height: 4),
          ],
          Text.rich(
            TextSpan(
              children: [
                if (slot != null)
                  TextSpan(
                    text: '${slot.label}  ',
                    style: mono(context, size: 15.2, weight: FontWeight.w800, color: c.accent),
                  ),
                TextSpan(
                  text: catalogEx?.name ?? 'Exercício',
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text, fontSize: 15.2),
                ),
              ],
            ),
          ),
          if (exerciseMethod != null || (ex.notes ?? '').trim().isNotEmpty)
            Text.rich(
              TextSpan(
                style: small.copyWith(color: c.text),
                children: [
                  if (exerciseMethod != null) ...[
                    TextSpan(
                      text: '${exerciseMethod.$1}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: '${exerciseMethod.$2} '),
                  ],
                  if (ex.notes != null) TextSpan(text: ex.notes),
                ],
              ),
            ),
          const SizedBox(height: 4),
          for (final set in ex.sets) _set(context, set, small),
          if (slot != null && !slot.isLast)
            Text('→ próximo', style: small)
          else if (rest != null && rest > 0)
            Text.rich(
              TextSpan(
                style: small,
                children: [
                  const TextSpan(text: 'Descanso '),
                  TextSpan(
                    text: '$rest',
                    style: mono(context, size: 12.8, color: c.textMuted),
                  ),
                  const TextSpan(text: ' s'),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _set(BuildContext context, PlanSetDraft set, TextStyle small) {
    final c = context.colors;
    final method = _methodText(set.methodKey ?? set.setType, exercise: false);
    final showMethod = (set.setType != null && set.setType != 'normal') || set.methodKey != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 24, child: Text('${set.setNumber}', style: mono(context, size: 13.6))),
          const SizedBox(width: AppSpace.x1),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13.6, color: c.text),
                    children: [
                      TextSpan(text: '${_reps(set)} · ${TrainingMethods.loadText(set.targetLoad)}'),
                      if ((set.rir ?? '').trim().isNotEmpty) ...[
                        TextSpan(
                          text: '  RIR ',
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                        TextSpan(
                          text: set.rir,
                          style: mono(context, size: 12, color: c.textMuted),
                        ),
                      ],
                      if (showMethod)
                        TextSpan(
                          text: '  ${method?.$1 ?? SetTypes.label(set.setType)}',
                          style: TextStyle(fontSize: 12, color: c.accent),
                        ),
                    ],
                  ),
                ),
                if (method != null && method.$2.isNotEmpty && set.setType != 'normal') Text(method.$2, style: small),
                for (final stage in set.stages)
                  Text(
                    '↳ ${stage.pauseSeconds > 0 ? 'pausa ${stage.pauseSeconds} s → ' : 'sem pausa → '}'
                    '${TrainingMethods.loadText(stage.load)} × ${stage.reps}',
                    style: small,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `AiPlanRequestSummary` (só o que o histórico usa).
class AiPlanRequestSummary {
  AiPlanRequestSummary.fromJson(Json j)
    : status = j['status'] as String,
      submittedAt = parseInstantOrNull(j['submittedAt']),
      workoutPlanId = j['workoutPlanId'] as String?,
      dietId = j['dietId'] as String?,
      justificativa = (j['notes'] as Json?)?['justificativa'] as String?,
      alertas = jsonStrings((j['notes'] as Json?)?['alertas']) ?? const [],
      hasNotes = j['notes'] != null;

  final String status;
  final DateTime? submittedAt;
  final String? workoutPlanId, dietId, justificativa;
  final List<String> alertas;
  final bool hasNotes;
}

/// `AiPlanHistory.razor`: o último plano que o aluno gerou com IA, com alertas e o porquê,
/// para o profissional revisar. Sem pedido, não aparece.
class AiPlanHistory extends StatefulWidget {
  const AiPlanHistory({super.key, required this.studentId, this.part = 'training'});

  final String studentId;

  /// `training` ou `diet`: só os pedidos que geraram essa parte.
  final String part;

  /// Os concluídos que geraram a [part], do mais novo ao mais antigo.
  static List<AiPlanRequestSummary> generated(List<AiPlanRequestSummary> list, String part) =>
      list
          .where((x) => x.status == 'completed' && (part == 'diet' ? x.dietId != null : x.workoutPlanId != null))
          .toList()
        ..sort((a, b) => (b.submittedAt ?? DateTime(0)).compareTo(a.submittedAt ?? DateTime(0)));

  @override
  State<AiPlanHistory> createState() => _AiPlanHistoryState();
}

class _AiPlanHistoryState extends State<AiPlanHistory> {
  AiPlanRequestSummary? _latest;
  int _count = 0;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AiPlanHistory old) {
    super.didUpdateWidget(old);
    if (old.studentId != widget.studentId) {
      _latest = null;
      _load();
    }
  }

  Future<void> _load() async {
    final student = widget.studentId;
    final result = await context.read<ApiClient>().call(
      'GET',
      'api/ai-plans/students/$student',
      parse: (d) => jsonList(d, AiPlanRequestSummary.fromJson),
    );
    if (!mounted || student != widget.studentId || !result.isSuccess) return;
    final generated = AiPlanHistory.generated(result.value!, widget.part);
    setState(() {
      _count = generated.length;
      _latest = generated.firstOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _latest;
    if (r == null) return const SizedBox.shrink();
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.x2),
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                child: Row(
                  children: [
                    Container(
                      constraints: const BoxConstraints(minWidth: 32),
                      height: 24,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                      decoration: BoxDecoration(
                        border: Border.all(color: c.border),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        'IA',
                        style: mono(context, size: 12, weight: FontWeight.w700, color: c.accent),
                      ),
                    ),
                    const SizedBox(width: AppSpace.x1),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.part == 'diet' ? 'Dieta gerada por IA' : 'Treino gerado por IA',
                            style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                          ),
                          Text.rich(
                            TextSpan(
                              style: TextStyle(color: c.textMuted, fontSize: 12),
                              children: [
                                const TextSpan(text: 'pelo aluno em '),
                                TextSpan(
                                  text: r.submittedAt == null ? '' : fmtDate(r.submittedAt!),
                                  style: mono(context, size: 12, color: c.textMuted),
                                ),
                                if (_count > 1) ...[
                                  const TextSpan(text: ' · '),
                                  TextSpan(
                                    text: '$_count',
                                    style: mono(context, size: 12, color: c.textMuted),
                                  ),
                                  const TextSpan(text: ' pedidos'),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open) ...[
            for (final alert in r.alertas)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.sand, shape: BoxShape.circle),
                      child: Text(
                        '!',
                        style: mono(context, size: 12, weight: FontWeight.w700, color: c.onAccent),
                      ),
                    ),
                    const SizedBox(width: AppSpace.x1),
                    Expanded(
                      child: Text(alert, style: TextStyle(fontSize: 13, color: c.text)),
                    ),
                  ],
                ),
              ),
            if ((r.justificativa ?? '').trim().isNotEmpty) Text(r.justificativa!, style: TextStyle(color: c.text)),
            Text(
              'Sugestão automática: revise e ajuste antes de o aluno seguir.',
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
