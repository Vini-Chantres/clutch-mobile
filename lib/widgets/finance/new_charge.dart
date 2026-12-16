import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../buttons.dart';
import '../form.dart';
import '../surfaces.dart';
import 'finance_ui.dart';
import 'mode_picker.dart';

/// `FinanceNewCharge.razor`: cobrança avulsa (avaliação, consulta extra). Escolher um plano
/// preenche descrição, valor e forma (tudo continua editável). Fecha com a [Charge] criada.
class FinanceNewCharge extends StatefulWidget {
  const FinanceNewCharge({
    super.key,
    required this.api,
    required this.students,
    this.plans = const [],
    this.isNutritionist = false,
    this.clutchActive = false,
    this.today,
  });

  final FinanceApi api;
  final List<FinanceStudent> students;
  final List<FinancePlan> plans;
  final bool isNutritionist, clutchActive;
  final DateTime? today;

  @override
  State<FinanceNewCharge> createState() => _FinanceNewChargeState();
}

class _FinanceNewChargeState extends State<FinanceNewCharge> {
  String _studentId = '';
  String _planId = '';
  late final _description = TextEditingController(text: widget.isNutritionist ? 'Consulta avulsa' : 'Avaliação física');
  final _value = TextEditingController();
  late DateTime _due = () {
    final t = widget.today ?? DateTime.now();
    return DateTime(t.year, t.month, t.day + 7);
  }();
  FinanceMethod _method = FinanceMethod.pix;
  late FinanceMode _mode = widget.clutchActive ? FinanceMode.clutch : FinanceMode.outside;
  bool _busy = false;
  String? _error;

  List<FinancePlan> get _activePlans => widget.plans.where((p) => p.active).toList();

  @override
  void dispose() {
    _description.dispose();
    _value.dispose();
    super.dispose();
  }

  void _planChosen(String id) {
    setState(() {
      _planId = id;
      final plan = widget.plans.where((p) => p.id == id).firstOrNull;
      if (plan == null) return;
      _description.text = plan.name;
      _value.text = FinanceText.money(plan.priceCents);
      if (widget.clutchActive) _mode = plan.defaultMode;
    });
  }

  Future<void> _create() async {
    final cents = FinanceText.parseCents(_value.text);
    final error = _studentId.isEmpty
        ? 'Escolha o aluno.'
        : _description.text.trim().isEmpty
        ? 'Informe a descrição.'
        : cents == null
        ? 'Informe o valor.'
        : null;
    setState(() => _error = error);
    if (error != null) return;

    setState(() => _busy = true);
    final created = await widget.api.createCharge(
      CreateChargeRequest(
        _studentId,
        _description.text.trim(),
        cents!,
        _due,
        _mode == FinanceMode.clutch ? FinanceMethod.pix : _method,
        null,
        _mode,
        _planId.isEmpty ? null : _planId,
      ),
    );
    if (!mounted) return;
    if (!created.isSuccess) {
      setState(() {
        _busy = false;
        _error = created.error;
      });
      return;
    }
    Navigator.pop(context, created.value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.students.isEmpty) {
      return FinNote('Você ainda não tem ${widget.isNutritionist ? 'pacientes vinculados' : 'alunos vinculados'}.');
    }
    final plans = _activePlans;
    return finColumn([
      AppSelect<String>(
        label: widget.isNutritionist ? 'Paciente' : 'Aluno',
        value: _studentId,
        options: [('', 'Escolha…'), for (final s in widget.students) (s.id, s.name)],
        onChanged: (v) => setState(() => _studentId = v),
      ),
      if (plans.isNotEmpty)
        AppSelect<String>(
          label: 'Plano (opcional)',
          value: _planId,
          options: [
            ('', 'Sem plano (avulsa)'),
            for (final p in plans) (p.id, '${p.name} · ${FinanceText.money(p.priceCents)}'),
          ],
          onChanged: _planChosen,
        ),
      AppTextField(label: 'Descrição', controller: _description, maxLength: 120),
      AppTextField(label: 'Valor', controller: _value, hint: 'R\$ 0,00', decimal: true),
      FinDateField(label: 'Vencimento', value: _due, onChanged: (d) => setState(() => _due = d)),
      FinanceModePicker(mode: _mode, clutchActive: widget.clutchActive, onChanged: (m) => setState(() => _mode = m)),
      if (_mode == FinanceMode.outside)
        AppSelect<FinanceMethod>(
          label: 'Forma (por fora)',
          value: _method,
          options: [for (final m in FinanceMethod.values) (m, FinanceText.method(m))],
          onChanged: (m) => setState(() => _method = m),
        ),
      if (_error != null) AlertBox(_error!),
      AppButton.primary(label: 'Criar cobrança', onPressed: _busy ? null : _create, expand: true),
    ]);
  }
}
