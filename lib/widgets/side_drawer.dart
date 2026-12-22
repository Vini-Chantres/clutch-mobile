import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../layout/student_nav.dart';
import '../theme/motion.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';

/// `SideDrawer` (`.perf-drawer`): gaveta pela direita, tela cheia no celular, com
/// rótulo opcional, título, subtítulo, fechar e conteúdo rolando. Toque fora ou o voltar
/// do sistema fecham (Jakob). É o único lugar com sombra (regra 4). [expandable] põe, ao lado do
/// fechar, o botão que leva a gaveta à tela inteira e de volta (2026-12-15). [keepScroll] guarda a
/// rolagem do endereço aberto (a ficha do aluno).
Future<T?> showSideDrawer<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? eyebrow,
  bool expandable = false,
  bool keepScroll = false,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: const Color(0x990F0C0B), // rgba(15,12,11,.6) do .perf-scrim, nos dois temas
    transitionDuration: AppMotion.of(context, AppMotion.drawer),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: _Drawer(
          title: title,
          subtitle: subtitle,
          eyebrow: eyebrow,
          expandable: expandable,
          keepScroll: keepScroll,
          child: Builder(builder: builder)),
    ),
    transitionBuilder: (context, animation, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: animation, curve: AppMotion.drawerCurve)),
      child: child,
    ),
  );
}

class _Drawer extends StatefulWidget {
  const _Drawer({required this.title, this.subtitle, this.eyebrow, this.expandable = false, this.keepScroll = false, required this.child});

  final String title;
  final String? subtitle, eyebrow;
  final bool expandable, keepScroll;
  final Widget child;

  @override
  State<_Drawer> createState() => _DrawerState();
}

class _DrawerState extends State<_Drawer> {
  bool _expanded = false;

  // Um botão da gaveta que troca de página (`context.go`) muda a tela por baixo dela. No site a
  // gaveta faz parte da página e some junto; aqui ela fecha quando o caminho muda.
  GoRouter? _router;
  String? _path;

  String? get _currentPath => _router?.routerDelegate.currentConfiguration.uri.path;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_router != null) return;
    _router = GoRouter.maybeOf(context);
    _path = _currentPath;
    _router?.routerDelegate.addListener(_onRoute);
  }

  void _onRoute() {
    if (!mounted || _currentPath == _path) return;
    _router!.routerDelegate.removeListener(_onRoute);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRoute);
    super.dispose();
  }

  Widget _body(ScrollController? scroll) => SingleChildScrollView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, 28),
        child: widget.child,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = widget.title, subtitle = widget.subtitle, eyebrow = widget.eyebrow;
    final width = MediaQuery.sizeOf(context).width;
    return Material(
      color: c.surface,
      elevation: 0,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.drawer),
        curve: AppMotion.drawerCurve,
        width: _expanded || width < 560 ? width : 560,
        // A cor de fundo pinta por cima da sombra: sem ela, a sombra borrada escurece o próprio painel.
        decoration: BoxDecoration(
          color: c.surface,
          boxShadow: const [BoxShadow(color: Color(0x73000000), offset: Offset(-20, 0), blurRadius: 60)],
        ),
        child: SafeArea(
          left: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(AppSpace.x2, 20, AppSpace.x2, 14),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (eyebrow != null)
                            Text(eyebrow.toUpperCase(),
                                style: TextStyle(
                                    color: c.textFaint, fontSize: 11, letterSpacing: .9, fontWeight: FontWeight.w500)),
                          Semantics(
                            header: true,
                            child: Text(title,
                                style: TextStyle(
                                    color: c.text, fontSize: 19, fontWeight: FontWeight.w800, height: 1.25)),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 13)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (widget.expandable) ...[
                      _HeadButton(
                        label: _expanded ? 'Voltar ao tamanho da gaveta' : 'Expandir para a tela inteira',
                        toggled: _expanded,
                        onTap: () => setState(() => _expanded = !_expanded),
                        child: AppIcon(_expanded ? 'collapse' : 'expand', size: 20, color: c.sand),
                      ),
                      const SizedBox(width: AppSpace.x1),
                    ],
                    _HeadButton(
                      label: 'Fechar',
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Text('×', style: TextStyle(color: c.sand, fontSize: 18)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: widget.keepScroll ? KeepScroll(builder: (_, scroll) => _body(scroll)) : _body(null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.perf-x`: fechar e, na gaveta expansível, o expandir/recolher.
class _HeadButton extends StatelessWidget {
  const _HeadButton({required this.label, required this.onTap, required this.child, this.toggled});

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      toggled: toggled,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: kMinTouch,
          height: kMinTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: ExcludeSemantics(child: child),
        ),
      ),
    );
  }
}
