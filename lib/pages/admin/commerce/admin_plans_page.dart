import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/billing_api.dart';
import '../../../billing/billing_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/finance/finance_ui.dart' show FinSwitchRow;
import '../../../widgets/form.dart';
import '../../../widgets/side_drawer.dart';
import '../../../widgets/surfaces.dart';
import '../../billing/billing_widgets.dart' show BillingBadge;
import '../../home/home_widgets.dart' show unitSpan;
import '../../profile/profile_widgets.dart' show SectionTitle;
import '../../system_pages.dart';
import 'commerce_widgets.dart';

const _audiences = [('professional', 'Personal e nutricionista'), ('student', 'Aluno')];

/// O que o plano inclui, como no card do admin (difere do público: mostra o "ilimitado" do aluno).
List<String> adminPlanFeatures(AdminBillingPlan p) => [
      if (p.audience == 'professional')
        p.maxClients == null ? 'Alunos e pacientes ilimitados' : BillingText.clients(p.maxClients!)
      else ...[
        p.maxWorkoutRoutines == null ? 'Rotinas de treino ilimitadas' : 'Até ${p.maxWorkoutRoutines} rotinas de treino',
        p.maxDiets == null ? 'Dietas ilimitadas' : 'Até ${p.maxDiets} dietas',
        if (p.includesAiWorkout) 'Treino com IA',
        if (p.includesAiDiet) 'Dieta com IA',
      ],
      if (p.trialDays > 0) '${p.trialDays} dias de teste no cartão',
    ];

/// O admin pensa em reais; a API guarda centavos. Negativo vira 0.
int reaisToCents(double reais) => (reais < 0 ? 0 : reais * 100).round();

/// `Admin/BillingPlans.razor` (`/admin/planos`). O formulário abre na gaveta (era um modal).
class AdminPlansPage extends StatefulWidget {
  const AdminPlansPage({super.key});

  @override
  State<AdminPlansPage> createState() => _AdminPlansPageState();
}

class _AdminPlansPageState extends State<AdminPlansPage> {
  late final _api = BillingApi(context.read<ApiClient>());
  List<AdminBillingPlan>? _plans;
  String? _info, _error;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _api.listAdminPlans();
    if (!mounted) return;
    setState(() => result.isSuccess ? _plans = result.value : _error = result.error);
  }

  Future<void> _openForm(AdminBillingPlan? editing) async {
    final saved = await showSideDrawer<AdminBillingPlanSaved>(
      context,
      title: editing == null ? 'Novo plano' : 'Editar ${editing.name}',
      builder: (_) => _PlanForm(api: _api, editing: editing),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _error = null;
      _info = saved.productSyncError != null
          ? 'Plano ${saved.plan.name} salvo, mas os produtos do pagamento não foram criados (${saved.productSyncError}). Aperte "Sincronizar produtos do pagamento".'
          : 'Plano ${saved.plan.name} salvo.';
    });
    await _load();
  }

  Future<void> _sync() async {
    setState(() {
      _syncing = true;
      _info = _error = null;
    });
    final result = await _api.syncProducts();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      final r = result.value;
      if (r != null) {
        _info =
            'Produtos do pagamento sincronizados: ${r.created} criados, ${r.adopted} adotados do painel, ${r.existing} já existiam.';
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) => adminList(gapped([
        const PageTitle('Planos'),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton.primary(label: 'Novo plano', onPressed: () => _openForm(null)),
          // Liga os produtos do cartão do gateway ao Clutch; sem isso o checkout no cartão responde "indisponível".
          AppButton(
              label: _syncing ? 'Sincronizando...' : 'Sincronizar produtos do pagamento',
              onPressed: _syncing ? null : _sync),
        ]),
        if (_info != null) AlertBox(_info!, kind: AlertKind.info),
        if (_error != null) AlertBox(_error!),
        if (_plans == null && _error == null)
          const Skeleton.cards(count: 3)
        else if (_plans != null)
          for (final (audience, title) in _audiences) ...[
            SectionTitle(title),
            for (final plan in _plans!.where((p) => p.audience == audience))
              _AdminPlanCard(plan: plan, onEdit: () => _openForm(plan)),
          ],
      ]));
}

