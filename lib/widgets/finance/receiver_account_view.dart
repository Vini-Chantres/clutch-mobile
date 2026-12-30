import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/finance_api.dart';
import '../../api/user_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../form.dart';
import '../surfaces.dart';
import 'asaas_seal.dart';
import 'finance_ui.dart';

/// `ReceiverAccountView.razor`: receber pelo app, com a conta do profissional no Asaas.
/// Apresentação, cadastro, análise e saldo com saque.
class ReceiverAccountView extends StatefulWidget {
  const ReceiverAccountView({
    super.key,
    required this.api,
    required this.account,
    this.professionalName,
    required this.onChanged,
    required this.onMessage,
  });

  final FinanceApi api;
  final ReceiverAccount account;
  final String? professionalName;
  final ValueChanged<ReceiverAccount> onChanged;
  final ValueChanged<String> onMessage;

  @override
  State<ReceiverAccountView> createState() => _ReceiverAccountViewState();
}

class _ReceiverAccountViewState extends State<ReceiverAccountView> {
  late final _name = TextEditingController(text: widget.professionalName ?? '');
  final _taxId = TextEditingController(), _income = TextEditingController(), _phone = TextEditingController();
  final _postalCode = TextEditingController(), _street = TextEditingController(), _number = TextEditingController();
  final _complement = TextEditingController(), _province = TextEditingController(), _amount = TextEditingController();
  DateTime? _birthDate;
  ReceiverCompanyType? _companyType;
  bool _form = false, _terms = false, _accept = false, _busy = false;
  String? _error;

  ReceiverAccount get _a => widget.account;
  bool get _isCompany => _taxId.text.replaceAll(RegExp(r'\D'), '').length > 11;
  String get _percent => _a.commissionPercent == null ? '—' : '${FinanceText.decimal(_a.commissionPercent!, 2)}%';

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void didUpdateWidget(ReceiverAccountView old) {
    super.didUpdateWidget(old);
    _prefill();
  }

  /// O valor do saque começa com todo o disponível.
  void _prefill() {
    final b = _a.balanceCents ?? 0;
    if (b > 0 && _amount.text.isEmpty) _amount.text = FinanceText.amount(b);
  }

