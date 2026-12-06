import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import 'auth_widgets.dart';

/// `VerifyEmail.razor`: código de 8 dígitos; reenviar com espera de 60 s. O link do
/// e-mail traz o código em `#code=` e confirma sem digitar.
class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({super.key, required this.email, this.sent = false, this.code});

  final String email;
  final bool sent;

  /// Código vindo do link (`#code=`).
  final String? code;

  static const resendCooldownSeconds = 60;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  final _code = TextEditingController();
  bool _submitting = false, _resending = false;
  int _resendSeconds = 0;
  Timer? _timer;
  String? _error, _info, _codeError;

  @override
  void initState() {
    super.initState();
    if (widget.sent) _startCooldown();
    if (widget.code?.isNotEmpty == true) {
      _code.text = widget.code!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _submit());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text;
    setState(() => _codeError = code.trim().isEmpty
        ? 'Informe o código.'
        : !RegExp(r'^\d{8}$').hasMatch(code)
            ? 'O código deve ter 8 dígitos.'
            : null);
    if (_codeError != null) return;

    setState(() {
      _submitting = true;
      _error = null;
      _info = null;
    });
    final result = await context.read<AuthApi>().verifyEmail(widget.email, code);
    if (!mounted) return;
    if (result.isSuccess) {
      await context.read<AuthState>().setSession(result.value!);
      if (mounted) context.go('/inicio');
      return;
    }
    setState(() {
      _error = result.error;
      _submitting = false;
    });
  }

  Future<void> _resend() async {
    if (_resending || _resendSeconds > 0) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    final result = await context.read<AuthApi>().resendCode(widget.email);
    if (!mounted) return;
    setState(() {
      _info = result.isSuccess ? 'Código reenviado. Verifique seu e-mail.' : result.error;
      _resending = false;
    });
    if (result.isSuccess) _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    final availableAt = DateTime.now().add(const Duration(seconds: VerifyEmailPage.resendCooldownSeconds));
    setState(() => _resendSeconds = VerifyEmailPage.resendCooldownSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = (availableAt.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      setState(() => _resendSeconds = left < 0 ? 0 : left);
      if (_resendSeconds == 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final canResend = !_resending && _resendSeconds == 0;
    final InlineSpan resend = _resending
        ? linkSpan(context, 'Reenviando...', null)
        : _resendSeconds > 0
            ? TextSpan(children: [
                const TextSpan(text: 'Reenviar em '),
                TextSpan(text: '$_resendSeconds', style: mono(context, size: 14.4, color: c.textMuted)),
                // Unidade a 40% do corpo do número (regra 3).
                TextSpan(text: 's', style: mono(context, size: 14.4 * .4, color: c.textMuted).copyWith(letterSpacing: .04 * 14.4 * .4)),
              ])
            : linkSpan(context, 'Reenviar código', canResend ? _resend : null);

    return AuthCard(
      title: 'Verifique seu e-mail',
      subtitle: Text.rich(TextSpan(children: [
        const TextSpan(text: 'Enviamos um código de 8 dígitos para '),
        TextSpan(text: widget.email, style: const TextStyle(fontWeight: FontWeight.w700)),
        const TextSpan(text: '. Informe-o abaixo.'),
      ])),
      children: [
        FormGroup(
          child: AppTextField(
            label: 'Código',
            controller: _code,
            enabled: !_submitting,
            numeric: true,
            maxLength: 8,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _submit(),
            error: _codeError,
          ),
        ),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x2)],
        AppButton.primary(
            label: _submitting ? 'Verificando...' : 'Verificar', expand: true, onPressed: _submitting ? null : _submit),
        AuthSwitch([const TextSpan(text: 'Não recebeu? '), resend]),
        // O cadastro não diz se o e-mail já tinha conta (não revela quem usa o CLUTCH). Nesse
        // caso nenhum código sai: o titular recebe o link de troca de senha.
        if (widget.sent)
          AuthSwitch([
            const TextSpan(text: 'Já tem conta com este e-mail? Mandamos um link para trocar a senha. '),
            linkSpan(context, 'Entrar', () => context.go('/login')),
            const TextSpan(text: ' · '),
            linkSpan(
                context,
                'Trocar a senha',
                () => context.push(
                    Uri(path: '/esqueci-minha-senha', queryParameters: {'email': widget.email}).toString())),
          ]),
      ],
    );
  }
}
