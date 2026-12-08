import 'package:material_ui/material_ui.dart';

import '../../api/api_result.dart';
import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../form.dart';
import '../side_drawer.dart';
import '../surfaces.dart';
import 'finance_ui.dart';
import 'mode_picker.dart';

/// `FinancePlansView.razor`: planos (o modelo) e assinaturas (aluno + plano, com valor, dia e
/// forma próprios). Mudar o valor de um plano com alunos pergunta: só novos ou todos.
class FinancePlansView extends StatelessWidget {
  const FinancePlansView({
    super.key,
    required this.api,
    required this.plans,
    required this.subscriptions,
    this.students = const [],
    this.isNutritionist = false,
    this.clutchActive = false,
    required this.onChanged,
    required this.onMessage,
  });

  final FinanceApi api;
  final List<FinancePlan> plans;
  final List<FinanceSubscription> subscriptions;
  final List<FinanceStudent> students;
  final bool isNutritionist, clutchActive;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  static String next(FinanceSubscription s) => switch (s.state) {
    FinanceSubscriptionState.paused => s.pausedUntil == null ? '—' : 'volta ${FinanceText.day(s.pausedUntil!)}',
    FinanceSubscriptionState.ended => '—',
    _ when s.period == FinancePeriod.oneOff => 'única',
    _ => s.nextDue == null ? '—' : FinanceText.day(s.nextDue!),
  };

  Future<void> _open(BuildContext context, String title, String? subtitle, WidgetBuilder builder) async {
    final message = await showSideDrawer<String>(context, title: title, subtitle: subtitle, builder: builder);
    if (message == null) return;
    onMessage(message);
    onChanged();
  }

  void _editPlan(BuildContext context, FinancePlan? p) => _open(
    context,
    p == null ? 'Novo plano' : 'Editar plano',
    null,
    (_) => _PlanForm(api: api, plan: p, isNutritionist: isNutritionist, clutchActive: clutchActive),
  );

  void _subscription(BuildContext context, FinanceSubscription? s) => _open(
    context,
    s == null ? 'Nova assinatura' : 'Assinatura',
    s?.studentName,
    (_) => _SubForm(
      api: api,
      sub: s,
      plans: plans,
      students: [
        for (final st in students)
          if (!subscriptions.any((x) => x.studentId == st.id && x.state != FinanceSubscriptionState.ended)) st,
      ],
      isNutritionist: isNutritionist,
      clutchActive: clutchActive,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = subscriptions.where((s) => s.state == FinanceSubscriptionState.active).length;
    final paused = subscriptions.where((s) => s.state == FinanceSubscriptionState.paused).length;
    return finColumn([
      _head(context, 'Planos', AppButton.primary(label: 'Novo plano', onPressed: () => _editPlan(context, null))),
      for (final p in plans)
        FinCard(
          title: p.name,
          trailing: FinLink('Editar', onPressed: () => _editPlan(context, p)),
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: FinanceText.money(p.priceCents, withCents: false),
                    style: mono(context, size: 28, weight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: '/ ${FinanceText.period(p.period)}',
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                  ),
                ],
              ),
            ),
            if (p.includes.isNotEmpty) ...[
              const SizedBox(height: AppSpace.x1),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final i in p.includes) FinPill(i, outlined: true)]),
            ],
            const SizedBox(height: AppSpace.x1),
            Row(
              children: [
                Expanded(
                  child: FinNote(
                    p.period == FinancePeriod.oneOff
                        ? 'Cobrança única'
                        : p.dueDay != null
                        ? 'Vence dia ${p.dueDay}'
                        : 'Vence no dia do início',
                  ),
                ),
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                    children: [
                      TextSpan(
                        text: '${p.activeStudents}',
                        style: mono(context, size: 13, weight: FontWeight.w700),
                      ),
                      TextSpan(text: ' ${p.activeStudents == 1 ? 'aluno' : 'alunos'}'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      Semantics(
        button: true,
        child: InkWell(
          onTap: () => _editPlan(context, null),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            padding: const EdgeInsets.all(AppSpace.x2),
            decoration: BoxDecoration(
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              children: [
                Text('+', style: TextStyle(fontSize: 24, color: c.sand)),
                Text(
                  'Novo plano',
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                ),
                const FinNote('Mensal, trimestral, semestral ou avulso'),
              ],
            ),
          ),
        ),
      ),
      _head(
        context,
        'Assinaturas',
        AppButton(label: 'Nova assinatura', onPressed: plans.isEmpty ? null : () => _subscription(context, null)),
        sub: Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 13, color: c.textMuted),
            children: [
              TextSpan(text: '$active', style: monoInherit),
              const TextSpan(text: ' ativas · '),
              TextSpan(text: '$paused', style: monoInherit),
              const TextSpan(text: ' pausadas'),
            ],
          ),
        ),
      ),
      if (subscriptions.isEmpty)
        FinCard(
          children: [
            FinNote(
              plans.isEmpty ? 'Crie um plano e depois ligue cada aluno a ele.' : 'Nenhum aluno assina um plano ainda.',
            ),
          ],
        )
      else
        for (final s in subscriptions) _subCard(context, s),
    ]);
  }

  Widget _head(BuildContext context, String title, Widget action, {Widget? sub}) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.colors.text),
              ),
            ),
            ?sub,
          ],
        ),
      ),
      action,
    ],
  );

  Widget _subCard(BuildContext context, FinanceSubscription s) {
    final c = context.colors;
    final (label, bg, fg) = switch (s.state) {
      FinanceSubscriptionState.active => ('Ativa', c.successBg, c.successText),
      FinanceSubscriptionState.paused => ('Pausada', c.surface2, c.textMuted),
      FinanceSubscriptionState.ended => ('Encerrada', c.surface2, c.textFaint),
    };
    return FinCard(
      key: ValueKey(s.id),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.studentName,
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                  ),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 13, color: c.textMuted),
                      children: [
                        TextSpan(text: '${s.planName} · próx. '),
                        TextSpan(text: next(s), style: monoInherit),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            FinMoney(s.priceCents, withCents: false, weight: FontWeight.w700),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: 4,
          children: [
            FinPill(label, bg: bg, fg: fg),
            FinPill(FinanceText.howPays(s.mode, s.method), outlined: true),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(label: 'Gerenciar', onPressed: () => _subscription(context, s)),
        ),
      ],
    );
  }
}

