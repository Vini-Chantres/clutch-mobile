import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/brand_mark.dart';

/// `AuthLayout`: fundo de ferro sólido, lockup vertical da marca (símbolo, CLUTCH, régua
/// e lema), o formulário e o rodapé com os documentos e a versão.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});

  final Widget child;

  /// Mesma versão do pubspec (`version:`), mostrada como no APP.
  static const version = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final small = TextStyle(color: c.sidebarText, fontSize: 12);
    return Scaffold(
      backgroundColor: c.topbarBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.x3),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 384),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Lockup(),
                  const SizedBox(height: AppSpace.x3),
                  child,
                  const SizedBox(height: AppSpace.x3),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _FooterLink('Termos de Uso', onTap: () => context.push('/termos')),
                      Text(' · ', style: small),
                      _FooterLink('Privacidade', onTap: () => context.push('/privacidade')),
                      Text(' · Versão ', style: small),
                      Text(version, style: mono(context, size: 12, color: c.sidebarText)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Lockup extends StatelessWidget {
  const _Lockup();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      children: [
        const BrandMark(size: 56),
        const SizedBox(height: 12),
        Text('CLUTCH',
            style: TextStyle(
                color: c.sidebarText, fontSize: 40, height: 1, fontWeight: FontWeight.w800, letterSpacing: -1.8)),
        Container(width: 48, height: 1, margin: const EdgeInsets.symmetric(vertical: 14), color: c.sand),
        Text('SOB PRESSÃO, OS MELHORES APARECEM.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppFonts.mono, color: c.sidebarText, fontSize: 10, letterSpacing: .8)),
      ],
    );
  }
}

class _FooterLink extends StatelessWidget {
  const _FooterLink(this.text, {required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        link: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // Link pequeno como a versão, com área de toque cheia (Fitts).
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            child: Center(
              widthFactor: 1,
              child: Text(text,
                  style: TextStyle(
                      color: context.colors.sidebarText,
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                      decorationColor: context.colors.sidebarText)),
            ),
          ),
        ),
      );
}
