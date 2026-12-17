import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/file_save.dart';
import '../../app/format.dart';
import '../../api/api_client.dart';
import '../../api/user_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/theme_controller.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';
import 'profile_widgets.dart';

/// `LegalInfo.PrivacyEmail` do APP.
const kPrivacyEmail = 'contato@clutch.app.br';

/// Chave do "Permitir notificações" (a mesma do `rest-alert.js`). O alerta do fim do
/// descanso (F3) lê esta preferência.
const kRestAlertMutedKey = 'restAlertMuted.v2';

/// Opções fechadas de antecedência do lembrete de consulta.
const kReminderLeads = [
  (15, '15 minutos antes'),
  (30, '30 minutos antes'),
  (60, '1 hora antes'),
  (120, '2 horas antes'),
  (1440, '1 dia antes'),
];

/// Validação local da troca de senha. `null` = pode enviar.
String? validatePasswordChange(String newPassword, String confirmation) {
  if (newPassword.length < 8) return 'A nova senha deve ter ao menos 8 caracteres.';
  if (newPassword != confirmation) return 'A confirmação de senha não confere.';
  return null;
}

/// Nome do arquivo de "Baixar meus dados".
String exportFileName(DateTime now) =>
    'clutch-meus-dados-${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.json';

/// `Settings.razor` (/configuracoes).
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final ApiClient _client = context.read<ApiClient>();
  late final UserApi _api = UserApi(_client);
  late final String? _role = context.read<AuthState>().currentUser?.role;

  SharedPreferences? _prefs;
  bool _muted = false;
  late String _exerciseLanguage = _client.language.get();

  int? _leadMinutes;
  bool _reminderByEmail = false;
  String? _reminderError;

  CalendarFeed? _feed;
  bool _feedBusy = false, _copied = false;
  String? _feedError;

  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _passwordConfirmation = TextEditingController();
  bool _securityBusy = false, _securityError = false;
  String? _securityMessage;

  bool _exportBusy = false;
  String? _exportError;

  bool get _hasAgenda => _role == Roles.student || _role == Roles.personal;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => (_prefs = p, _muted = p.getString(kRestAlertMutedKey) == 'true'));
    }, onError: (_) {});
    // A preferência de lembrete vem da API: é da conta, não do aparelho.
    if (_hasAgenda) {
      _api.getReminder().then((r) {
        if (!mounted || !r.isSuccess) return;
        setState(() {
          _leadMinutes = r.value!.leadMinutes;
          _reminderByEmail = r.value!.byEmail;
        });
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_currentPassword, _newPassword, _passwordConfirmation]) {
      c.dispose();
    }
    super.dispose();
  }

  // --- Neste aparelho ---

  Future<void> _setMuted(bool muted) async {
    setState(() => _muted = muted);
    // Preferência é conforto: armazenamento bloqueado não derruba a tela.
    try {
      await _prefs?.setString(kRestAlertMutedKey, muted ? 'true' : 'false');
    } catch (_) {}
  }

  // ponytail: som do sistema + vibração; o alerta de verdade (som curto e vibração com a
  // tela bloqueada) chega na F3 com o descanso, e este botão passa a tocá-lo.
  void _test() {
    if (_muted) return;
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.vibrate();
  }

  Future<void> _changeLanguage(String language) async {
    setState(() => _exerciseLanguage = language);
    await _client.language.set(language);
  }

  // --- Lembrete ---

  Future<void> _saveReminder(int? lead, bool byEmail) async {
    setState(() => _reminderError = null);
    final result = await _api.setReminder(lead, byEmail);
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _reminderError = result.error;
        return;
      }
      // Reflete o que a API devolveu: ela zera o e-mail quando o lembrete é desligado.
      _leadMinutes = result.value!.leadMinutes;
      _reminderByEmail = result.value!.byEmail;
    });
  }

  // --- Calendário ---
  // O link não carrega com a tela: pedi-lo cria o segredo no banco.

  Future<void> _loadFeed({bool rotate = false}) async {
    setState(() {
      _feedBusy = true;
      _feedError = null;
      if (rotate) _copied = false;
    });
    final result = rotate ? await _api.rotateCalendarFeed() : await _api.getCalendarFeed();
    if (!mounted) return;
    setState(() {
      _feedBusy = false;
      result.isSuccess ? _feed = result.value : _feedError = result.error;
    });
  }

  Future<void> _copy() async {
    if (_feed == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: _feed!.url));
      if (mounted) setState(() => _copied = true);
    } catch (_) {}
  }

  // --- Segurança ---

  Future<void> _changePassword() async {
    setState(() => _securityMessage = null);
    final invalid = validatePasswordChange(_newPassword.text, _passwordConfirmation.text);
    if (invalid != null) {
      setState(() {
        _securityError = true;
        _securityMessage = invalid;
      });
      return;
    }
    setState(() => _securityBusy = true);
    final result = await _api.changePassword(_currentPassword.text, _newPassword.text, _passwordConfirmation.text);
    if (!mounted) return;
    setState(() => _securityBusy = false);
    if (!result.isSuccess) {
      setState(() {
        _securityError = true;
        _securityMessage = result.error;
      });
      return;
    }
    await _endSession('/login');
  }

  Future<void> _logoutAll() async {
    if (!await askConfirmation(context,
        title: 'Sair de todos os dispositivos',
        message: 'Todas as sessões, inclusive esta, serão encerradas. Deseja continuar?')) {
      return;
    }
    setState(() => _securityBusy = true);
    final result = await _api.logoutAll();
    if (!mounted) return;
    setState(() => _securityBusy = false);
    if (!result.isSuccess) {
      setState(() {
        _securityError = true;
        _securityMessage = result.error;
      });
      return;
    }
    await _endSession('/login');
  }

  Future<void> _endSession(String to) async {
    final router = GoRouter.of(context);
    await context.read<AuthState>().clear();
    router.go(to);
  }

  // --- Privacidade ---

  Future<void> _exportMyData() async {
    setState(() {
      _exportBusy = true;
      _exportError = null;
    });
    try {
      final result = await _api.exportMyData();
      if (!mounted) return;
      if (!result.isSuccess) {
        setState(() => _exportError = result.error);
        return;
      }
      await saveBytes(result.value!, exportFileName(DateTime.now()), 'application/json');
    } catch (_) {
      if (mounted) setState(() => _exportError = 'Não foi possível baixar seus dados.');
    } finally {
      if (mounted) setState(() => _exportBusy = false);
    }
  }

  Future<void> _openDeleteAccount() async {
    final deleted = await showDeleteAccountDialog(context, _api);
    if (deleted != true || !mounted) return;
    // ponytail: o treino em andamento deste aparelho (F3) também precisa ser descartado aqui.
    await _endSession('/login?conta=excluida');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListView(
      padding: kPagePadding,
      children: [
        const PageTitle('Configurações'),
        const SizedBox(height: AppSpace.x2),
        if (_hasAgenda || _role == Roles.nutritionist)
          SectionCard(children: [
            _Row(children: [
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Assinatura', style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 2),
                MutedText('Plano, pagamento e faturas', size: 12.8),
              ]),
              AppButton(label: 'Abrir', onPressed: () => context.go('/assinatura')),
            ]),
          ]),
        // Relógios saíram do Endurance (17/12/2026): é configuração da conta, feita uma vez.
        if (_hasAgenda)
          SectionCard(children: [
            _Row(children: [
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Relógios', style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 2),
                MutedText('Conexão e sincronização', size: 12.8),
              ]),
              AppButton(label: 'Abrir', onPressed: () => context.go('/configuracoes/relogios')),
            ]),
          ]),
        SectionCard(children: [
          const SectionTitle('Neste aparelho'),
          const SizedBox(height: 4),
          const MutedText('Tema e som valem só neste aparelho.'),
          const SizedBox(height: AppSpace.x2),
          _Row(children: [const Text('Aparência do app'), const ThemeSwitch()]),
          const SizedBox(height: AppSpace.x1),
          AppSelect<String>(
            label: 'Idioma dos exercícios',
            value: _exerciseLanguage,
            options: ExerciseLanguage.options,
            onChanged: _changeLanguage,
          ),
          const SizedBox(height: 4),
          const MutedText('Quando uma tradução não existir, o conteúdo será mostrado em inglês.', size: 12.5),
        ]),
        SectionCard(children: [
          const SectionTitle('Notificações'),
          const SizedBox(height: AppSpace.x1),
          _Row(children: [
            CheckboxRow(label: 'Permitir notificações', value: !_muted, onChanged: (v) => _setMuted(!v)),
            ChipButton(onPressed: _muted ? null : _test, child: const Text('Ouvir')),
          ]),
          const MutedText(
              'Hoje o único alerta é o fim do descanso no treino — som curto e vibração. O volume é o do celular.',
              size: 12.5),
        ]),
        if (_hasAgenda) ...[_reminderCard(), _calendarCard()],
        if (_role == Roles.personal) const StudentAlertSettings(),
        _securityCard(),
        SectionCard(children: [
          const SectionTitle('Privacidade'),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              const TextSpan(
                  text: 'Baixe uma cópia dos seus dados num arquivo JSON ou exclua a conta. Outros pedidos: '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: () => launchUrl(Uri(scheme: 'mailto', path: kPrivacyEmail)),
                  child: Text(kPrivacyEmail,
                      style: TextStyle(
                          fontSize: 13.6, color: c.text, decoration: TextDecoration.underline)),
                ),
              ),
              const TextSpan(text: '.'),
            ]),
            style: TextStyle(fontSize: 13.6, color: c.textMuted),
          ),
          const SizedBox(height: AppSpace.x2),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ChipButton(onPressed: () => context.push('/termos'), child: const Text('Termos de Uso')),
            ChipButton(onPressed: () => context.push('/privacidade'), child: const Text('Política de Privacidade')),
            AppButton(label: _exportBusy ? 'Preparando...' : 'Baixar meus dados', onPressed: _exportBusy ? null : _exportMyData),
            AppButton.danger(label: 'Excluir minha conta', onPressed: _openDeleteAccount),
          ]),
          if (_exportError != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_exportError!)],
        ]),
      ],
    );
  }

  Widget _reminderCard() => SectionCard(children: [
        const SectionTitle('Lembrete de consulta'),
        const SizedBox(height: 4),
        const MutedText('Esta opção é da sua conta e vale em qualquer aparelho.'),
        const SizedBox(height: AppSpace.x1),
        CheckboxRow(
          label: 'Avisar antes da consulta',
          value: _leadMinutes != null,
          onChanged: (v) => _saveReminder(v ? 60 : null, _reminderByEmail),
        ),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.base),
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: _leadMinutes == null
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 12),
                  AppSelect<int>(
                    // A chave força o select a refletir o valor devolvido pela API.
                    key: ValueKey(_leadMinutes),
                    label: 'Antecedência',
                    value: _leadMinutes!,
                    options: [
                      for (final o in kReminderLeads) o,
                      // Valor fora das opções (gravado por outra versão) aparece em vez de sumir.
                      if (!kReminderLeads.any((o) => o.$1 == _leadMinutes)) (_leadMinutes!, '$_leadMinutes min'),
                    ],
                    onChanged: (v) => _saveReminder(v, _reminderByEmail),
                  ),
                  const SizedBox(height: AppSpace.x1),
                  CheckboxRow(
                    label: 'Enviar também por e-mail',
                    value: _reminderByEmail,
                    onChanged: (v) => _saveReminder(_leadMinutes, v),
                  ),
                ]),
        ),
        if (_reminderError != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_reminderError!)],
      ]);

  Widget _calendarCard() {
    final feed = _feed;
    return SectionCard(children: [
      const SectionTitle('Calendário'),
      const SizedBox(height: 4),
      const MutedText(
          'Assine este endereço no Google, Outlook ou Apple para ver suas consultas junto com o resto da sua agenda.'),
      const SizedBox(height: AppSpace.x2),
      if (feed == null)
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: _feedBusy ? null : _loadFeed, child: const Text('Gerar meu link')),
        )
      else ...[
        Row(children: [
          Expanded(
            child: SelectableText(feed.url,
                maxLines: 1, style: mono(context, size: 12.8, color: context.colors.text)),
          ),
          const SizedBox(width: AppSpace.x1),
          ChipButton(onPressed: _copy, child: Text(_copied ? 'Copiado' : 'Copiar')),
        ]),
        const SizedBox(height: 4),
        const MutedText(
            'Quem tiver este endereço vê seus horários e locais de consulta. Se ele vazar, gere outro — o anterior para de funcionar na hora.',
            size: 12.5),
        const SizedBox(height: AppSpace.x1),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          ChipButton(
            onPressed: () => launchUrl(Uri.parse(feed.webcalUrl), mode: LaunchMode.externalApplication),
            child: const Text('Assinar agora'),
          ),
          ChipButton(onPressed: _feedBusy ? null : () => _loadFeed(rotate: true), child: const Text('Gerar outro link')),
        ]),
      ],
      if (_feedError != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_feedError!)],
    ]);
  }

  Widget _securityCard() => SectionCard(children: [
        const SectionTitle('Segurança'),
        const SizedBox(height: 4),
        const MutedText('A alteração de senha encerra todas as sessões da conta.'),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
            label: 'Senha atual',
            controller: _currentPassword,
            obscureText: true,
            autofillHints: const [AutofillHints.password]),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
            label: 'Nova senha',
            controller: _newPassword,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword]),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
            label: 'Confirmar nova senha',
            controller: _passwordConfirmation,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword]),
        if (_securityMessage != null) ...[
          const SizedBox(height: AppSpace.x2),
          AlertBox(_securityMessage!, kind: _securityError ? AlertKind.error : AlertKind.info),
        ],
        const SizedBox(height: AppSpace.x2),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppButton(label: 'Alterar senha', onPressed: _securityBusy ? null : _changePassword),
          ChipButton(onPressed: _securityBusy ? null : _logoutAll, child: const Text('Sair de todos os dispositivos')),
        ]),
      ]);
}

