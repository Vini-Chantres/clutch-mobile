import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/main_shell.dart' show goBackTo;
import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/dashboard_api.dart';
import '../../api/finance_api.dart';
import '../../api/links_api.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../finance/finance_models.dart' show LateStudent;
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/plan_editing.dart';
import '../../training/text_key.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/atendimento_picker.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/side_drawer.dart';
import '../links/former_clients_drawer.dart';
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

/// `PersonalPlans.razor` (`/alunos`, só personal): lista compacta (PROMPT 13) com atendimento,
/// alertas em código curto e o resto no ⋯ e na ficha. A lista do gestor de
/// academia fica de fora: o papel está desligado (academias), como no route_table.
class PersonalPlansPage extends StatefulWidget {
  const PersonalPlansPage({super.key, this.sheet, this.tab});

  /// Ficha aberta pelo endereço (`/alunos?ficha=…&aba=…`): é para onde volta o Voltar das telas do aluno.
  final String? sheet, tab;

  // 25 por página (PROMPT 13): 39 alunos cabem em duas páginas.
  static const pageSize = 25;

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

  // Abre sempre em "Todos", em ordem alfabética, de 25 em 25.
  String _filter = 'todos';
  // Atendimento (PROMPT 13): "todos", "Presencial", "Online", "Hibrido" ou "sem"; combina com _filter.
  String _mode = 'todos';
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
  void didUpdateWidget(PersonalPlansPage old) {
    super.didUpdateWidget(old);
    if (old.sheet != widget.sheet) _openFromAddress();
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
    final lateF = FinanceApi(_api).lateStudents(3);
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
        final lateDays = {for (final l in late.value ?? const <LateStudent>[]) l.studentId: l.daysLate};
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
    _openFromAddress();
  }

  // ─── Lista ───

  int _countFor(String filter) => filter == 'conv'
      ? _pendingCount
      : _statuses.where((s) => rosterMatchesMode(s, _mode) && rosterMatches(s, filter)).length;

  int _countForMode(String mode) => _statuses.where((s) => rosterMatchesMode(s, mode)).length;

