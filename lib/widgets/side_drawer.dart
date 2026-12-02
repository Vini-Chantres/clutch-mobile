import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/tokens.dart';

/// `SideDrawer` (`.perf-drawer`): gaveta pela direita, tela cheia no celular, com
/// rótulo opcional, título, subtítulo, fechar e conteúdo rolando. Toque fora ou o voltar
/// do sistema fecham (Jakob). É o único lugar com sombra (regra 4).
Future<T?> showSideDrawer<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? eyebrow,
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
      child: _Drawer(title: title, subtitle: subtitle, eyebrow: eyebrow, child: Builder(builder: builder)),
    ),
    transitionBuilder: (context, animation, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: animation, curve: AppMotion.drawerCurve)),
      child: child,
    ),
  );
}

class _Drawer extends StatelessWidget {
  const _Drawer({required this.title, this.subtitle, this.eyebrow, required this.child});

  final String title;
  final String? subtitle, eyebrow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    return Material(
      color: c.surface,
      elevation: 0,
      child: Container(
        width: width < 560 ? width : 560,
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Color(0x73000000), offset: Offset(-20, 0), blurRadius: 60)],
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
                            Text(eyebrow!.toUpperCase(),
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
                              child: Text(subtitle!, style: TextStyle(color: c.textMuted, fontSize: 13)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _CloseButton(onTap: () => Navigator.of(context).maybePop()),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, 28),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Fechar',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: kMinTouch,
          height: kMinTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: ExcludeSemantics(child: Text('×', style: TextStyle(color: c.sand, fontSize: 18))),
        ),
      ),
    );
  }
}
