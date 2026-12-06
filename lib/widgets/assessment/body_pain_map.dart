import 'package:material_ui/material_ui.dart';

import '../../assessment/self_assessment.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';
import '../feedback.dart';
import '../training/muscle_body_map.dart';

/// `BodyPainMap.razor`: o mesmo corpo anatômico do resumo de treino, com os códigos de região
/// já persistidos nas avaliações. [pains] é mutada no lugar (o pai a lê ao salvar);
/// [onChanged] avisa o pai a cada mudança.
class BodyPainMap extends StatefulWidget {
  const BodyPainMap({super.key, required this.pains, this.onChanged});

  final List<PainEntry> pains;
  final VoidCallback? onChanged;

  /// `IntensityColor`: EVA em 5 degraus (`--pain-0..4`).
  static Color intensityColor(AppColors c, int intensity) => c.pain[intensity <= 0
      ? 0
      : intensity <= 3
          ? 1
          : intensity <= 6
              ? 2
              : intensity <= 8
                  ? 3
                  : 4];

  /// `PainRegionFor`: máscara do boneco → região de dor (código e rótulo). Na frente, o lado da
  /// imagem é o espelho do lado anatômico.
  static ({String key, String label})? regionFor(String mask) {
    final front = mask.startsWith('frente-');
    final imageLeft = mask.endsWith('esquerdo') || mask.endsWith('esquerda');
    final side = (front ? !imageLeft : imageLeft) ? 'esq' : 'dir';
    final suffix = side == 'esq' ? 'Esquerdo' : 'Direito';
    bool has(String p) => mask.contains(p);
    ({String key, String label}) r(String key, String label) => (key: key, label: label);

    if (has('cabeca')) return r(front ? 'cabeca' : 'b_cabeca', front ? 'Cabeça' : 'Cabeça (posterior)');
    if (has('pescoco')) return r(front ? 'pescoco' : 'b_pescoco', front ? 'Pescoço' : 'Pescoço (posterior)');
    if (has('deltoide')) return r(front ? 'ombro_$side' : 'b_ombro_$side', 'Ombro $suffix${front ? '' : ' (post.)'}');
    if (front && (has('peitoral') || has('serratil'))) return r('torax', 'Tórax / Peito');
    if (front && (has('abdominal') || has('obliquo'))) return r('abdomen', 'Abdômen');
    if (mask == 'frente-pelve') return r('pelve', 'Pelve / Virilha');
    if (!front && (has('trapezio') || has('romboide') || has('latissimo'))) {
      return r('b_costas_sup', 'Costas Superiores / Trapézio');
    }
    if (has('eretor')) return r('b_lombar', 'Lombar');
    if (mask == 'costas-sacro') return r('b_sacro', 'Sacro / Cóccix');
    if (front && has('biceps')) return r('braco_$side', 'Braço $suffix');
    if (!front && has('triceps')) return r('b_braco_$side', 'Tríceps $suffix');
    if (has('antebraco')) {
      return r(front ? 'antebraco_$side' : 'b_antebraco_$side', 'Antebraço $suffix${front ? '' : ' (post.)'}');
    }
    if (has('mao')) return r(front ? 'mao_$side' : 'b_mao_$side', 'Mão $suffix${front ? '' : ' (dorso)'}');
    if (front && (has('vasto') || has('reto-femoral'))) return r('coxa_$side', 'Coxa $suffix');
    if (!front && has('gluteo')) return r('b_gluteo_$side', 'Glúteo $suffix');
    if (!front && (has('biceps-femoral') || has('semitendinoso'))) return r('b_isqui_$side', 'Isquiotibial $suffix');
    if (has('joelho')) return r(front ? 'joelho_$side' : 'b_joelho_$side', 'Joelho $suffix${front ? '' : ' (post.)'}');
    if (front && (has('tibial') || has('gastrocnemio'))) return r('perna_$side', 'Perna / Tíbia $suffix');
    if (!front && (has('gastrocnemio') || has('soleo'))) return r('b_panturrilha_$side', 'Panturrilha $suffix');
    if (has('-pe-')) return r(front ? 'pe_$side' : 'b_pe_$side', 'Pé $suffix${front ? '' : ' (plantar)'}');
    return null;
  }

  @override
  State<BodyPainMap> createState() => _BodyPainMapState();
}

class _BodyPainMapState extends State<BodyPainMap> {
  String? _selected;
  String _selectedLabel = '';
  final _note = TextEditingController();

