import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/dashboard_api.dart';
import '../../api/finance_api.dart';
import '../../api/links_api.dart';
import '../../app/file_save.dart';
import '../../auth/auth_state.dart';
import '../../finance/finance_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/finance/charge_detail.dart';
import '../../widgets/finance/charge_sheet.dart';
import '../../widgets/finance/charges_view.dart';
import '../../widgets/finance/finance_ui.dart';
import '../../widgets/finance/new_charge.dart';
import '../../widgets/finance/pay_sheet.dart';
import '../../widgets/finance/plans_view.dart';
import '../../widgets/finance/receiver_account_view.dart';
import '../../widgets/finance/receiver_view.dart';
import '../../widgets/finance/regua_view.dart';
import '../../widgets/finance/summary_view.dart';
import '../../widgets/side_drawer.dart';
import '../links/link_widgets.dart' show feedbackBoxes;
import '../system_pages.dart';

enum FinanceTab { summary, charges, plans, regua, receive }

/// `Finance.razor` (`/financeiro`): financeiro do profissional. Cinco áreas; no celular as abas
/// ficam fixas embaixo, as tabelas viram cartões e as janelas abrem em tela cheia.
class FinancePage extends StatefulWidget {
  const FinancePage({super.key, this.aba});

  /// `?aba=`: cobrancas, planos, regua ou receber (outro = Resumo).
  final String? aba;

  static const tabs = [
    (FinanceTab.summary, 'Resumo', 'graph-up', null),
    (FinanceTab.charges, 'Cobranças', 'cash', 'cobrancas'),
    (FinanceTab.plans, 'Planos', 'list', 'planos'),
    (FinanceTab.regua, 'Régua', 'send', 'regua'),
    (FinanceTab.receive, 'Receber', 'wallet', 'receber'),
  ];

  static FinanceTab tabOf(String? aba) =>
      tabs.where((t) => t.$4 != null && t.$4 == aba).firstOrNull?.$1 ?? FinanceTab.summary;

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  late final _api = FinanceApi(context.read<ApiClient>());
  final _scroll = ScrollController();

  late FinanceTab _tab = FinancePage.tabOf(widget.aba);
  String _chargeFilter = 'atencao';
  String _chargeSearch = '';
  int _chargePage = 1;
  DateTime _today = DateUtils.dateOnly(DateTime.now());
  bool _loading = true;
  bool _busy = false;
  late final bool _isNutri = context.read<AuthState>().currentUser?.role == 'nutritionist';
  String? _error;
  String? _info;

  FinanceSummary? _summary;
  ChargePage? _charges;
  List<FinancePlan> _plans = const [];
  List<FinanceSubscription> _subs = const [];
  FinanceSettings? _settings;
  FinanceReceiver? _receiver;
  List<FinanceStudent> _students = const [];
  Set<String> _selected = {};

  ReceiverAccount? _account;

  /// A conta no Asaas já está liberada no ambiente ou esta pessoa já tem cadastro nela.
  bool get _usesAsaas => _account != null && (_account!.available || _account!.status != null);

  /// Recebe pelo app: libera "Pelo app" nos planos e nas cobranças.
  bool get _clutchActive => _receiver?.active == true || _account?.readyToCharge == true;

