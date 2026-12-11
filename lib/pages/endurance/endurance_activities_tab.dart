import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_models.dart' hide EnduranceActivityPage;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import 'endurance_ui.dart';

/// Seletor do arquivo `.fit`: injetável para os testes. Nulo = cancelado.
typedef FitPicker = Future<({String name, int size, Future<List<int>> Function() read})?> Function();

Future<({String name, int size, Future<List<int>> Function() read})?> _pickFit() async {
  final file = await FilePicker.pickFile(type: FileType.any);
  if (file == null) return null;
  return (name: file.name, size: await file.length() ?? 0, read: () async => await file.xFile.readAsBytes());
}

/// `EnduranceActivitiesTab.razor`: atividades realizadas, mais recentes primeiro, com
/// importação de FIT.
class EnduranceActivitiesTab extends StatefulWidget {
  const EnduranceActivitiesTab({super.key, this.ownerId, this.pickFit, this.allowUpload = true});

  final String? ownerId;

  /// Falso no Histórico: lá é consulta, a importação fica na aba Atividades do Endurance.
  final bool allowUpload;
  final FitPicker? pickFit;

  @override
  State<EnduranceActivitiesTab> createState() => _EnduranceActivitiesTabState();
}

class _EnduranceActivitiesTabState extends State<EnduranceActivitiesTab> {
  static const _maxBytes = 25 * 1024 * 1024;
  late final _api = EnduranceApi(context.read<ApiClient>());
  List<EnduranceActivitySummary>? _items;
  String? _sport, _next, _note;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _items = null;
        _next = null;
      });
    }
    final result = await _api.listActivities(widget.ownerId, _sport, reset ? null : _next);
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _note = result.error;
        _items ??= const [];
        return;
      }
      _items = reset ? result.value!.items : [...?_items, ...result.value!.items];
      _next = result.value!.nextCursor;
    });
  }

  Future<void> _upload() async {
    final file = await (widget.pickFit ?? _pickFit)();
    if (file == null || !mounted) return;
    if (file.size > _maxBytes) {
      setState(() => _note = 'O arquivo FIT deve ter até 25 MB.');
      return;
    }
    setState(() {
      _uploading = true;
      _note = null;
    });
    final bytes = await file.read();
    final result = await _api.uploadActivity(widget.ownerId, file.name, Uint8List.fromList(bytes));
    if (!mounted) return;
    setState(() => _uploading = false);
    if (!result.isSuccess) {
      setState(() => _note = result.error);
      return;
    }
    context.go('/endurance/atividades/${result.value!.activityId}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        SportChips(sport: _sport, onChanged: (s) {
          _sport = s;
          _load(reset: true);
        }),
        if (widget.allowUpload)
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              label: _uploading ? 'Importando…' : 'Importar FIT',
              icon: const AppIcon('upload', size: 20),
              onPressed: _uploading ? null : _upload,
            ),
          ),
        if (_note != null) endNote(context, _note!),
        if (items == null)
          const Skeleton()
        else if (items.isEmpty && !widget.allowUpload)
          EndCard(children: [Text('Nenhum treino de endurance feito ainda.', style: TextStyle(color: c.textMuted, fontSize: 14))])
        else if (items.isEmpty)
          EndCard(children: [
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Nenhuma atividade ainda. Importe o arquivo '),
                TextSpan(text: '.fit', style: mono(context, size: 14, color: c.textMuted)),
                const TextSpan(text: ' que o relógio grava (no Garmin, pasta '),
                TextSpan(text: 'GARMIN/Activity', style: mono(context, size: 14, color: c.textMuted)),
                const TextSpan(text: ').'),
              ]),
              style: TextStyle(color: c.textMuted, fontSize: 14),
            ),
          ])
        else ...[
          EndCard(
            bodyPadding: EdgeInsets.zero,
            children: [
              Column(children: [
                for (final (i, a) in items.indexed) activityRow(context, a, first: i == 0),
              ]),
            ],
          ),
          if (_next != null) Align(alignment: Alignment.centerLeft, child: AppButton(label: 'Carregar mais', onPressed: () => _load(reset: false))),
        ],
      ],
    );
  }
}

/// `.end-li` de uma atividade: data, nome, tempo · distância · ritmo, carga e cumprimento.
Widget activityRow(BuildContext context, EnduranceActivitySummary a, {bool first = false}) {
  final c = context.colors;
  final load = a.load;
  return EndListRow(
    first: first,
    date: a.localDate,
    onTap: () => context.go('/endurance/atividades/${a.id}'),
    title: sportTitle(context, a.sport, a.name),
    meta: metaRow(context, [
      TextSpan(text: EnduranceFormat.text(EnduranceFormat.duration(a.movingSeconds))),
      TextSpan(text: EnduranceFormat.text(EnduranceFormat.distance(a.distanceMeters))),
      TextSpan(text: EnduranceFormat.text(EnduranceFormat.pace(a.sport, a.avgSpeed))),
    ]),
    trailing: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 4,
      children: [
        if (load != null) Text.rich(loadSpan(context, load, 14), style: mono(context, size: 14, weight: FontWeight.w700, color: c.text)),
        if (a.durationCompliance != null) complianceBadge(context, a.durationCompliance) else const EndBadge(child: Text('Sem planejado')),
      ],
    ),
  );
}
