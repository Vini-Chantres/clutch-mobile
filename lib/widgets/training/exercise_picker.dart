import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../training/text_key.dart';
import '../../training/training_models.dart';
import '../app_icon.dart';
import '../buttons.dart';
import '../feedback.dart';
import '../form.dart';
import 'training_modal.dart';

/// Abre o seletor e devolve o exercício escolhido (`null` = cancelou). Para manter o
/// modal aberto enquanto a troca salva (`Busy` do APP), use o [ExercisePicker] dentro do
/// próprio `showTrainingModal`.
Future<Exercise?> showExercisePicker(
  BuildContext context, {
  required List<Exercise> catalog,
  Exercise? current,
  Widget? child,
}) =>
    showTrainingModal<Exercise>(
      context,
      label: current == null ? 'Adicionar exercício' : 'Trocar exercício',
      maxWidth: 480,
      builder: (dialog) => ExercisePicker(
        catalog: catalog,
        current: current,
        onChoose: (e) => Navigator.of(dialog).pop(e),
        onCancel: () => Navigator.of(dialog).pop(),
        child: child,
      ),
    );

/// Uma seção da lista (`Section` do APP): título nulo = lista única.
typedef PickerSection = ({String? title, List<Exercise> items});

/// `ExercisePicker.razor`: lista buscável (nome ou grupo, sem acento) para acrescentar ou
/// trocar exercício. Na troca, primeiro o mesmo grupo (do mais parecido ao menos), depois
/// o mesmo equipamento, depois o resto.
class ExercisePicker extends StatefulWidget {
  const ExercisePicker({
    super.key,
    required this.catalog,
    this.current,
    this.child,
    this.busy = false,
    required this.onChoose,
    required this.onCancel,
  });

  final List<Exercise> catalog;

  /// Exercício a substituir; nulo = acrescentar.
  final Exercise? current;

  /// Texto da troca, logo abaixo do título (`ChildContent`).
  final Widget? child;
  final bool busy;
  final ValueChanged<Exercise> onChoose;
  final VoidCallback onCancel;

  static String _fold(String? value) => value == null || value.trim().isEmpty ? '' : TextKey.fold(value.trim());

  static int _byName(Exercise a, Exercise b) {
    final r = _fold(a.name).compareTo(_fold(b.name));
    return r != 0 ? r : a.name.compareTo(b.name);
  }

  static List<Exercise> filtered(List<Exercise> catalog, String filter) {
    // Sem acento e com erro de digitação ("agachamnto"); o exato vem antes do aproximado.
    if (filter.trim().isEmpty) return catalog;
    final ranked = [
      for (final (i, e) in catalog.indexed)
        if (TextKey.fuzzyRank('${e.name} ${e.muscleGroup ?? ''}', filter) case final rank?) (e: e, rank: rank, i: i),
    ];
    // Estável como o OrderBy: no empate, a ordem do catálogo.
    ranked.sort((a, b) => a.rank != b.rank ? a.rank.compareTo(b.rank) : a.i.compareTo(b.i));
    return [for (final x in ranked) x.e];
  }

  /// As seções na ordem da tela (regra do `Sections` do APP).
  static List<PickerSection> sections(List<Exercise> catalog, Exercise? current, String filter) {
    final options = filtered(catalog, filter).where((e) => e.id != current?.id).toList();
    if (current == null) return options.isEmpty ? const [] : [(title: null, items: options)];

    final group = _fold(current.muscleGroup);
    final equipment = _fold(current.equipment);
    final same = group.isEmpty ? <Exercise>[] : options.where((e) => _fold(e.muscleGroup) == group).toList();
    same.sort((a, b) {
      final r = similarity(current, b).compareTo(similarity(current, a));
      return r != 0 ? r : _byName(a, b);
    });
    final rest = options.where((e) => !same.contains(e)).toList();
    final sameEquipment = equipment.isEmpty ? <Exercise>[] : rest.where((e) => _fold(e.equipment) == equipment).toList()
      ..sort(_byName);
    final others = rest.where((e) => !sameEquipment.contains(e)).toList();

    return [
      (title: 'Mesmo grupo muscular · ${current.muscleGroup}', items: same),
      (title: 'Mesmo equipamento · ${current.equipment}', items: sameEquipment),
      (title: 'Outros exercícios', items: others),
    ].where((s) => s.items.isNotEmpty).toList();
  }

  /// "Mais próximo": mesmo alvo (8), mesmo equipamento (4), mesmo jeito de registrar (2)
  /// e até 2 músculos secundários em comum.
  // ponytail: heurística por campos do catálogo, como no APP.
  static int similarity(Exercise current, Exercise candidate) {
    bool same(String? a, String? b) => a != null && a.trim().isNotEmpty && _fold(a) == _fold(b);
    var score = 0;
    if (same(current.target, candidate.target)) score += 8;
    if (same(current.equipment, candidate.equipment)) score += 4;
    if (ExerciseTracking.label(current.trackingType) == ExerciseTracking.label(candidate.trackingType)) score += 2;
    final mine = (current.secondaryMuscles ?? const []).map(_fold).toSet();
    final theirs = (candidate.secondaryMuscles ?? const []).map(_fold).toSet();
    return score + math.min(2, mine.intersection(theirs).length);
  }

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sections = ExercisePicker.sections(widget.catalog, widget.current, _filter);
    final height = MediaQuery.sizeOf(context).height;

    return ConstrainedBox(
      // `.picker-card`: até 90% da altura (ou 704, APP `ff28ee5`); as seções rolam juntas numa lista só.
      constraints: BoxConstraints(maxHeight: math.min(height * 0.9, 704)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(widget.current == null ? 'Adicionar exercício' : 'Trocar exercício',
                style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
          ?widget.child,
          AppTextField(
            hint: 'Buscar por nome ou grupo muscular',
            onChanged: (v) => setState(() => _filter = v),
            textInputAction: TextInputAction.search,
          ),
          Flexible(
            child: sections.isEmpty
                ? const EmptyState(compact: true, iconName: 'search', description: 'Nenhum exercício encontrado.')
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(top: 12),
                    children: [
                      for (final section in sections) ...[
                        if (section.title != null)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpace.x2, bottom: AppSpace.x1),
                            child: Text(section.title!,
                                style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w800)),
                          ),
                        for (final option in section.items) _item(context, option),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          AppButton(label: 'Cancelar', expand: true, onPressed: widget.busy ? null : widget.onCancel),
        ],
      ),
    );
  }

  /// `.picker-item`: capa à esquerda (identifica o movimento antes da leitura), nome e meta.
  Widget _item(BuildContext context, Exercise e) {
    final c = context.colors;
    final empty = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: c.surface2, border: Border.all(color: c.border)),
      child: Center(child: AppIcon('activity', size: 24, color: c.textMuted)),
    );
    final group = (e.muscleGroup ?? '').trim().isEmpty ? '—' : e.muscleGroup!;
    final equipment = (e.equipment ?? '').trim().isEmpty ? '' : ' · ${e.equipment}';
    return Semantics(
      button: true,
      enabled: !widget.busy,
      child: InkWell(
        onTap: widget.busy ? null : () => widget.onChoose(e),
        hoverColor: c.surface2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 10),
            child: Row(
              children: [
                if (e.capa case final capa?)
                  Image.network(capa, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (_, _, _) => empty)
                else
                  Semantics(label: 'Imagem padrão do exercício', image: true, child: empty),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('$group$equipment · ${ExerciseTracking.label(e.trackingType)}',
                          style: TextStyle(color: c.textMuted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
