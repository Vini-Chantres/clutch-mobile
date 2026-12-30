import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/finance_api.dart';
import '../../app/format.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../feedback.dart';
import '../form.dart';
import '../surfaces.dart';
import 'asaas_seal.dart';
import 'finance_ui.dart';

/// `StudentPayView.razor`: o aluno paga a cobrança por PIX ou cartão na conta do profissional no
/// Asaas. Escolhe a forma, vê o total e acompanha até confirmar. O cartão é digitado na página do
/// Asaas, aberta por cima do app. Use uma [Key] com o id da cobrança.
class StudentPayView extends StatefulWidget {
  const StudentPayView({
    super.key,
    required this.api,
    required this.chargeId,
    required this.onPaid,
    this.pollEvery = const Duration(seconds: 5),
  });

  final FinanceApi api;
  final String chargeId;
  final ValueChanged<StudentPayment> onPaid;
  final Duration pollEvery;

  @override
  State<StudentPayView> createState() => _StudentPayViewState();
}

class _StudentPayViewState extends State<StudentPayView> {
  PaymentOptions? _options;
  StudentPayment? _payment;
  Timer? _polling;
  bool _asking = false, _cardOpen = false;
  FinanceMethod _method = FinanceMethod.pix;
  int _installments = 1;
  final _taxId = TextEditingController(), _name = TextEditingController();
  bool _other = false, _choosing = false, _copied = false, _busy = false, _loading = true, _needsTaxId = false;
  String? _error;

  List<PaymentOption> get _cards => [
    for (final o in _options?.options ?? const <PaymentOption>[])
      if (o.method == FinanceMethod.card) o,
  ];

  PaymentOption? get _pix => _options?.options.where((o) => o.method == FinanceMethod.pix).firstOrNull;

