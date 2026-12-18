import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/former_clients_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';

/// `FormerClientsDrawer.razor` (2026-12-15): quem perdeu ou desfez o vínculo, para o
/// profissional ver quantos estão saindo e conseguir falar com eles depois.
Future<void> showFormerClients(BuildContext context, {bool nutritionist = false}) => showSideDrawer<void>(
      context,
      title: nutritionist ? 'Ex-pacientes' : 'Ex-alunos',
      subtitle: 'Vínculos encerrados que não voltaram.',
      builder: (_) => FormerClientsList(nutritionist: nutritionist),
    );

class FormerClientsList extends StatefulWidget {
  const FormerClientsList({super.key, this.nutritionist = false});

  final bool nutritionist;

  @override
  State<FormerClientsList> createState() => _FormerClientsListState();
}

class _FormerClientsListState extends State<FormerClientsList> {
  List<FormerClient>? _items;
  String? _error;
  final _sent = <String>{};
  String? _busy;
  String? _reactivateError;

  Future<void> _reactivate(FormerClient item) async {
    setState(() {
      _busy = item.id;
      _reactivateError = null;
    });
    final result = await FormerClientsApi(context.read<ApiClient>()).reactivate(item.id, nutritionist: widget.nutritionist);
    if (!mounted) return;
    setState(() {
      _busy = null;
      result.isSuccess ? _sent.add(item.id) : _reactivateError = result.error;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await FormerClientsApi(context.read<ApiClient>()).list(nutritionist: widget.nutritionist);
    if (!mounted) return;
    setState(() => result.isSuccess ? _items = result.value : _error = result.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _items;
    if (_error != null) return AlertBox(_error!);
    if (items == null) return const Skeleton(lines: 4);
    if (items.isEmpty) {
      return EmptyState(
          compact: true,
          iconName: 'group',
          description: widget.nutritionist ? 'Nenhum paciente saiu até agora.' : 'Nenhum aluno saiu até agora.');
    }
    final cutoff = DateTime.now().subtract(const Duration(days: 90));
    final last90 = items.where((i) => !i.endedAt.isBefore(cutoff)).length;
    final muted = TextStyle(color: c.textMuted);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_reactivateError != null) ...[AlertBox(_reactivateError!), const SizedBox(height: AppSpace.x2)],
      Text.rich(TextSpan(style: muted, children: [
        TextSpan(text: '${items.length}', style: mono(context, color: c.textMuted)),
        const TextSpan(text: ' no total · '),
        TextSpan(text: '$last90', style: mono(context, color: c.textMuted)),
        const TextSpan(text: ' nos últimos 90 dias'),
      ])),
      const SizedBox(height: AppSpace.x2),
      for (final item in items)
        Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text.rich(TextSpan(style: muted, children: [
              TextSpan(text: fmtShortDate(item.linkedSince), style: mono(context, color: c.textMuted)),
              const TextSpan(text: ' – '),
              TextSpan(text: fmtShortDate(item.endedAt), style: mono(context, color: c.textMuted)),
              TextSpan(
                  text: ' · ${item.endedByClient ? (widget.nutritionist ? 'o paciente encerrou' : 'o aluno encerrou') : 'você encerrou'}'),
            ])),
            const SizedBox(height: AppSpace.x1),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (_sent.contains(item.id))
                Semantics(
                  liveRegion: true,
                  child: Text('Convite enviado', style: TextStyle(color: c.successText, fontWeight: FontWeight.w600)),
                )
              else
                Semantics(
                  label: 'Reativar ${item.name}: enviar convite pelo app e por e-mail',
                  excludeSemantics: true,
                  button: true,
                  child: AppButton.primary(
                    label: _busy == item.id ? 'Enviando…' : 'Reativar',
                    onPressed: _busy != null ? null : () => _reactivate(item),
                  ),
                ),
              if (item.whatsapp case final phone? when phone.isNotEmpty)
                AppButton(
                    label: 'WhatsApp',
                    onPressed: () =>
                        launchUrl(Uri.parse('https://wa.me/$phone'), mode: LaunchMode.externalApplication)),
              AppButton(label: 'E-mail', onPressed: () => launchUrl(Uri(scheme: 'mailto', path: item.email))),
            ]),
          ]),
        ),
    ]);
  }
}
