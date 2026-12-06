import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/links_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import 'link_widgets.dart';

/// Campo de convite por e-mail + "Convidar" (`.admin-actions` com `.invite-input`).
class InviteForm extends StatelessWidget {
  const InviteForm({super.key, required this.controller, required this.hint, required this.busy, required this.onInvite});
  final TextEditingController controller;
  final String hint;
  final bool busy;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: hint,
            child: AppTextField(
              controller: controller,
              hint: hint,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.send,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => onInvite(),
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Convidar', onPressed: busy ? null : onInvite),
          ),
        ],
      );
}

/// `TrainerContact.razor` (`/meu-personal`): o aluno vê o personal (vínculo aluno↔personal);
/// o nutricionista vê o personal parceiro (vínculo personal↔nutricionista), convida por
/// e-mail e procura no catálogo.
class TrainerContactPage extends StatefulWidget {
  const TrainerContactPage({super.key});

  @override
  State<TrainerContactPage> createState() => _TrainerContactPageState();
}

class _TrainerContactPageState extends State<TrainerContactPage> {
  late final LinksApi _api = LinksApi(context.read<ApiClient>());
  late final bool _isNutri = context.read<AuthState>().currentUser?.role == Roles.nutritionist;
  final _invite = TextEditingController();

  MyProfessional? _trainer;
  List<CareLink> _links = const [];
  bool _loadingTrainer = true, _busy = false;
  String? _error, _info;

  List<CareLink> get _pending => _links.where((l) => l.status == 'pending').toList();
  String _nameOf(CareLink l) => _isNutri ? l.personalName : l.trainerName;
  String? get _activeLinkId => _links.where((l) => l.status == 'accepted').firstOrNull?.id;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  // 404 é "não tem personal", não falha: a tela desenha o estado vazio.
  Future<void> _loadContact() async {
    final r = await (_isNutri ? _api.myPersonal() : _api.myTrainer());
    if (mounted) setState(() => _trainer = r.isSuccess ? r.value : null);
  }

  Future<void> _reloadLinks() async {
    final r = await (_isNutri ? _api.listPersonalNutritionist() : _api.listTrainerStudent());
    if (mounted && r.isSuccess) setState(() => _links = r.value!);
  }

  Future<void> _init() async {
    await Future.wait([_loadContact(), _reloadLinks()]);
    if (mounted) setState(() => _loadingTrainer = false);
  }

  Future<void> _doInvite() async {
    setState(() {
      _error = null;
      _info = null;
    });
    if (_invite.text.trim().isEmpty) {
      setState(() => _error = 'Informe o e-mail do personal.');
      return;
    }
    setState(() => _busy = true);
    final ApiResult<Object> r = _isNutri
        ? await _api.invitePersonalNutritionist(_invite.text)
        : await _api.inviteTrainerStudent(_invite.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    _invite.clear();
    setState(() => _info = 'Convite enviado.');
    await _reloadLinks();
  }

  Future<ApiResult<CareLink>> _act(String id, String action) =>
      _isNutri ? _api.personalNutritionist(id, action) : _api.trainerStudent(id, action);

  Future<void> _respond(String id, bool accept) async {
    setState(() {
      _error = null;
      _busy = true;
    });
    final r = await _act(id, accept ? 'accept' : 'reject');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    setState(() => _info = accept ? 'Convite aceito.' : 'Convite recusado.');
    await _reloadLinks();
    if (accept) await _loadContact();
  }

  Future<void> _end(String id) async {
    if (!await askConfirmation(context, title: 'Encerrar vínculo', message: 'Confirma o encerramento deste vínculo?')) {
      return;
    }
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final r = await _act(id, 'end');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    setState(() {
      _trainer = null;
      _info = 'Vínculo encerrado.';
    });
    await _reloadLinks();
  }

  Future<void> _cancel(String id) async {
    if (!await askConfirmation(context, title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite?')) {
      return;
    }
    setState(() => _busy = true);
    final r = await _act(id, 'cancel');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = 'Não foi possível cancelar o convite.');
      return;
    }
    setState(() => _info = 'Convite cancelado.');
    await _reloadLinks();
  }

  @override
  Widget build(BuildContext context) {
    final received = _pending.where((l) => l.awaitingMyResponse).toList();
    final sent = _pending.where((l) => !l.awaitingMyResponse).toList();
    return LinksPage(children: [
      ...pageHeader('Meu personal', _error, _info),
      SectionCard(title: 'Convites', children: [
        if (_isNutri) ...[
          InviteForm(controller: _invite, hint: 'E-mail do personal', busy: _busy, onInvite: _doInvite),
          const SizedBox(height: AppSpace.x1),
        ],
        if (received.isEmpty && sent.isEmpty)
          emptyLine('Nenhum convite pendente.')
        else ...[
          for (final l in received)
            PendingRow(
                name: _nameOf(l),
                received: true,
                receivedSuffix: ' convidou você.',
                busy: _busy,
                onRespond: (a) => _respond(l.id, a),
                onCancel: () {}),
          for (final l in sent)
            PendingRow(
                name: _nameOf(l), received: false, busy: _busy, onRespond: (_) {}, onCancel: () => _cancel(l.id)),
        ],
      ]),
      if (_loadingTrainer)
        const Skeleton(lines: 4)
      else if (_trainer == null)
        AppCard(
          child: EmptyState(
            iconName: 'group',
            title: 'Você ainda não tem personal',
            description: 'Quando um personal te convidar e você aceitar, os dados de contato dele aparecem aqui.',
            action: const MutedText('Quando receber um convite, aceite-o acima.'),
          ),
        )
      else ...[
        ContactCard(pro: _trainer!, activeLinkId: _activeLinkId, busy: _busy, onEnd: _end),
        if (_trainer!.whatsappUrl == null)
          const MutedText('Seu personal ainda não cadastrou um WhatsApp. Fale com ele por e-mail.', size: 13.6),
      ],
      if (_isNutri)
        CatalogSection(
          title: 'Encontrar personal',
          subtitle: 'Perfis publicados por profissionais cadastrados no CLUTCH.',
          search: (n, c, s, p) => _api.searchProfessionals(name: n, city: c, state: s, page: p, role: 'personal'),
          empty: const EmptyState(
            iconName: 'search',
            title: 'Nenhum personal encontrado',
            description: 'Tente remover algum filtro ou pesquisar outra cidade.',
          ),
        ),
    ]);
  }
}

