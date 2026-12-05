import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_api.dart';
import '../../auth/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/birth_data_fields.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import 'auth_widgets.dart';

/// `Register.razor`: conta de aluno, personal ou nutricionista, ou de aluno pelo convite
/// (`?invite=`). O cadastro externo (Google/Microsoft) não existe no app nativo.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.invite});

  final String? invite;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _whatsapp = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'student';
  DateTime? _birth;
  String? _sex;
  bool _accepted = false, _submitting = false, _loadingInvitation = false;
  String? _error;
  Map<String, String?> _fieldErrors = const {};
  InvitationDetails? _invitation;

  static const _roles = [('student', 'Aluno'), ('personal', 'Personal trainer'), ('nutritionist', 'Nutricionista')];

  @override
  void initState() {
    super.initState();
    if (widget.invite?.trim().isNotEmpty == true) _resolveInvitation();
  }

  Future<void> _resolveInvitation() async {
    setState(() => _loadingInvitation = true);
    final resolved = await context.read<AuthApi>().resolveInvitation(widget.invite!);
    if (!mounted) return;
    setState(() {
      _loadingInvitation = false;
      if (!resolved.isSuccess) {
        _error = resolved.error;
        return;
      }
      _invitation = resolved.value;
      _email.text = _invitation!.email ?? '';
      _role = 'student';
    });
  }

  @override
  void dispose() {
    for (final c in [_username, _email, _whatsapp, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _hasFixedInvitationEmail => _invitation?.email?.trim().isNotEmpty == true;
  bool get _needsBirthData => _role == 'student';

  /// Mesmas regras do `RegisterForm` do APP, na mesma ordem de mensagem.
  Map<String, String?> _validate() {
    final name = _username.text;
    final password = _password.text;
    return {
      'username': name.trim().isEmpty
          ? 'Informe seu nome.'
          : name.length < 3
              ? 'Mínimo de 3 caracteres.'
              : name.length > 100
                  ? 'Máximo de 100 caracteres.'
                  : null,
      'email': Rules.email(_email.text),
      // Valida sobre os dígitos: aceita "(11) 98888-7777", "11988887777" ou "+55 11 98888-7777";
      // quem normaliza é a API. 10 = fixo com DDD; 13 = 55 + DDD + celular de 9.
      'whatsapp': _whatsapp.text.trim().isEmpty
          ? 'Informe seu WhatsApp.'
          : !RegExp(r'^\D*(\d\D*){10,13}$').hasMatch(_whatsapp.text)
              ? 'WhatsApp inválido. Use DDD + número.'
              : null,
      'password': password.trim().isEmpty
          ? 'Informe a senha.'
          : password.length < 8
              ? 'A senha deve ter ao menos 8 caracteres.'
              : password.length > 128
                  ? 'Máximo de 128 caracteres.'
                  : null,
      'confirm': _confirm.text.trim().isEmpty
          ? 'Confirme a senha.'
          : _confirm.text != password
              ? 'As senhas não coincidem.'
              : null,
      // Mesma frase da API (RegisterRequestValidator): sem aceite, não há conta.
      'terms': _accepted ? null : 'Aceite os Termos de Uso e a Política de Privacidade para criar a conta.',
    };
  }

  Future<void> _submit() async {
    final errors = _validate();
    setState(() => _fieldErrors = errors);
    if (errors.values.any((e) => e != null)) return;

    final now = DateTime.now();
    setState(() => _error = _needsBirthData
        ? BirthDataFields.validate(_birth, _sex, DateTime(now.year, now.month, now.day))
        : null);
    if (_error != null) return;

    setState(() => _submitting = true);
    final result = await context.read<AuthApi>().register(
          email: _email.text,
          username: _username.text,
          password: _password.text,
          role: _role,
          whatsapp: _whatsapp.text,
          invitationToken: widget.invite,
          acceptedTerms: _accepted,
          dateOfBirth: _needsBirthData ? _birth : null,
          biologicalSex: _needsBirthData ? _sex : null,
        );
    if (!mounted) return;
    if (result.isSuccess) {
      // A conta nasce não verificada: segue para o código, ainda sem sessão.
      context.go(Uri(path: '/verify-email', queryParameters: {'email': result.value!, 'sent': 'true'}).toString());
      return;
    }
    setState(() {
      _error = result.error;
      _submitting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AutofillGroup(
      child: AuthCard(
        title: 'Criar conta',
        subtitle: const Text('Crie sua conta e comece a usar o CLUTCH.'),
        children: [
          if (_invitation != null) ...[
            AlertBox.rich(
              TextSpan(children: [
                TextSpan(text: _invitation!.inviterName, style: const TextStyle(fontWeight: FontWeight.w700)),
                const TextSpan(text: ' convidou você como aluno. Conclua o cadastro e confirme o e-mail para aceitar o vínculo.'),
              ]),
              kind: AlertKind.info,
            ),
            const SizedBox(height: AppSpace.x2),
          ],
          if (_loadingInvitation)
            Text('Validando convite...', style: TextStyle(color: c.textMuted, fontSize: 14.4))
          else ..._form(context),
          AuthSwitch([
            const TextSpan(text: 'Já tem conta? '),
            linkSpan(context, 'Entrar', () => context.go('/login')),
          ]),
        ],
      ),
    );
  }

  List<Widget> _form(BuildContext context) => [
        FormGroup(
          child: AppSelect<String>(
            label: 'Tipo de conta',
            value: _role,
            options: _roles,
            onChanged: _submitting || _invitation != null ? null : (v) => setState(() => _role = v),
          ),
        ),
        FormGroup(
          child: AppTextField(
            label: 'Seu nome',
            controller: _username,
            enabled: !_submitting,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            error: _fieldErrors['username'],
          ),
        ),
        if (_needsBirthData)
          FormGroup(
            child: BirthDataFields(
              dateOfBirth: _birth,
              onDateChanged: (d) => setState(() => _birth = d),
              sex: _sex,
              onSexChanged: (s) => setState(() => _sex = s),
              disabled: _submitting,
            ),
          ),
        FormGroup(
          child: AppTextField(
            label: 'E-mail',
            controller: _email,
            enabled: !_submitting && !_hasFixedInvitationEmail,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            error: _fieldErrors['email'],
          ),
        ),
        FormGroup(
          child: AppTextField(
            label: 'WhatsApp',
            controller: _whatsapp,
            enabled: !_submitting,
            monoText: true,
            hint: '(11) 98888-7777',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            error: _fieldErrors['whatsapp'],
          ),
        ),
        FormGroup(
          child: AppTextField(
            label: 'Senha',
            controller: _password,
            enabled: !_submitting,
            obscureText: true,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            error: _fieldErrors['password'],
          ),
        ),
        FormGroup(
          child: AppTextField(
            label: 'Confirmar senha',
            controller: _confirm,
            enabled: !_submitting,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            error: _fieldErrors['confirm'],
          ),
        ),
        FormGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConsentBox(
                value: _accepted,
                onChanged: _submitting ? null : (v) => setState(() => _accepted = v),
              ),
              if (_fieldErrors['terms'] != null) FieldError(_fieldErrors['terms']!),
            ],
          ),
        ),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        AppButton.primary(
            label: _submitting ? 'Criando...' : 'Criar conta', expand: true, onPressed: _submitting ? null : _submit),
      ];
}

/// `.sa-consent`: caixa de aceite dos Termos e da Política, com os links para os textos.
/// Usada no cadastro e no portão dos Termos.
class ConsentBox extends StatelessWidget {
  const ConsentBox({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      checked: value,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: value,
                  onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
                  activeColor: c.accent,
                  checkColor: c.onAccent,
                  side: BorderSide(color: c.textMuted),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: AppSpace.x1),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Li e aceito os '),
                    linkSpan(context, 'Termos de Uso', () => context.push('/termos')),
                    const TextSpan(text: ' e a '),
                    linkSpan(context, 'Política de Privacidade', () => context.push('/privacidade')),
                    const TextSpan(text: ', inclusive o tratamento dos meus dados de saúde para o acompanhamento.'),
                  ]),
                  style: TextStyle(color: c.text, fontSize: 13, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
