import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/assessment_api.dart';
import '../../app/format.dart';
import '../../assessment/assessment_models.dart';
import '../../pages/home/home_widgets.dart' show fmtNum, unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../feedback.dart';
import '../form.dart';
import '../surfaces.dart';

/// Uma medida presente nas duas avaliações.
class ComparisonRow {
  const ComparisonRow(this.label, this.unit, this.from, this.to);
  final String label, unit;
  final double from, to;
  double get delta => to - from;
}

/// `AssessmentComparison.Rows`: só entra a medida presente NAS DUAS avaliações — linha com um
/// lado vazio não é comparação, e "0" no lugar do que não foi medido seria mentira.
List<ComparisonRow> comparisonRows(Avaliacao a, Avaliacao b) {
  final ca = a.composition, cb = b.composition;
  final rows = <ComparisonRow>[];
  void pair(String label, String unit, num? from, num? to) {
    if (from != null && to != null) rows.add(ComparisonRow(label, unit, from.toDouble(), to.toDouble()));
  }

  pair('Peso', 'kg', ca?.weight, cb?.weight);
  pair('IMC', '', ca?.imc, cb?.imc);
  // % de gordura por método: a fita existe na presencial e na autoavaliação; as dobras, só na
  // presencial. Diferença só dentro do mesmo método.
  pair('Gordura · fita', '%', ca?.bodyFatTapePercent, cb?.bodyFatTapePercent);
  pair('Massa gorda · fita', 'kg', ca?.fatMassTape, cb?.fatMassTape);
  pair('Massa magra · fita', 'kg', ca?.leanMassTape, cb?.leanMassTape);
  pair('Gordura · dobras', '%', ca?.bodyFatPercent, cb?.bodyFatPercent);
  pair('Massa gorda · dobras', 'kg', ca?.fatMass, cb?.fatMass);
  pair('Massa magra · dobras', 'kg', ca?.leanMass, cb?.leanMass);
  pair('Pescoço', 'cm', ca?.neck, cb?.neck);
  pair('Cintura', 'cm', ca?.waist, cb?.waist);
  pair('Abdômen', 'cm', ca?.abdomen, cb?.abdomen);
  pair('Quadril', 'cm', ca?.hip, cb?.hip);
  pair('Peito', 'cm', ca?.chest, cb?.chest);
  pair('Braço', 'cm', ca?.arm, cb?.arm);
  pair('Coxa', 'cm', ca?.thigh, cb?.thigh);
  pair('Panturrilha', 'cm', ca?.calf, cb?.calf);
  pair('VO₂ máx', 'ml/kg/min', a.physical?.vo2Max, b.physical?.vo2Max);
  pair('FC repouso', 'bpm', a.physical?.restingHeartRate, b.physical?.restingHeartRate);
  return rows;
}

String _fmt(double v) => fmtNum(v, decimals: 2);

/// `MethodNote`: só uma das duas tem dobras — avisa que os métodos não se comparam.
String? comparisonMethodNote(Avaliacao a, Avaliacao b) {
  final fa = a.composition?.bodyFatPercent, fb = b.composition?.bodyFatPercent;
  if ((fa == null) == (fb == null)) return null;
  final (withFolds, without) = fa != null ? (a, b) : (b, a);
  final tape = without.composition?.bodyFatTapePercent;
  return 'Métodos diferentes: ${fmtShortDate(withFolds.assessedAt)} tem gordura pelas dobras (${_fmt((fa ?? fb)!)}%)'
      '${tape != null ? ' e ${fmtShortDate(without.assessedAt)} só pela fita (${_fmt(tape)}%)' : ' e ${fmtShortDate(without.assessedAt)} não'}'
      '. Esses dois números não se comparam entre si.';
}

/// `AssessmentComparison.razor`: duas avaliações lado a lado. Mostra RESULTADO, não o que foi
/// digitado — por isso entram peso, composição e VO₂ mesmo na visão do aluno.
class AssessmentComparison extends StatefulWidget {
  const AssessmentComparison({super.key, required this.history});

  /// Avaliações disponíveis, da mais recente para a mais antiga.
  final List<AvaliacaoSummary> history;

  @override
  State<AssessmentComparison> createState() => _AssessmentComparisonState();
}