const _includesNutri = ['Plano alimentar', 'Dieta no app', 'Ajuste mensal', 'Consultas', 'Bioimpedância', 'Chat'];
const _includesPersonal = [
  'Treino',
  'Treino no app',
  'Acompanhamento no app',
  'Ajuste quinzenal',
  'Reavaliação a cada 8 sem',
  'Autoavaliação mensal',
  'WhatsApp',
];

/// Janela do plano: fecha com a mensagem quando salva ou exclui.
class _PlanForm extends StatefulWidget {
  const _PlanForm({required this.api, this.plan, required this.isNutritionist, required this.clutchActive});
  final FinanceApi api;
  final FinancePlan? plan;
  final bool isNutritionist, clutchActive;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  late final FinancePlan? _p = widget.plan;
  late final _name = TextEditingController(text: _p?.name ?? '');
  late final _value = TextEditingController(text: _p == null ? '' : FinanceText.amount(_p.priceCents));
  late int _dueDay = _p == null ? 5 : _p.dueDay ?? 0;
  late FinancePeriod _period = _p?.period ?? FinancePeriod.monthly;
  late final List<String> _includes = [...?_p?.includes];
  late FinanceMode _mode = _p?.defaultMode ?? (widget.clutchActive ? FinanceMode.clutch : FinanceMode.outside);
  bool _askApply = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  /// [applyToCurrent] nulo = ainda não perguntou.
  Future<void> _save(bool? applyToCurrent) async {
    final cents = FinanceText.parseCents(_value.text);
    final error = _name.text.trim().isEmpty
        ? 'Informe o nome do plano.'
        : cents == null
        ? 'Informe o valor.'
        : null;
    setState(() => _error = error);
    if (error != null) return;

    final p = _p;
    if (applyToCurrent == null && p != null && p.activeStudents > 0 && cents != p.priceCents) {
      setState(() => _askApply = true);
      return;
    }
    setState(() => _busy = true);
    final saved = await widget.api.savePlan(
      p?.id,
      SaveFinancePlanRequest(
        _name.text.trim(),
        cents!,
        _period,
        _dueDay == 0 ? null : _dueDay,
        _includes,
        _mode,
        false,
        applyToCurrent == true,
      ),
    );
    if (!mounted) return;
    if (!saved.isSuccess) {
      setState(() {
        _busy = false;
        _error = saved.error;
        _askApply = false;
      });
      return;
    }
    Navigator.pop(context, p == null ? 'Plano criado.' : 'Plano salvo.');
  }

