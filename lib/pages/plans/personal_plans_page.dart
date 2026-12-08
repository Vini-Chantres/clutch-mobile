import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/dashboard_api.dart';
import '../../api/links_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/plan_editing.dart';
import '../../training/text_key.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/perf_parts.dart' show PerfEyebrow;
import '../../widgets/training/training_kind_tabs.dart';
import '../links/patients_page.dart' show showAssistedRegistration;
import '../plan_builder/plan_pages.dart' show StudentPlansPage;
import '../progress/evolution_pages.dart' show StudentProgressPage;
import '../progress/statistics_page.dart' show StatisticsPage;
import '../system_pages.dart';
import '../assessment/avaliacao_fisica_page.dart';
import '../diet/diet_page.dart';
import '../endurance/endurance_hub.dart';
import 'students_logic.dart';
import 'student_history.dart';

enum StudentTab { treinos, evolucao, estatisticas, dieta, avaliacao, historico, financeiro }

const _tabs = [
  (StudentTab.treinos, 'Treinos'),
  (StudentTab.evolucao, 'Evolução'),
  (StudentTab.estatisticas, 'Estatísticas'),
  (StudentTab.dieta, 'Dieta'),
  (StudentTab.avaliacao, 'Avaliação'),
  (StudentTab.historico, 'Histórico'),
  (StudentTab.financeiro, 'Financeiro'),
];

enum _InviteKind { studentPersonal, nutritionistPersonal }

typedef _Pending = ({String id, String name, bool awaitingMyResponse, _InviteKind kind, DateTime? createdAt});

/// `PersonalPlans.razor` (`/alunos`, só personal): quem precisa do personal agora vem
/// primeiro, com o atalho do momento na linha e o resto na ficha. A lista do gestor de
/// academia fica de fora: o papel está desligado (academias), como no route_table.
class PersonalPlansPage extends StatefulWidget {
  const PersonalPlansPage({super.key});

  static const pageSize = 10;

  @override
  State<PersonalPlansPage> createState() => _PersonalPlansPageState();
}

class _PersonalPlansPageState extends State<PersonalPlansPage> {
  late final _api = context.read<ApiClient>();
  late final _links = LinksApi(_api);

  List<StudentRosterItem>? _students;
  List<RosterStatus> _statuses = const [];
  ProfessionalPreferences _prefs = const ProfessionalPreferences();
  List<CareLink>? _trainerLinks;
  List<CareLink> _nutritionistLinks = const [];
  List<AssistedRegistration> _assisted = const [];

