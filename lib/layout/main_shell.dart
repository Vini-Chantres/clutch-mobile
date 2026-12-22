import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'dart:async';

import 'student_nav.dart';
import '../api/api_client.dart';
import '../api/billing_api.dart';
import '../api/endurance_api.dart';
import '../api/links_api.dart';
import '../auth/auth_state.dart';
import '../endurance/phone_health.dart';
import '../pages/train/active_workout_bar.dart';
import '../widgets/confirmation.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import '../widgets/brand_mark.dart';
import 'nav_menu.dart';
import 'notification_bell.dart';
import 'pending_counts.dart';
import 'terms_gate.dart';

/// `MainLayout` no celular (≤ 640 px no APP): faixa de 56 com o lockup à esquerda e o
/// botão do menu à direita; o menu abre como painel logo abaixo da faixa e fecha ao
/// escolher um item. O conteúdo rola por baixo.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.location, String? href, this.navigatorKey, required this.child})
      : href = href ?? location;

  /// Só o caminho, para o menu e as regras; [href] leva a query junto, para o voltar.
  final String location;
  final String href;

  /// Navegador das telas (o do `ShellRoute`): o voltar deixa a tela de cima decidir primeiro.
  final GlobalKey<NavigatorState>? navigatorKey;
  final Widget child;

  @override
  State<MainShell> createState() => _MainShellState();
}

/// Sobe um nível: volta à tela anterior quando ela é a de destino; senão troca o endereço atual, para
/// o voltar do celular não cair de novo na tela fechada. Também troca a query no mesmo nível.
void goBackTo(BuildContext context, String href) {
  final shell = context.findAncestorStateOfType<_MainShellState>();
  shell == null ? context.go(href) : shell._backTo(href);
}

class _MainShellState extends State<MainShell> {
  bool _menuOpen = false;

  // Voltar do Android. O app troca de tela com `context.go`, que não empilha nada, e o voltar
  // fechava o app em qualquer tela. O histórico fica aqui: voltar leva à tela anterior, sem
  // histórico vai ao início, e só no início o app fecha.
  final _history = <String>[];
  String? _returningTo;
  StreamSubscription<(String, String)>? _billing;

  /// Telas que o profissional sem plano ainda alcança: as de cobrança e o perfil.
  static const _openWithoutPlan = ['planos', 'assinatura', 'perfil', 'login'];

  @override
  void initState() {
    super.initState();
    _billing = context.read<BillingGate>().paymentRequired.listen(_onPaymentRequired);
    _pending.addListener(_onPending);
    _loadCounters();
    _ensureProfessionalHasPlan();
    _readPhoneHealth();
  }

  /// Treinos do Health Connect / Apple Saúde ao abrir o app (só se a pessoa ligou a leitura).
  /// Quem tem Garmin conectado não lê o Garmin pelo celular: ele já chega direto, com o FIT.
  Future<void> _readPhoneHealth() async {
    final api = EnduranceApi(context.read<ApiClient>());
    final phone = PhoneHealthSync(api);
    try {
      if (!await phone.isEnabled()) return;
      final connections = await api.listDeviceConnections(null);
      final garmin = (connections.value ?? const []).any((x) => x.provider == 'garmin' && x.status == 'active');
      await phone.autoSync(skipGarmin: garmin);
    } catch (_) {/* sem permissão ou sem rede: tenta de novo na próxima abertura */}
  }

  /// `EnsureProfessionalHasPlanAsync`: profissional sem plano vai para os planos logo ao entrar.
  Future<void> _ensureProfessionalHasPlan() async {
    final role = context.read<AuthState>().currentUser?.role;
    if (role != Roles.personal && role != Roles.nutritionist) return;
    final status = await BillingApi(context.read<ApiClient>()).getSubscription();
    if (mounted && status.isSuccess && !status.value!.hasAccess) _goToPlansUnlessOpen();
  }

  void _onPending() {
    if (mounted) setState(() {});
  }

  bool _showMyPersonal = false;

  /// Badges de solicitações e consultas: as telas acertam o número depois de cada ação.
  final _pending = PendingCounts();

  NavCounters get _counters => NavCounters(
      pendingRequests: _pending.requests, pendingAppointments: _pending.appointments, showMyPersonal: _showMyPersonal);

