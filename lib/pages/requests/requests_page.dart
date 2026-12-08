import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/links_api.dart';
import '../../api/requests_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../layout/pending_counts.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/text_key.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../links/link_widgets.dart' show SectionCard, StatusBadge, feedbackBoxes;
import '../system_pages.dart';

typedef _Recipient = ({String userId, String name, String role});

const _situacoes = [('todas', 'Todas'), ('open', 'Abertas'), ('finished', 'Finalizadas')];

/// `Filtradas()`: em memória, sobre a lista inteira já carregada. Datas em local, "até"
/// inclusivo; a busca olha a conversa toda, sem acento nem maiúscula.
List<StudentRequest> filterRequests(
  List<StudentRequest> requests, {
  String situacao = 'todas',
  RequestReason? motivo,
  DateTime? de,
  DateTime? ate,
  String busca = '',
}) {
  final q = busca.trim();
  DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  return requests.where((r) {
    if (situacao != 'todas' && r.status != situacao) return false;
    if (motivo != null && r.reason != motivo) return false;
    final quando = day(r.createdAt);
    if (de != null && quando.isBefore(day(de))) return false;
    if (ate != null && quando.isAfter(day(ate))) return false;
    return q.isEmpty || r.messages.any((m) => TextKey.contains(m.body, q));
  }).toList();
}

String _roleLabel(String role) => switch (role) {
      'student' => 'aluno',
      'personal' => 'personal',
      'nutritionist' => 'nutricionista',
      _ => role,
    };

/// Para o aluno, o cabeçalho diz qual profissional recebeu.
String _atendentes(StudentRequest r) {
  if ((r.trainerName ?? '').trim().isNotEmpty) return r.trainerName!;
  if ((r.nutritionistName ?? '').trim().isNotEmpty) return r.nutritionistName!;
  return r.gymName ?? '—';
}

String _statusLabel(StudentRequest r) {
  if (r.status != 'finished') return 'Aberta';
  return (r.finishedByName ?? '').trim().isEmpty ? 'Finalizada' : 'Finalizada por ${r.finishedByName}';
}

