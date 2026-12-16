import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/links_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/atendimento_picker.dart';
import '../../widgets/birth_data_fields.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../auth/auth_widgets.dart';
import 'former_clients_drawer.dart';
import 'link_widgets.dart';

/// `Patients.razor` (`/pacientes`): pacientes do nutricionista, convites e cadastro assistido.
class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});

  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  late final LinksApi _api = LinksApi(context.read<ApiClient>());
  final _invite = TextEditingController();

  List<PatientRosterItem>? _patients;
  List<CareLink> _links = const [];
  List<AssistedRegistration>? _assisted;
  InvitationDispatch? _prepared, _public;
  String? _preparedEmail, _error, _info;
  bool _busy = false;

  List<CareLink> get _pending => _links.where((l) => l.status == 'pending').toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  Future<void> _load() async {
    final (patients, links, assisted) =
        await (_api.listPatients(), _api.listNutritionistPatient(), _api.listAssistedRegistrations()).wait;
    _set(() {
      if (patients.isSuccess) {
        _patients = patients.value;
      } else {
        _error = patients.error;
      }
      if (links.isSuccess) {
        _links = links.value!;
      } else {
        _error ??= links.error;
      }
      if (assisted.isSuccess) {
        _assisted = assisted.value;
      } else {
        _error ??= assisted.error;
      }
    });
  }

  void _clearFeedback() => _set(() {
        _error = null;
        _info = null;
      });

  Future<InvitationDispatch?> _preparePublic() async {
    _clearFeedback();
    if (_public != null) return _public;
    _set(() => _busy = true);
    final r = await _api.createPublicInvitation();
    _set(() => _busy = false);
    if (!r.isSuccess) {
      _set(() => _error = r.error);
      return null;
    }
    return _public = r.value;
  }

  Future<InvitationDispatch?> _prepareInvitation() async {
    _clearFeedback();
    final email = _invite.text.trim().toLowerCase();
    if (email.isEmpty) {
      _set(() => _error = 'Informe o e-mail do paciente.');
      return null;
    }
    if (_prepared != null && _preparedEmail == email) return _prepared;
    _set(() => _busy = true);
    final r = await _api.inviteNutritionistPatient(email);
    _set(() => _busy = false);
    if (!r.isSuccess) {
      _set(() => _error = r.error);
      return null;
    }
    _prepared = r.value;
    _preparedEmail = email;
    await _load();
    return _prepared;
  }

  Future<void> _inviteByEmail() async {
    final inv = await _prepareInvitation();
    if (inv != null) _set(() => _info = inv.message);
  }

  // No app nativo não há aba para pré-abrir (o `whatsappInvite.begin` do site): o link
  // vai direto para o WhatsApp, como no MAUI.
  Future<void> _inviteByWhatsapp() async {
    final inv = await _preparePublic();
    if (inv == null) return;
    if (inv.whatsappUrl != null) {
      if (!await openExternal(inv.whatsappUrl)) _set(() => _error = 'Não foi possível abrir o WhatsApp. Tente novamente.');
      return;
    }
    _set(() => _error = 'Este paciente já possui cadastro; o convite foi enviado dentro do aplicativo.');
  }

  Future<void> _copyLink() async {
    final inv = await _preparePublic();
    if (inv == null) return;
    if (inv.registrationUrl == null) {
      _set(() => _error = 'Este paciente já possui cadastro e não precisa de link de criação de conta.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: inv.registrationUrl!));
    _set(() => _info = 'Link de convite copiado.');
  }

  Future<void> _linkAction(String id, String action, String success) async {
    _set(() {
      _busy = true;
      _error = null;
      if (action == 'end') _info = null;
    });
    final r = await _api.nutritionistPatient(id, action);
    _set(() => _busy = false);
    if (!r.isSuccess) {
      _set(() => _error = r.error);
      return;
    }
    _set(() => _info = success);
    await _load();
  }

  Future<void> _end(String id) async {
    if (await askConfirmation(context,
        title: 'Encerrar vínculo', message: 'Confirma o encerramento do vínculo com este paciente?')) {
      await _linkAction(id, 'end', 'Vínculo encerrado.');
    }
  }

  Future<void> _cancel(String id) async {
    if (await askConfirmation(context, title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite?')) {
      await _linkAction(id, 'cancel', 'Convite cancelado.');
    }
  }

  Future<void> _cancelAssisted(String id) async {
    if (!await askConfirmation(context,
        title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite de cadastro?')) {
      return;
    }
    final r = await _api.cancelAssistedInvitation(id);
    if (!r.isSuccess) {
      _set(() => _error = r.error);
      return;
    }
    _set(() => _info = 'Convite cancelado.');
    await _load();
  }

  Future<void> _resendAssisted(AssistedRegistration inv) async {
    _set(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    if (inv.studentId == null) {
      final r = await _api.inviteNutritionistPatient(inv.email);
      _set(() => _busy = false);
      if (!r.isSuccess) {
        _set(() => _error = r.error);
        return;
      }
      _prepared = r.value;
      _preparedEmail = inv.email.trim().toLowerCase();
    } else {
      final r = await _api.resendVerification(inv.email);
      _set(() => _busy = false);
      if (!r.isSuccess) {
        _set(() => _error = r.error);
        return;
      }
    }
    _set(() => _info = 'E-mail reenviado.');
    await _load();
  }

  String? _acceptedLinkFor(String patientId) =>
      _links.where((l) => l.patientId == patientId && l.status == 'accepted').firstOrNull?.id;

  Future<void> _openAssisted() async {
    final message = await showAssistedRegistration(context, _api);
    if (message == null) return;
    _set(() => _info = message);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final patients = _patients;
    return LinksPage(children: [
      ...pageHeader('Meus pacientes', _error, _info),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton(label: 'Ex-pacientes', onPressed: () => showFormerClients(context, nutritionist: true)),
        AppButton.primary(label: 'Cadastrar aluno', onPressed: _openAssisted),
      ]),
      if (_assisted?.isNotEmpty == true)
        AssistedRegistrationList(
            items: _assisted!, disabled: _busy, onResend: _resendAssisted, onCancel: _cancelAssisted),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('Pacientes vinculados'),
        const SizedBox(height: AppSpace.x1),
        if (patients == null)
          const Skeleton.cards()
        else if (patients.isEmpty)
          const AppCard(child: EmptyState(compact: true, iconName: 'group', description: 'Nenhum paciente vinculado.'))
        else
          for (final p in patients) ...[_patientCard(p), const SizedBox(height: AppSpace.x2)],
      ]),
      SectionCard(title: 'Convidar paciente', children: [
        Semantics(
          label: 'E-mail do paciente',
          child: AppTextField(
            controller: _invite,
            hint: 'E-mail do aluno ou personal',
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            onSubmitted: (_) => _inviteByEmail(),
          ),
        ),
        const SizedBox(height: AppSpace.x1),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton(label: 'Convidar por e-mail', onPressed: _busy ? null : _inviteByEmail),
          AppButton(label: _busy ? 'Preparando...' : 'Convidar por WhatsApp', onPressed: _busy ? null : _inviteByWhatsapp),
          AppButton(label: 'Copiar link para convidar', onPressed: _busy ? null : _copyLink),
        ]),
      ]),
      // Só com convite: o formulário acima fica sempre.
      if (_pending.isNotEmpty)
        SectionCard(title: 'Convites pendentes', children: [
          for (final l in _pending)
            PendingRow(
              name: l.patientName,
              received: l.awaitingMyResponse,
              busy: _busy,
              onRespond: (a) => _linkAction(l.id, a ? 'accept' : 'reject', a ? 'Convite aceito.' : 'Convite recusado.'),
              onCancel: () => _cancel(l.id),
            ),
        ]),
    ]);
  }

  Widget _patientCard(PatientRosterItem p) {
    final linkId = _acceptedLinkFor(p.patientId);
    Widget go(String label, String path) =>
        ChipButton(onPressed: () => context.go('/pacientes/${p.patientId}/$path'), child: Text(label));
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PersonHead(
            name: p.name,
            avatarUrl: p.avatarUrl,
            big: false,
            sub: MutedText(p.patientRole == 'personal' ? 'Personal' : 'Aluno')),
        const SizedBox(height: AppSpace.x1),
        Wrap(spacing: AppSpace.x1, children: [
          go('Dieta', 'dieta'),
          go('Treinos', 'treinos'),
          go('Progressão', 'evolucao/treinos'),
          go('Avaliação', 'avaliacao'),
          if (linkId != null)
            ChipButton(onPressed: _busy ? null : () => _end(linkId), child: const Text('Encerrar vínculo')),
        ]),
      ]),
    );
  }
}

