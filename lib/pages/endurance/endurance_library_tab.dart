import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../endurance/endurance_format.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/endurance/endurance_parts.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import 'endurance_ui.dart';

/// `EnduranceLibraryTab.razor`: biblioteca de treinos de endurance do personal (os do admin
/// aparecem como globais), na aba Endurance de "Biblioteca de treinos".
class EnduranceLibraryTab extends StatefulWidget {
  const EnduranceLibraryTab({super.key});

  @override
  State<EnduranceLibraryTab> createState() => _EnduranceLibraryTabState();
}

class _EnduranceLibraryTabState extends State<EnduranceLibraryTab> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  List<EnduranceTemplateSummary>? _items;
  String? _sport, _search, _note;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _api.listTemplates(_sport, _search);
    if (!mounted) return;
    setState(() {
      _note = result.isSuccess ? null : result.error;
      _items = result.isSuccess ? result.value!.items : const [];
    });
  }

  Future<void> _duplicate(String id) async {
    final result = await _api.duplicateTemplate(id);
    if (!mounted) return;
    await _load();
    if (mounted) setState(() => _note = result.isSuccess ? 'Treino duplicado.' : result.error);
  }

  Future<void> _archive(String id) async {
    final result = await _api.archiveTemplate(id);
    if (!mounted) return;
    await _load();
    if (mounted) setState(() => _note = result.isSuccess ? 'Treino arquivado.' : result.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        AppTextField(
          hint: 'Buscar treino',
          keyboardType: TextInputType.text,
          suffix: AppIcon('search', size: 20, color: c.textMuted),
          onChanged: (v) {
            _search = v;
            _load();
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.primary(
            label: 'Novo treino',
            icon: const AppIcon('plus', size: 20),
            onPressed: () => context.go('/endurance/biblioteca/novo'),
          ),
        ),
        SportChips(sport: _sport, onChanged: (s) {
          setState(() => _sport = s);
          _load();
        }),
        if (_note != null) endNote(context, _note!),
        if (items == null)
          const Skeleton()
        else if (items.isEmpty)
          EndCard(children: [Text('Nenhum treino. Monte o primeiro em "Novo treino".', style: TextStyle(color: c.textMuted))])
        else
          for (final t in items) _TemplateCard(t: t, onDuplicate: () => _duplicate(t.id), onArchive: () => _archive(t.id)),
      ],
    );
  }
}

/// `.end-lit`: card do treino (abre o editor) com duplicar e arquivar.
class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.t, required this.onDuplicate, required this.onArchive});

  final EnduranceTemplateSummary t;
  final VoidCallback onDuplicate, onArchive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: () => context.go('/endurance/biblioteca/${t.id}'),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.x2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.x1,
                  children: [
                    DefaultTextStyle.merge(
                      style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w700),
                      child: sportTitle(context, t.sport, t.name,
                          after: t.isGlobal ? const EndBadge(child: Text('Clutch')) : null),
                    ),
                    metaRow(context, [
                      TextSpan(text: EnduranceFormat.text(EnduranceFormat.duration(t.estimatedDurationSeconds))),
                      if (t.estimatedDistanceMeters > 0)
                        TextSpan(text: EnduranceFormat.text(EnduranceFormat.distance(t.estimatedDistanceMeters.toDouble()))),
                      loadSpan(context, t.estimatedLoad, 12),
                    ]),
                    EnduranceProfile(bars: t.profile, height: 20),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.x1),
            child: Column(children: [
              EndIconButton(icon: 'copy', label: 'Duplicar', onTap: onDuplicate),
              if (!t.isGlobal) EndIconButton(icon: 'trash', label: 'Arquivar', onTap: onArchive),
            ]),
          ),
        ],
      ),
    );
  }
}