  String? get _professionalName => context.read<AuthState>().currentUser?.username;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _reload();
    final students = await _loadStudents();
    if (!mounted) return;
    setState(() {
      _students = students;
      _loading = false;
    });
  }

  Future<void> _reload() async {
    final summary = _api.summary();
    final charges = _api.charges(_chargeFilter, page: _chargePage, search: _chargeSearch);
    final plans = _api.plans();
    final subs = _api.subscriptions();
    final settings = _api.settings();
    final receiver = _api.receiver();
    final account = _api.receiverAccount();
    final s = await summary, ch = await charges, p = await plans, sb = await subs, st = await settings;
    final r = await receiver, ac = await account;
    if (!mounted) return;
    setState(() {
      _error = [s.error, ch.error, p.error, sb.error, st.error].nonNulls.firstOrNull;
      _summary = s.value ?? _summary;
      _charges = ch.value ?? _charges;
      _plans = p.value ?? _plans;
      _subs = sb.value ?? _subs;
      _settings = st.value ?? _settings;
      // Sem o recebedor (gateway fora do ar), o resto do financeiro segue funcionando.
      _receiver = r.value ?? _receiver;
      _account = ac.value ?? _account;
      if (_summary != null) _today = _summary!.today;
    });
    await _backToLastPage();
  }

  Future<void> _loadCharges() async {
    final result = await _api.charges(_chargeFilter, page: _chargePage, search: _chargeSearch);
    if (!mounted) return;
    setState(() => result.isSuccess ? _charges = result.value : _error = result.error);
    await _backToLastPage();
  }

  /// Baixa ou cancelamento esvaziou a última página: mostra a anterior que existe.
  Future<void> _backToLastPage() async {
    final page = _charges;
    if (page == null || page.items.isNotEmpty || page.total <= 0) return;
    _chargePage = (page.total - 1) ~/ page.pageSize + 1;
    final result = await _api.charges(_chargeFilter, page: _chargePage, search: _chargeSearch);
    if (mounted && result.isSuccess) setState(() => _charges = result.value);
  }

  /// Quem pode ser cobrado: alunos do personal, pacientes da nutricionista.
  Future<List<FinanceStudent>> _loadStudents() async {
    final client = context.read<ApiClient>();
    final List<FinanceStudent> list;
    if (_isNutri) {
      final patients = await LinksApi(client).listPatients();
      list = [for (final p in patients.value ?? const []) FinanceStudent(p.patientId, p.name)];
    } else {
      final roster = await DashboardApi(client).studentRoster();
      list = [for (final s in roster.value ?? const []) FinanceStudent(s.studentId, s.name)];
    }
    return list..sort((a, b) => a.name.compareTo(b.name));
  }

  void _go(FinanceTab tab) {
    setState(() {
      _tab = tab;
      _info = null;
    });
    // Sem trocar a URL (no app não há barra de endereço; o `?aba=` só abre na área).
    // Troca de área começa do topo.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _message(String message) => setState(() {
    _info = message;
    _error = null;
  });

  void _changeFilter(String filter) {
    _chargeFilter = filter;
    _chargePage = 1;
    _loadCharges();
  }

  void _changeSearch(String search) {
    _chargeSearch = search;
    _chargePage = 1;
    _loadCharges();
  }

  Future<void> _changePage(int page) async {
    _chargePage = page < 1 ? 1 : page;
    await _loadCharges();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Exemplo real para as prévias da régua: uma atrasada, senão a primeira.
  Charge? get _exampleCharge =>
      _summary?.late.firstOrNull ??
      _charges?.items.where((c) => c.isLate).firstOrNull ??
      _summary?.next7Days.firstOrNull ??
      _charges?.items.firstOrNull;

  // ---------- Janelas ----------

  Future<void> _openCharge(Charge charge, {List<WhatsAppQueueItem>? queue}) async {
    final outcome = await showSideDrawer<SheetOutcome>(
      context,
      title: queue != null ? 'Fila de WhatsApp' : 'Cobrar',
      subtitle: queue != null ? null : charge.studentName,
      builder: (_) => FinanceChargeSheet(api: _api, charge: charge, queue: queue, settings: _settings, today: _today),
    );
    if (!mounted) return;
    if (outcome?.pay != null) {
      await _openPay([outcome!.pay!]);
    } else {
      await _reload();
    }
  }

  Future<void> _openQueue() async {
    final queue = await _api.whatsAppQueue();
    if (!mounted) return;
    if (!queue.isSuccess || queue.value!.isEmpty) {
      _message('Nenhuma mensagem de WhatsApp pendente hoje.');
      return;
    }
    await _openCharge(queue.value!.first.charge, queue: queue.value);
  }

  Future<void> _openPay(List<Charge> charges) async {
    final open = charges.where((c) => !c.isPaid).toList();
    if (open.isEmpty) return;
    final message = await showSideDrawer<String>(
      context,
      title: FinancePaySheet.title(open.length),
      builder: (_) => FinancePaySheet(api: _api, charges: open, settings: _settings, today: _today),
    );
    if (message == null || !mounted) return;
    _message(message);
    await _reload();
  }

  Future<void> _openDetail(Charge charge) async {
    final detail = await _api.charge(charge.id);
    if (!mounted) return;
    if (!detail.isSuccess) {
      setState(() => _error = detail.error);
      return;
    }
    final outcome = await showSideDrawer<SheetOutcome>(
      context,
      title: 'Cobrança',
      subtitle: detail.value!.charge.studentName,
      builder: (_) => FinanceChargeDetailView(api: _api, detail: detail.value!, today: _today),
    );
    if (outcome == null || !mounted) return;
    if (outcome.charge != null) {
      await _openCharge(outcome.charge!);
    } else if (outcome.pay != null) {
      await _openPay([outcome.pay!]);
    } else if (outcome.message != null) {
      _message(outcome.message!);
      await _reload();
    }
  }

  Future<void> _newCharge() async {
    final created = await showSideDrawer<Charge>(
      context,
      title: 'Nova cobrança',
      builder: (_) => FinanceNewCharge(
        api: _api,
        students: _students,
        plans: _plans,
        isNutritionist: _isNutri,
        clutchActive: _clutchActive,
        today: _today,
      ),
    );
    if (created == null || !mounted) return;
    _message('Cobrança criada.');
    await _reload();
    if (mounted) await _openCharge(created);
  }

  /// Cobrar em lote: app sai na hora para todos; quem tem WhatsApp na régua vai para a fila.
  Future<void> _batchCharge(List<Charge> charges) async {
    setState(() => _busy = true);
    var sent = 0;
    for (final c in charges.where((c) => !c.isPaid)) {
      final r = await _api.sendNotice(c.id, SendNoticeRequest('App', c.suggestedTemplate, null));
      if (r.isSuccess) sent++;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _message(
      '$sent ${sent == 1 ? 'aviso enviado' : 'avisos enviados'} no app. Para o WhatsApp, use Cobrar em cada um.',
    );
    await _reload();
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    final file = await _api.exportMonth(_today.year, _today.month);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!file.isSuccess) {
      setState(() => _error = file.error);
      return;
    }
    await saveBytes(
      file.value!,
      'financeiro-${_today.year}-${_today.month.toString().padLeft(2, '0')}.csv',
      'text/csv',
    );
  }

  // ---------- Tela ----------

  (String, String) get _heading => switch (_tab) {
    FinanceTab.charges => ('Cobranças', 'Mensalidades e avulsos de todos os alunos'),
    FinanceTab.plans => ('Planos e assinaturas', 'O que você vende e quem assina cada plano'),
    FinanceTab.regua => ('Régua de cobrança', 'O que sai sozinho antes e depois do vencimento'),
    FinanceTab.receive => ('Receber pelo app', 'Pagamento no app, baixa automática e saque para o seu banco'),
    FinanceTab.summary => ('Resumo', 'Atualizado hoje, ${FinanceText.day(_today)}'),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (title, subtitle) = _heading;
    final chosen = [
      for (final ch in _charges?.items ?? const <Charge>[])
        if (_selected.contains(ch.id)) ch,
    ];
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
            children: [
              FinEyebrow(
                'Financeiro${_tab == FinanceTab.summary ? ' · ${FinanceText.monthName(_today.month)} ${_today.year}' : ''}',
              ),
              const SizedBox(height: 4),
              PageTitle(title),
              Text(subtitle, style: TextStyle(fontSize: 14, color: c.textMuted)),
              if (_tab == FinanceTab.summary || _tab == FinanceTab.charges) ...[
                const SizedBox(height: AppSpace.x2),
                Wrap(
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  children: [
                    if (_tab == FinanceTab.summary)
                      AppButton(
                        label: 'Exportar mês',
                        icon: const AppIcon('download'),
                        onPressed: _busy || _loading ? null : _export,
                      ),
                    AppButton.primary(
                      label: 'Nova cobrança',
                      icon: const AppIcon('plus'),
                      onPressed: _loading ? null : _newCharge,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.x2),
              for (final w in feedbackBoxes(_error, _info)) ...[w, const SizedBox(height: AppSpace.x2)],
              if (_loading) const Skeleton(lines: 6) else _body(),
            ],
          ),
        ),
        if (_tab == FinanceTab.charges && chosen.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x1),
            child: FinanceBatchBar(
              chosen: chosen,
              onClear: () => setState(() => _selected = {}),
              onPay: () {
                setState(() => _selected = {});
                _openPay(chosen);
              },
              onCharge: () {
                setState(() => _selected = {});
                _batchCharge(chosen);
              },
            ),
          ),
        _TabBar(tab: _tab, onTab: _go),
      ],
    );
  }

  Widget _body() => switch (_tab) {
    FinanceTab.summary =>
      _summary == null
          ? const SizedBox.shrink()
          : FinanceSummaryView(
              summary: _summary!,
              onCharge: _openCharge,
              onPay: (ch) => _openPay([ch]),
              onQueue: _openQueue,
              onSeeAll: (f) {
                _changeFilter(f);
                _go(FinanceTab.charges);
              },
            ),
    FinanceTab.charges => FinanceChargesView(
      page: _charges,
      today: _today,
      filter: _chargeFilter,
      onFilter: _changeFilter,
      search: _chargeSearch,
      onSearch: _changeSearch,
      onPage: _changePage,
      onCharge: _openCharge,
      onPay: _openPay,
      onDetail: _openDetail,
      selected: _selected,
      onSelected: (s) => setState(() => _selected = s),
    ),
    FinanceTab.plans => FinancePlansView(
      api: _api,
      plans: _plans,
      subscriptions: _subs,
      students: _students,
      isNutritionist: _isNutri,
      clutchActive: _clutchActive,
      onChanged: _reload,
      onMessage: _message,
    ),
    FinanceTab.receive => finColumn([
      if (_usesAsaas)
        ReceiverAccountView(
          api: _api,
          account: _account!,
          professionalName: _professionalName,
          onChanged: (a) => setState(() => _account = a),
          onMessage: _message,
        ),
      // Quem já recebia antes da conta no Asaas continua vendo e sacando o saldo antigo.
      if (_usesAsaas && _receiver?.active == true)
        Text(
          'Saldo anterior',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.colors.text),
        ),
      if (_receiver != null && (!_usesAsaas || _receiver!.active))
        FinanceReceiverView(
          api: _api,
          receiver: _receiver!,
          professionalName: _professionalName,
          onChanged: (r) => setState(() => _receiver = r),
          onMessage: _message,
        ),
    ]),
    FinanceTab.regua =>
      _settings == null
          ? const SizedBox.shrink()
          : FinanceReguaView(
              api: _api,
              settings: _settings!,
              example: _exampleCharge,
              professionalName: _professionalName,
              isNutritionist: _isNutri,
              onSaved: (s) {
                setState(() => _settings = s);
                _message('Régua salva.');
              },
            ),
  };
}

/// `.fin-tabs` no celular: fixas embaixo, ícone sobre o rótulo, a ativa em terracota.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.onTab});
  final FinanceTab tab;
  final ValueChanged<FinanceTab> onTab;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: 'Áreas do financeiro',
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (final (t, label, icon, _) in FinancePage.tabs)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: t == tab,
                    child: InkWell(
                      onTap: () => onTab(t),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AppIcon(icon, size: 20, color: t == tab ? c.accent : c.textMuted),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: t == tab ? FontWeight.w700 : FontWeight.w500,
                                color: t == tab ? c.accent : c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