class _AdminPlanCard extends StatelessWidget {
  const _AdminPlanCard({required this.plan, required this.onEdit});

  final AdminBillingPlan plan;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    return Opacity(
      // `.is-off`: desativado fica apagado, mas editável.
      opacity: plan.active ? 1 : 0.65,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionTitle(plan.name),
                  Text(plan.code, style: mono(context, size: 13, color: c.textMuted)),
                ]),
              ),
              const SizedBox(width: AppSpace.x1),
              BillingBadge.text(plan.active ? 'À venda' : 'Desativado'),
            ]),
            if (plan.description.trim().isNotEmpty) Text(plan.description, style: muted),
            for (final price in plan.prices)
              Row(children: [
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: BillingText.cycle(price.cycle)),
                    if (price.discountPercent > 0) TextSpan(text: ' −${price.discountPercent}%', style: monoInherit),
                  ]), style: muted),
                ),
                Text.rich(TextSpan(children: [
                  unitSpan(context, 'R\$', 16),
                  TextSpan(text: BillingText.amount(price.totalPriceCents), style: mono(context, size: 16)),
                ])),
              ]),
            for (final feature in adminPlanFeatures(plan)) Text('· $feature', style: TextStyle(color: c.text)),
            Row(children: [
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${plan.subscribers}', style: monoInherit),
                  TextSpan(text: plan.subscribers == 1 ? ' assinatura em vigor' : ' assinaturas em vigor'),
                ]), style: muted),
              ),
              AppButton(label: 'Editar', onPressed: onEdit),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Formulário de criar/editar. Fecha devolvendo o plano salvo.
class _PlanForm extends StatefulWidget {
  const _PlanForm({required this.api, required this.editing});

  final BillingApi api;
  final AdminBillingPlan? editing;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  late final BillingPlanForm _form =
      widget.editing == null ? BillingPlanForm() : BillingPlanForm.from(widget.editing!);
  late final _price = TextEditingController(text: _reais(_form.monthlyPriceCents));
  late final _annual = TextEditingController(text: _reais(_form.annualPriceCents));
  late final _trial = TextEditingController(text: '${_form.trialDays}');
  late final _code = TextEditingController(text: _form.code);
  late final _name = TextEditingController(text: _form.name);
  late final _description = TextEditingController(text: _form.description);
  late final _clients = TextEditingController(text: _opt(_form.maxClients));
  late final _routines = TextEditingController(text: _opt(_form.maxWorkoutRoutines));
  late final _diets = TextEditingController(text: _opt(_form.maxDiets));
  bool _saving = false;
  String? _error;

  static String _reais(int cents) =>
      cents % 100 == 0 ? '${cents ~/ 100}' : '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

  static String _opt(int? v) => v?.toString() ?? '';
  static int? _parseOpt(String s) => int.tryParse(s.trim());