/// `AssistedStudentRegistrationList`: convites e cadastros iniciados pelo profissional.
class AssistedRegistrationList extends StatelessWidget {
  const AssistedRegistrationList(
      {super.key, required this.items, required this.disabled, this.onResend, this.onCancel});

  final List<AssistedRegistration> items;
  final bool disabled;
  final void Function(AssistedRegistration)? onResend;
  final void Function(String invitationId)? onCancel;

  static String statusLabel(String status) => switch (status) {
        'accepted' => 'Ativo',
        'pending' => 'Aguardando validação',
        'cancelled' => 'Cancelado',
        'ended' => 'Vínculo encerrado',
        _ => 'Validação expirada',
      };

  @override
  Widget build(BuildContext context) => SectionCard(title: 'Convites e cadastros iniciados por você', children: [
        for (final r in items)
          LinkRow(
            lead: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              MutedText(r.email, size: 13.6),
            ]),
            actions: [
              Text(statusLabel(r.status), style: mono(context, size: 13.6, color: context.colors.textMuted)),
              if (r.status == 'pending') ...[
                if (onResend != null)
                  ChipButton(onPressed: disabled ? null : () => onResend!(r), child: const Text('Reenviar e-mail')),
                if (onCancel != null)
                  ChipButton(
                      onPressed: disabled ? null : () => onCancel!(r.invitationId), child: const Text('Cancelar convite')),
              ],
            ],
          ),
      ]);
}