  @override
  void dispose() {
    for (final c in [
      _name, _taxId, _income, _phone, _postalCode, _street, _number, _complement, _province, _amount, //
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// O CEP preenche rua e bairro; se a consulta falhar, a pessoa digita.
  Future<void> _findAddress(String text) async {
    if (text.replaceAll(RegExp(r'\D'), '').length != 8) return;
    final found = (await UserApi(context.read<ApiClient>()).findPostalCode(text)).value;
    if (!mounted || found == null) return;
    if (found.street.isNotEmpty) _street.text = found.street;
    if (found.neighborhood.isNotEmpty) _province.text = found.neighborhood;
  }

  Future<void> _open() async {
    final income = FinanceText.parseCents(_income.text);
    final error = income == null
        ? (_isCompany ? 'Informe o faturamento mensal.' : 'Informe a renda mensal.')
        : _accept
        ? null
        : 'Leia e aceite as condições para continuar.';
    setState(() => _error = error);
    if (error != null) return;

    setState(() => _busy = true);
    final result = await widget.api.openReceiverAccount(
      OpenReceiverAccountRequest(
        name: _name.text.trim(),
        taxId: _taxId.text,
        birthDate: _isCompany ? null : _birthDate,
        companyType: _isCompany ? _companyType : null,
        monthlyIncomeCents: income!,
        mobilePhone: _phone.text,
        postalCode: _postalCode.text,
        address: _street.text,
        addressNumber: _number.text,
        complement: _complement.text.trim().isEmpty ? null : _complement.text.trim(),
        province: _province.text,
        acceptTerms: _accept,
      ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
      if (result.isSuccess) _form = false;
    });
    if (!result.isSuccess) return;
    widget.onChanged(result.value!);
    widget.onMessage('Cadastro enviado. Avisamos no sino quando a conta for aprovada.');
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.receiverAccount();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
    });
    if (result.isSuccess) widget.onChanged(result.value!);
  }

  Future<void> _withdraw() async {
    final cents = FinanceText.parseCents(_amount.text);
    final balance = _a.balanceCents ?? 0;
    if (cents == null || cents > balance) {
      setState(
        () => _error = cents == null ? 'Informe o valor do saque.' : 'O disponível é ${FinanceText.money(balance)}.',
      );
      return;
    }
    final ok = await askConfirmation(
      context,
      title: 'Sacar',
      message: 'Sacar ${FinanceText.money(cents)} para a chave PIX do CPF ou CNPJ ${_a.taxIdMasked}?',
      confirmLabel: 'Sacar',
      cancelLabel: 'Voltar',
    );
    if (!ok || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.withdrawFromAccount(cents);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    _amount.clear();
    await _reload();
    if (!mounted) return;
    widget.onMessage(
      result.value!.status == FinancePayoutStatus.completed
          ? 'Saque de ${FinanceText.money(cents)} enviado.'
          : 'Saque de ${FinanceText.money(cents)} em andamento. Se não for concluído, avisamos no sino.',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_form) return _signUp();
    return switch (_a.status) {
      null => _intro(),
      ReceiverAccountStatus.approved => _approved(),
      final s => _situation(s),
    };
  }

  Widget _intro() => FinCard(
    title: 'Seu aluno paga por PIX ou cartão',
    children: [
      finColumn([
        const FinNote('Você recebe em uma conta no seu nome, aberta no Asaas. A baixa é automática.'),
        Column(
          children: [
            _line('Desconto por pagamento', TextSpan(text: _percent, style: monoInherit)),
            _line('PIX', const TextSpan(text: 'cai na hora')),
            _line(
              'Cartão',
              const TextSpan(
                children: [
                  TextSpan(text: 'cerca de '),
                  TextSpan(text: '32', style: monoInherit),
                  TextSpan(text: ' dias por parcela'),
                ],
              ),
            ),
            _line('Cobrança mínima', const TextSpan(text: 'R\$ 50,00', style: monoInherit)),
          ],
        ),
        Text(
          'O desconto já inclui a tarifa do Asaas e a taxa de serviço do Clutch. Cada pagamento mostra as duas separadas.',
          style: TextStyle(fontSize: 13, color: context.colors.textMuted, height: 1.4),
        ),
        AppButton.primary(label: 'Abrir minha conta', expand: true, onPressed: () => setState(() => _form = true)),
        const AsaasSeal('Conta e pagamentos são serviços do Asaas.'),
      ]),
    ],
  );

  Widget _line(String label, InlineSpan value) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: FinBetween(
        Text(label, style: TextStyle(fontSize: 14, color: c.textMuted)),
        Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 14, color: c.text),
            children: [value],
          ),
        ),
      ),
    );
  }

  Widget _signUp() {
    final now = DateTime.now();
    return FinCard(
      title: 'Abrir conta no Asaas',
      children: [
        finColumn([
          const FinEyebrow('Seus dados'),
          AppTextField(
            label: 'Nome do titular',
            controller: _name,
            maxLength: 100,
            autofillHints: const [AutofillHints.name],
          ),
          _digits('CPF ou CNPJ', _taxId, '000.000.000-00', 18, onChanged: (_) => setState(() {})),
          if (_isCompany)
            AppSelect<ReceiverCompanyType?>(
              label: 'Tipo de empresa',
              value: _companyType,
              options: const [
                (null, 'Escolha'),
                (ReceiverCompanyType.mei, 'MEI'),
                (ReceiverCompanyType.limited, 'Limitada (LTDA)'),
                (ReceiverCompanyType.individual, 'Empresário individual'),
                (ReceiverCompanyType.association, 'Associação'),
              ],
              onChanged: (v) => setState(() => _companyType = v),
            )
          else
            FinDateField(
              label: 'Data de nascimento',
              value: _birthDate,
              first: DateTime(1900),
              last: DateTime(now.year - 18, now.month, now.day),
              onChanged: (d) => setState(() => _birthDate = d),
            ),
          AppTextField(
            label: _isCompany ? 'Faturamento mensal' : 'Renda mensal',
            controller: _income,
            hint: 'R\$ 0,00',
            decimal: true,
          ),
          _digits('Celular com DDD', _phone, '(00) 00000-0000', 16),
          const FinEyebrow('Endereço'),
          _digits('CEP', _postalCode, '00000-000', 9, onChanged: _findAddress),
          AppTextField(label: 'Rua', controller: _street, maxLength: 200),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(label: 'Número', controller: _number, maxLength: 20, monoText: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(label: 'Compl. (opcional)', controller: _complement, maxLength: 100),
              ),
            ],
          ),
          AppTextField(label: 'Bairro', controller: _province, maxLength: 100),
          Align(
            alignment: Alignment.centerLeft,
            child: FinLink(
              _terms ? 'Fechar as condições' : 'Ler as condições de recebimento',
              onPressed: () => setState(() => _terms = !_terms),
            ),
          ),
          if (_terms) _termsBox(),
          FinCheck(
            value: _accept,
            onChanged: (v) => setState(() => _accept = v),
            text:
                'Li e aceito as condições. Sei que respondo por estornos e contestações e que o aluno verá '
                'meu nome, CPF ou CNPJ, e-mail e celular na página de pagamento.',
          ),
          if (_error != null) AlertBox(_error!),
          AppButton.primary(label: _busy ? 'Enviando...' : 'Abrir conta', expand: true, onPressed: _busy ? null : _open),
          AppButton(
            label: 'Voltar',
            expand: true,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _form = false;
                    _error = null;
                  }),
          ),
          const AsaasSeal('Conta aberta no Asaas, instituição de pagamento autorizada pelo Banco Central.'),
        ]),
      ],
    );
  }

  Widget _digits(
    String label,
    TextEditingController controller,
    String hint,
    int max, {
    ValueChanged<String>? onChanged,
  }) => AppTextField(
    label: label,
    controller: controller,
    hint: hint,
    maxLength: max,
    monoText: true,
    keyboardType: TextInputType.number,
    onChanged: onChanged,
  );

  /// O primeiro bloco é a cláusula-modelo do Asaas: não mudar as palavras.
  Widget _termsBox() {
    final style = TextStyle(fontSize: 13, color: context.colors.text, height: 1.4);
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return FinBox(
      child: finColumn(gap: AppSpace.x1, [
        Text('Prestação de Serviços Financeiros', style: style.merge(bold)),
        Text(
          'Os serviços financeiros e de pagamentos disponibilizados por meio da presente plataforma, incluindo '
          'abertura e manutenção de conta de pagamento, processamento de transações, emissão de boletos, '
          'transferências, pagamentos e demais movimentações de valores, são prestados pelo ASAAS GESTÃO '
          'FINANCEIRA INSTITUIÇÃO DE PAGAMENTOS S.A., instituição de pagamento autorizada a funcionar pelo '
          'Banco Central do Brasil.',
          style: style,
        ),
        Text(
          'A DOKIMOS TECNOLOGIA LTDA atua exclusivamente como integradora tecnológica e distribuidora da '
          'experiência do produto, não sendo instituição financeira ou de pagamento, nem realizando '
          'intermediação financeira em nome próprio.',
          style: style,
        ),
        Text(
          'O cliente declara ciência de que o relacionamento financeiro/de pagamentos e a responsabilidade '
          'regulatória pelos serviços acima descritos são do ASAAS GESTÃO FINANCEIRA S.A., nos termos da '
          'regulamentação vigente.',
          style: style,
        ),
        Text('Uso do Clutch', style: style.merge(bold)),
        Text.rich(
          TextSpan(
            style: style,
            children: [
              const TextSpan(text: '• De cada pagamento são descontados '),
              TextSpan(text: _percent, style: monoInherit),
              const TextSpan(
                text: ' do valor cobrado. Desse desconto sai a tarifa do Asaas, pelo processamento do pagamento; o restante é a taxa de serviço do Clutch, pelo uso da plataforma.',
              ),
            ],
          ),
        ),
        for (final t in const [
          'No cartão parcelado, o aluno paga um acréscimo, que cobre a tarifa maior do Asaas.',
          'Quem vende o serviço é você: estornos e contestações de cartão saem da sua conta.',
          'Se um cartão for contestado depois do saque, a sua conta pode ficar negativa até novos recebimentos cobrirem.',
          'O saque vai sempre para a chave PIX do seu próprio CPF ou CNPJ.',
          'A página de pagamento do Asaas mostra ao aluno o seu nome, CPF ou CNPJ, e-mail e celular.',
        ])
          Text('• $t', style: style),
      ]),
    );
  }

  Widget _situation(ReceiverAccountStatus status) {
    final c = context.colors;
    final (label, title, text) = switch (status) {
      ReceiverAccountStatus.opening => (
        'Confirmando',
        'Seu cadastro está sendo confirmado',
        'Costuma levar poucos minutos. Se demorar, envie os dados de novo: a conta não fica duplicada.',
      ),
      ReceiverAccountStatus.underReview => (
        'Em análise',
        'Sua conta está em análise',
        'Pode levar até 48 horas. Avisamos no sino quando sair o resultado.',
      ),
      ReceiverAccountStatus.missingDocuments => (
        'Falta documento',
        'Envie seu documento e uma selfie',
        'O envio é feito na página do Asaas. A análise pode levar até 48 horas, e avisamos no sino.',
      ),
      ReceiverAccountStatus.blockedByCentralBank => (
        'Bloqueada',
        'Você bloqueou a abertura de contas',
        'A proteção está ligada no Banco Central. Desative-a no Meu BC e volte aqui para atualizar.',
      ),
      ReceiverAccountStatus.closed => (
        'Encerrada',
        'Sua conta foi encerrada',
        'Para voltar a receber pelo app, fale com o suporte do Clutch.',
      ),
      _ => (
        'Não aprovada',
        'O Asaas não aprovou sua conta',
        'Fale com o suporte para saber o motivo. Enquanto isso, cobre por fora e dê baixa em Recebi.',
      ),
    };
    final waiting = status == ReceiverAccountStatus.opening || status == ReceiverAccountStatus.underReview;
    return FinCard(
      children: [
        finColumn([
          Align(
            alignment: Alignment.centerLeft,
            child: FinPill(label, bg: waiting ? c.surface2 : c.warningBg, fg: waiting ? c.textMuted : c.warningText),
          ),
          Text(
            title,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text),
          ),
          FinNote(text),
          if (_error != null) AlertBox(_error!),
          if (Uri.tryParse(_a.documentsUrl ?? '')?.scheme == 'https')
            AppButton.primary(label: 'Enviar no Asaas', expand: true, onPressed: () => openHttps(_a.documentsUrl)),
          if (status != ReceiverAccountStatus.closed)
            AppButton(label: 'Atualizar situação', expand: true, onPressed: _busy ? null : _reload),
          if (status == ReceiverAccountStatus.opening)
            AppButton(
              label: 'Enviar os dados de novo',
              expand: true,
              onPressed: _busy ? null : () => setState(() => _form = true),
            ),
          const AsaasSeal('A análise é feita pelo Asaas.', support: true),
        ]),
      ],
    );
  }

  Widget _approved() {
    final balance = _a.balanceCents;
    return finColumn([
      FinCard(
        children: [
          finColumn([
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FinEyebrow('Disponível para saque'),
                const SizedBox(height: 4),
                Text(
                  balance == null ? '—' : FinanceText.money(balance),
                  style: mono(context, size: 30, weight: FontWeight.w700),
                ),
              ],
            ),
            if (balance == null)
              const FinNote('Saldo indisponível agora. Tente de novo em instantes.')
            else if (balance < 0)
              const FinCallout(
                warn: true,
                badge: '!',
                child: Text(
                  'Um estorno ou contestação deixou a conta negativa. Os próximos recebimentos cobrem o valor '
                  'e liberam o saque.',
                ),
              ),
            if (!_a.readyToCharge)
              const FinCallout(
                badge: '!',
                child: Text(
                  'Falta ativar a chave PIX da conta. Costuma levar alguns minutos, e só depois dá para cobrar '
                  'pelo app.',
                ),
              ),
            if ((balance ?? 0) > 0)
              AppTextField(label: 'Valor do saque', controller: _amount, hint: 'R\$ 0,00', decimal: true),
            if (_error != null) AlertBox(_error!),
            AppButton.primary(
              label: 'Sacar',
              expand: true,
              onPressed: _busy || (balance ?? 0) <= 0 ? null : _withdraw,
            ),
            Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 13, color: context.colors.textMuted, height: 1.4),
                children: [
                  const TextSpan(text: 'Vai por PIX para a chave do seu CPF ou CNPJ '),
                  TextSpan(text: _a.taxIdMasked ?? '', style: monoInherit),
                  const TextSpan(text: '. Cartão entra no saldo cerca de '),
                  const TextSpan(text: '32', style: monoInherit),
                  const TextSpan(text: ' dias depois de cada parcela.'),
                ],
              ),
            ),
            const AsaasSeal('Conta mantida pelo Asaas.', support: true),
          ]),
        ],
      ),
      FinCard(
        title: 'Saques',
        children: [
          if (_a.payouts.isEmpty)
            const FinNote('Nenhum saque ainda.')
          else
            for (final p in _a.payouts) FinPayoutRow(p),
        ],
      ),
    ]);
  }
}