  @override
  void dispose() {
    for (final c in [_price, _annual, _trial, _code, _name, _description, _clients, _routines, _diets]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setPrice(String raw) {
    _form.monthlyPriceCents = reaisToCents(parseDecimal(raw) ?? 0);
    if (_form.monthlyPriceCents == 0) {
      _form.trialDays = _form.annualPriceCents = 0;
      _trial.text = _annual.text = '0';
    }
    setState(() {});
  }

  Future<void> _save() async {
    final form = _form;
    // Limite que não se aplica ao público vai vazio, para não ficar escondido no plano.
    if (form.audience == 'professional') {
      form.maxWorkoutRoutines = form.maxDiets = null;
      form.includesAiWorkout = form.includesAiDiet = false;
    } else {
      form.maxClients = null;
    }
    if (form.monthlyPriceCents == 0) form.trialDays = form.annualPriceCents = 0;
    setState(() {
      _saving = true;
      _error = null;
    });
    final editing = widget.editing;
    final result = editing == null ? await widget.api.createPlan(form) : await widget.api.updatePlan(editing.code, form);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _saving = false;
        _error = result.error;
      });
      return;
    }
    Navigator.of(context).pop(result.value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final editing = widget.editing;
    final professional = _form.audience == 'professional';
    final free = _form.monthlyPriceCents == 0;
    final enabled = !_saving;
    TextStyle muted = TextStyle(color: c.textMuted, fontSize: 13.6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        if (editing != null)
          Text.rich(
            TextSpan(children: [
              const TextSpan(
                  text: 'Preço e dias de teste novos valem para quem assinar depois; quem já assina segue pagando o valor '
                      'de antes. Limites e recursos mudam na hora para as '),
              TextSpan(text: '${editing.subscribers}', style: monoInherit),
              const TextSpan(text: ' assinaturas em vigor.'),
            ]),
            style: TextStyle(color: c.textMuted),
          ),
        if (editing == null) ...[
          AppSelect<String>(
            label: 'Para quem',
            value: _form.audience,
            options: _audiences,
            onChanged: enabled ? (v) => setState(() => _form.audience = v) : null,
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppTextField(
              label: 'Código',
              hint: 'professional-20',
              monoText: true,
              enabled: enabled,
              controller: _code,
              onChanged: (v) => _form.code = v,
            ),
            const SizedBox(height: 4),
            Text('Fica fixo. Letras minúsculas, números e hífen.', style: muted),
          ]),
        ],
        AppTextField(
          label: 'Nome',
          maxLength: 60,
          enabled: enabled,
          controller: _name,
          onChanged: (v) => _form.name = v,
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Preço mensal (R\$)',
            decimal: true,
            controller: _price,
            enabled: enabled && !(editing?.isFree ?? false),
            onChanged: _setPrice,
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: '0', style: monoInherit),
              const TextSpan(text: ' = gratuito.'),
            ]),
            style: muted,
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'Preço anual (R\$)',
            decimal: true,
            controller: _annual,
            enabled: enabled && !free,
            onChanged: (v) => _form.annualPriceCents = reaisToCents(parseDecimal(v) ?? 0),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'O ano inteiro, de uma vez. No máximo '),
              const TextSpan(text: '12', style: monoInherit),
              const TextSpan(text: ' vezes o mensal.'),
            ]),
            style: muted,
          ),
        ]),
        AppTextField(
          label: 'Dias de teste no cartão',
          numeric: true,
          controller: _trial,
          enabled: enabled && !free,
          onChanged: (v) => _form.trialDays = (int.tryParse(v) ?? 0).clamp(0, 30),
        ),
        if (professional)
          AppTextField(
            label: 'Máximo de alunos ou pacientes',
            numeric: true,
            hint: 'Sem limite',
            enabled: enabled,
            controller: _clients,
            onChanged: (v) => _form.maxClients = _parseOpt(v),
          )
        else ...[
          AppTextField(
            label: 'Máximo de rotinas de treino',
            numeric: true,
            hint: 'Sem limite',
            enabled: enabled,
            controller: _routines,
            onChanged: (v) => _form.maxWorkoutRoutines = _parseOpt(v),
          ),
          AppTextField(
            label: 'Máximo de dietas',
            numeric: true,
            hint: 'Sem limite',
            enabled: enabled,
            controller: _diets,
            onChanged: (v) => _form.maxDiets = _parseOpt(v),
          ),
          FinSwitchRow(
            title: 'Treino com IA',
            value: _form.includesAiWorkout,
            onChanged: enabled ? (v) => setState(() => _form.includesAiWorkout = v) : null,
          ),
          FinSwitchRow(
            title: 'Dieta com IA',
            value: _form.includesAiDiet,
            onChanged: enabled ? (v) => setState(() => _form.includesAiDiet = v) : null,
          ),
        ],
        AppTextField(
          label: 'Descrição',
          maxLength: 200,
          maxLines: 3,
          minLines: 2,
          enabled: enabled,
          controller: _description,
          onChanged: (v) => _form.description = v,
        ),
        if (editing != null)
          FinSwitchRow(
            title: 'À venda',
            subtitle: 'Desativado some da página de planos; quem já assina continua.',
            value: _form.active,
            onChanged: enabled && !const {'student-free', 'professional-base'}.contains(editing.code) ? (v) => setState(() => _form.active = v) : null,
          ),
        if (_error != null) AlertBox(_error!),
        AppButton.primary(label: _saving ? 'Salvando...' : 'Salvar', onPressed: enabled ? _save : null, expand: true),
        AppButton(label: 'Cancelar', onPressed: enabled ? () => Navigator.of(context).pop() : null, expand: true),
      ],
    );
  }
}
