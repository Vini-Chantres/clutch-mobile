import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/api_result.dart';
import '../api/notifications_api.dart';
import '../app/format.dart';
import '../auth/local_navigation.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/buttons.dart';
import '../widgets/feedback.dart';
import '../widgets/surfaces.dart';
import 'system_pages.dart';

/// `Notifications.razor` (`/notificacoes`).
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late final _api = NotificationsApi(context.read<ApiClient>());
  NotificationSummary? _summary;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _api.list();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _summary = result.value;
    });
    if (result.isSuccess) context.read<NotificationState>().set(result.value!.unreadCount);
  }

  Future<void> _run(Future<ApiResult<bool>> Function() action) async {
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.isSuccess) {
      await _load();
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _open(UserNotification item) async {
    if (item.readAt == null) await _api.markRead(item.id);
    if (!mounted) return;
    final state = context.read<NotificationState>();
    state.set(state.unreadCount - (item.readAt == null ? 1 : 0));
    context.go(localDestination(item.link));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final summary = _summary;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Notificações'),
        const SizedBox(height: AppSpace.x1),
        Text('Atualizações importantes sobre sua conta e seus vínculos.', style: TextStyle(color: c.textMuted)),
        if (summary != null && summary.unreadCount > 0) ...[
          const SizedBox(height: AppSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Marcar todas como lidas', onPressed: _busy ? null : () => _run(_api.markAllRead)),
          ),
        ],
        const SizedBox(height: AppSpace.x2),
        if (_error != null)
          AlertBox(_error!)
        else if (_loading)
          const Skeleton(lines: 4)
        else if (summary == null || summary.items.isEmpty)
          const AppCard(
            outlined: true,
            child: EmptyState(iconName: 'bell', description: 'Você ainda não possui notificações.'),
          )
        else
          for (final item in summary.items) ...[
            _NotificationItem(
              item: item,
              busy: _busy,
              onOpen: () => _open(item),
              onMarkRead: () => _run(() => _api.markRead(item.id)),
            ),
            const SizedBox(height: AppSpace.x1),
          ],
      ],
    );
  }
}

/// `.notification-item`: bloco sólido; não lida ganha o elevado. No celular as ações
/// descem para baixo do texto (`flex-direction: column` abaixo de 640 px).
class _NotificationItem extends StatelessWidget {
  const _NotificationItem({required this.item, required this.busy, required this.onOpen, required this.onMarkRead});

  final UserNotification item;
  final bool busy;
  final VoidCallback onOpen, onMarkRead;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final unread = item.readAt == null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: AppSpace.x2),
      decoration: BoxDecoration(
        color: unread ? c.surface2 : c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(item.title, style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpace.x1),
          Text(item.message, style: TextStyle(color: c.text)),
          const SizedBox(height: AppSpace.x1),
          Text(fmtDateTime(item.createdAt), style: mono(context, size: 14, color: c.textMuted)),
          if (item.link != null || unread) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (item.link != null) AppButton(label: 'Abrir', onPressed: busy ? null : onOpen),
                if (unread) ChipButton(onPressed: busy ? null : onMarkRead, child: const Text('Marcar como lida')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