  /// `NavMenu.OnInitializedAsync`: "Meu personal" do nutricionista e os contadores de
  /// solicitações e consultas. Falha aqui só deixa o contador em zero.
  Future<void> _loadCounters() async {
    final api = context.read<ApiClient>();
    final role = context.read<AuthState>().currentUser?.role;
    var showMyPersonal = false;

    // O aluno vê Personal e Nutricionista sempre: só o nutricionista depende do vínculo.
    if (role == Roles.nutritionist) {
      showMyPersonal = await LinksApi(api).nutritionistHasPersonal();
    }
    // Admin não participa de solicitação; agenda é só de aluno e personal.
    if (role == Roles.student || role == Roles.personal || role == Roles.nutritionist) {
      final result = await api.call('GET', 'api/solicitacoes/pendentes', parse: (d) => d as int);
      if (result.isSuccess && mounted) _pending.requests = result.value ?? 0;
    }
    if (role == Roles.student || role == Roles.personal) {
      final result = await api.call('GET', 'api/agenda/pendentes', parse: (d) => (d as List).length);
      if (result.isSuccess && mounted) _pending.appointments = result.value ?? 0;
    }
    if (!mounted) return;
    setState(() => _showMyPersonal = showMyPersonal);
  }

  @override
  void dispose() {
    _billing?.cancel();
    _pending.dispose();
    super.dispose();
  }

  /// 402 da API (`MainLayout.OnPaymentRequired`): sem assinatura vai aos planos; limite do
  /// plano pergunta se quer ver os planos.
  Future<void> _onPaymentRequired((String, String) event) async {
    final (code, message) = event;
    if (!mounted) return;
    if (code == BillingGate.subscriptionRequired) {
      _goToPlansUnlessOpen();
      return;
    }
    // O título já diz "Limite do plano"; a mensagem da API começa com o mesmo prefixo.
    const prefix = 'Limite do plano: ';
    var detail = message.startsWith(prefix) ? message.substring(prefix.length) : message;
    if (detail.isNotEmpty) detail = detail[0].toUpperCase() + detail.substring(1);
    if (code == BillingGate.planLimit &&
        await askConfirmation(context,
            title: 'Limite do plano', message: detail, confirmLabel: 'Ver planos', cancelLabel: 'Manter como está') &&
        mounted) {
      context.go('/planos');
    }
  }

  void _goToPlansUnlessOpen() {
    final path = widget.location.startsWith('/') ? widget.location.substring(1) : widget.location;
    if (!_openWithoutPlan.any(path.startsWith)) context.go('/planos');
  }

  @override
  void didUpdateWidget(MainShell old) {
    super.didUpdateWidget(old);
    // Navegou (inclusive pelo voltar do sistema): o menu fecha, como o clique no APP.
    if (old.location != widget.location && _menuOpen) _menuOpen = false;
    if (old.href == widget.href) return;
    if (_returningTo == widget.href) {
      _returningTo = null;
    } else {
      _returningTo = null;
      KeepScroll.forget(widget.href);
      if (_history.isEmpty || _history.last != old.href) _history.add(old.href);
      // ponytail: 50 telas bastam para o voltar; as mais antigas saem.
      if (_history.length > 50) _history.removeAt(0);
    }
  }

  void _backTo(String href) {
    if (href == widget.href) return;
    if (_history.lastOrNull == href) _history.removeLast();
    _returningTo = href;
    context.go(href);
  }

  Future<bool> _onBack() async {
    // Diálogo ou gaveta por cima: o navegador fecha ela, como antes.
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (_menuOpen) {
      setState(() => _menuOpen = false);
      return true;
    }
    // A tela pode segurar a saída (envio em andamento, mudança sem salvar): ela decide primeiro.
    final screen = widget.navigatorKey?.currentState;
    if (screen != null && await screen.maybePop()) return true;
    if (!mounted) return true;
    while (_history.isNotEmpty) {
      final previous = _history.removeLast();
      if (previous == widget.href) continue;
      _returningTo = previous;
      context.go(previous);
      return true;
    }
    if (widget.location == '/inicio') return false;
    _returningTo = '/inicio';
    context.go('/inicio');
    return true;
  }

  void _go(String href) {
    setState(() => _menuOpen = false);
    context.go(href);
  }