  List<RosterStatus> get _visible {
    final q = _query.text;
    return _statuses
        .where((s) => rosterMatchesMode(s, _mode) && rosterMatches(s, _filter))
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

  void _setMode(String key) => setState(() {
        _mode = key;
        if (_filter == 'conv') _filter = 'todos';
        _page = 1;
        _confirmEnd = null;
      });

  // Os chips de atenção ligam e desligam: tocar no ativo volta a "todos".
  void _toggleFilter(String key) => _setFilter(_filter == key ? 'todos' : key);

  /// Ficha (um aluno) e lote: grava na API e troca só o campo na lista, sem recarregar tudo.
  Future<bool> _setAtendimento(List<String> studentIds, String? atendimento) async {
    setState(() {
      _error = null;
      _info = null;
      _busy = true;
    });
    final result = await _links.setAtendimento(studentIds, atendimento);
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      final ids = studentIds.toSet();
      _statuses = [
        for (final st in _statuses)
          ids.contains(st.student.studentId) && st.student.linkKind == 'aluno'
              ? RosterStatus(
                  student: st.student.withAtendimento(atendimento),
                  alerts: st.alerts,
                  score: st.score,
                  shortcut: st.shortcut,
                  planAgeDays: st.planAgeDays,
                  lastWorkoutDays: st.lastWorkoutDays,
                  assessmentAgeDays: st.assessmentAgeDays,
                  weekDone: st.weekDone,
                  weekTarget: st.weekTarget,
                )
              : st,
      ];
      _students = [for (final st in _statuses) st.student];
      if (ids.length > 1) {
        final updated = result.value!;
        _info = updated == 1 ? 'Atendimento marcado em 1 aluno.' : 'Atendimento marcado em $updated alunos.';
      }
    });
    return result.isSuccess;
  }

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

  Future<InvitationDispatch?> _invite(String email, String? name, {String? atendimento}) async {
    setState(() => _busy = true);
    final result = await _links.inviteTrainerStudent(email, targetName: name, atendimento: atendimento);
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
    final message = await showAssistedRegistration(context, _links, showAtendimento: true);
    if (message == null || !mounted) return;
    setState(() => _info = message);
    await _load();
  }

  // ─── Ficha ───

  bool _sheetOpen = false;

  bool get _hasAddress => (currentAddress(context) ?? '').startsWith('/alunos');

  /// Depois do quadro: o endereço muda no meio da montagem da tela.
  void _openFromAddress() {
    final id = widget.sheet;
    if (id == null || _sheetOpen || _students == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _sheetOpen || widget.sheet != id) return;
      final status = _statuses.where((s) => s.student.studentId == id).firstOrNull;
      if (status == null) return goBackTo(context, '/alunos');
      _openSheet(status, StudentTab.values.asNameMap()[widget.tab] ?? StudentTab.treinos, endurance: widget.tab == 'endurance');
    });
  }

  Future<void> _openSheet(RosterStatus status, StudentTab tab, {bool startCreating = false, bool endurance = false}) async {
    final id = status.student.studentId;
    if (_hasAddress && widget.sheet != id) context.go(studentSheet(id, endurance ? 'endurance' : tab.name));
    _sheetOpen = true;
    await _showSheet(status, tab, startCreating, endurance);
    _sheetOpen = false;
    // Fechou a ficha (e não saiu dela por um link): o endereço volta à lista.
    if (mounted && widget.sheet == id && _hasAddress && !currentAddress(context)!.startsWith('/alunos/')) goBackTo(context, '/alunos');
  }

  Future<void> _showSheet(RosterStatus status, StudentTab tab, bool startCreating, bool endurance) {
    final student = status.student;
    var current = tab, creating = startCreating, inEndurance = endurance;
    var atendimento = student.atendimento;
    // Trocar de aba fica no mesmo nível: não vira mais um passo do Voltar.
    void address() {
      if (_hasAddress) goBackTo(context, studentSheet(student.studentId, current == StudentTab.treinos && inEndurance ? 'endurance' : current.name));
    }

    return showSideDrawer<void>(
      context,
      title: student.name,
      subtitle: (student.objetivo ?? '').trim().isEmpty ? 'Objetivo não informado' : student.objetivo,
      expandable: true,
      keepScroll: true,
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
            if (student.linkKind == 'aluno') ...[
              const SizedBox(height: AppSpace.x2),
              AtendimentoPicker(
                label: 'Atendimento',
                value: atendimento,
                disabled: _busy,
                onChanged: (v) async {
                  if (await _setAtendimento([student.studentId], v) && sheet.mounted) setSheet(() => atendimento = v);
                },
              ),
            ],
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
                          address();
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
                    address();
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
    String? atendimento;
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
          final invitation = await _invite(address, targetName, atendimento: atendimento);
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
            AtendimentoPicker(value: atendimento, disabled: _busy, onChanged: (v) => setDrawer(() => atendimento = v)),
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
                AppButton(label: 'Ex-alunos', onPressed: () => showFormerClients(context)),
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
      _modes(),
      const SizedBox(height: AppSpace.x2),
      Semantics(
        container: true,
        label: 'Filtrar alunos',
        child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          for (final (key, label) in rosterFilters(_prefs))
            ChipButton(
              selected: _filter == key,
              onPressed: () => _toggleFilter(key),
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
                      _filter == 'att' && _mode == 'todos' && _query.text.trim().isEmpty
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
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.x1),
            child: Text.rich(
              TextSpan(children: [
                for (final (i, (code, text)) in _legend.indexed) ...[
                  if (i > 0) const TextSpan(text: ' · '),
                  TextSpan(text: code, style: const TextStyle(fontFamily: AppFonts.mono)),
                  TextSpan(text: ' $text'),
                ],
              ]),
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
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

  static const _legend = [
    ('14d', 'parado há 14 dias'),
    ('0×', 'nunca treinou'),
    ('7s', 'plano há 7 semanas'),
    ('AV', 'avaliação'),
    ('∅', 'sem plano'),
    ('↔', 'lados diferentes'),
    ('⚠', 'alerta na autoavaliação'),
    ('↓', 'adesão baixa'),
    ('DN', 'sem nascimento'),
    (r'R$', 'pagamento atrasado'),
  ];

  /// `.mya-modes`: chave segmentada de atendimento acima dos chips de atenção.
  Widget _modes() {
    final c = context.colors;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Semantics(
          container: true,
          label: 'Filtrar por atendimento',
          child: Wrap(children: [
            for (final (i, (key, label)) in rosterModes.indexed)
              Semantics(
                button: true,
                selected: _mode == key,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _setMode(key),
                  child: AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.quick),
                    constraints: const BoxConstraints(minHeight: kMinTouch),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
                    decoration: BoxDecoration(
                      color: _mode == key ? c.accent : null,
                      border: i == 0 ? null : Border(left: BorderSide(color: c.border)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(label,
                          style: TextStyle(
                              color: _mode == key ? c.onAccent : c.textMuted, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 4),
                      Text('${_countForMode(key)}', style: mono(context, color: _mode == key ? c.onAccent : c.textMuted)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  /// `.mya-row` em cartão (o celular fica sempre abaixo dos 900 px do APP): quem em cima, as
  /// seis células em 2×3 com o rótulo em cima e as ações embaixo. Tocar no cartão abre a ficha.
  Widget _row(RosterStatus s) {
    final c = context.colors;
    final student = s.student;
    final selected = _selected.contains(student.studentId);
    Widget cell(String label, Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label.toUpperCase(), style: TextStyle(color: c.textFaint, fontSize: 10.9, letterSpacing: 0.4)),
            child,
          ],
        );
    Text t(String text, {Color? color, bool isMono = false}) => Text(
          text,
          style: isMono ? mono(context, size: 14, color: color ?? c.text) : TextStyle(color: color ?? c.text, fontSize: 14),
        );
    Widget pill(String text, Color color, {required String tip, bool isMono = false}) => Tooltip(
          message: tip,
          child: Semantics(
            label: tip,
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                border: Border.all(color: color),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(text,
                  style: isMono
                      ? mono(context, size: 11.5, weight: FontWeight.w600, color: color).copyWith(height: 20 / 11.5)
                      : TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600, height: 20 / 11.5)),
            ),
          ),
        );

    final mode = atendimentoLabel(student.atendimento);
    final atend = cell(
        'Atendimento',
        mode == null
            ? t('—', color: c.textFaint)
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                decoration: BoxDecoration(
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(mode, style: TextStyle(color: c.text, fontSize: 12, height: 22 / 12)),
              ));
    final plan = cell('Plano', student.planName == null ? t('—', color: c.textFaint) : t(student.planName!));
    final week = cell(
      'Semana',
      s.weekTarget == 0
          ? t('—', color: c.textFaint)
          : Semantics(
              label: '${s.weekDone} de ${s.weekTarget} treinos na semana',
              excludeSemantics: true,
              child: Wrap(spacing: 4, runSpacing: 4, children: [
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
              ]),
            ),
    );
    final last = s.lastWorkoutDays;
    final lastCell = cell(
        'Último treino',
        switch (last) {
          null => t('nunca', color: c.textFaint, isMono: true),
          0 => t('hoje', isMono: true),
          1 => t('ontem', isMono: true),
          final d => t('há $d d', isMono: true, color: s.has(RosterAlertKind.inactive) ? c.dangerText : null),
        });
    final age = s.assessmentAgeDays;
    final assessment = cell(
        'Avaliação',
        age == null
            ? t('fazer a 1ª', color: c.warningText, isMono: true)
            : age > _prefs.alertAssessmentDays
                ? t('vencida', color: c.warningText, isMono: true)
                : t('em ${_prefs.alertAssessmentDays - age} dias', isMono: true));
    final alerts = cell(
      'Alertas',
      Wrap(spacing: 4, runSpacing: 4, children: [
        if (s.alerts.isEmpty) pill('ok', c.successText, tip: 'Em dia'),
        for (final a in s.alerts) pill(a.code, a.bad ? c.dangerText : c.warningText, tip: a.text, isMono: true),
      ]),
    );
    final whatsapp = rosterWhatsappLink(s);

    Widget pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: AppSpace.x2),
          Expanded(child: b),
        ]);

    return Material(
      color: selected ? c.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: () => _openSheet(s, StudentTab.treinos),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.x2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
                  ExcludeSemantics(
                    child: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle),
                      child: Text(rosterInitials(student.name),
                          style: TextStyle(color: c.sand, fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: AppSpace.x1),
                  Expanded(
                    child: Text(student.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.x1),
              Padding(
                padding: const EdgeInsets.only(left: 40),
                child: Column(
                  spacing: AppSpace.x1,
                  children: [pair(atend, plan), pair(week, lastCell), pair(assessment, alerts)],
                ),
              ),
              const SizedBox(height: AppSpace.x1),
              Row(
                spacing: AppSpace.x1,
                children: [
                  if (whatsapp != null)
                    Tooltip(
                      message: 'WhatsApp',
                      child: Semantics(
                        button: true,
                        label: 'WhatsApp de ${student.name}',
                        child: _iconButton(AppIcon('chat-bubble', size: 20, color: c.text), () => openExternal(whatsapp)),
                      ),
                    ),
                  _moreMenu(s),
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
                                text:
                                    '? Ele deixa de ver os treinos e a dieta que você prescreveu. O histórico fica guardado.'),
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
        ),
      ),
    );
  }

  /// `.mya-icon-btn`: bloco elevado de 48 com linha de 1 px.
  Widget _iconButton(Widget child, [VoidCallback? onTap]) {
    final c = context.colors;
    final box = Container(
      width: kMinTouch,
      height: kMinTouch,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: child,
    );
    return onTap == null ? box : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box);
  }

  /// `.mya-more`: atalho do plano, agendar avaliação, abas da ficha, Endurance e encerrar vínculo.
  Widget _moreMenu(RosterStatus s) {
    final c = context.colors;
    final student = s.student;
    final shortcut = s.shortcut;
    PopupMenuItem<VoidCallback> item(String label, VoidCallback action, {Color? color}) => PopupMenuItem(
          value: action,
          child: Text(label, style: TextStyle(color: color ?? c.text)),
        );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Mais ações para ${student.name}',
      color: c.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (shortcut?.kind == ShortcutKind.updatePlan)
          item(shortcut!.text, () => context.go('/treinos/${student.planId}?editar=true'))
        else if (shortcut?.kind == ShortcutKind.buildPlan)
          item(shortcut!.text, () => _openSheet(s, StudentTab.treinos, startCreating: true)),
        item('Agendar avaliação', () => context.go('/agenda?aluno=${student.studentId}&tipo=avaliacao')),
        const PopupMenuDivider(),
        for (final (key, label) in _tabs) item(label, () => _openSheet(s, key)),
        item('Endurance', () => _openSheet(s, StudentTab.treinos, endurance: true)),
        if (student.linkId != null) ...[
          const PopupMenuDivider(),
          item('Encerrar vínculo…', () => setState(() => _confirmEnd = student.studentId), color: c.dangerText),
        ],
      ],
      child: _iconButton(Text('⋯', style: TextStyle(color: c.text, fontSize: 17.6, height: 1))),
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
                for (final (value, text) in atendimentoModes)
                  ChipButton(
                    onPressed: _busy ? null : () => _setAtendimento(_selected.toList(), value),
                    child: Text('Marcar ${text.toLowerCase()}'),
                  ),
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