  Future<void> _delete() async {
    final ok = await askConfirmation(
      context,
      title: 'Excluir plano',
      message: 'Excluir o plano ${_p!.name}?',
      confirmLabel: 'Excluir',
      cancelLabel: 'Voltar',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final deleted = await widget.api.deletePlan(_p.id);
    if (!mounted) return;
    if (!deleted.isSuccess) {
      setState(() {
        _busy = false;
        _error = deleted.error;
      });
      return;
    }
    Navigator.pop(context, 'Plano excluído.');
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.isNutritionist ? _includesNutri : _includesPersonal;
    final all = [...options, ..._includes.where((i) => !options.contains(i))];
    final students = _p?.activeStudents ?? 0;
    return finColumn([
      AppTextField(label: 'Nome do plano', controller: _name, maxLength: 80, hint: 'Ex.: Presencial 3×/semana'),
      AppTextField(label: 'Valor', controller: _value, hint: 'R\$ 0,00', decimal: true),
      AppSelect<int>(
        key: ValueKey(_period == FinancePeriod.oneOff),
        label: 'Vence todo dia',
        value: _dueDay,
        options: [(0, 'Dia do início'), for (var d = 1; d <= 28; d++) (d, '$d')],
        onChanged: _period == FinancePeriod.oneOff ? null : (d) => setState(() => _dueDay = d),
      ),
      _chips('Periodicidade', [
        for (final p in FinancePeriod.values)
          ChipButton(
            selected: _period == p,
            onPressed: () => setState(() => _period = p),
            child: Text(FinanceText.periodName(p)),
          ),
      ]),
      _chips('Inclui (aparece para o aluno)', [
        for (final item in all)
          ChipButton(
            selected: _includes.contains(item),
            onPressed: () => setState(() => _includes.contains(item) ? _includes.remove(item) : _includes.add(item)),
            child: Text(item),
          ),
      ]),
      FinanceModePicker(
        mode: _mode,
        clutchActive: widget.clutchActive,
        label: 'Forma padrão',
        onChanged: (m) => setState(() => _mode = m),
      ),
      if (_askApply) ...[
        FinCallout(
          warn: true,
          badge: '!',
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$students', style: monoInherit),
                TextSpan(
                  text:
                      ' ${students == 1 ? 'aluno assina' : 'alunos assinam'} este plano. O novo valor vale para quem?',
                ),
              ],
            ),
          ),
        ),
        AppButton.primary(label: 'Só para novos alunos', expand: true, onPressed: _busy ? null : () => _save(false)),
        AppButton(
          label: 'Para todos, a partir da próxima cobrança (avisa os alunos)',
          expand: true,
          onPressed: _busy ? null : () => _save(true),
        ),
      ],
      if (_error != null) AlertBox(_error!),
      if (!_askApply) ...[
        AppButton.primary(
          label: _p == null ? 'Criar plano' : 'Salvar',
          expand: true,
          onPressed: _busy ? null : () => _save(null),
        ),
        if (_p != null && students == 0)
          AppButton.danger(label: 'Excluir plano', expand: true, onPressed: _busy ? null : _delete),
      ],
    ]);
  }
}

Widget _chips(String label, List<Widget> chips) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    FinEyebrow(label),
    const SizedBox(height: AppSpace.x1),
    Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: chips),
  ],
);

/// Janela da assinatura (nova ou gerenciar): fecha com a mensagem do que mudou.
class _SubForm extends StatefulWidget {
  const _SubForm({
    required this.api,
    this.sub,
    required this.plans,
    required this.students,
    required this.isNutritionist,
    required this.clutchActive,
  });

  final FinanceApi api;
  final FinanceSubscription? sub;
  final List<FinancePlan> plans;
  final List<FinanceStudent> students;
  final bool isNutritionist, clutchActive;

  @override
  State<_SubForm> createState() => _SubFormState();
}

class _SubFormState extends State<_SubForm> {
  late final FinanceSubscription? _s = widget.sub;
  late String _studentId = _s?.studentId ?? '';
  late String _planId = _s?.planId ?? '';
  late final _value = TextEditingController(text: _s == null ? '' : FinanceText.amount(_s.priceCents));
  late int _dueDay = _s?.dueDay ?? 5;
  late FinanceMethod _method = _s?.method ?? FinanceMethod.pix;
  late FinanceMode _mode = _s?.mode ?? FinanceMode.outside;
  late DateTime _start = _s?.startDate ?? _today;
  late bool _reminderPaused = _s?.reminderPaused ?? false;
  late DateTime _pauseUntil = DateTime(_today.year, _today.month + 1, _today.day);
  bool _busy = false;
  String? _error;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    if (_s == null) _choosePlan(widget.plans.first.id);
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _choosePlan(String planId) {
    final plan = widget.plans.firstWhere((p) => p.id == planId);
    _planId = planId;
    _value.text = FinanceText.amount(plan.priceCents);
    if (plan.dueDay != null) _dueDay = plan.dueDay!;
    // Assinatura nova segue a forma do plano (Pelo Clutch só se o recebimento estiver ativo).
    if (_s == null) _mode = widget.clutchActive ? plan.defaultMode : FinanceMode.outside;
  }

  FinanceMethod get _payMethod => _mode == FinanceMode.clutch ? FinanceMethod.pix : _method;