/// Abre o `AssistedStudentRegistrationModal`. Devolve a mensagem da API ao criar.
/// [showAtendimento]: só o personal marca presencial/online/híbrido (PROMPT 13).
Future<String?> showAssistedRegistration(BuildContext context, LinksApi api, {bool showAtendimento = false}) =>
    showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cancelar',
      barrierColor: context.colors.bg,
      transitionDuration: AppMotion.of(context, AppMotion.base),
      pageBuilder: (_, _, _) => _AssistedModal(api, showAtendimento: showAtendimento),
      transitionBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: animation, curve: AppMotion.standard), child: child),
    );

class _AssistedModal extends StatefulWidget {
  const _AssistedModal(this.api, {this.showAtendimento = false});
  final LinksApi api;
  final bool showAtendimento;

  @override
  State<_AssistedModal> createState() => _AssistedModalState();
}

class _AssistedModalState extends State<_AssistedModal> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _whatsapp = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  DateTime? _birth;
  String? _sex, _error, _atendimento;
  bool _submitting = false;
  Map<String, String?> _errors = const {};

  @override
  void dispose() {
    for (final c in [_name, _email, _whatsapp, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Mesmas anotações do `AssistedRegistrationForm`.
  Map<String, String?> _validate() {
    final name = _name.text, email = _email.text, pass = _password.text;
    return {
      'name': name.trim().isEmpty
          ? 'Informe o nome do aluno.'
          : name.length < 3
              ? 'Mínimo de 3 caracteres.'
              : name.length > 100
                  ? 'Máximo de 100 caracteres.'
                  : null,
      'email': Rules.email(email) ?? (email.length > 320 ? 'Máximo de 320 caracteres.' : null),
      'whatsapp': _whatsapp.text.trim().isEmpty
          ? 'Informe o WhatsApp.'
          : !RegExp(r'^\D*(\d\D*){10,13}$').hasMatch(_whatsapp.text)
              ? 'WhatsApp inválido. Use DDD + número.'
              : null,
      'password': pass.trim().isEmpty
          ? 'Informe a senha.'
          : pass.length < 8
              ? 'A senha deve ter ao menos 8 caracteres.'
              : pass.length > 128
                  ? 'Máximo de 128 caracteres.'
                  : null,
      'confirm': _confirm.text.trim().isEmpty
          ? 'Confirme a senha.'
          : _confirm.text != pass
              ? 'As senhas não coincidem.'
              : null,
    };
  }

  Future<void> _submit() async {
    final errors = _validate();
    setState(() => _errors = errors);
    if (errors.values.any((e) => e != null)) return;
    final now = DateTime.now();
    setState(() => _error = BirthDataFields.validate(_birth, _sex, DateTime(now.year, now.month, now.day)));
    if (_error != null) return;

    setState(() => _submitting = true);
    final r = await widget.api.registerStudent(
      email: _email.text,
      username: _name.text,
      password: _password.text,
      passwordConfirmation: _confirm.text,
      whatsapp: _whatsapp.text,
      dateOfBirth: _birth,
      biologicalSex: _sex,
      atendimento: widget.showAtendimento ? _atendimento : null,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    Navigator.of(context).pop(r.value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const gap = SizedBox(height: AppSpace.x2);
    return PopScope(
      canPop: !_submitting,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Cadastrar aluno',
                child: Container(
                  margin: const EdgeInsets.all(AppSpace.x2),
                  decoration: BoxDecoration(
                    color: c.modalSurface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(AppSpace.x3),
                    children: [
                      Text('Cadastrar aluno', style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      const MutedText('Crie a conta durante o atendimento. Peça ao aluno para digitar a própria senha. '
                          'O vínculo será ativado quando ele validar o e-mail.'),
                      gap,
                      AppTextField(
                          label: 'Nome do aluno', controller: _name, enabled: !_submitting, error: _errors['name']),
                      gap,
                      BirthDataFields(
                        dateOfBirth: _birth,
                        onDateChanged: (d) => setState(() => _birth = d),
                        sex: _sex,
                        onSexChanged: (s) => setState(() => _sex = s),
                        disabled: _submitting,
                      ),
                      if (widget.showAtendimento) ...[
                        gap,
                        AtendimentoPicker(
                          value: _atendimento,
                          onChanged: (v) => setState(() => _atendimento = v),
                          disabled: _submitting,
                        ),
                      ],
                      gap,
                      AppTextField(
                          label: 'E-mail',
                          controller: _email,
                          enabled: !_submitting,
                          keyboardType: TextInputType.emailAddress,
                          error: _errors['email']),
                      gap,
                      AppTextField(
                          label: 'WhatsApp',
                          controller: _whatsapp,
                          hint: '(11) 98888-7777',
                          monoText: true,
                          enabled: !_submitting,
                          keyboardType: TextInputType.phone,
                          error: _errors['whatsapp']),
                      gap,
                      AppTextField(
                          label: 'Senha',
                          controller: _password,
                          obscureText: true,
                          enabled: !_submitting,
                          autofillHints: const [AutofillHints.newPassword],
                          error: _errors['password']),
                      gap,
                      AppTextField(
                          label: 'Confirmar senha',
                          controller: _confirm,
                          obscureText: true,
                          enabled: !_submitting,
                          autofillHints: const [AutofillHints.newPassword],
                          error: _errors['confirm']),
                      if (_error != null) ...[gap, AlertBox(_error!)],
                      const SizedBox(height: 20),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        AppButton(label: 'Cancelar', onPressed: _submitting ? null : () => Navigator.of(context).pop()),
                        const SizedBox(width: AppSpace.x1),
                        AppButton.primary(label: _submitting ? 'Criando...' : 'Criar conta', onPressed: _submitting ? null : _submit),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