  // Abre sempre em "Todos", em ordem alfabética, de 10 em 10.
  String _filter = 'todos';
  final _query = TextEditingController();
  int _page = 1;
  final Set<String> _selected = {};
  String? _confirmEnd;
  bool _composing = false;
  final _message = TextEditingController();
  bool _invitesOpen = false;
  bool _showOldInvites = false;
  InvitationDispatch? _publicInvitation;
  bool _busy = false;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() => _page = 1));
    _message.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final training = TrainingApi(_api);
    final rosterF = DashboardApi(_api).studentRoster();
    final linksF = _links.listTrainerStudent();
    final nutriF = _links.listPersonalNutritionist();
    final assistedF = _links.listAssistedRegistrations();
    final prefsF = training.getProfessionalPreferences();
    // Pagamento atrasado (≥ 3 dias) entra nos alertas. Falha do financeiro só tira o alerta.
    final lateF = _api.call('GET', 'api/financeiro/alunos-atrasados?dias=3',
        parse: (d) => {
              for (final l in d as List) (l as Map<String, dynamic>)['studentId'] as String: l['daysLate'] as int,
            });
    final roster = await rosterF;
    final links = await linksF;
    final nutri = await nutriF;
    final assisted = await assistedF;
    final prefs = await prefsF;
    final late = await lateF;
    if (!mounted) return;
    setState(() {
      // Sem preferências (falha ou conta antiga) valem os limites padrão.
      if (prefs.isSuccess && prefs.value != null) _prefs = prefs.value!;
      if (roster.isSuccess) {
        _students = roster.value!;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final lateDays = late.value ?? const <String, int>{};
        _statuses = [
          for (final s in _students!) evaluateRoster(s, _prefs, today, latePaymentDays: lateDays[s.studentId] ?? 0),
        ];
        _selected.retainAll(_students!.map((s) => s.studentId));
      } else {
        _error = roster.error;
      }
      if (links.isSuccess) {
        _trainerLinks = links.value;
      } else {
        _error ??= links.error;
      }
      if (nutri.isSuccess) {
        _nutritionistLinks = nutri.value!;
      } else {
        _error ??= nutri.error;
      }
      if (assisted.isSuccess) {
        _assisted = assisted.value!;
      } else {
        _error ??= assisted.error;
      }
    });
  }

  // ─── Lista ───

  int _countFor(String filter) =>
      filter == 'conv' ? _pendingCount : _statuses.where((s) => rosterMatches(s, filter)).length;

  List<RosterStatus> get _visible {
    final q = _query.text;
    return _statuses
        .where((s) => rosterMatches(s, _filter))
        .where((s) => TextKey.contains('${s.student.name} ${s.student.objetivo ?? ''} ${s.student.planName ?? ''}', q))
        .toList()
      ..sort((a, b) => TextKey.fold(a.student.name).compareTo(TextKey.fold(b.student.name)));
  }

  int _totalPages(int count) {
    final pages = (count + PersonalPlansPage.pageSize - 1) ~/ PersonalPlansPage.pageSize;
    return pages < 1 ? 1 : pages;
  }

  // ─── Convites ───

  List<_Pending> get _allPendingLinks => [
        for (final l in _trainerLinks ?? const <CareLink>[])
          if (l.status == 'pending')
            (
              id: l.id,
              name: l.studentName,
              awaitingMyResponse: l.awaitingMyResponse,
              kind: _InviteKind.studentPersonal,
              createdAt: l.createdAt
            ),
        for (final l in _nutritionistLinks)
          if (l.status == 'pending')
            (
              id: l.id,
              name: l.nutritionistName,
              awaitingMyResponse: l.awaitingMyResponse,
              kind: _InviteKind.nutritionistPersonal,
              createdAt: l.createdAt
            ),
      ];

  List<AssistedRegistration> get _registrationsPending => _assisted.where((x) => x.status == 'pending').toList();
  List<AssistedRegistration> get _registrationsOld =>
      _assisted.where((x) => x.status != 'pending' && x.status != 'accepted').toList();
  int get _pendingCount => _allPendingLinks.length + _registrationsPending.length;

  static int? _daysSinceNow(DateTime? at) {
    final now = DateTime.now();
    return daysSince(at, DateTime(now.year, now.month, now.day));
  }

  static String _channelLabel(String channel) => channel == 'whatsapp' ? 'WhatsApp' : 'E-mail';

  static String _oldStatusLabel(String status) => switch (status) {
        'cancelled' => 'Cancelado',
        'ended' => 'Vínculo encerrado',
        _ => 'Validação expirada',
      };

  // A listagem mostra o e-mail no lugar do nome quando o convite não tinha nome.
  static String? _nameOf(AssistedRegistration r) => r.name == r.email ? null : r.name;

  // ─── Ações ───

  void _clearMessages() => setState(() {
        _error = null;
        _info = null;
      });

  Future<void> _run(Future<ApiResult<Object?>> Function() action, String success, {bool reload = true}) async {
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _info = success;
      } else {
        _error = result.error;
      }
    });
    if (result.isSuccess && reload) await _load();
  }

  void _setFilter(String key) => setState(() {
        _filter = key;
        _page = 1;
        _confirmEnd = null;
        if (key == 'conv') _invitesOpen = true;
      });

  void _toggleSelect(String id, bool on) => setState(() {
        on ? _selected.add(id) : _selected.remove(id);
        if (_selected.isEmpty) _composing = false;
      });

  String _bulkHref(String page) => '/$page?${_selected.map((id) => 'aluno=$id').join('&')}';

  Future<void> _sendMessage() async {
    final text = _message.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final result = await _links.sendStudentMessage(_selected.toList(), text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      final sent = result.value!;
      _info = sent == 1 ? 'Mensagem enviada para 1 aluno.' : 'Mensagem enviada para $sent alunos.';
      _message.clear();
      _composing = false;
    });
  }

  Future<void> _endLink(StudentRosterItem student) async {
    final linkId = student.linkId;
    if (linkId == null) return;
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final result = student.linkKind == 'nutricionista'
        ? await _links.personalNutritionist(linkId, 'end')
        : await _links.trainerStudent(linkId, 'end');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _confirmEnd = null;
    });
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() {
      _selected.remove(student.studentId);
      _info = 'Vínculo encerrado.';
    });
    await _load();
  }

  Future<void> _respond(_Pending p, bool accept) => _run(
        () => p.kind == _InviteKind.studentPersonal
            ? _links.trainerStudent(p.id, accept ? 'accept' : 'reject')
            : _links.personalNutritionist(p.id, accept ? 'accept' : 'reject'),
        accept ? 'Convite aceito.' : 'Convite recusado.',
      );

  Future<void> _cancelPending(_Pending p) async {
    if (!await askConfirmation(context, title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite?')) {
      return;
    }
    setState(() => _busy = true);
    final result = p.kind == _InviteKind.studentPersonal
        ? await _links.trainerStudent(p.id, 'cancel')
        : await _links.personalNutritionist(p.id, 'cancel');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = 'Não foi possível cancelar o convite.';
      } else {
        _info = 'Convite cancelado.';
      }
    });
    if (result.isSuccess) await _load();
  }

  Future<void> _cancelAssisted(String id) async {
    if (!await askConfirmation(context,
        title: 'Cancelar convite', message: 'Confirma o cancelamento deste convite de cadastro?')) {
      return;
    }
    final result = await _links.cancelAssistedInvitation(id);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() => _info = 'Convite cancelado.');
    await _load();
  }

  Future<void> _resendAssisted(AssistedRegistration r) => _run(
        () => r.studentId == null
            ? _links.inviteTrainerStudent(r.email, targetName: _nameOf(r))
            : _links.resendVerification(r.email),
        'E-mail reenviado.',
      );

  Future<InvitationDispatch?> _invite(String email, String? name) async {
    setState(() => _busy = true);
    final result = await _links.inviteTrainerStudent(email, targetName: name);
    if (!mounted) return null;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return null;
    }
    await _load();
    return result.value;
  }

  Future<void> _inviteAgain(AssistedRegistration r) async {
    _clearMessages();
    final invitation = await _invite(r.email, _nameOf(r));
    if (invitation != null && mounted) setState(() => _info = invitation.message);
  }

  Future<InvitationDispatch?> _preparePublicInvitation() async {
    _clearMessages();
    if (_publicInvitation != null) return _publicInvitation;
    setState(() => _busy = true);
    final result = await _links.createPublicInvitation();
    if (!mounted) return null;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return null;
    }
    return _publicInvitation = result.value;
  }

  Future<void> _openAssistedRegistration() async {
    final message = await showAssistedRegistration(context, _links);
    if (message == null || !mounted) return;
    setState(() => _info = message);
    await _load();
  }

  // ─── Ficha ───

  Future<void> _openSheet(RosterStatus status, StudentTab tab, {bool startCreating = false, bool endurance = false}) {
    final student = status.student;
    var current = tab, creating = startCreating, inEndurance = endurance;
    return showSideDrawer<void>(
      context,
      title: student.name,
      subtitle: (student.objetivo ?? '').trim().isEmpty ? 'Objetivo não informado' : student.objetivo,
      builder: (sheet) => StatefulBuilder(builder: (sheet, setSheet) {
        final c = sheet.colors;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KpiRow(items: [
              ('Semana', TextSpan(text: status.weekTarget == 0 ? '—' : '${status.weekDone}/${status.weekTarget}')),
              (
                'Último treino',
                TextSpan(
                    text: switch (status.lastWorkoutDays) {
                  null => 'nunca',
                  0 => 'hoje',
                  final d => '$d d',
                })
              ),
              ('Avaliação', TextSpan(text: status.assessmentAgeDays == null ? '—' : '${status.assessmentAgeDays} d')),
            ]),
            StudentAlertBadges(status: status, hideWhenFine: true),
            const SizedBox(height: AppSpace.x2),
            Container(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.border))),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (key, label) in _tabs)
                      _SheetTab(
                        label: label,
                        selected: current == key,
                        onTap: () => setSheet(() {
                          current = key;
                          creating = false;
                        }),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.x2),
            KeyedSubtree(
              key: ValueKey((student.studentId, current)),
              child: _tabBody(sheet, student, current, creating, inEndurance, (v) => setSheet(() {
                    inEndurance = v;
                    creating = false;
                  })),
            ),
          ],
        );
      }),
    );
  }

  Widget _tabBody(BuildContext context, StudentRosterItem student, StudentTab tab, bool startCreating, bool endurance,
      ValueChanged<bool> enduranceChanged) {
    final c = context.colors;
    switch (tab) {
      case StudentTab.treinos:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TrainingKindTabs(endurance: endurance, enduranceChanged: enduranceChanged),
            const SizedBox(height: AppSpace.x2),
            if (endurance)
              EnduranceHub(ownerId: student.studentId, heading: false)
            else ...[
              if (student.planId == null) ...[
                Text.rich(
                  TextSpan(children: [
                    const TextSpan(text: 'Este aluno ainda não tem plano. Monte do zero (já vem com o seu padrão) ou '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(context).pop();
                          this.context.go('/biblioteca-treinos?aluno=${student.studentId}');
                        },
                        child: Text('aplique um da biblioteca',
                            style: TextStyle(color: c.textMuted, decoration: TextDecoration.underline)),
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ]),
                  style: TextStyle(color: c.textMuted),
                ),
                const SizedBox(height: AppSpace.x2),
              ],
              StudentPlansPage(studentId: student.studentId, embedded: true, startCreating: startCreating),
            ],
          ],
        );
      case StudentTab.evolucao:
        return StudentProgressPage(studentId: student.studentId, embedded: true);
      case StudentTab.estatisticas:
        return StatisticsPage(studentId: student.studentId, embedded: true);
      case StudentTab.dieta:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (student.hasNutritionist) ...[
              Text('A dieta é da nutricionista vinculada: você vê, mas não edita.', style: TextStyle(color: c.textMuted)),
              const SizedBox(height: AppSpace.x2),
            ],
            DietPage(key: ValueKey(student.studentId), ownerId: student.studentId, embedded: true),
          ],
        );
      case StudentTab.financeiro:
        return const EmptyState(
            compact: true,
            iconName: 'info-circle',
            description: 'Em breve: mensalidade, pagamentos e pendências deste aluno.');
      case StudentTab.historico:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StudentWorkoutHistory(studentId: student.studentId),
            const SizedBox(height: AppSpace.x3),
            Semantics(
              header: true,
              child: Text('Planos montados', style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: AppSpace.x1),
            StudentPlanHistory(studentId: student.studentId),
          ],
        );
      case StudentTab.avaliacao:
        return AvaliacaoFisicaPage(key: ValueKey(student.studentId), studentId: student.studentId, embedded: true);
    }
  }

  Future<void> _openInvite() async {
    _clearMessages();
    final name = TextEditingController(), email = TextEditingController();
    var copied = false;
    await showSideDrawer<void>(
      context,
      title: 'Convidar aluno',
      subtitle: 'O aluno cria a conta e já fica vinculado a você.',
      builder: (drawer) => StatefulBuilder(builder: (drawer, setDrawer) {
        final c = drawer.colors;
        Future<void> byEmail() async {
          _clearMessages();
          final address = email.text.trim().toLowerCase();
          if (address.isEmpty) {
            setState(() => _error = 'Informe o e-mail do aluno.');
            setDrawer(() {});
            return;
          }
          final targetName = name.text.trim().isEmpty ? null : name.text.trim();
          setDrawer(() {});
          final invitation = await _invite(address, targetName);
          if (invitation == null || !mounted) {
            if (drawer.mounted) setDrawer(() {});
            return;
          }
          setState(() => _info = invitation.message);
          if (drawer.mounted) Navigator.of(drawer).pop();
        }

        Future<void> byWhatsapp() async {
          final invitation = await _preparePublicInvitation();
          final url = invitation?.whatsappUrl;
          if (url == null) {
            if (invitation != null) {
              setState(() => _error = 'Este aluno já possui cadastro; o convite foi enviado dentro do aplicativo.');
            }
          } else if (!await openExternal(url) && mounted) {
            setState(() => _error = 'Não foi possível abrir o WhatsApp. Tente novamente.');
          }
          if (drawer.mounted) setDrawer(() {});
        }

        Future<void> copyLink() async {
          final invitation = await _preparePublicInvitation();
          final url = invitation?.registrationUrl;
          if (url == null) {
            if (invitation != null) {
              setState(() => _error = 'Este aluno já possui cadastro e não precisa de link de criação de conta.');
            }
          } else {
            await Clipboard.setData(ClipboardData(text: url));
            copied = true;
          }
          if (drawer.mounted) setDrawer(() {});
        }

        final url = _publicInvitation?.registrationUrl;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x2,
          children: [
            if (_error != null) AlertBox(_error!),
            AppTextField(label: 'Nome (opcional)', controller: name, maxLength: 100, enabled: !_busy),
            AppTextField(
              label: 'E-mail',
              controller: email,
              maxLength: 320,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              onSubmitted: (_) => byEmail(),
            ),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton.primary(label: _busy ? 'Enviando...' : 'Enviar por e-mail', onPressed: _busy ? null : byEmail),
              AppButton(label: 'Enviar por WhatsApp', onPressed: _busy ? null : byWhatsapp),
            ]),
            Container(
              padding: const EdgeInsets.only(top: AppSpace.x3),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.x2,
                children: [
                  const PerfEyebrow('Link de convite'),
                  Text('Quem abrir o link cria a conta e fica vinculado a você.', style: TextStyle(color: c.textMuted)),
                  if (url != null)
                    Semantics(
                      label: 'Link de convite',
                      child: AppTextField(controller: TextEditingController(text: url), readOnly: true, monoText: true),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton(label: copied ? 'Link copiado' : 'Copiar link', onPressed: _busy ? null : copyLink),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
    name.dispose();
    email.dispose();
  }

  // ─── Tela ───

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final students = _students;
    final showBulk = _selected.isNotEmpty && _filter != 'conv';
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
            children: [
              const PageTitle('Meus alunos'),
              if (students != null)
                Builder(builder: (context) {
                  final attention = _statuses.where((s) => s.needsAttention).length;
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${students.length}', style: mono(context, color: c.textMuted)),
                        TextSpan(text: ' ${students.length == 1 ? 'aluno vinculado' : 'alunos vinculados'} · '),
                        TextSpan(text: '$attention', style: mono(context, color: c.textMuted)),
                        TextSpan(text: ' ${attention == 1 ? 'precisa' : 'precisam'} de atenção'),
                      ]),
                      style: TextStyle(color: c.textMuted),
                    ),
                  );
                }),
              const SizedBox(height: AppSpace.x2),
              Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                AppButton(label: 'Cadastrar aluno', onPressed: _openAssistedRegistration),
                AppButton.primary(label: 'Convidar aluno', onPressed: _openInvite),
              ]),
              const SizedBox(height: AppSpace.x2),
              if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x1)],
              if (_info != null) ...[AlertBox(_info!, kind: AlertKind.info), const SizedBox(height: AppSpace.x1)],
              if (students == null) const Skeleton.cards() else ..._list(students),
            ],
          ),
        ),
        if (showBulk) _bulkBar(),
      ],
    );
  }

  List<Widget> _list(List<StudentRosterItem> students) {
    final c = context.colors;
    final visible = _visible;
    final totalPages = _totalPages(visible.length);
    final page = _page > totalPages ? totalPages : _page;
    final items = visible.skip((page - 1) * PersonalPlansPage.pageSize).take(PersonalPlansPage.pageSize).toList();
    return [
      Semantics(
        container: true,
        label: 'Filtrar alunos',
        child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          for (final (key, label) in rosterFilters(_prefs))
            ChipButton(
              selected: _filter == key,
              onPressed: () => _setFilter(key),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: label),
                TextSpan(text: '  ${_countFor(key)}', style: const TextStyle(fontFamily: AppFonts.mono)),
              ])),
            ),
        ]),
      ),
      const SizedBox(height: AppSpace.x2),
      if (_filter != 'conv') ...[
        Semantics(
          label: 'Buscar aluno',
          child: AppTextField(
            controller: _query,
            hint: 'Buscar por nome, objetivo ou plano',
            textInputAction: TextInputAction.search,
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        if (students.isEmpty)
          const AppCard(
            outlined: true,
            child: EmptyState(
                compact: true, iconName: 'group', description: 'Nenhum aluno vinculado. Use Convidar aluno para começar.'),
          )
        else ...[
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x3),
                    child: Text(
                      _filter == 'att' && _query.text.trim().isEmpty
                          ? 'Nenhum aluno precisando de atenção agora. Bom sinal.'
                          : 'Nenhum aluno neste filtro.',
                      style: TextStyle(color: c.textMuted),
                    ),
                  ),
                for (final (i, s) in items.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: c.border),
                  _row(s),
                ],
              ],
            ),
          ),
          if (totalPages > 1)
            NumberPager(
              label: 'Páginas de alunos',
              page: page,
              pages: [for (var n = 1; n <= totalPages; n++) n],
              totalPages: totalPages,
              onPage: (n) => setState(() => _page = n),
            ),
        ],
      ],
      const SizedBox(height: AppSpace.x3),
      _invites(),
    ];
  }

  /// `.mya-row` em cartão (o celular fica sempre abaixo dos 860 px do APP): quem em cima,
  /// as quatro células em 2×2 com o rótulo em cima e as ações embaixo.
  Widget _row(RosterStatus s) {
    final c = context.colors;
    final student = s.student;
    final selected = _selected.contains(student.studentId);
    Widget cell(String label, List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label.toUpperCase(), style: TextStyle(color: c.textFaint, fontSize: 10.9, letterSpacing: 0.4)),
            ...children,
          ],
        );
    Text b(String text, {Color? color, bool isMono = false}) => Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: isMono
              ? mono(context, weight: FontWeight.w600, color: color ?? c.text)
              : TextStyle(color: color ?? c.text, fontWeight: FontWeight.w600),
        );
    Text small(String text, Color color) => Text(text, style: TextStyle(color: color, fontSize: 12.5));

    final plan = cell('Plano atual', [
      if (student.planName == null) ...[b('Sem plano', color: c.textFaint), small('aplique um da biblioteca', c.textMuted)]
      else ...[
        b(student.planName!),
        small('atualizado ${ago(s.planAgeDays)}', s.has(RosterAlertKind.stalePlan) ? c.warningText : c.textMuted),
      ],
    ]);
    final week = cell('Semana', [
      if (s.weekTarget == 0)
        small('—', c.textMuted)
      else
        Semantics(
          label: '${s.weekDone} de ${s.weekTarget} treinos na semana',
          excludeSemantics: true,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < s.weekTarget; i++)
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: i < s.weekDone ? c.textMuted : null,
                    border: Border.all(color: i < s.weekDone ? c.textMuted : c.textFaint),
                    shape: BoxShape.circle,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text('${s.weekDone}/${s.weekTarget}', style: mono(context, size: 12.8, color: c.textMuted)),
              ),
            ],
          ),
        ),
    ]);
    final last = s.lastWorkoutDays;
    final lastCell = cell('Último treino', [
      if (last == null)
        b('Nunca', color: c.textFaint)
      else ...[
        b(last == 0 ? 'Hoje' : 'há $last ${last == 1 ? 'dia' : 'dias'}', isMono: true),
        if (s.has(RosterAlertKind.inactive)) small('parado', c.dangerText),
      ],
    ]);
    final age = s.assessmentAgeDays;
    final assessment = cell('Avaliação', [
      if (age == null) ...[b('Nunca', color: c.textFaint), small('fazer a 1ª', c.warningText)]
      else if (age > _prefs.alertAssessmentDays) ...[b('há $age dias', isMono: true), small('vencida', c.warningText)]
      else ...[b('em ${_prefs.alertAssessmentDays - age} dias', isMono: true), small('próxima', c.textMuted)],
    ]);

    final whatsapp = rosterWhatsappLink(s);
    final shortcut = s.shortcut;
    Widget? shortcutButton;
    if (shortcut != null) {
      shortcutButton = ChipButton(
        onPressed: () => switch (shortcut.kind) {
          ShortcutKind.whatsapp => openExternal(whatsapp),
          ShortcutKind.updatePlan => context.go('/treinos/${student.planId}?editar=true'),
          ShortcutKind.scheduleAssessment => context.go('/agenda?aluno=${student.studentId}&tipo=avaliacao'),
          ShortcutKind.buildPlan => _openSheet(s, StudentTab.treinos, startCreating: true),
        },
        child: Text(shortcut.text),
      );
    }

    return Container(
      color: selected ? c.accentSoft : null,
      padding: const EdgeInsets.all(AppSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 40,
                child: Checkbox(
                  value: selected,
                  activeColor: c.accent,
                  semanticLabel: 'Selecionar ${student.name}',
                  onChanged: (on) => _toggleSelect(student.studentId, on == true),
                ),
              ),
              const SizedBox(width: AppSpace.x2),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
                        child: Text(rosterInitials(student.name),
                            style: TextStyle(color: c.sand, fontSize: 12.8, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: AppSpace.x2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(student.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                          if ((student.objetivo ?? '').trim().isEmpty)
                            small('objetivo não informado', c.textFaint)
                          else
                            Text(student.objetivo!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: c.textMuted, fontSize: 12.5)),
                          StudentAlertBadges(status: s),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          Padding(
            padding: const EdgeInsets.only(left: 40),
            child: Column(
              spacing: AppSpace.x1,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: plan),
                  const SizedBox(width: AppSpace.x2),
                  Expanded(child: week),
                ]),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: lastCell),
                  const SizedBox(width: AppSpace.x2),
                  Expanded(child: assessment),
                ]),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          Row(
            children: [
              if (shortcutButton != null) Flexible(child: shortcutButton),
              const Spacer(),
              ChipButton(onPressed: () => _openSheet(s, StudentTab.treinos), child: const Text('Abrir ficha')),
              const SizedBox(width: AppSpace.x1),
              _moreMenu(s, whatsapp),
            ],
          ),
          if (_confirmEnd == student.studentId)
            Container(
              margin: const EdgeInsets.only(top: AppSpace.x1),
              padding: const EdgeInsets.all(AppSpace.x2),
              decoration: BoxDecoration(
                color: c.dangerBg,
                border: Border.all(color: c.dangerText),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Semantics(
                container: true,
                label: 'Confirmar encerramento',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.x2,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Encerrar o vínculo com '),
                        TextSpan(text: student.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(
                            text: '? Ele deixa de ver os treinos e a dieta que você prescreveu. O histórico fica guardado.'),
                      ]),
                      style: TextStyle(color: c.text),
                    ),
                    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                      ChipButton(onPressed: () => setState(() => _confirmEnd = null), child: const Text('Cancelar')),
                      AppButton.danger(label: 'Encerrar vínculo', onPressed: _busy ? null : () => _endLink(student)),
                    ]),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// `.mya-more`: abas da ficha, Endurance, WhatsApp e encerrar vínculo.
  Widget _moreMenu(RosterStatus s, String? whatsapp) {
    final c = context.colors;
    PopupMenuItem<VoidCallback> item(String label, VoidCallback action, {Color? color}) => PopupMenuItem(
          value: action,
          child: Text(label, style: TextStyle(color: color ?? c.text)),
        );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Mais ações para ${s.student.name}',
      color: c.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final (key, label) in _tabs) item(label, () => _openSheet(s, key)),
        item('Endurance', () => _openSheet(s, StudentTab.treinos, endurance: true)),
        if (whatsapp != null) ...[
          const PopupMenuDivider(),
          item('Chamar no WhatsApp', () => openExternal(whatsapp)),
        ],
        if (s.student.linkId != null) ...[
          const PopupMenuDivider(),
          item('Encerrar vínculo…', () => setState(() => _confirmEnd = s.student.studentId), color: c.dangerText),
        ],
      ],
      child: Container(
        width: kMinTouch,
        height: kMinTouch,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Text('⋯', style: TextStyle(color: c.text, fontSize: 17.6, height: 1)),
      ),
    );
  }

  /// `.mya-bulk`: preso ao rodapé enquanto houver seleção.
  Widget _bulkBar() {
    final c = context.colors;
    final n = _selected.length;
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x2),
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: SafeArea(
        top: false,
        child: Semantics(
          container: true,
          label: 'Ações em lote',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.x1,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '$n', style: mono(context, weight: FontWeight.w700, color: c.text)),
                  TextSpan(text: ' ${n == 1 ? 'aluno selecionado' : 'alunos selecionados'}'),
                ]),
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
              ),
              Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
                ChipButton(
                    onPressed: () => context.go(_bulkHref('biblioteca-treinos')),
                    child: const Text('Aplicar treino da biblioteca')),
                ChipButton(
                    selected: _composing,
                    onPressed: () => setState(() => _composing = !_composing),
                    child: const Text('Enviar mensagem')),
                ChipButton(
                    onPressed: () => context.go('${_bulkHref('agenda')}&tipo=avaliacao'),
                    child: const Text('Agendar avaliação')),
                ChipButton(
                  onPressed: () => setState(() {
                    _selected.clear();
                    _composing = false;
                  }),
                  child: const Text('Limpar seleção'),
                ),
              ]),
              if (_composing) ...[
                AppTextField(
                  label: 'Mensagem (vai no sino do app e por e-mail)',
                  controller: _message,
                  maxLines: 3,
                  minLines: 3,
                  maxLength: 500,
                ),
                Row(children: [
                  Text('${_message.text.length}/500', style: mono(context, size: 12.5, color: c.textMuted)),
                  const Spacer(),
                  AppButton.primary(
                    label: _busy ? 'Enviando...' : 'Enviar',
                    onPressed: _busy || _message.text.trim().isEmpty ? null : _sendMessage,
                  ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// `.mya-invites`: convites num bloco só, recolhido.
  Widget _invites() {
    final c = context.colors;
    final received = _allPendingLinks.where((x) => x.awaitingMyResponse).toList();
    final sent = _allPendingLinks.where((x) => !x.awaitingMyResponse).toList();
    final regPending = _registrationsPending;
    final old = _registrationsOld;
    final pending = _pendingCount;
    Widget row({required Widget who, Widget? status, required List<Widget> actions, bool isOld = false}) => Opacity(
          opacity: isOld ? 0.75 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                who,
                ?status,
                Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: actions),
              ],
            ),
          ),
        );
    Widget who(String name, String detail) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
            Text(detail, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          ],
        );
    Widget statusText(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13.6));

    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _invitesOpen,
            child: InkWell(
              onTap: () => setState(() => _invitesOpen = !_invitesOpen),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text('Convites', style: TextStyle(color: c.text, fontSize: 18.4, fontWeight: FontWeight.w800)),
                    const SizedBox(width: AppSpace.x2),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '$pending', style: mono(context, color: c.textMuted)),
                          TextSpan(text: ' ${pending == 1 ? 'pendente' : 'pendentes'}'),
                        ]),
                        style: TextStyle(color: c.textMuted),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _invitesOpen ? 0.25 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Text('›', style: TextStyle(color: c.textMuted, fontSize: 20)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_invitesOpen) ...[
            if (received.isNotEmpty) ...[
              const SizedBox(height: AppSpace.x1),
              Text('Aguardando sua resposta', style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
              for (final inv in received)
                row(who: who(inv.name, 'enviou um convite'), actions: [
                  ChipButton(onPressed: _busy ? null : () => _respond(inv, true), child: const Text('Aceitar')),
                  ChipButton(onPressed: _busy ? null : () => _respond(inv, false), child: const Text('Recusar')),
                ]),
            ],
            for (final inv in sent)
              row(
                who: who(inv.name, 'no app · enviado ${ago(_daysSinceNow(inv.createdAt))}'),
                status: statusText('Aguardando resposta'),
                actions: [ChipButton(onPressed: _busy ? null : () => _cancelPending(inv), child: const Text('Cancelar'))],
              ),
            for (final r in regPending)
              row(
                who: who(r.name, '${_channelLabel(r.channel)} · enviado ${ago(_daysSinceNow(r.createdAt))}'),
                status: statusText('Aguardando validação do e-mail'),
                actions: [
                  ChipButton(onPressed: _busy ? null : () => _resendAssisted(r), child: const Text('Reenviar')),
                  ChipButton(
                      onPressed: _busy ? null : () => _cancelAssisted(r.invitationId), child: const Text('Cancelar')),
                ],
              ),
            if (pending == 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.x1),
                child: Text('Nenhum convite pendente.', style: TextStyle(color: c.textMuted)),
              ),
            if (old.isNotEmpty) ...[
              const SizedBox(height: AppSpace.x2),
              Align(
                alignment: Alignment.centerLeft,
                child: ChipButton(
                  onPressed: () => setState(() => _showOldInvites = !_showOldInvites),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${_showOldInvites ? 'Esconder' : 'Mostrar'} expirados e cancelados ('),
                    TextSpan(text: '${old.length}', style: const TextStyle(fontFamily: AppFonts.mono)),
                    const TextSpan(text: ')'),
                  ])),
                ),
              ),
              if (_showOldInvites)
                for (final r in old)
                  row(
                    isOld: true,
                    who: who(r.name, '${_channelLabel(r.channel)} · ${ago(_daysSinceNow(r.createdAt))}'),
                    status: statusText(_oldStatusLabel(r.status)),
                    actions: [
                      ChipButton(onPressed: _busy ? null : () => _inviteAgain(r), child: const Text('Convidar de novo')),
                    ],
                  ),
            ],
          ],
        ],
      ),
    );
  }
}

/// `.mya-tabs button`: aba com linha terracota embaixo quando ativa.
class _SheetTab extends StatelessWidget {
  const _SheetTab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: selected ? c.accent : Colors.transparent)),
          ),
          child: Text(label, style: TextStyle(color: selected ? c.text : c.textMuted)),
        ),
      ),
    );
  }
}
