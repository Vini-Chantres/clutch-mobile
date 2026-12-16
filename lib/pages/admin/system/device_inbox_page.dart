import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/endurance_api.dart';
import '../../../app/format.dart';
import '../../../endurance/endurance_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/finance/finance_ui.dart';
import '../../../widgets/pager.dart';
import '../../../widgets/surfaces.dart';
import '../../system_pages.dart';

/// `DeviceInbox.razor` (`/admin/relogios`): webhooks dos relógios. Tabela vira cartão no celular.
class DeviceInboxAdminPage extends StatefulWidget {
  const DeviceInboxAdminPage({super.key});

  static const pageSize = 30;
  static const filters = [('failed', 'Falhou'), ('pending', 'Na fila'), ('ignored', 'Ignorados'), ('', 'Todos')];

  /// Só estes podem ser reprocessados (o APP esconde o botão nos demais).
  static bool canRetry(String status) => status == 'failed' || status == 'ignored' || status == 'done';

  @override
  State<DeviceInboxAdminPage> createState() => _DeviceInboxPageState();
}

class _DeviceInboxPageState extends State<DeviceInboxAdminPage> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  ({List<DeviceInboxEvent> items, int total})? _page;
  String _status = 'failed';
  int _pageNumber = 1;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _api.listDeviceInbox(_status, _pageNumber);
    if (!mounted) return;
    setState(() {
      _error = result.isSuccess ? null : result.error;
      final v = result.value;
      _page = (items: v?.items ?? const [], total: v?.total ?? 0);
    });
  }

  void _filter(String status) {
    setState(() {
      _status = status;
      _pageNumber = 1;
    });
    _load();
  }

  void _go(int page) {
    setState(() => _pageNumber = page);
    _load();
  }

  Future<void> _retry(String id) async {
    setState(() => _busy = true);
    final result = await _api.retryDeviceInboxEvent(id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final page = _page;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Eventos dos relógios'),
        const SizedBox(height: AppSpace.x1),
        Text(
          'Webhooks recebidos (Garmin...). Falhou = esgotou as tentativas ou o erro não melhora repetindo. '
          'O conteúdo é cifrado e não aparece aqui.',
          style: TextStyle(color: c.textMuted),
        ),
        const SizedBox(height: AppSpace.x2),
        Wrap(spacing: AppSpace.x1, children: [
          for (final (value, label) in DeviceInboxAdminPage.filters)
            ChipButton(selected: _status == value, onPressed: () => _filter(value), child: Text(label)),
        ]),
        if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        const SizedBox(height: AppSpace.x2),
        if (page == null)
          const Skeleton(lines: 4)
        else if (page.items.isEmpty)
          const EmptyState(compact: true, iconName: 'activity', description: 'Nenhum evento com este filtro.')
        else ...[
          finColumn([
            for (final e in page.items) _EventCard(event: e, busy: _busy, onRetry: () => _retry(e.id)),
          ], gap: AppSpace.x1),
          const SizedBox(height: AppSpace.x2),
          Pager(page: _pageNumber, pageSize: DeviceInboxAdminPage.pageSize, total: page.total, onPage: _go),
        ],
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, required this.busy, required this.onRetry});
  final DeviceInboxEvent event;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('${event.provider} · ${event.eventType}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
            ),
            FinPill(event.status, outlined: true),
          ]),
          const SizedBox(height: 4),
          Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: c.textMuted), children: [
            const TextSpan(text: 'Recebido '),
            TextSpan(text: fmtDayMonthTime(event.receivedAt), style: mono(context, size: 13)),
            const TextSpan(text: ' · tentativas '),
            TextSpan(text: '${event.attempts}', style: mono(context, size: 13, color: c.text)),
          ])),
          if (event.lastError != null) ...[
            const SizedBox(height: 4),
            Text(event.lastError!, style: TextStyle(fontSize: 12.5, color: c.dangerText)),
          ],
          if (DeviceInboxAdminPage.canRetry(event.status)) ...[
            const SizedBox(height: AppSpace.x1),
            AppButton(label: 'Reprocessar', onPressed: busy ? null : onRetry),
          ],
        ],
      ),
    );
  }
}
