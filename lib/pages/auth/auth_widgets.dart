import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';

/// `.auth-card`: painel com o `h1`, o subtítulo apagado e o formulário.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.title, this.subtitle, required this.children});

  final String title;
  final Widget? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x3),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: TextStyle(fontSize: 25.6, fontWeight: FontWeight.w800, color: c.text)),
          ),
          const SizedBox(height: 4),
          if (subtitle != null) ...[
            DefaultTextStyle.merge(style: TextStyle(color: c.textMuted, fontSize: 14.4), child: subtitle!),
            const SizedBox(height: AppSpace.x3),
          ],
          ...children,
        ],
      ),
    );
  }
}

/// `.auth-card .form-group`: 16 abaixo de cada campo.
class FormGroup extends StatelessWidget {
  const FormGroup({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: AppSpace.x2), child: child);
}

/// Trecho de texto com link sublinhado (`<a>` / `.auth-linkbutton`), para usar em [Text.rich].
TextSpan linkSpan(BuildContext context, String text, VoidCallback? onTap) {
  final c = context.colors;
  final color = onTap == null ? c.textMuted : c.text;
  return TextSpan(
    text: text,
    style: TextStyle(color: color, decoration: TextDecoration.underline, decorationColor: color),
    recognizer: onTap == null ? null : (TapGestureRecognizer()..onTap = onTap),
  );
}

/// `.auth-switch`: linha centralizada e apagada no pé do card ("Não tem conta? Criar conta").
/// A linha inteira tem 48 dp de alto para o link ser fácil de acertar (Fitts).
class AuthSwitch extends StatelessWidget {
  const AuthSwitch(this.spans, {super.key});

  final List<InlineSpan> spans;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          child: Center(
            child: Text.rich(
              TextSpan(children: spans),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.textMuted, fontSize: 14.4, height: 1.6),
            ),
          ),
        ),
      );
}

/// Botão de mostrar/esconder a senha (`.password-visibility-toggle`): olho na cor do texto.
class PasswordToggle extends StatelessWidget {
  const PasswordToggle({super.key, required this.visible, required this.onPressed});

  final bool visible;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: visible,
        label: visible ? 'Esconder senha' : 'Mostrar senha',
        excludeSemantics: true,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: SizedBox(
            width: kMinTouch,
            height: kMinTouch,
            child: Center(child: AssetIcon(visible ? 'eye-closed' : 'eye', size: 24, color: context.colors.text)),
          ),
        ),
      );
}

/// Regras do `DataAnnotations` usadas nos formulários de entrada.
abstract final class Rules {
  /// `[EmailAddress]` do .NET: um único `@`, nem no começo nem no fim. Vazio passa
  /// (quem barra vazio é o `[Required]`).
  static bool isEmail(String s) {
    if (s.isEmpty) return true;
    final at = s.indexOf('@');
    return at > 0 && at == s.lastIndexOf('@') && at < s.length - 1;
  }

  static String? email(String s) => s.trim().isEmpty
      ? 'Informe o e-mail.'
      : !isEmail(s)
          ? 'E-mail inválido.'
          : null;
}
