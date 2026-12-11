import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../api/notifications_api.dart';
import '../app/format.dart';
import '../auth/local_navigation.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';

/// `NotificationBell.razor`: sino na faixa do topo (no celular o APP o fixa à esquerda do
/// menu) com o número de não lidas; o toque abre a lista das não lidas por cima do conteúdo.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  late final _api = NotificationsApi(context.read<ApiClient>());
  NotificationSummary? _summary;
  bool _loading = true, _busy = false;
  String? _error;

  /// Reconstrói o painel aberto quando a lista muda.
  final _version = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _version.dispose();
    super.dispose();
  }

  void _changed(VoidCallback f) {
    if (!mounted) return;
    setState(f);
    _version.value++;
  }

  Future<void> _load() async {
    if (_busy) return;
    _changed(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.list();
    _changed(() {
      _loading = false;
      if (result.isSuccess) {
        _summary = result.value;
      } else {
        _error = result.error;
      }
    });
    if (mounted && result.isSuccess) context.read<NotificationState>().set(result.value!.unreadCount);
  }

  Future<void> _openItem(BuildContext popup, UserNotification item) async {
    _changed(() => _busy = true);
    final result = await _api.markRead(item.id);
    _changed(() => _busy = false);
    if (!result.isSuccess) {
      _changed(() => _error = result.error);
      return;
    }
    final s = _summary!;
    final unread = (s.unreadCount - 1) < 0 ? 0 : s.unreadCount - 1;
    _changed(() => _summary = NotificationSummary(s.items.where((x) => x.id != item.id).toList(), unread));
    if (!mounted) return;
    context.read<NotificationState>().set(unread);
    if (popup.mounted) Navigator.of(popup).pop();
    final link = item.link;
    if (link != null && link.trim().isNotEmpty && mounted) context.go(localDestination(link));
  }

  Future<void> _show() async {
    _load();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar notificações',
      barrierColor: Colors.transparent,
      transitionDuration: AppMotion.of(context, AppMotion.quick),
      transitionBuilder: (context, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: AppMotion.standard),
        child: child,
      ),
      pageBuilder: (popup, _, _) => ValueListenableBuilder(
        valueListenable: _version,
        builder: (popup, _, _) => _Popover(
          loading: _loading,
          error: _error,
          busy: _busy,
          items: _summary?.items.where((x) => x.readAt == null).toList() ?? const [],
          onAll: () {
            Navigator.of(popup).pop();
            context.go('/notificacoes');
          },
          onOpen: (item) => _openItem(popup, item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = context.watch<NotificationState>().unreadCount;
    final badge = count > 99 ? '99+' : '$count';
    return Semantics(
      button: true,
      label: count == 0
          ? 'Abrir notificações'
          : 'Abrir notificações, ${count == 1 ? '1 notificação não lida' : '$count notificações não lidas'}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _show,
        child: SizedBox(
          width: kMinTouch,
          height: kMinTouch,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Igual ao botão do menu (pedido de 11/12/2026): sem bloco de fundo, linha de
                // 1 px e o símbolo em areia.
                Container(
                  width: 44,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.topbarBg,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: AppIcon('bell', size: 24, color: c.brandLine),
                ),
                if (count > 0)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.accent,
                        border: Border.all(color: c.border),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(badge,
                          textAlign: TextAlign.center,
                          style: mono(context, size: 11, color: c.onAccent).copyWith(height: 16 / 11)),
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

/// `.notification-popover` no celular: painel abaixo da faixa, 16 de margem dos lados.
class _Popover extends StatelessWidget {
  const _Popover({
    required this.loading,
    required this.error,
    required this.busy,
    required this.items,
    required this.onAll,
    required this.onOpen,
  });

  final bool loading, busy;
  final String? error;
  final List<UserNotification> items;
  final VoidCallback onAll;
  final ValueChanged<UserNotification> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top + 56 + AppSpace.x1;
    Widget message(String text, {bool isError = false}) => Padding(
          padding: const EdgeInsets.all(AppSpace.x2),
          child: Semantics(
            liveRegion: isError,
            child: Text(text, style: TextStyle(color: isError ? c.dangerText : c.textMuted)),
          ),
        );

    return Stack(
      children: [
        Positioned(
          top: top,
          left: AppSpace.x2,
          right: AppSpace.x2,
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            label: 'Notificações não lidas',
            child: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: size.height - top - AppSpace.x2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x1, AppSpace.x1, AppSpace.x1),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text('Notificações',
                                  style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w800)),
                            ),
                          ),
                          TextButton(
                            onPressed: onAll,
                            style: TextButton.styleFrom(
                              foregroundColor: c.text,
                              minimumSize: const Size(kMinTouch, kMinTouch),
                            ),
                            child: const Text('Ver todas', style: TextStyle(decoration: TextDecoration.underline)),
                          ),
                        ],
                      ),
                    ),
                    if (loading && items.isEmpty)
                      message('Carregando...')
                    else if (error != null)
                      message(error!, isError: true)
                    else if (items.isEmpty)
                      message('Nenhuma notificação não lida.')
                    else
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          children: [
                            for (final item in items)
                              InkWell(
                                onTap: busy ? null : () => onOpen(item),
                                hoverColor: c.surface2,
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpace.x2),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.title, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                                      const SizedBox(height: AppSpace.x1),
                                      Text(item.message, style: TextStyle(color: c.textMuted)),
                                      const SizedBox(height: AppSpace.x1),
                                      Text(fmtDateTime(item.createdAt), style: mono(context, size: 12, color: c.textMuted)),
                                    ],
                                  ),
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
        ),
      ],
    );
  }
}
