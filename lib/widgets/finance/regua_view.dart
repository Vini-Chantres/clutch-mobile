import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../form.dart';
import '../side_drawer.dart';
import '../surfaces.dart';
import 'finance_ui.dart';

/// `FinanceReguaView.razor`: 5 passos fixos (D−3, D0, D+1, D+3, D+7) com liga/desliga, canais e
/// texto; e as regras (multa, juros, desconto, Pix, horário, domingo, recibo). App e e-mail
/// saem sozinhos; WhatsApp entra na fila do dia do Resumo.
class FinanceReguaView extends StatefulWidget {
  const FinanceReguaView({
    super.key,
    required this.api,
    required this.settings,
    this.example,
    this.professionalName,
    this.isNutritionist = false,
    required this.onSaved,
  });

  final FinanceApi api;
  final FinanceSettings settings;

  /// Cobrança real para as prévias (uma atrasada, senão a primeira).
  final Charge? example;
  final String? professionalName;
  final bool isNutritionist;
  final ValueChanged<FinanceSettings> onSaved;

  static const channelNames = [('App', 'App'), ('Email', 'E-mail'), ('WhatsApp', 'WhatsApp · fila')];
  static const variables = [
    '{nome}',
    '{plano}',
    '{valor}',
    '{vencimento}',
    '{competencia}',
    '{valor_atualizado}',
    '{prazo}',
    '{pagamento}',
    '{profissional}',
  ];

  static String when(int offset) => offset == 0 ? 'D0' : '${offset > 0 ? 'D+' : 'D−'}${offset.abs()}';

  /// Prévia com um aluno real (ou um exemplo). Mesma troca de variáveis da API.
  static String fill(String template, {Charge? example, String? professionalName, String? pixKey, DateTime? today}) {
    final c = example;
    final now = today ?? DateTime.now();
    final first = FinanceText.firstName(c?.studentName);
    final name = first.isEmpty ? 'Ana' : first;
    final pro = FinanceText.firstName(professionalName);
    final net = c?.netCents ?? 18000;
    final due = c?.dueDate ?? DateTime(now.year, now.month, now.day);
    final pix = pixKey?.trim() ?? '';
    final payment = pix.isEmpty ? 'Combine o pagamento direto com $pro.' : 'Pix: $pixKey ($professionalName)';
    return template
        .replaceAll('{nome}', name)
        .replaceAll('{plano}', c?.planName ?? c?.description ?? 'Mensal')
        .replaceAll('{valor}', FinanceText.money(net))
        .replaceAll('{vencimento}', FinanceText.day(due))
        .replaceAll('{competencia}', FinanceText.monthName((c?.competence ?? due).month))
        .replaceAll('{valor_atualizado}', FinanceText.money(c?.updatedCents ?? net))
        .replaceAll('{prazo}', FinanceText.day(DateTime(now.year, now.month, now.day + 3)))
        .replaceAll('{pagamento}', payment)
        .replaceAll('{profissional}', pro);
  }

  @override
  State<FinanceReguaView> createState() => _FinanceReguaViewState();
}