  PaymentOption? get _selected => _method == FinanceMethod.pix
      ? _pix
      : _cards.where((o) => o.installments == _installments).firstOrNull ?? _cards.firstOrNull;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _polling?.cancel();
    _taxId.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await widget.api.paymentOptions(widget.chargeId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _options = result.value;
      _needsTaxId = result.value?.needsTaxId ?? false;
      _error = result.error;
      _method = _pix == null ? FinanceMethod.card : FinanceMethod.pix;
    });
    final current = result.value?.current;
    if (current != null) _show(current);
  }

  Future<void> _start() async {
    final s = _selected;
    if (s == null) return;
    final error = _needsTaxId && _taxId.text.trim().isEmpty
        ? 'Informe o CPF de quem vai pagar.'
        : _needsTaxId && _other && _name.text.trim().isEmpty
        ? 'Informe o nome de quem vai pagar.'
        : null;
    setState(() => _error = error);
    if (error != null) return;

    setState(() => _busy = true);
    _polling?.cancel();
    final result = await widget.api.startPayment(
      widget.chargeId,
      method: s.method,
      installments: s.installments,
      payerName: _needsTaxId && _other ? _name.text.trim() : null,
      payerTaxId: _needsTaxId ? _taxId.text.trim() : null,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
      if (result.isSuccess) _needsTaxId = false;
    });
    if (result.isSuccess) {
      _show(result.value!);
    } else if (_payment != null) {
      _poll(_payment!.id); // o anterior pode continuar valendo
    }
  }

  void _show(StudentPayment p) {
    _polling?.cancel();
    _copied = false;
    if (p.isPaid) {
      _paid(p);
      return;
    }
    setState(() {
      _payment = p.isOver ? null : p;
      _choosing = false;
    });
    if (!p.isOver) _poll(p.id);
  }

  /// Pergunta a cada 5 s enquanto a tela está aberta; a API confirma com o Asaas se o aviso dele atrasar.
  void _poll(String id) {
    _polling?.cancel();
    late final Timer timer;
    timer = Timer.periodic(widget.pollEvery, (_) async {
      if (_asking) return; // uma consulta por vez
      _asking = true;
      final s = (await widget.api.paymentStatus(id)).value;
      _asking = false;
      if (!mounted || !timer.isActive || s == null) return;
      if (s.isPaid) {
        timer.cancel();
        _paid(s);
      } else if (s.isOver) {
        timer.cancel();
        setState(() {
          _payment = null;
          _choosing = false;
          _error = 'Este pagamento venceu ou foi cancelado. Escolha de novo como pagar.';
        });
      } else {
        setState(() => _payment = s.keepingPixOf(_payment));
      }
    });
    _polling = timer;
  }

  /// Página do Asaas por cima do app, no navegador do sistema: o app não enxerga o cartão.
  Future<void> _openCard(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
    } on PlatformException {
      // sem navegador: cai no aviso
    }
    if (opened) {
      _cardOpen = true;
    } else if (mounted) {
      setState(() => _error = 'Não foi possível abrir a página do Asaas. Tente novamente.');
    }
  }

  /// Fecha a página do cartão onde o sistema deixa (iPhone). No Android ela é do navegador, e quem fecha é o aluno.
  Future<void> _paid(StudentPayment p) async {
    widget.onPaid(p);
    if (_cardOpen && await supportsCloseForLaunchMode(LaunchMode.inAppBrowserView)) await closeInAppWebView();
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final payment = _payment;
    return finColumn([
      if (_error != null) AlertBox(_error!),
      if (_loading)
        const Skeleton(lines: 3)
      else if (payment != null && !_choosing)
        ..._waiting(payment)
      else if (_options != null)
        ..._choose(),
    ]);
  }

  List<Widget> _choose() {
    final c = context.colors;
    final s = _selected;
    final cards = _cards;
    return [
      if (_pix != null)
        _option(FinanceMethod.pix, 'PIX', TextSpan(text: FinanceText.money(_options!.priceCents), style: monoInherit)),
      if (cards.isNotEmpty)
        _option(
          FinanceMethod.card,
          'Cartão',
          TextSpan(
            children: [
              const TextSpan(text: 'à vista'),
              if (cards.length > 1) ...[
                const TextSpan(text: ' ou até '),
                TextSpan(text: '${cards.last.installments}x', style: monoInherit),
              ],
            ],
          ),
        ),
      if (s != null) ...[
        if (s.method == FinanceMethod.card && cards.length > 1)
          AppSelect<int>(
            label: 'Parcelas',
            value: s.installments,
            options: [
              for (final o in cards)
                (
                  o.installments,
                  o.installments == 1
                      ? 'À vista, ${FinanceText.money(o.totalCents)}'
                      : '${o.installments}x de ${FinanceText.money(o.installmentCents)}',
                ),
            ],
            onChanged: (v) => setState(() => _installments = v),
          ),
        if (s.extraCents > 0) FinKv('Acréscimo do parcelamento', FinanceText.money(s.extraCents)),
        FinKv('Total', FinanceText.money(s.totalCents), strong: true),
        if (_needsTaxId) ...[
          AppTextField(
            label: 'CPF de quem vai pagar',
            controller: _taxId,
            hint: '000.000.000-00',
            maxLength: 18,
            monoText: true,
            keyboardType: TextInputType.number,
          ),
          FinCheck(value: _other, text: 'Outra pessoa vai pagar', onChanged: (v) => setState(() => _other = v)),
          if (_other) AppTextField(label: 'Nome de quem vai pagar', controller: _name, maxLength: 100),
          Text(
            'O CPF vai para o Asaas e é pedido só no primeiro pagamento.',
            style: TextStyle(fontSize: 13, color: c.textMuted),
          ),
        ],
        AppButton.primary(
          label: _busy
              ? 'Gerando...'
              : s.method == FinanceMethod.pix
              ? 'Gerar PIX'
              : 'Continuar para o cartão',
          expand: true,
          onPressed: _busy ? null : _start,
        ),
      ],
      if (_payment != null)
        AppButton(
          label: 'Voltar ao pagamento aberto',
          expand: true,
          onPressed: _busy ? null : () => setState(() => _choosing = false),
        ),
      const AsaasSeal('Pagamento processado pelo Asaas.'),
    ];
  }

  Widget _option(FinanceMethod method, String title, InlineSpan value) {
    final c = context.colors;
    final on = _method == method;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => setState(() => _method = method),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
          decoration: BoxDecoration(
            color: on ? c.accentSoft : c.surface2,
            border: Border.all(color: on ? c.accent : c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: FinBetween(
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
            ),
            Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 14, color: c.text),
                children: [value],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _waiting(StudentPayment p) {
    final small = TextStyle(fontSize: 13, color: context.colors.textMuted, height: 1.4);
    final qr = _qrBytes(p.pixQrBase64);
    final pix = p.method == FinanceMethod.pix;
    return [
      if (p.status == ChargePaymentStatus.analyzing)
        const FinCallout(
          badge: '!',
          child: Text('O cartão está em análise. Avisamos no sino assim que sair o resultado.'),
        )
      else if (pix) ...[
        if (qr != null)
          Center(
            child: Semantics(
              image: true,
              label: 'QR Code do PIX de ${FinanceText.money(p.totalCents)}',
              child: Container(
                padding: const EdgeInsets.all(AppSpace.x1),
                color: const Color(0xFFFFFFFF), // o QR precisa de fundo claro para ler, nos dois temas
                child: Image.memory(
                  qr,
                  width: 200,
                  height: 200,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox(width: 200, height: 200),
                ),
              ),
            ),
          ),
        if (p.pixCode != null) ...[
          Text(
            p.pixCode!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mono(context, size: 13, color: context.colors.textMuted),
          ),
          AppButton.primary(
            label: _copied ? 'Código copiado' : 'Copiar código PIX',
            expand: true,
            onPressed: () => _copy(p.pixCode!),
          ),
        ],
        Text.rich(
          TextSpan(
            style: small,
            children: [
              const TextSpan(text: 'Aguardando o pagamento. A confirmação aparece aqui sozinha. Vale até '),
              TextSpan(text: fmtTime(p.expiresAt), style: monoInherit),
              const TextSpan(text: '.'),
            ],
          ),
        ),
      ] else ...[
        const FinNote(
          'Digite o cartão na página do Asaas, que abre por cima do app. Depois feche a página para voltar aqui.',
        ),
        FinKv(
          p.installments == 1
              ? 'Cartão à vista'
              : '${p.installments}x de ${FinanceText.money(p.totalCents ~/ p.installments)}',
          FinanceText.money(p.totalCents),
        ),
        if (Uri.tryParse(p.url ?? '')?.scheme == 'https')
          AppButton.primary(label: 'Digitar o cartão', expand: true, onPressed: () => _openCard(p.url!)),
        Text('Aguardando a confirmação. Ela aparece aqui sozinha.', style: small),
      ],
      if (p.status != ChargePaymentStatus.analyzing)
        AppButton(label: 'Pagar de outro jeito', expand: true, onPressed: () => setState(() => _choosing = true)),
      AsaasSeal(
        pix ? 'Pagamento processado pelo Asaas.' : 'O Clutch não recebe o número do seu cartão.',
        support: true,
      ),
    ];
  }

  /// Se o QR vier quebrado, fica só o copia e cola.
  static Uint8List? _qrBytes(String? data) {
    if (data == null) return null;
    try {
      return base64Decode(data);
    } on FormatException {
      return null;
    }
  }
}