class _AssessmentComparisonState extends State<AssessmentComparison> {
  late final _api = AssessmentApi(context.read<ApiClient>());
  String? _leftId, _rightId, _error;
  Avaliacao? _left, _right;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.history.length < 2) return;
    // Começa pela mais antiga contra a mais recente: a leitura que interessa de primeira.
    _leftId = widget.history.last.id;
    _rightId = widget.history.first.id;
    _loadPair();
  }

  Future<void> _loadPair() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final left = await _api.get(_leftId!);
    final right = await _api.get(_rightId!);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!left.isSuccess) {
        _error = left.error;
      } else if (!right.isSuccess) {
        _error = right.error;
      } else {
        _left = left.value;
        _right = right.value;
      }
    });
  }

  Widget _select(String label, String value, ValueChanged<String> onChanged) => AppSelect<String>(
        key: ValueKey('$label$value'),
        label: label,
        value: value,
        options: [for (final a in widget.history) (a.id, fmtShortDate(a.assessedAt))],
        onChanged: (v) {
          onChanged(v);
          _loadPair();
        },
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (widget.history.length < 2) {
      return const EmptyState(
        iconName: 'clipboard-check',
        title: 'Ainda não dá para comparar',
        description: 'A comparação precisa de pelo menos duas avaliações registradas.',
      );
    }
    final left = _left, right = _right;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        Row(
          spacing: AppSpace.x2,
          children: [
            Expanded(child: _select('De', _leftId!, (v) => _leftId = v)),
            Expanded(child: _select('Para', _rightId!, (v) => _rightId = v)),
          ],
        ),
        if (_error != null) AlertBox(_error!),
        if (_loading)
          const Skeleton(lines: 6)
        else if (left != null && right != null)
          if (left.id == right.id)
            const EmptyState(compact: true, iconName: 'clipboard-check', description: 'Escolha duas datas diferentes.')
          else
            ..._table(context, left, right, c),
      ],
    );
  }

  List<Widget> _table(BuildContext context, Avaliacao left, Avaliacao right, AppColors c) {
    final rows = comparisonRows(left, right);
    if (rows.isEmpty) {
      return const [
        EmptyState(
            compact: true,
            iconName: 'clipboard-check',
            description: 'Nenhuma medida em comum entre as duas avaliações.'),
      ];
    }
    final head = TextStyle(color: c.textMuted, fontWeight: FontWeight.w600, fontSize: 13);
    Widget cell(Widget child) => Padding(padding: const EdgeInsets.symmetric(vertical: AppSpace.x1), child: child);
    Widget value(double v, String unit, {Color? color, String prefix = ''}) => Text.rich(
          TextSpan(children: [
            TextSpan(text: '$prefix${_fmt(v)}', style: mono(context, size: 14, color: color ?? c.text)),
            if (unit.isNotEmpty) unitSpan(context, unit, 14),
          ]),
        );
    final note = comparisonMethodNote(left, right);
    return [
      Table(
        columnWidths: const {0: FlexColumnWidth(1.4), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(horizontalInside: BorderSide(color: c.border)),
        children: [
          TableRow(children: [
            cell(Text('Medida', style: head)),
            cell(Text(fmtShortDate(left.assessedAt), style: mono(context, size: 13, color: c.textMuted))),
            cell(Text(fmtShortDate(right.assessedAt), style: mono(context, size: 13, color: c.textMuted))),
            cell(Text('Diferença', style: head)),
          ]),
          for (final row in rows)
            TableRow(children: [
              cell(Text(row.label, style: TextStyle(color: c.text, fontSize: 14))),
              cell(value(row.from, row.unit)),
              cell(value(row.to, row.unit)),
              // Direção sem cor de "bom/ruim": quem julga é o profissional, não a tabela.
              cell(value(row.delta.abs(), row.unit,
                  color: row.delta == 0 ? c.textMuted : c.text,
                  prefix: row.delta > 0
                      ? '▲ '
                      : row.delta < 0
                          ? '▼ '
                          : '= ')),
            ]),
        ],
      ),
      Text('A seta mostra a direção da mudança, não se ela é boa ou ruim.',
          style: TextStyle(color: c.textMuted, fontSize: 13)),
      if (note != null) Text(note, style: TextStyle(color: c.textMuted, fontSize: 13)),
    ];
  }
}