  List<PainEntry> get _pains => widget.pains;
  PainEntry? get _current => _selected == null ? null : _pains.where((p) => p.region == _selected).firstOrNull;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged?.call();
  }

  void _selectMask(String mask) {
    final region = BodyPainMap.regionFor(mask);
    if (region == null) return;
    setState(() {
      _selected = region.key;
      _selectedLabel = region.label;
      _note.text = _current?.note ?? '';
    });
  }

  void _applyEva(int intensity) {
    final selected = _selected;
    if (selected == null) return;
    if (intensity == 0) {
      _remove(selected);
      return;
    }
    final entry = _current;
    if (entry == null) {
      _pains.add(PainEntry(region: selected, label: _selectedLabel, intensity: intensity));
    } else {
      entry.intensity = intensity;
    }
    _changed();
  }

  void _onNote(String note) {
    final entry = _current;
    if (entry != null) {
      entry.note = note;
    } else if (note.trim().isNotEmpty && _selected != null) {
      // Nota sem intensidade ainda: registra com EVA 1 para não perder o texto.
      _pains.add(PainEntry(region: _selected!, label: _selectedLabel, intensity: 1, note: note));
    } else {
      return;
    }
    _changed();
  }

  void _remove(String region) {
    _pains.removeWhere((p) => p.region == region);
    if (region == _selected) _note.clear();
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final current = _current;
    final sorted = [..._pains]..sort((a, b) => b.intensity.compareTo(a.intensity));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MuscleBodyMap(
          ariaLabel: 'Mapa corporal para registrar dores',
          regionSelected: _selectMask,
          regionLabelSelector: (mask) => BodyPainMap.regionFor(mask)?.label,
          regionStyleSelector: (mask) {
            final region = BodyPainMap.regionFor(mask);
            if (region == null) return null;
            final entry = _pains.where((p) => p.region == region.key).firstOrNull;
            final selected = region.key == _selected;
            return RegionStyle(
              fill: entry == null ? Colors.transparent : BodyPainMap.intensityColor(c, entry.intensity),
              fillOpacity: entry == null ? 0 : 0.58,
              stroke: selected ? c.accent : Colors.transparent,
              strokeWidth: selected ? 4 : 0,
            );
          },
        ),
        const SizedBox(height: 20),
        if (_selected == null)
          Text('Clique numa região do corpo para registrar a dor.', style: TextStyle(color: c.textMuted))
        else ...[
          Text(_selectedLabel, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('Intensidade (EVA 0 = sem dor · 10 = máxima):',
                style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          ),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              for (var v = 0; v <= 10; v++)
                _EvaButton(
                  value: v,
                  active: v != 0 && v == (current?.intensity ?? 0),
                  onTap: () => _applyEva(v),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          TextField(
            key: ValueKey('pain-note-$_selected'),
            controller: _note,
            onChanged: _onNote,
            decoration: const InputDecoration(hintText: 'Nota: tipo, frequência, fatores...'),
          ),
        ],
        const SizedBox(height: AppSpace.x2),
        Text('Dores registradas', style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.x1),
        if (_pains.isEmpty)
          const EmptyState(compact: true, iconName: 'activity', description: 'Nenhuma dor registrada ainda.')
        else
          for (final p in sorted)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: Row(
                children: [
                  Container(
                    width: 11,
                    height: 11,
                    margin: const EdgeInsets.only(right: 6),
                    color: BodyPainMap.intensityColor(c, p.intensity),
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: p.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(text: ' — '),
                        TextSpan(text: 'EVA ${p.intensity}', style: monoInherit),
                        if ((p.note ?? '').trim().isNotEmpty) TextSpan(text: ' · ${p.note}'),
                      ]),
                      style: TextStyle(color: c.text, fontSize: 14),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover ${p.label}',
                    constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
                    onPressed: () => _remove(p.region),
                    icon: AppIcon('xmark', size: 20, color: c.text),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// `.eva-btn`: 48 (toque mínimo; o APP usa 44), linha de 1 px, número em mono; o ativo ganha o fundo da ação.
class _EvaButton extends StatelessWidget {
  const _EvaButton({required this.value, required this.active, required this.onTap});
  final int value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = active ? c.onAccent : c.text;
    return Semantics(
      button: true,
      selected: active,
      label: value == 0 ? 'Sem dor' : 'EVA $value',
      excludeSemantics: true,
      child: Material(
        color: active ? c.accent : Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: active ? c.accent : c.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: SizedBox(
            width: kMinTouch,
            height: kMinTouch,
            child: Center(
              child: value == 0 ? AppIcon('xmark', size: 20, color: fg) : Text('$value', style: mono(context, size: 13, color: fg)),
            ),
          ),
        ),
      ),
    );
  }
}
