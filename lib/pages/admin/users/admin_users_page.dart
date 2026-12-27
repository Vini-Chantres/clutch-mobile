import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/admin_users_api.dart';
import '../../../api/api_client.dart';
import '../../../api/billing_api.dart';
import '../../../billing/billing_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/pager.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/training/training_modal.dart';
import '../../auth/auth_widgets.dart' show Rules;
import '../../links/link_widgets.dart' show feedbackBoxes, MutedText, SectionTitle;
import '../../system_pages.dart';

String adminRoleLabel(String role) => switch (role) {
      'admin' => 'Admin',
      'manager' => 'Gestor',
      'personal' => 'Personal',
      'nutritionist' => 'Nutricionista',
      'student' => 'Aluno',
      _ => role,
    };

/// `Users.razor` (`/admin/users`): contas com busca, filtros, página da API e os modais de
/// conta, senha e período gratuito. A tabela vira cartões no celular.
class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key, this.debounce = const Duration(milliseconds: 250)});

  /// Pausa da digitação antes de buscar.
  final Duration debounce;

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  static const _pageSize = 50;

  // Academia/gestor está adiado: "Todos os papéis" pede os quatro, sem gestor.
  static const _visibleRoles = ['admin', 'personal', 'nutritionist', 'student'];

  late final _client = context.read<ApiClient>();
  late final _api = AdminUsersApi(_client);
  late final _billing = BillingApi(_client);

  AdminUserPage? _page;
  LifetimeOverview? _lifetime;
  Timer? _debounce;
  String _query = '', _role = '', _active = '', _verified = '', _access = '';
  String? _error;

  static bool? _yesNo(String v) => switch (v) {
        'yes' => true,
        'no' => false,
        _ => null,
      };

  AdminUserFilter get _filter => AdminUserFilter(
        search: _query,
        roles: _role.isEmpty ? _visibleRoles : [_role],
        active: _yesNo(_active),
        verified: _yesNo(_verified),
        access: _yesNo(_access),
      );

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(widget.debounce, () => _load(1));
  }

  Future<void> _load(int page) async {
    setState(() => _error = null);
    final lifetime = _billing.getLifetimeOverview();
    var result = await _api.list(_filter, page: page < 1 ? 1 : page, pageSize: _pageSize);
    final lifetimeResult = await lifetime;
    if (result.value case final past? when past.items.isEmpty && past.total > 0 && past.page > 1) {
      // Excluir o último da última página: mostra a anterior que existe.
      result = await _api.list(_filter, page: (past.total - 1) ~/ past.pageSize + 1, pageSize: _pageSize);
    }
    if (!mounted) return;
    setState(() {
      if (lifetimeResult.isSuccess) _lifetime = lifetimeResult.value;
      if (result.isSuccess) {
        _page = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _reload() => _load(1);
  Future<void> _refresh() => _load(_page?.page ?? 1);

  LifetimeGrant? _grantFor(String userId) => _lifetime?.grants.where((g) => g.userId == userId).firstOrNull;

  Future<void> _openModal(String label, Widget Function(BuildContext) builder) async {
    setState(() => _error = null);
    final changed = await showTrainingModal<bool>(context, label: label, maxWidth: 560, builder: builder);
    if (changed == true && mounted) await _refresh();
  }

  Future<void> _delete(AdminUser u) async {
    if (!await askConfirmation(context,
        title: 'Excluir usuário', message: 'Confirma a exclusão de ${u.username}? A conta e seus acessos serão encerrados.')) {
      return;
    }
    setState(() => _error = null);
    final result = await _api.delete(u.id);
    if (!mounted) return;
    if (result.isSuccess) {
      await _refresh();
    } else {
      setState(() => _error = result.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Contas'),
        const SizedBox(height: AppSpace.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.primary(
            label: 'Nova conta',
            onPressed: () => _openModal('Nova conta', (_) => _UserFormModal(api: _api)),
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        AppTextField(hint: 'Buscar por nome ou e-mail', onChanged: _onSearch, textInputAction: TextInputAction.search),
        const SizedBox(height: AppSpace.x1),
        _filterSelect(_role, const [
          ('', 'Todos os papéis'),
          ('admin', 'Admin'),
          ('personal', 'Personal'),
          ('nutritionist', 'Nutricionista'),
          ('student', 'Aluno'),
        ], (v) => _role = v),
        _filterSelect(_active, const [('', 'Ativas e inativas'), ('yes', 'Só ativas'), ('no', 'Só inativas')],
            (v) => _active = v),
        _filterSelect(_verified, const [
          ('', 'E-mail verificado ou não'),
          ('yes', 'E-mail verificado'),
          ('no', 'E-mail não verificado'),
        ], (v) => _verified = v),
        _filterSelect(_access, const [
          ('', 'Com ou sem acesso liberado'),
          ('yes', 'Com acesso liberado'),
          ('no', 'Sem acesso liberado'),
        ], (v) => _access = v),
        const SizedBox(height: AppSpace.x1),
        for (final w in feedbackBoxes(_error, null)) ...[w, const SizedBox(height: AppSpace.x2)],
        if (page == null)
          const Skeleton.cards(count: 4)
        else if (page.items.isEmpty)
          const EmptyState(iconName: 'user-circle', title: 'Nenhuma conta', description: 'Nenhuma conta com estes filtros.')
        else ...[
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${page.total}', style: mono(context, color: context.colors.textMuted)),
              TextSpan(text: page.total == 1 ? ' conta' : ' contas'),
            ]),
            key: const Key('users-count'),
            style: TextStyle(color: context.colors.textMuted, fontSize: 14.4),
          ),
          const SizedBox(height: AppSpace.x1),
          for (final u in page.items) ...[_userCard(u), const SizedBox(height: AppSpace.x1)],
          const SizedBox(height: AppSpace.x1),
          // A paginação compartilhada não cabe em 342 px: reduz em vez de estourar (como em Cobranças).
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Pager(
                page: page.page, pageSize: page.pageSize, total: page.total, label: 'Páginas de contas', onPage: _load),
          ),
        ],
      ],
    );
  }

  Widget _filterSelect(String value, List<(String, String)> options, ValueChanged<String> set) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.x1),
        child: AppSelect<String>(
          key: ValueKey(options.first.$2),
          value: value,
          options: options,
          onChanged: (v) {
            setState(() => set(v));
            _reload();
          },
        ),
      );

  Widget _userCard(AdminUser u) {
    final c = context.colors;
    final grant = _grantFor(u.id);
    return AppCard(
      // Tocar na pessoa abre a tela dela (dados e avaliação retroativa).
      onTap: () => context.go('/admin/users/${u.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(u.username, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: c.text)),
          Text(u.email, style: TextStyle(color: c.textMuted, fontSize: 14.4)),
          const SizedBox(height: AppSpace.x1),
          Text(
            [
              adminRoleLabel(u.role),
              'Verif. ${u.emailVerified ? 'Sim' : 'Não'}',
              'Ativo ${u.isActive ? 'Sim' : 'Não'}',
            ].join(' · '),
            style: TextStyle(color: c.textMuted, fontSize: 14.4),
          ),
          Text('Acesso liberado: ${grant == null ? '—' : '${grant.planName} · ${grantLabel(grant)}'}',
              style: TextStyle(color: c.textMuted, fontSize: 14.4)),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              if (u.role == 'student' || u.role == 'personal')
                ChipButton(onPressed: () => context.go('/admin/users/${u.id}/dieta'), child: const Text('Dieta')),
              ChipButton(
                onPressed: () => _openModal('Editar conta', (_) => _UserFormModal(api: _api, user: u)),
                child: const Text('Editar'),
              ),
              ChipButton(
                onPressed: () => _openModal('Redefinir senha', (_) => _ResetModal(api: _api, user: u)),
                child: const Text('Senha'),
              ),
              if (const ['student', 'personal', 'nutritionist'].contains(u.role))
                ChipButton(
                  onPressed: () => _openModal(
                    'Plano',
                    (_) => _LifetimeModal(
                      billing: _billing,
                      user: u,
                      grant: grant,
                      plans: _lifetime?.plans.where((p) => p.role == u.role).toList() ?? const [],
                    ),
                  ),
                  child: const Text('Plano'),
                ),
              ChipButton(onPressed: () => _delete(u), child: const Text('Excluir')),
            ],
          ),
        ],
      ),
    );
  }
}