/// `.settings-row`: rótulo e controle nas pontas, quebrando linha quando não cabe.
class _Row extends StatelessWidget {
  const _Row({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinTouch),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x2,
          runSpacing: AppSpace.x1,
          children: children,
        ),
      );
}

/// `ThemeToggle`: par de blocos sólidos CIMENTO/FERRO; o ativo ganha o elevado.
class ThemeSwitch extends StatelessWidget {
  const ThemeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    final dark = theme.isDark(context);
    final c = context.colors;
    Widget option(String label, String tip, bool night) {
      final on = dark == night;
      return Semantics(
        button: true,
        selected: on,
        label: tip,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => theme.setDark(night),
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minWidth: 72, minHeight: kMinTouch),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            color: on ? c.surface2 : Colors.transparent,
            child: Text(label, style: mono(context, size: 11, color: c.text).copyWith(letterSpacing: 0.7)),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Tema',
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.md)),
        clipBehavior: Clip.antiAlias,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          option('CIMENTO', 'Claro', false),
          option('FERRO', 'Escuro', true),
        ]),
      ),
    );
  }
}

/// Modal "Excluir minha conta": senha confirma o titular. Devolve `true` se excluiu.
Future<bool?> showDeleteAccountDialog(BuildContext context, UserApi api) {
  final c = context.colors;
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Cancelar',
    barrierColor: c.bg,
    transitionDuration: AppMotion.of(context, AppMotion.base),
    pageBuilder: (context, _, _) => const _DeleteAccountDialog(),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppMotion.standard),
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(CurvedAnimation(parent: animation, curve: AppMotion.standard)),
        child: Provider.value(value: api, child: child),
      ),
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await context.read<UserApi>().deleteAccount(_password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget bullet(String text) => Padding(
          padding: const EdgeInsets.only(left: AppSpace.x1, top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('•  ', style: TextStyle(color: c.textMuted)),
            Expanded(child: Text(text, style: TextStyle(color: c.textMuted))),
          ]),
        );
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.x2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 416),
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: 'Excluir minha conta',
                  child: Container(
                    padding: const EdgeInsets.all(AppSpace.x3),
                    decoration: BoxDecoration(
                      color: c.modalSurface,
                      border: Border.all(color: c.border),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: c.text, fontSize: 15),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Excluir minha conta',
                              style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          const Text.rich(TextSpan(children: [
                            TextSpan(text: 'A exclusão é '),
                            TextSpan(
                                text: 'imediata e não pode ser desfeita',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                            TextSpan(text: '. Serão apagados:'),
                          ])),
                          bullet('treinos, histórico, avaliações, fotos, medidas e dieta;'),
                          bullet('vínculos com profissionais e alunos, agenda e solicitações;'),
                          bullet('seu perfil e o acesso com e-mail ou Google/Microsoft.'),
                          const SizedBox(height: 12),
                          Text(
                              'Uma assinatura ativa é cancelada na hora. O histórico de pagamentos fica guardado sem seus dados, pelo prazo que a lei exige.',
                              style: TextStyle(color: c.textMuted)),
                          const SizedBox(height: AppSpace.x2),
                          AppTextField(
                            label: 'Digite sua senha para confirmar',
                            controller: _password,
                            obscureText: true,
                            enabled: !_busy,
                            autofillHints: const [AutofillHints.password],
                          ),
                          if (_error != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_error!)],
                          const SizedBox(height: 20),
                          AppButton.danger(
                            label: _busy ? 'Excluindo...' : 'Excluir definitivamente',
                            expand: true,
                            onPressed: _busy || _password.text.trim().isEmpty ? null : _delete,
                          ),
                          const SizedBox(height: 10),
                          AppButton(
                            label: 'Cancelar',
                            expand: true,
                            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                          ),
                        ],
                      ),
                    ),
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