  /// Com treino em andamento, pergunta antes (Finalizar e sair / Descartar e sair).
  Future<void> _logout() async {
    setState(() => _menuOpen = false);
    if (!await resolveWorkoutBeforeLogout(context) || !mounted) return;
    final auth = context.read<AuthState>();
    await auth.logout();
    if (mounted && !auth.isAuthenticated) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final auth = context.watch<AuthState>();
    final top = MediaQuery.paddingOf(context).top;

    // As telas da agenda e das solicitações acertam os badges por aqui.
    return ChangeNotifierProvider.value(
      value: _pending,
      child: BackButtonListener(
      onBackButtonPressed: _onBack,
      child: PopScope(
      // Voltar com o menu aberto fecha o menu primeiro (Jakob: o voltar desfaz o último gesto).
      canPop: !_menuOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _menuOpen) setState(() => _menuOpen = false);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        // O portão dos Termos cobre a tela inteira, faixa e menu incluídos.
        body: auth.currentUser?.needsTermsAcceptance == true ? const TermsGate() : Column(
          children: [
            Container(
              color: c.topbarBg,
              padding: EdgeInsets.only(top: top),
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    const SizedBox(width: AppSpace.x2),
                    // Menu à esquerda (pedido de 11/12/2026); o sino fica sozinho à direita.
                    _MenuToggler(open: _menuOpen, onTap: () => setState(() => _menuOpen = !_menuOpen)),
                    const SizedBox(width: AppSpace.x1),
                    // O símbolo é o botão de abrir/fechar, como no APP; a palavra vai para o início.
                    _BrandToggle(open: _menuOpen, onTap: () => setState(() => _menuOpen = !_menuOpen)),
                    const SizedBox(width: AppSpace.x1),
                    Semantics(
                      link: true,
                      label: 'CLUTCH, início',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => _go('/inicio'),
                        child: Text('CLUTCH',
                            style: TextStyle(
                                color: c.sidebarText, fontSize: 17.6, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                      ),
                    ),
                    const Spacer(),
                    if (auth.isAuthenticated) const NotificationBell(),
                    const SizedBox(width: AppSpace.x2),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: widget.child),
                  // Treino em andamento: presa embaixo, some sozinha em /treinar.
                  Positioned(left: 0, right: 0, bottom: 0, child: ActiveWorkoutBar(location: widget.location)),
                  // Painel do menu por cima do conteúdo, preso à faixa.
                  AnimatedSwitcher(
                    duration: AppMotion.of(context, AppMotion.quick),
                    switchInCurve: AppMotion.standard,
                    transitionBuilder: (child, a) => SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: child),
                    child: _menuOpen
                        ? Container(
                            key: const ValueKey('menu'),
                            color: c.sidebarBg,
                            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height - 56 - top),
                            child: NavMenuPanel(
                              location: widget.location,
                              role: auth.currentUser?.role,
                              counters: _counters,
                              onNavigate: _go,
                              onLogout: _logout,
                            ),
                          )
                        : const SizedBox.shrink(key: ValueKey('closed')),
                  ),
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

class _BrandToggle extends StatelessWidget {
  const _BrandToggle({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        expanded: open,
        label: open ? 'Esconder menu' : 'Mostrar menu',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: const SizedBox(width: kMinTouch, height: kMinTouch, child: Center(child: BrandMark(size: 28))),
        ),
      );
}

/// `.navbar-toggler`: 56×40 com linha de 1 px e as três barras em areia.
class _MenuToggler extends StatelessWidget {
  const _MenuToggler({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      expanded: open,
      label: 'Menu de navegação',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: kMinTouch,
          child: Center(
            child: Container(
              width: 56,
              height: 40,
              decoration: BoxDecoration(
                color: c.topbarBg,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: CustomPaint(painter: _BarsPainter(c.brandLine)),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // SVG do APP: viewBox 30, linhas em y 7/15/23 de x 4 a 26, desenhado em 28 px.
    const s = 28 / 30;
    final dx = (size.width - 28) / 2, dy = (size.height - 28) / 2;
    final p = Paint()
      ..color = color
      ..strokeWidth = 2 * s
      ..strokeCap = StrokeCap.round;
    for (final y in [7.0, 15.0, 23.0]) {
      canvas.drawLine(Offset(dx + 4 * s, dy + y * s), Offset(dx + 26 * s, dy + y * s), p);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.color != color;
}
