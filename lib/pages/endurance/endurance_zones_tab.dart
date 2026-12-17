import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../app/format.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/endurance/endurance_parts.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/training/perf_parts.dart';
import 'endurance_ui.dart';

/// `EnduranceZonesTab.razor`: limiares por modalidade (com histórico) e as 5 zonas
/// calculadas a partir deles.
class EnduranceZonesTab extends StatefulWidget {
  const EnduranceZonesTab({super.key, this.ownerId});

  final String? ownerId;

  @override
  State<EnduranceZonesTab> createState() => _EnduranceZonesTabState();
}

/// Regras de exibição do limiar (testáveis sem tela).
abstract final class ZoneText {
  static String label(String sport) => switch (sport) { 'ride' => 'FTP', 'swim' => 'CSS', _ => 'Pace de limiar' };
  static String unit(String sport) => switch (sport) { 'ride' => 'W', 'swim' => '/100 m', _ => '/km' };

  static double? reference(String sport, EnduranceThresholds t) => switch (sport) {
        'ride' => t.ftp?.toDouble(),
        'swim' => t.criticalSwimSpeed,
        _ => t.thresholdSpeed,
      };

  static String threshold(String sport, double reference) => sport == 'ride'
      ? '${roundHalfEven(reference)}'
      : EnduranceFormat.clock((sport == 'swim' ? 100 : 1000) / reference);

  static List<double> _bounds(String sport, EnduranceThresholds t) => switch (sport) {
        'ride' => t.zones.power,
        'swim' => t.zones.css,
        _ => t.zones.pace,
      };

  static String _p(double v) => '${roundHalfEven(v)}';

  static String percent(String sport, EnduranceThresholds t, int z) {
    final b = _bounds(sport, t);
    return z == 1 ? '< ${_p(b[0])}%' : z == 5 ? '> ${_p(b[3])}%' : '${_p(b[z - 2])}–${_p(b[z - 1])}%';
  }

  /// Potência sobe com a %; ritmo é velocidade × %, mostrado como pace (mais rápido = menor).
  static String range(String sport, EnduranceThresholds t, int z) {
    final reference = ZoneText.reference(sport, t);
    if (reference == null) return '—';
    final b = _bounds(sport, t);
    String at(double pct) => sport == 'ride'
        ? '${roundHalfEven(reference * pct / 100)}'
        : EnduranceFormat.clock((sport == 'swim' ? 100 : 1000) / (reference * pct / 100));
    final unit = sport == 'ride' ? ' W' : sport == 'swim' ? '/100 m' : '/km';
    final ride = sport == 'ride';
    return switch (z) {
      1 => ride ? '< ${at(b[0])}$unit' : '> ${at(b[0])}$unit',
      5 => ride ? '> ${at(b[3])}$unit' : '< ${at(b[3])}$unit',
      _ => ride ? '${at(b[z - 2])}–${at(b[z - 1])}$unit' : '${at(b[z - 1])}–${at(b[z - 2])}$unit',
    };
  }

  /// CSS = 200 m ÷ (tempo dos 400 m − tempo dos 200 m), em segundos por 100 m.
  static double? css(String? t400, String? t200) {
    final a = EnduranceFormat.parseClock(t400), b = EnduranceFormat.parseClock(t200);
    return a != null && b != null && a > b && b > 0 ? (a - b) / 2.0 : null;
  }
}