/// `StudentAlertSettings`: limites de "Precisam de atenção" em Meus alunos (personal).
class StudentAlertSettings extends StatefulWidget {
  const StudentAlertSettings({super.key});

  @override
  State<StudentAlertSettings> createState() => _StudentAlertSettingsState();
}

class _StudentAlertSettingsState extends State<StudentAlertSettings> {
  late final UserApi _api = UserApi(context.read<ApiClient>());
  Map<String, dynamic>? _prefs;
  final _inactive = TextEditingController();
  final _neverTrained = TextEditingController();
  final _staleWeeks = TextEditingController();
  final _assessment = TextEditingController();
  final _adherence = TextEditingController();
  bool _busy = false, _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _api.getProfessionalPreferences().then((r) {
      if (!mounted) return;
      setState(() => r.isSuccess ? _fill(r.value!) : _error = r.error);
    });
  }

  @override
  void dispose() {
    for (final c in [_inactive, _neverTrained, _staleWeeks, _assessment, _adherence]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(Map<String, dynamic> p) {
    _prefs = p;
    _inactive.text = '${p['alertInactiveDays'] ?? 7}';
    _neverTrained.text = '${p['alertNeverTrainedDays'] ?? 3}';
    _staleWeeks.text = '${roundHalfEven(((p['alertPlanStaleDays'] as num?) ?? 42) / 7.0)}';
    _assessment.text = '${p['alertAssessmentDays'] ?? 90}';
    _adherence.text = '${p['alertLowAdherencePercent'] ?? 50}';
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    // Campo vazio mantém o valor salvo, como o `@bind` de int quando não converte.
    int read(TextEditingController c, String key, {int factor = 1}) =>
        int.tryParse(c.text.trim()) != null ? int.parse(c.text.trim()) * factor : (prefs[key] as num? ?? 0).toInt();
    setState(() {
      _busy = true;
      _saved = false;
      _error = null;
    });
    final result = await _api.saveProfessionalPreferences({
      ...prefs,
      'alertInactiveDays': read(_inactive, 'alertInactiveDays'),
      'alertNeverTrainedDays': read(_neverTrained, 'alertNeverTrainedDays'),
      'alertPlanStaleDays': int.tryParse(_staleWeeks.text.trim()) != null
          ? int.parse(_staleWeeks.text.trim()) * 7
          : (prefs['alertPlanStaleDays'] as num? ?? 42).toInt(),
      'alertAssessmentDays': read(_assessment, 'alertAssessmentDays'),
      'alertLowAdherencePercent': read(_adherence, 'alertLowAdherencePercent'),
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _fill(result.value!);
        _saved = true;
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String label, TextEditingController c) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.x2),
          child: AppTextField(label: label, controller: c, numeric: true, maxLength: 3),
        );
    return SectionCard(children: [
      const SectionTitle('Alertas dos alunos'),
      const SizedBox(height: 4),
      const MutedText('Quando um aluno aparece em "Precisam de atenção" em Meus alunos.'),
      const SizedBox(height: AppSpace.x2),
      if (_prefs == null && _error == null)
        const Skeleton(lines: 3)
      else if (_prefs != null) ...[
        field('Parado a partir de (dias)', _inactive),
        field('Nunca treinou, com plano há (dias)', _neverTrained),
        field('Plano antigo a partir de (semanas)', _staleWeeks),
        field('Avaliação vale por (dias)', _assessment),
        field('Adesão baixa abaixo de (%)', _adherence),
        Row(children: [
          AppButton.primary(label: 'Salvar limites', onPressed: _busy ? null : _save),
          if (_saved) ...[
            const SizedBox(width: AppSpace.x2),
            Semantics(liveRegion: true, child: const MutedText('Salvo.', size: 16)),
          ],
        ]),
      ],
      if (_error != null) ...[const SizedBox(height: AppSpace.x1), AlertBox(_error!)],
    ]);
  }
}