  Future<void> _done(Future<ApiResult<FinanceSubscription>> Function() action, String message) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await action();
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    Navigator.pop(context, message);
  }

  void _save() {
    final cents = FinanceText.parseCents(_value.text);
    final error = _s == null && _studentId.isEmpty
        ? 'Escolha o aluno.'
        : cents == null
        ? 'Informe o valor.'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final s = _s;
    if (s == null) {
      _done(
        () => widget.api.createSubscription(
          CreateFinanceSubscriptionRequest(_studentId, _planId, cents, _dueDay, _payMethod, _start, _mode),
        ),
        'Assinatura criada. A cobrança sai ~10 dias antes do vencimento.',
      );
    } else {
      _done(
        () => widget.api.updateSubscription(
          s.id,
          UpdateFinanceSubscriptionRequest(_planId, cents!, _dueDay, _payMethod, _reminderPaused, _mode),
        ),
        'Assinatura salva.',
      );
    }
  }

  Future<void> _end() async {
    final s = _s!;
    final ok = await askConfirmation(
      context,
      title: 'Encerrar assinatura',
      message:
          'Encerrar a assinatura de ${s.studentName}? Para de gerar cobranças; as em aberto continuam até '
          'serem pagas ou canceladas.',
      confirmLabel: 'Encerrar',
      cancelLabel: 'Voltar',
    );
    if (ok && mounted) await _done(() => widget.api.end(s.id, null), 'Assinatura encerrada.');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final first = FinanceText.firstName(s?.studentName);
    return finColumn([
      if (s == null)
        AppSelect<String>(
          label: widget.isNutritionist ? 'Paciente' : 'Aluno',
          value: _studentId,
          options: [('', 'Escolha…'), for (final st in widget.students) (st.id, st.name)],
          onChanged: (v) => setState(() => _studentId = v),
        ),
      AppSelect<String>(
        label: 'Plano',
        value: _planId,
        options: [
          for (final p in widget.plans)
            (p.id, '${p.name} · ${FinanceText.money(p.priceCents, withCents: false)}/${FinanceText.period(p.period)}'),
        ],
        onChanged: (id) => setState(() => _choosePlan(id)),
      ),
      AppTextField(label: 'Valor para ${first.isEmpty ? 'o aluno' : first}', controller: _value, decimal: true),
      AppSelect<int>(
        key: ValueKey('due$_planId'),
        label: 'Vence todo dia',
        value: _dueDay,
        options: [for (var d = 1; d <= 28; d++) (d, '$d')],
        onChanged: (d) => setState(() => _dueDay = d),
      ),
      FinanceModePicker(mode: _mode, clutchActive: widget.clutchActive, onChanged: (m) => setState(() => _mode = m)),
      if (_mode == FinanceMode.outside)
        AppSelect<FinanceMethod>(
          label: 'Paga com',
          value: _method,
          options: [for (final m in FinanceMethod.values) (m, FinanceText.method(m))],
          onChanged: (m) => setState(() => _method = m),
        ),
      if (s == null) FinDateField(label: 'Início', value: _start, onChanged: (d) => setState(() => _start = d)),
      if (s != null) ...[
        FinSwitchRow(
          title: 'Régua de cobrança',
          subtitle: _reminderPaused ? 'Pausada para este aluno' : 'Ativa',
          value: !_reminderPaused,
          onChanged: (v) => setState(() => _reminderPaused = !v),
        ),
        if (s.state == FinanceSubscriptionState.active) ...[
          FinDateField(label: 'Pausar até', value: _pauseUntil, onChanged: (d) => setState(() => _pauseUntil = d)),
          AppButton(
            label: 'Pausar (férias, lesão)',
            expand: true,
            onPressed: _busy
                ? null
                : () => _done(
                    () => widget.api.pause(s.id, _pauseUntil),
                    'Assinatura pausada até ${FinanceText.day(_pauseUntil)}.',
                  ),
          ),
        ] else if (s.state == FinanceSubscriptionState.paused)
          AppButton(
            label: 'Reativar agora',
            expand: true,
            onPressed: _busy ? null : () => _done(() => widget.api.resume(s.id), 'Assinatura reativada.'),
          ),
        if (s.state != FinanceSubscriptionState.ended)
          AppButton.danger(label: 'Encerrar assinatura', expand: true, onPressed: _busy ? null : _end),
        const FinNote('Encerrar não apaga o histórico. Cobranças em aberto continuam até serem pagas ou canceladas.'),
      ],
      if (_error != null) AlertBox(_error!),
      if (s?.state != FinanceSubscriptionState.ended)
        AppButton.primary(
          label: s == null ? 'Criar assinatura' : 'Salvar',
          expand: true,
          onPressed: _busy ? null : _save,
        ),
    ]);
  }
}