String grantLabel(LifetimeGrant g) => g.endsAt == null ? 'vitalício' : 'até ${BillingText.date(g.endsAt)}';

/// Botões do rodapé dos modais (`.admin-actions`).
Widget _actions(List<Widget> buttons) =>
    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: buttons);

/// Nova conta / Editar conta. Devolve `true` ao salvar.
class _UserFormModal extends StatefulWidget {
  const _UserFormModal({required this.api, this.user});
  final AdminUsersApi api;
  final AdminUser? user;

  @override
  State<_UserFormModal> createState() => _UserFormModalState();
}

class _UserFormModalState extends State<_UserFormModal> {
  late final _email = TextEditingController(text: widget.user?.email);
  late final _name = TextEditingController(text: widget.user?.username);
  final _password = TextEditingController();
  late String _role = widget.user?.role ?? 'student';
  late bool _active = widget.user?.isActive ?? true;
  Map<String, String?> _errors = const {};
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.user == null;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text;
    final errors = {
      'email': Rules.email(_email.text),
      'name': name.trim().isEmpty
          ? 'Informe o nome.'
          : name.length < 3
              ? 'Mínimo de 3 caracteres.'
              : null,
      // `[MinLength(8)]` sem `[Required]`: vazio passa e a API decide, como no APP.
      'password': _isNew && _password.text.isNotEmpty && _password.text.length < 8
          ? 'A senha deve ter ao menos 8 caracteres.'
          : null,
    };
    setState(() => _errors = errors);
    if (errors.values.any((e) => e != null)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = _isNew
        ? await widget.api.create(_email.text, name, _password.text, _role)
        : await widget.api.update(widget.user!.id, _email.text, name, _role, _active);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = result.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(_isNew ? 'Nova conta' : 'Editar conta'),
            const SizedBox(height: AppSpace.x2),
            AppTextField(
                label: 'E-mail',
                controller: _email,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                error: _errors['email']),
            const SizedBox(height: AppSpace.x2),
            AppTextField(label: 'Nome', controller: _name, enabled: !_saving, error: _errors['name']),
            const SizedBox(height: AppSpace.x2),
            AppSelect<String>(
              label: 'Papel',
              value: _role,
              options: const [
                ('student', 'Aluno'),
                ('personal', 'Personal'),
                ('nutritionist', 'Nutricionista'),
                ('admin', 'Admin'),
              ],
              onChanged: _saving ? null : (v) => setState(() => _role = v),
            ),
            const SizedBox(height: AppSpace.x2),
            if (_isNew)
              AppTextField(
                  label: 'Senha',
                  controller: _password,
                  obscureText: true,
                  enabled: !_saving,
                  error: _errors['password'])
            else
              CheckboxListTile(
                value: _active,
                onChanged: _saving ? null : (v) => setState(() => _active = v ?? false),
                title: const Text('Ativo'),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            const SizedBox(height: AppSpace.x2),
            _actions([
              AppButton.primary(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
              AppButton(label: 'Cancelar', onPressed: _saving ? null : () => Navigator.of(context).pop()),
            ]),
            if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
          ],
        ),
      );
}

