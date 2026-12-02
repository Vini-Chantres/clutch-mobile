import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_api.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import 'auth_widgets.dart';

/// `ForgotPassword.razor`: pede o link de redefinição. O e-mail pode chegar preenchido.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, this.email});

  final String? email;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  late final _email = TextEditingController(text: widget.email?.trim() ?? '');
  bool _busy = false, _error = false;
  String? _message, _emailError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _emailError = Rules.email(_email.text));
    if (_emailError != null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await context.read<AuthApi>().forgotPassword(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = !result.isSuccess;
      _message = result.isSuccess ? result.value : result.error;
    });
  }

  @override
  Widget build(BuildContext context) => AuthCard(
        title: 'Redefinir senha',
        subtitle: const Text('Enviaremos um link temporário para o e-mail cadastrado.'),
        children: [
          FormGroup(
            child: AppTextField(
              label: 'E-mail',
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _send(),
              error: _emailError,
            ),
          ),
          if (_message != null) ...[
            AlertBox(_message!, kind: _error ? AlertKind.error : AlertKind.info),
            const SizedBox(height: AppSpace.x2),
          ],
          AppButton.primary(label: _busy ? 'Enviando...' : 'Enviar link', expand: true, onPressed: _busy ? null : _send),
          AuthSwitch([linkSpan(context, 'Voltar para entrar', () => context.go('/login'))]),
        ],
      );
}

/// `ResetPassword.razor`: nova senha a partir do token do e-mail.
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, this.token});

  final String? token;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error, _passwordError, _confirmationError;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    setState(() {
      _passwordError = _password.text.trim().isEmpty
          ? 'Informe a nova senha.'
          : _password.text.length < 8
              ? 'A senha deve ter ao menos 8 caracteres.'
              : null;
      _confirmationError = _confirmation.text.trim().isEmpty ? 'Confirme a nova senha.' : null;
    });
    if (_passwordError != null || _confirmationError != null) return;
    if (_password.text != _confirmation.text) {
      setState(() => _error = 'A confirmação de senha não confere.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await context.read<AuthApi>().resetPassword(widget.token!, _password.text, _confirmation.text);
    if (!mounted) return;
    if (result.isSuccess) {
      context.go('/login');
      return;
    }
    setState(() {
      _busy = false;
      _error = result.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasToken = widget.token?.trim().isNotEmpty == true;
    return AuthCard(
      title: 'Criar nova senha',
      subtitle: Text.rich(TextSpan(children: [
        const TextSpan(text: 'Escolha uma senha com pelo menos '),
        TextSpan(text: '8', style: mono(context, size: 14.4, color: c.textMuted)),
        const TextSpan(text: ' caracteres.'),
      ])),
      children: [
        if (!hasToken)
          const AlertBox('O link de redefinição é inválido.')
        else ...[
          FormGroup(
            child: AppTextField(
              label: 'Nova senha',
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              error: _passwordError,
            ),
          ),
          FormGroup(
            child: AppTextField(
              label: 'Confirmar nova senha',
              controller: _confirmation,
              enabled: !_busy,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _reset(),
              error: _confirmationError,
            ),
          ),
          if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
          AppButton.primary(
              label: _busy ? 'Salvando...' : 'Salvar nova senha', expand: true, onPressed: _busy ? null : _reset),
        ],
        AuthSwitch([linkSpan(context, 'Voltar para entrar', () => context.go('/login'))]),
      ],
    );
  }
}