class _EnduranceZonesTabState extends State<EnduranceZonesTab> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  String _sport = 'run';
  List<EnduranceThresholds>? _history;
  bool _form = false, _busy = false;
  final _canEdit = true;
  String? _note;
  final _value = TextEditingController(), _lthr = TextEditingController(), _maxHr = TextEditingController();
  final _restHr = TextEditingController(), _t400 = TextEditingController(), _t200 = TextEditingController();
  DateTime _date = _today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_value, _lthr, _maxHr, _restHr, _t400, _t200]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.listThresholds(widget.ownerId);
    if (!mounted) return;
    setState(() {
      _history = result.isSuccess ? [...result.value!] : [];
      if (!result.isSuccess) _note = result.error;
    });
  }

  void _select(String sport) => setState(() {
        _sport = sport;
        _form = false;
        _note = null;
      });

  int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  Future<void> _save() async {
    double? speed, css;
    int? ftp;
    final value = _value.text.trim();
    if (value.isNotEmpty) {
      if (_sport == 'ride') {
        final w = int.tryParse(value);
        if (w == null) return setState(() => _note = 'Informe o FTP em watts, por exemplo 250.');
        ftp = w;
      } else {
        final v = EnduranceFormat.speedFromPace(_sport, value);
        if (v == null) return setState(() => _note = 'Informe o ritmo como mm:ss, por exemplo 4:20.');
        if (_sport == 'swim') {
          css = v;
        } else {
          speed = v;
        }
      }
    }
    setState(() => _busy = true);
    final result = await _api.createThresholds(CreateEnduranceThresholdsRequest(
      ownerId: widget.ownerId,
      sport: _sport,
      effectiveFrom: _date,
      maxHeartRate: _int(_maxHr),
      restingHeartRate: _int(_restHr),
      thresholdHeartRate: _int(_lthr),
      thresholdSpeed: speed,
      criticalSwimSpeed: css,
      ftp: ftp,
      source: 'manual',
    ));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _note = result.error;
        return;
      }
      _history!.add(result.value!);
      _form = false;
      _value.clear();
      _note = 'Limiar salvo. As zonas e os alvos dos treinos novos já usam o valor.';
    });
  }

  Future<void> _delete(String id) async {
    final result = await _api.deleteThresholds(id);
    if (!mounted) return;
    setState(() => result.isSuccess ? _history!.removeWhere((h) => h.id == id) : _note = result.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final history = _history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        PerfSegmented<String>(
          label: 'Modalidade',
          options: [for (final s in EnduranceFormat.sports) (s, EnduranceFormat.sportName(s))],
          value: _sport,
          onChanged: _select,
        ),
        if (history == null) const Skeleton() else ..._body(context, c, history),
      ],
    );
  }

  List<Widget> _body(BuildContext context, AppColors c, List<EnduranceThresholds> history) {
    final label = ZoneText.label(_sport), unit = ZoneText.unit(_sport);
    final mine = history.where((h) => h.sport == _sport).toList()..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
    final current = ([...mine.where((h) => !h.effectiveFrom.isAfter(_today))]
          ..sort((a, b) {
            final d = b.effectiveFrom.compareTo(a.effectiveFrom);
            return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
          }))
        .firstOrNull;
    final reference = current == null ? null : ZoneText.reference(_sport, current);
    final muted = TextStyle(color: c.textMuted, fontSize: 14);
    final css = _sport == 'swim' ? ZoneText.css(_t400.text, _t200.text) : null;

    return [
      EndCard(
        head: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  PerfEyebrow('$label vigente'),
                  if (reference != null)
                    Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        bigValue(context, (value: ZoneText.threshold(_sport, reference), unit: unit), size: 36),
                        if (current!.thresholdHeartRate case final lthr?)
                          Text.rich(TextSpan(children: [
                            const TextSpan(text: 'FC limiar '),
                            TextSpan(text: '$lthr', style: mono(context, size: 14, color: c.textMuted)),
                            TextSpan(text: ' bpm', style: mono(context, size: 10, color: c.textFaint)),
                          ]), style: muted),
                      ],
                    )
                  else
                    Text('Sem limiar', style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            if (_canEdit)
              AppButton.primary(
                label: 'Novo limiar',
                icon: const AppIcon('plus', size: 20),
                onPressed: () => setState(() => _form = !_form),
              ),
          ],
        ),
        children: [
          if (_form) _formFields(context, label),
          if (_note != null) endNote(context, _note!),
          if (current != null) ...[
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Desde '),
              TextSpan(text: fmtDate(current.effectiveFrom), style: mono(context, size: 14, color: c.textMuted)),
            ]), style: muted),
            _zonesTable(context, c, current, label),
          ] else
            Text('Cadastre o $label para o app calcular as zonas, os alvos do relógio e a carga dos treinos.', style: muted),
        ],
      ),
      EndCard(
        head: cardHead(context, 'Histórico'),
        children: [
          if (mine.isEmpty) Text('Nenhum registro.', style: TextStyle(color: c.textFaint, fontSize: 14)),
          for (final h in mine)
            Row(
              spacing: 12,
              children: [
                Text(fmtDate(h.effectiveFrom), style: mono(context, size: 14)),
                Expanded(
                  child: Text(
                    switch (ZoneText.reference(_sport, h)) { final r? => '${ZoneText.threshold(_sport, r)} $unit', _ => '—' },
                    style: mono(context, size: 14, weight: FontWeight.w700),
                  ),
                ),
                if (_canEdit) EndIconButton(icon: 'trash', label: 'Apagar limiar', onTap: () => _delete(h.id)),
              ],
            ),
        ],
      ),
      if (_sport == 'swim')
        EndCard(
          head: cardHead(context, 'Calculadora de CSS', eyebrow: 'Natação'),
          children: [
            Row(
              spacing: AppSpace.x1,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: AppTextField(label: 'Tempo dos 400 m', controller: _t400, hint: '6:52', monoText: true, onChanged: (_) => setState(() {}))),
                Expanded(child: AppTextField(label: 'Tempo dos 200 m', controller: _t200, hint: '3:08', monoText: true, onChanged: (_) => setState(() {}))),
              ],
            ),
            if (css != null) ...[
              bigValue(context, (value: EnduranceFormat.clock(css), unit: '/100 m'), size: 36),
              if (_canEdit)
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppButton(
                    label: 'Usar como CSS',
                    onPressed: () => setState(() {
                      _value.text = EnduranceFormat.clock(css);
                      _form = true;
                    }),
                  ),
                ),
            ] else
              Text('CSS = 200 m ÷ (tempo dos 400 m − tempo dos 200 m).', style: TextStyle(color: c.textFaint, fontSize: 14)),
          ],
        ),
    ];
  }

  Widget _formFields(BuildContext context, String label) {
    final unitHint = _sport == 'ride' ? 'W' : _sport == 'swim' ? 'mm:ss por 100 m' : 'mm:ss por km';
    final placeholder = _sport == 'ride' ? '250' : _sport == 'swim' ? '1:52' : '4:20';
    Widget two(Widget a, Widget b) =>
        Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: AppSpace.x1, children: [Expanded(child: a), Expanded(child: b)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        AppTextField(label: '$label ($unitHint)', controller: _value, hint: placeholder, monoText: true, keyboardType: TextInputType.datetime),
        two(AppTextField(label: 'FC de limiar (bpm)', controller: _lthr, numeric: true),
            AppTextField(label: 'FC máxima (bpm)', controller: _maxHr, numeric: true)),
        two(
          AppTextField(label: 'FC de repouso (bpm)', controller: _restHr, numeric: true),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              const FieldLabel('Vale a partir de'),
              DateButton(label: 'Vale a partir de', value: _date, onChanged: (d) => setState(() => _date = d)),
            ],
          ),
        ),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            AppButton(label: 'Cancelar', onPressed: () => setState(() => _form = false)),
            AppButton.primary(label: 'Salvar limiar', onPressed: _busy ? null : _save),
          ],
        ),
      ],
    );
  }

  Widget _zonesTable(BuildContext context, AppColors c, EnduranceThresholds t, String label) {
    final head = TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600);
    Widget cell(Widget child, {bool right = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
          child: Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: child),
        );
    return Table(
      columnWidths: const {0: FlexColumnWidth(), 1: IntrinsicColumnWidth(), 2: IntrinsicColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: c.border)),
      children: [
        TableRow(children: [
          cell(Text('Zona', style: head)),
          cell(Text(_sport == 'ride' ? 'Potência' : 'Ritmo', style: head), right: true),
          cell(Padding(padding: const EdgeInsets.only(left: 12), child: Text('% $label', style: head)), right: true),
        ]),
        for (var z = 1; z <= 5; z++)
          TableRow(children: [
            cell(Row(spacing: 6, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: zoneColor(context, z), shape: BoxShape.circle)),
              Text('Z$z', style: mono(context, size: 13)),
              Flexible(child: Text(EnduranceFormat.zoneNames[z - 1], style: TextStyle(color: c.text, fontSize: 13), overflow: TextOverflow.ellipsis)),
            ])),
            cell(Padding(
              padding: const EdgeInsets.only(left: AppSpace.x1),
              child: Text(ZoneText.range(_sport, t, z), style: mono(context, size: 13)),
            ), right: true),
            cell(Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(ZoneText.percent(_sport, t, z), style: mono(context, size: 13, color: c.textMuted)),
            ), right: true),
          ]),
      ],
    );
  }
}