/// Redefinir senha. Devolve `false` (nada muda na lista).
class _ResetModal extends StatefulWidget {
  const _ResetModal({required this.api, required this.user});
  final AdminUsersApi api;
  final AdminUser user;

  @override
  State<_ResetModal> createState() => _ResetModalState();
}

class _ResetModalState extends State<_ResetModal> {
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_password.text.trim().isEmpty || _password.text.length < 8) {
      setState(() => _error = 'A nova senha deve ter ao menos 8 caracteres.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.api.resetPassword(widget.user.id, _password.text);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(false);
    } else {
      setState(() {
        _saving = false;
        _error = result.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Redefinir senha — ${widget.user.username}'),
          const SizedBox(height: AppSpace.x2),
          AppTextField(label: 'Nova senha', controller: _password, obscureText: true, enabled: !_saving),
          const SizedBox(height: AppSpace.x2),
          _actions([
            AppButton.primary(label: 'Redefinir', onPressed: _saving ? null : _confirm),
            AppButton(label: 'Cancelar', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          ]),
          if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        ],
      );
}

/// Troca o plano da conta: Embaixador (sem prazo), plano à venda por N dias ou o gratuito.
class _LifetimeModal extends StatefulWidget {
  const _LifetimeModal({required this.billing, required this.user, required this.grant, required this.plans});
  final BillingApi billing;
  final AdminUser user;
  final LifetimeGrant? grant;
  final List<LifetimePlanOption> plans;

  @override
  State<_LifetimeModal> createState() => _LifetimeModalState();
}

class _LifetimeModalState extends State<_LifetimeModal> {
  late String _plan = widget.grant?.planCode ?? widget.plans.lastOrNull?.code ?? '';
  final _days = TextEditingController(text: '30');
  bool _saving = false;
  String? _error;
  SubscriptionStatus? _current;

  LifetimePlanOption? get _chosen => widget.plans.where((p) => p.code == _plan).firstOrNull;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    final result = await widget.billing.getUserSubscription(widget.user.id);
    if (mounted && result.isSuccess) setState(() => _current = result.value);
  }

  String get _currentPlan {
    final grant = widget.grant;
    if (grant != null) return '${grant.planName}, ${grantLabel(grant)}';
    final status = _current;
    if (status == null) return '—';
    final paid = status.subscription;
    return paid != null
        ? '${paid.planName}, ${BillingText.status(paid.status).toLowerCase()}'
        : status.planName ?? 'sem plano';
  }

  String get _effect => switch (_chosen) {
        LifetimePlanOption(isFree: true) =>
          'Encerra agora o plano que a pessoa tiver, pago ou liberado, e a renovação no cartão. '
              'O que ela já pagou não é devolvido por aqui.',
        LifetimePlanOption(needsDays: false) =>
          'Acesso a tudo o que o papel da conta oferece, sem cobrança e sem prazo, até um admin retirar. '
              'Se a pessoa paga no cartão, a renovação é cancelada.',
        _ => 'Vale pelos dias informados, sem cartão. Ao acabar, a pessoa precisa assinar e já não tem os dias de '
            'teste. Se ela paga no cartão, a renovação é cancelada.',
      };

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  Future<void> _grant() async {
    if (_plan.isEmpty) return;
    final chosen = _chosen;
    if (chosen != null && chosen.isFree) {
      final ok = await askConfirmation(context,
          title: 'Passar para o gratuito',
          message: '${widget.user.username} perde agora o plano que tiver, pago ou liberado.',
          confirmLabel: 'Passar para o gratuito',
          cancelLabel: 'Manter');
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.billing.grantLifetime(
        widget.user.id, _plan, chosen?.needsDays == false ? null : int.tryParse(_days.text.trim()) ?? 0);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = result.error;
      });
    }
  }

  Future<void> _revoke() async {
    final u = widget.user;
    if (!await askConfirmation(context,
        title: 'Retirar acesso',
        message:
            '${u.username} perde o acesso liberado. Aluno volta ao plano gratuito; profissional precisa assinar para continuar.',
        confirmLabel: 'Retirar',
        cancelLabel: 'Manter')) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.billing.revokeLifetime(u.id);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = result.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final grant = widget.grant;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Plano — ${widget.user.username}'),
          const SizedBox(height: AppSpace.x1),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Hoje: '),
              TextSpan(text: _currentPlan, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            style: TextStyle(color: context.colors.textMuted, fontSize: 14.4),
          ),
          const SizedBox(height: AppSpace.x2),
          if (widget.plans.isNotEmpty)
            AppSelect<String>(
              label: 'Plano',
              value: widget.plans.any((p) => p.code == _plan) ? _plan : widget.plans.last.code,
              options: [for (final p in widget.plans) (p.code, p.name)],
              onChanged: _saving ? null : (v) => setState(() => _plan = v),
            ),
          if (_chosen?.needsDays != false) ...[
            const SizedBox(height: AppSpace.x2),
            AppTextField(label: 'Dias grátis', controller: _days, numeric: true, enabled: !_saving),
          ],
          const SizedBox(height: AppSpace.x1),
          MutedText(_effect),
          const SizedBox(height: AppSpace.x2),
          _actions([
            AppButton.primary(label: 'Trocar plano', onPressed: _saving ? null : _grant),
            if (grant != null) ChipButton(onPressed: _saving ? null : _revoke, child: const Text('Retirar acesso')),
            AppButton(label: 'Cancelar', onPressed: _saving ? null : () => Navigator.of(context).pop()),
          ]),
          if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        ],
      ),
    );
  }
}