/// `NutritionistContact.razor` (`/meu-nutricionista`): aluno e personal veem o
/// nutricionista; o personal também convida e procura no catálogo.
class NutritionistContactPage extends StatefulWidget {
  const NutritionistContactPage({super.key});

  @override
  State<NutritionistContactPage> createState() => _NutritionistContactPageState();
}

class _NutritionistContactPageState extends State<NutritionistContactPage> {
  late final LinksApi _api = LinksApi(context.read<ApiClient>());
  late final bool _isStudent = context.read<AuthState>().currentUser?.role == Roles.student;
  final _invite = TextEditingController();

  MyProfessional? _nutritionist;
  List<CareLink> _links = const [];
  bool _loading = true, _busy = false;
  String? _error, _info;

  List<CareLink> get _pending => _links.where((l) => l.status == 'pending').toList();
  String? get _activeLinkId => _links.where((l) => l.status == 'accepted').firstOrNull?.id;

  @override
  void initState() {
    super.initState();
    _loadLinks();
    _loadContact();
  }

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  Future<void> _loadContact() async {
    final r = await _api.myNutritionist();
    if (mounted) {
      setState(() {
        _nutritionist = r.isSuccess ? r.value : null;
        _loading = false;
      });
    }
  }

  Future<void> _loadLinks() async {
    final r = await _api.listNutritionistPatient();
    if (!mounted) return;
    setState(() {
      if (r.isSuccess) {
        _links = r.value!;
      } else {
        _error = r.error;
      }
    });
  }

  Future<void> _doInvite() async {
    setState(() {
      _error = null;
      _info = null;
    });
    if (_invite.text.trim().isEmpty) {
      setState(() => _error = 'Informe o e-mail do nutricionista.');
      return;
    }
    setState(() => _busy = true);
    final r = await _api.inviteNutritionistPatient(_invite.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    _invite.clear();
    setState(() => _info = 'Convite enviado.');
    await _loadLinks();
  }

  Future<void> _respond(String id, bool accept) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await _api.nutritionistPatient(id, accept ? 'accept' : 'reject');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    setState(() => _info = accept ? 'Convite aceito.' : 'Convite recusado.');
    await _loadLinks();
    if (accept) await _loadContact();
  }

  Future<void> _end(String id) async {
    if (!await askConfirmation(context, title: 'Encerrar vínculo', message: 'Confirma o encerramento deste vínculo?')) {
      return;
    }
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final r = await _api.nutritionistPatient(id, 'end');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    setState(() {
      _nutritionist = null;
      _info = 'Vínculo encerrado.';
    });
    await _loadLinks();
  }

  Future<void> _cancel(String id) async {
    if (!await askConfirmation(context, title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite?')) {
      return;
    }
    setState(() => _busy = true);
    final r = await _api.nutritionistPatient(id, 'cancel');
    if (!mounted) return;
    setState(() => _busy = false);
    if (!r.isSuccess) {
      setState(() => _error = r.error);
      return;
    }
    setState(() => _info = 'Convite cancelado.');
    await _loadLinks();
  }

  @override
  Widget build(BuildContext context) => LinksPage(children: [
        ...pageHeader('Meu nutricionista', _error, _info),
        if (!_isStudent)
          SectionCard(title: 'Convites', children: [
            InviteForm(controller: _invite, hint: 'E-mail do nutricionista', busy: _busy, onInvite: _doInvite),
            const SizedBox(height: AppSpace.x1),
            if (_pending.isEmpty)
              emptyLine('Nenhum convite pendente.')
            else
              for (final l in _pending)
                PendingRow(
                  name: l.nutritionistName,
                  received: l.awaitingMyResponse,
                  busy: _busy,
                  onRespond: (a) => _respond(l.id, a),
                  onCancel: () => _cancel(l.id),
                ),
          ]),
        if (_loading)
          const Skeleton(lines: 4)
        else if (_nutritionist == null)
          const AppCard(
            child: EmptyState(
              iconName: 'group',
              title: 'Você ainda não tem nutricionista',
              description: 'Quando um nutricionista convidar você e o vínculo for aceito, os dados dele aparecerão aqui.',
            ),
          )
        else
          ContactCard(pro: _nutritionist!, activeLinkId: _activeLinkId, busy: _busy, onEnd: _end),
        if (!_isStudent)
          CatalogSection(
            title: 'Encontrar nutricionista',
            subtitle: 'Profissionais cadastrados e com perfil publicado.',
            retryCurrentPage: true,
            search: (n, c, s, p) => _api.searchProfessionals(name: n, city: c, state: s, page: p, role: 'nutritionist'),
            empty: const EmptyState(compact: true, iconName: 'search', description: 'Nenhum nutricionista encontrado.'),
          ),
      ]);
}