class _FinanceReguaViewState extends State<FinanceReguaView> {
  late List<ReminderStep> _steps = [...widget.settings.steps];
  late final Map<String, String> _templates = {...widget.settings.templates};
  late final _fine = TextEditingController(text: FinanceText.decimal(widget.settings.finePercent, 2));
  late final _interest = TextEditingController(text: FinanceText.decimal(widget.settings.interestPercentPerMonth, 2));
  late final _discount = TextEditingController(
    text: FinanceText.decimal(widget.settings.punctualityDiscountPercent, 2),
  );
  late final _pix = TextEditingController(text: widget.settings.pixKey ?? '');
  late int _hour = widget.settings.sendHour;
  late bool _sunday = widget.settings.sendOnSunday;
  late bool _receipt = widget.settings.autoReceipt;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_fine, _interest, _discount, _pix]) {
      c.dispose();
    }
    super.dispose();
  }

  String _fill(String template) => FinanceReguaView.fill(
    template,
    example: widget.example,
    professionalName: widget.professionalName,
    pixKey: _pix.text,
  );

  void _toggleChannel(int index, String channel) {
    final s = _steps[index];
    final channels = s.channels.contains(channel)
        ? s.channels.where((c) => c != channel).toList()
        : [...s.channels, channel];
    setState(() => _steps = [..._steps]..[index] = s.copyWith(channels: channels));
  }

  Future<void> _editTemplate(String key) async {
    final text = await showSideDrawer<String>(
      context,
      title: 'Texto · ${FinanceText.templateName(key)}',
      builder: (_) => _TemplateEditor(initial: _templates[key] ?? '', example: widget.example, fill: _fill),
    );
    if (text != null && mounted) setState(() => _templates[key] = text);
  }

  Future<void> _save() async {
    final fine = FinanceText.parseDecimalPt(_fine.text);
    final interest = FinanceText.parseDecimalPt(_interest.text);
    final discount = FinanceText.parseDecimalPt(_discount.text);
    if (fine == null || interest == null || discount == null) {
      setState(() => _error = 'Confira multa, juros e desconto (só números).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final pix = _pix.text;
    final saved = await widget.api.saveSettings(
      FinanceSettings(
        finePercent: fine,
        interestPercentPerMonth: interest,
        punctualityDiscountPercent: discount,
        pixKey: pix.isEmpty ? null : pix,
        sendHour: _hour,
        sendOnSunday: _sunday,
        autoReceipt: _receipt,
        steps: _steps,
        templates: _templates,
      ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = saved.error;
    });
    if (saved.isSuccess) widget.onSaved(saved.value!);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return finColumn([
      FinCard(
        title: 'Passos',
        trailing: Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 12, color: c.textMuted),
            children: [
              const TextSpan(text: 'a partir das '),
              TextSpan(text: '${_hour.toString().padLeft(2, '0')}:00', style: monoInherit),
              if (!_sunday) const TextSpan(text: ', exceto domingo'),
            ],
          ),
        ),
        children: [
          for (final (i, s) in _steps.indexed) _step(i, s),
          const FinNote(
            'Variáveis: {nome} {plano} {valor} {vencimento} {competencia} {valor_atualizado} {prazo} '
            '{pagamento} {profissional}.',
          ),
        ],
      ),
      FinCard(
        title: 'Regras',
        children: [
          finColumn([
            _numRow('Multa por atraso', 'Cobrada uma vez (até 2%)', _fine, 'Multa em %'),
            _numRow('Juros', 'Ao mês, pró-rata por dia', _interest, 'Juros ao mês em %'),
            _numRow('Desconto de pontualidade', 'Pago até o vencimento', _discount, 'Desconto em %'),
            AppTextField(
              label: 'Chave Pix para quem paga por fora',
              hint: 'CPF, e-mail, telefone ou chave aleatória',
              controller: _pix,
              maxLength: 120,
              monoText: true,
              onChanged: (_) => setState(() {}),
            ),
            const FinNote('Vai nas mensagens no lugar do link'),
            AppSelect<int>(
              label: 'Enviar a partir das',
              value: _hour,
              options: [for (var h = 6; h <= 19; h++) (h, '${h.toString().padLeft(2, '0')}:00')],
              onChanged: (h) => setState(() => _hour = h),
            ),
            FinSwitchRow(
              title: 'Enviar recibo ao confirmar pagamento',
              subtitle: 'No app do aluno',
              value: _receipt,
              onChanged: (v) => setState(() => _receipt = v),
            ),
            FinSwitchRow(title: 'Enviar aos domingos', value: _sunday, onChanged: (v) => setState(() => _sunday = v)),
            Opacity(
              opacity: .6,
              child: FinSwitchRow(
                title: 'Suspender acesso ao ${widget.isNutritionist ? 'plano alimentar' : 'treino'} por atraso',
                subtitle: 'Em aberto: ainda não disponível',
                value: false,
                onChanged: null,
              ),
            ),
          ]),
        ],
      ),
      const FinCard(
        title: 'Boas práticas',
        children: [
          FinNote(
            '• Mensagem só para o aluno, nunca em grupo.\n'
            '• Sempre com valor, vencimento e como pagar.\n'
            '• Ofereça combinar outra data; pausar a régua do aluno é um toque.\n'
            '• Sem envio antes das 8 h ou depois das 20 h.',
          ),
        ],
      ),
      if (_error != null) AlertBox(_error!),
      AppButton.primary(label: 'Salvar régua', onPressed: _busy ? null : _save, expand: true),
    ]);
  }

  Widget _step(int index, ReminderStep s) {
    final c = context.colors;
    return Opacity(
      opacity: s.on ? 1 : .6,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(FinanceReguaView.when(s.offset), style: mono(context, size: 16, weight: FontWeight.w700)),
                  Text(
                    s.offset == 0
                        ? 'no dia'
                        : s.offset < 0
                        ? 'antes'
                        : 'depois',
                    style: TextStyle(fontSize: 11, color: c.textFaint),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.name,
                          style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                        ),
                      ),
                      FinSwitch(
                        value: s.on,
                        label: 'Ligar ${s.name}',
                        onChanged: (v) => setState(() => _steps = [..._steps]..[index] = s.copyWith(on: v)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: AppSpace.x1,
                    runSpacing: AppSpace.x1,
                    children: [
                      for (final (key, label) in FinanceReguaView.channelNames)
                        ChipButton(
                          selected: s.channels.contains(key),
                          onPressed: () => _toggleChannel(index, key),
                          child: Text(label),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.x1),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Text(
                      _fill(_templates[s.template] ?? ''),
                      style: TextStyle(fontSize: 13, color: c.textMuted),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FinLink('Editar texto', onPressed: () => _editTemplate(s.template)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numRow(String title, String subtitle, TextEditingController controller, String label) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w600, color: context.colors.text),
            ),
            FinNote(subtitle),
          ],
        ),
      ),
      SizedBox(
        width: 88,
        child: Semantics(
          label: label,
          child: AppTextField(controller: controller, decimal: true, suffix: const Text('%')),
        ),
      ),
    ],
  );
}

/// A janela "Texto · …": edita o modelo com as variáveis e mostra o exemplo.
class _TemplateEditor extends StatefulWidget {
  const _TemplateEditor({required this.initial, required this.example, required this.fill});
  final String initial;
  final Charge? example;
  final String Function(String) fill;

  @override
  State<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<_TemplateEditor> {
  late final _draft = TextEditingController(text: widget.initial);

  @override
  void initState() {
    super.initState();
    _draft.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ex = widget.example;
    return finColumn([
      AppTextField(label: 'Modelo', controller: _draft, maxLines: 9, minLines: 6),
      Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          for (final v in FinanceReguaView.variables)
            ChipButton(
              onPressed: () => _draft.text += v,
              child: Text(v, style: monoInherit),
            ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FinEyebrow('Exemplo${ex == null ? '' : ' com ${FinanceText.firstName(ex.studentName)}'}'),
          const SizedBox(height: AppSpace.x1),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Text(widget.fill(_draft.text), style: TextStyle(fontSize: 14, color: c.text)),
          ),
        ],
      ),
      AppButton.primary(
        label: 'Usar este texto',
        expand: true,
        onPressed: () {
          if (_draft.text.trim().isEmpty) return;
          Navigator.pop(context, _draft.text);
        },
      ),
    ]);
  }
}