/// `Requests.razor` (`/solicitacoes`): o aluno abre uma conversa curta; personal,
/// nutricionista e academia respondem; qualquer participante finaliza.
class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key});

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late final _api = RequestsApi(context.read<ApiClient>());
  late final _me = context.read<AuthState>().currentUser;
  bool get _isStudent => _me?.role == 'student';

  List<StudentRequest>? _requests;
  final _drafts = <String, TextEditingController>{};
  final _recipients = <_Recipient>[];
  bool _recipientsLoaded = false;
  String? _selectedRecipient;
  final _message = TextEditingController();
  final _busca = TextEditingController();
  RequestReason? _reason;
  bool _busy = false;
  String? _error, _info;

  String _situacao = 'todas';
  RequestReason? _filtroMotivo;
  DateTime? _de, _ate;

  bool get _temFiltro =>
      _situacao != 'todas' || _filtroMotivo != null || _de != null || _ate != null || _busca.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    _busca.dispose();
    for (final c in _drafts.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _draft(String id) => _drafts.putIfAbsent(id, TextEditingController.new);

  Future<void> _load() async {
    if (_isStudent && !_recipientsLoaded) await _loadRecipients();
    final result = await _api.list();
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() => _requests = result.value ?? const []);
    // O contador do menu sai da lista inteira (nunca da filtrada): as que esperam uma
    // palavra minha, qualquer que seja o meu papel. Fora do shell (testes) não há contador.
    Provider.of<PendingCounts?>(context, listen: false)?.requests = _requests!.where((r) => r.awaitingMyAction).length;
  }

  Future<void> _loadRecipients() async {
    final links = LinksApi(context.read<ApiClient>());
    final (trainers, nutritionists) = await (links.listTrainerStudent(), links.listNutritionistPatient()).wait;
    final me = _me?.id;
    _recipientsLoaded = true;
    if (trainers.isSuccess) {
      _recipients.addAll(trainers.value!
          .where((x) => x.status == 'accepted' && x.studentId == me && x.trainerId != null)
          .map((x) => (userId: x.trainerId!, name: x.trainerName, role: 'personal')));
    }
    if (nutritionists.isSuccess) {
      _recipients.addAll(nutritionists.value!
          .where((x) => x.status == 'accepted' && x.patientId == me && x.nutritionistId != null)
          .map((x) => (userId: x.nutritionistId!, name: x.nutritionistName, role: 'nutritionist')));
    }
    if (_recipients.length == 1) _selectedRecipient = _recipients.single.userId;
  }

  void _clear() => setState(() {
        _error = null;
        _info = null;
      });

  Future<void> _send() async {
    _clear();
    if (_message.text.trim().isEmpty) return setState(() => _error = 'Escreva a sua solicitação.');
    if (_reason == null) return setState(() => _error = 'Escolha o motivo da solicitação.');
    if (_selectedRecipient == null) return setState(() => _error = 'Escolha quem deve receber a solicitação.');
    setState(() => _busy = true);
    final result = await _api.open(_message.text, recipientUserId: _selectedRecipient, reason: _reason);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _error = result.error);
    setState(() {
      _message.clear();
      _reason = null;
      _info = 'Solicitação enviada.';
    });
    await _load();
  }

  Future<void> _reply(String id) async {
    final texto = _draft(id).text;
    if (texto.trim().isEmpty) return setState(() => _error = 'Escreva uma mensagem.');
    if (await _run(() => _api.reply(id, texto))) _drafts.remove(id)?.dispose();
  }

  Future<void> _finish(String id) async {
    if (await _run(() => _api.finish(id))) {
      _drafts.remove(id)?.dispose();
      setState(() => _info = 'Solicitação finalizada.');
    }
  }

  Future<bool> _run(Future<ApiResult<StudentRequest>> Function() action) async {
    _clear();
    setState(() => _busy = true);
    final result = await action();
    if (!mounted) return false;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return false;
    }
    await _load();
    return true;
  }

  Future<void> _pickDate(bool from) async {
    final current = from ? _de : _ate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => from ? _de = picked : _ate = picked);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Solicitações'),
        const SizedBox(height: AppSpace.x2),
        ...[for (final b in feedbackBoxes(_error, _info)) Padding(padding: const EdgeInsets.only(bottom: AppSpace.x2), child: b)],
        if (_isStudent) ...[_newRequest(context), const SizedBox(height: AppSpace.x2)],
        SectionCard(title: _isStudent ? 'Meus pedidos' : 'Pedidos dos alunos', children: _list(context)),
      ],
    );
  }

  Widget _newRequest(BuildContext context) {
    final c = context.colors;
    return SectionCard(title: 'Nova solicitação', children: [
      const SizedBox(height: AppSpace.x1),
      AppSelect<RequestReason?>(
        label: 'Motivo',
        value: _reason,
        options: [(null, 'Selecione o motivo'), for (final (v, l) in RequestReason.all) (v, l)],
        onChanged: _busy ? null : (v) => setState(() => _reason = v),
      ),
      const SizedBox(height: AppSpace.x2),
      AppTextField(
        label: 'Observações',
        controller: _message,
        hint: 'Troca de treino, dúvida sobre execução, remarcação...',
        maxLines: 3,
        minLines: 3,
        maxLength: 2000,
        enabled: !_busy,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: AppSpace.x2),
      if (_recipients.length > 1)
        AppSelect<String?>(
          label: 'Enviar para',
          value: _selectedRecipient,
          options: [
            (null, 'Selecione o profissional'),
            for (final r in _recipients) (r.userId, '${r.name} — ${_roleLabel(r.role)}'),
          ],
          onChanged: _busy ? null : (v) => setState(() => _selectedRecipient = v),
        )
      else if (_recipients.length == 1)
        Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
          const TextSpan(text: 'Para '),
          TextSpan(text: _recipients.single.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
          TextSpan(text: ' — ${_roleLabel(_recipients.single.role)}'),
        ]))
      else
        Text('Você precisa de um vínculo ativo com personal ou nutricionista.', style: TextStyle(color: c.textMuted)),
      const SizedBox(height: AppSpace.x2),
      // Regra 2: o menu já marca a rota ativa em terracota; enviar não disputa esse ponto.
      Align(
        alignment: Alignment.centerLeft,
        child: AppButton(
          label: _busy ? 'Enviando...' : 'Enviar',
          onPressed: _busy || _recipients.isEmpty || _selectedRecipient == null || _reason == null ? null : _send,
        ),
      ),
    ]);
  }

  List<Widget> _list(BuildContext context) {
    final c = context.colors;
    final requests = _requests;
    if (requests == null) return [if (_error == null) const Skeleton(lines: 3)];
    if (requests.isEmpty) {
      return [
        EmptyState(
          compact: true,
          iconName: 'user-circle',
          description: _isStudent ? 'Você ainda não abriu nenhuma solicitação.' : 'Nenhum aluno solicitou nada.',
        ),
      ];
    }
    final visiveis = filterRequests(requests,
        situacao: _situacao, motivo: _filtroMotivo, de: _de, ate: _ate, busca: _busca.text);
    return [
      _filters(context),
      if (visiveis.isEmpty)
        // Filtro que não acha nada se distingue de lista vazia.
        const EmptyState(compact: true, iconName: 'search', description: 'Nenhuma solicitação com esses filtros.')
      else ...[
        Align(
          alignment: Alignment.centerRight,
          child: Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 12.5), children: [
            TextSpan(text: '${visiveis.length}', style: mono(context, size: 12.5, color: c.textMuted)),
            const TextSpan(text: ' de '),
            TextSpan(text: '${requests.length}', style: mono(context, size: 12.5, color: c.textMuted)),
          ])),
        ),
        for (final r in visiveis) _item(context, r),
      ],
    ];
  }

  Widget _filters(BuildContext context) {
    final c = context.colors;
    Widget dateField(String label, DateTime? value, bool from) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
            const SizedBox(height: 4),
            Semantics(
              button: true,
              label: label,
              child: InkWell(
                onTap: () => _pickDate(from),
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: c.fieldBg,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(value == null ? 'dd/mm/aaaa' : fmtDate(value),
                      style: mono(context, size: 14, color: value == null ? c.textMuted : c.text)),
                ),
              ),
            ),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Semantics(
          container: true,
          label: 'Situação',
          child: Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (final (v, l) in _situacoes)
              ChipButton(selected: _situacao == v, onPressed: () => setState(() => _situacao = v), child: Text(l)),
          ]),
        ),
        AppSelect<RequestReason?>(
          label: 'Motivo',
          value: _filtroMotivo,
          options: [(null, 'Todos'), for (final (v, l) in RequestReason.all) (v, l)],
          onChanged: (v) => setState(() => _filtroMotivo = v),
        ),
        Row(spacing: AppSpace.x1, children: [dateField('De', _de, true), dateField('Até', _ate, false)]),
        AppTextField(
          label: 'Texto',
          controller: _busca,
          hint: 'Buscar na conversa...',
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
        ),
        if (_temFiltro)
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(
              onPressed: () => setState(() {
                _situacao = 'todas';
                _filtroMotivo = null;
                _de = null;
                _ate = null;
                _busca.clear();
              }),
              child: const Text('Limpar'),
            ),
          ),
      ]),
    );
  }

  Widget _item(BuildContext context, StudentRequest r) {
    final c = context.colors;
    final when = mono(context, size: 12.8, color: c.textMuted);
    return Padding(
      // A que pede resposta ganha recuo, sem repetir terracota pela lista.
      padding: EdgeInsets.only(top: 12, bottom: 12, left: r.awaitingMyAction ? 12 : 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: AppSpace.x1, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(_isStudent ? _atendentes(r) : r.studentName,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
          // Motivo: selo em pílula com contorno, sem cor de destaque.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
            decoration: BoxDecoration(
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(r.reason.label, style: TextStyle(color: c.textMuted, fontSize: 12, height: 2)),
          ),
          if (r.status == 'open')
            StatusBadge(_statusLabel(r))
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
              color: c.surface2,
              child: Text(_statusLabel(r), style: TextStyle(color: c.text, fontSize: 14)),
            ),
          Text('${fmtShortDate(r.createdAt)} ${fmtTime(r.createdAt)}', style: when),
        ]),
        if (r.subjectId != null && (r.subjectLabel ?? '').isNotEmpty)
          // O assunto é a sessão comentada: o link leva ao histórico de quem treinou.
          Semantics(
            link: true,
            child: InkWell(
              onTap: () => context.go(_isStudent ? '/historico' : '/alunos/${r.studentId}/historico'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                child: Wrap(spacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  AppIcon('gym', size: 18, color: c.textMuted),
                  Text(r.subjectLabel!, style: TextStyle(color: c.textMuted, fontSize: 14)),
                  Text(fmtDayMonth(r.createdAt), style: mono(context, size: 14, color: c.textMuted)),
                  Text('abrir treino ›', style: TextStyle(color: c.textFaint, fontSize: 14)),
                ]),
              ),
            ),
          ),
        const SizedBox(height: AppSpace.x1),
        // A conversa: sem balão nem lado alternado; a fala de quem lê se distingue pelo fundo.
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 1, children: [
          for (final m in r.messages)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpace.x1),
              decoration: BoxDecoration(
                color: m.mine ? null : c.surface2,
                border: m.mine ? Border.all(color: c.border) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(m.mine ? 'Você' : m.authorName,
                      style: TextStyle(color: c.text, fontSize: 12.8, fontWeight: FontWeight.w700)),
                  if (!m.mine) Text(_roleLabel(m.authorRole), style: TextStyle(color: c.textMuted, fontSize: 12.8)),
                  Text(fmtDayMonthTime(m.createdAt), style: when),
                ]),
                Text(m.body, style: TextStyle(color: c.text)),
              ]),
            ),
        ]),
        if (r.canReply) ...[
          const SizedBox(height: AppSpace.x1),
          AppTextField(controller: _draft(r.id), hint: 'Escrever...', maxLines: 2, minLines: 2, maxLength: 2000, enabled: !_busy),
          const SizedBox(height: AppSpace.x1),
          Wrap(spacing: AppSpace.x1, children: [
            ChipButton(onPressed: _busy ? null : () => _reply(r.id), child: const Text('Enviar')),
            // Fechar é de qualquer participante: o aluno também desiste.
            ChipButton(onPressed: _busy ? null : () => _finish(r.id), child: const Text('Finalizar')),
          ]),
        ],
      ]),
    );
  }
}
