import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/auth_api.dart';
import '../../auth/auth_state.dart';
import '../../auth/local_navigation.dart';
import '../../auth/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import 'auth_widgets.dart';

/// `Login.razor`: e-mail e senha; para o admin, o segundo passo com o código do app
/// autenticador. O login social não aparece (indisponível no app nativo, como no MAUI).
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.returnUrl, this.conta});

  final String? returnUrl;
  final String? conta;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _submitting = false, _showPassword = false, _needsVerification = false;
  String? _error, _emailError, _passwordError, _codeError;
  LoginResponse? _challenge;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _destination => localDestination(widget.returnUrl);

  Future<void> _submit() async {
    setState(() {
      _emailError = Rules.email(_email.text);
      _passwordError = _password.text.trim().isEmpty ? 'Informe a senha.' : null;
    });
    if (_emailError != null || _passwordError != null) return;

    setState(() {
      _submitting = true;
      _error = null;
      _needsVerification = false;
    });
    final result = await context.read<AuthApi>().login(_email.text, _password.text);
    if (!mounted) return;

    if (result.isSuccess && result.value!.challenge != null) {
      setState(() {
        _challenge = result.value;
        _code.clear();
        _submitting = false;
      });
      return;
    }
    if (result.isSuccess && result.value!.session != null) {
      await context.read<AuthState>().setSession(result.value!.session!);
      if (mounted) context.go(_destination);
      return;
    }
    setState(() {
      _error = result.error ?? 'Resposta inesperada do servidor.';
      // A API sinaliza conta não verificada com esta frase; oferece ir ao código.
      _needsVerification = _error!.contains('Confirme seu e-mail');
      _submitting = false;
    });
  }

  Future<void> _submitCode() async {
    final code = _code.text.trim();
    setState(() => _codeError = code.isEmpty
        ? 'Informe o código.'
        : !RegExp(r'^[0-9]{6}$').hasMatch(code)
            ? 'O código tem 6 dígitos.'
            : null);
    if (_codeError != null) return;

    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await context.read<AuthApi>().completeTwoFactor(_challenge!.challenge!, code);
    if (!mounted) return;
    if (result.isSuccess) {
      await context.read<AuthState>().setSession(result.value!);
      if (mounted) context.go(_destination);
      return;
    }
    setState(() {
      _error = result.error;
      _submitting = false;
    });
  }

  void _backToPassword() => setState(() {
        _challenge = null;
        _error = null;
        _password.clear();
      });

  @override
  Widget build(BuildContext context) => _challenge == null ? _passwordStep(context) : _codeStep(context);

  Widget _passwordStep(BuildContext context) {
    return AutofillGroup(
      child: AuthCard(
        title: 'Entrar',
        subtitle: const Text('Acesse sua conta para gerenciar treinos.'),
        children: [
          if (widget.conta == 'excluida') ...[
            const AlertBox('Sua conta e seus dados foram excluídos.', kind: AlertKind.info),
            const SizedBox(height: AppSpace.x2),
          ],
          FormGroup(
            child: AppTextField(
              label: 'E-mail',
              controller: _email,
              enabled: !_submitting,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              error: _emailError,
            ),
          ),
          FormGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: 'Senha',
                  controller: _password,
                  enabled: !_submitting,
                  obscureText: !_showPassword,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  autofillHints: const [AutofillHints.password],
                  suffix: PasswordToggle(
                    visible: _showPassword,
                    onPressed: _submitting ? null : () => setState(() => _showPassword = !_showPassword),
                  ),
                  error: _passwordError,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: kMinTouch),
                    child: Center(
                      widthFactor: 1,
                      child: Text.rich(linkSpan(context, 'Esqueci minha senha', () => context.push('/esqueci-minha-senha')),
                          style: const TextStyle(fontSize: 14.4)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            _ErrorWithLink(
              message: _error!,
              linkText: _needsVerification ? 'Verificar e-mail agora' : null,
              onLink: () => context.push(Uri(path: '/verify-email', queryParameters: {'email': _email.text}).toString()),
            ),
            const SizedBox(height: AppSpace.x2),
          ],
          AppButton.primary(label: _submitting ? 'Entrando...' : 'Entrar', expand: true, onPressed: _submitting ? null : _submit),
          AuthSwitch([
            const TextSpan(text: 'Não tem conta? '),
            linkSpan(context, 'Criar conta', () => context.push('/register')),
          ]),
        ],
      ),
    );
  }

  Widget _codeStep(BuildContext context) {
    final ch = _challenge!;
    final c = context.colors;
    return AuthCard(
      title: 'Código de acesso',
      subtitle: Text(ch.secret != null
          ? 'A conta de admin usa um app autenticador (Google Authenticator, Microsoft Authenticator, '
              '1Password...). Cadastre o CLUTCH nele e digite o código que aparecer.'
          : 'Digite o código de 6 dígitos do seu app autenticador.'),
      children: [
        if (ch.secret != null) ...[
          if (ch.otpAuthUri != null)
            FormGroup(
              child: AppButton(
                label: 'Abrir no app autenticador',
                expand: true,
                onPressed: () => launchUrl(Uri.parse(ch.otpAuthUri!), mode: LaunchMode.externalApplication),
              ),
            ),
          FormGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Ou digite esta chave no app'),
                const SizedBox(height: 6),
                // `.two-factor-secret`: bloco elevado, em grupos de 4 (mais fácil de copiar à mão).
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: SelectableText(_grouped(ch.secret!), style: mono(context, size: 16).copyWith(letterSpacing: 1.3)),
                ),
              ],
            ),
          ),
        ],
        FormGroup(
          child: AppTextField(
            label: 'Código',
            controller: _code,
            enabled: !_submitting,
            numeric: true,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _submitCode(),
            error: _codeError,
          ),
        ),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        AppButton.primary(
            label: _submitting ? 'Confirmando...' : 'Confirmar', expand: true, onPressed: _submitting ? null : _submitCode),
        AuthSwitch([linkSpan(context, 'Voltar para a senha', _backToPassword)]),
      ],
    );
  }

  static String _grouped(String s) =>
      [for (var i = 0; i < s.length; i += 4) s.substring(i, i + 4 > s.length ? s.length : i + 4)].join(' ');
}

/// `.auth-error` com o link "Verificar e-mail agora" embaixo da mensagem, como no APP.
class _ErrorWithLink extends StatelessWidget {
  const _ErrorWithLink({required this.message, this.linkText, required this.onLink});

  final String message;
  final String? linkText;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    if (linkText == null) return AlertBox(message);
    final color = context.colors.dangerText;
    return AlertBox.rich(TextSpan(children: [
      TextSpan(text: '$message\n'),
      TextSpan(
        text: linkText,
        style: TextStyle(decoration: TextDecoration.underline, decorationColor: color, height: 1.6),
        recognizer: TapGestureRecognizer()..onTap = onLink,
      ),
    ]));
  }
}
