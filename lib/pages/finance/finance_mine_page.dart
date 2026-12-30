import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/finance_api.dart';
import '../../app/format.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/finance/asaas_seal.dart';
import '../../widgets/finance/finance_ui.dart';
import '../../widgets/finance/student_pay.dart';
import '../links/link_widgets.dart' show feedbackBoxes;
import '../system_pages.dart';

/// `FinanceMine.razor` (`/financeiro/meu`): lado do aluno. O que deve hoje, com a composição,
/// como pagar e o histórico. "Por fora": a chave Pix do profissional e "Avisar que paguei".
/// Pelo app: PIX ou cartão na conta do profissional no Asaas ([StudentPayView]), ou o PIX antigo
/// gerado aqui; a baixa é automática.
class FinanceMinePage extends StatefulWidget {
  const FinanceMinePage({super.key, this.pollEvery = const Duration(seconds: 5)});

  /// Intervalo da consulta do PIX enquanto o QR está na tela.
  final Duration pollEvery;

  @override
  State<FinanceMinePage> createState() => _FinanceMinePageState();
}

class _FinanceMinePageState extends State<FinanceMinePage> {
  late final _api = FinanceApi(context.read<ApiClient>());
  List<StudentFinance>? _items;
  String? _selected;
  StudentPix? _pix;
  Timer? _polling;
  bool _polled = false, _paidOnAsaas = false;
  String? _paidMessage;
  final _reported = <String>{};
  String? _copied;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _polling?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = await _api.mine();
    if (!mounted) return;
    setState(() {
      _items = mine.value ?? const [];
      _error = mine.error;
    });
  }

  /// Leva a cobrança escolhida para o topo; um QR de outra cobrança na tela sai.
  void _select(StudentCharge charge) {
    _polling?.cancel();
    setState(() {
      _pix = null;
      _error = null;
      _selected = charge.id;
    });
  }

  Future<void> _payPix(StudentCharge charge) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final pix = await _api.pix(charge.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!pix.isSuccess) {
      setState(() => _error = pix.error);
      return;
    }
    setState(() => _pix = pix.value);
    if (_pix!.isPaid) {
      await _paid();
    } else {
      _poll(_pix!.chargeId);
    }
  }

  /// Pergunta a cada 5 s enquanto o QR está na tela; a API confirma com o banco se o aviso dele atrasar.
  void _poll(String chargeId) {
    _polling?.cancel();
    _polling = Timer.periodic(widget.pollEvery, (_) async {
      if (_polled) return; // uma consulta por vez
      _polled = true;
      final status = await _api.pixStatus(chargeId);
      _polled = false;
      final s = status.value;
      if (!mounted || s == null || _pix?.chargeId != chargeId) return;
      if (s.isPaid) {
        await _paid();
      } else if (s.brCode == null) {
        // Venceu ou foi cancelada: volta ao botão para gerar outro.
        _polling?.cancel();
        setState(() => _pix = null);
      }
    });
  }

  Future<void> _paid() async {
    _polling?.cancel();
    setState(() {
      _paidMessage = 'Pagamento de ${FinanceText.money(_pix!.amountCents)} confirmado. O recibo está no seu sino.';
      _pix = null;
    });
    await _load();
  }

  Future<void> _paidAsaas(StudentPayment p) async {
    setState(() {
      _paidMessage = 'Pagamento de ${FinanceText.money(p.totalCents)} confirmado. O recibo está no seu sino.';
      _paidOnAsaas = true;
      _selected = null;
    });
    await _load();
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = text);
  }

  Future<void> _report(StudentCharge charge) async {
    setState(() => _busy = true);
    final result = await _api.reportPayment(charge.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _reported.add(charge.id);
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const FinEyebrow('Perfil · Financeiro'),
        const SizedBox(height: 4),
        const PageTitle('Financeiro'),
        const SizedBox(height: AppSpace.x2),
        for (final w in feedbackBoxes(_error, _paidMessage)) ...[w, const SizedBox(height: AppSpace.x2)],
        if (_paidOnAsaas) ...[
          const AsaasSeal('Pagamento processado pelo Asaas.', support: true),
          const SizedBox(height: AppSpace.x2),
        ],
        if (items == null)
          const Skeleton(lines: 4)
        else if (items.isEmpty)
          const EmptyState(
            iconName: 'info-circle',
            title: 'Nada por aqui',
            description: 'Quando seu personal ou nutricionista registrar uma mensalidade, ela aparece aqui.',
          )
        else
          for (final item in items) ...[_professional(item), const SizedBox(height: AppSpace.x3)],
      ],
    );
  }

  Widget _professional(StudentFinance item) {
    final open = item.charges.where((c) => !c.isPaid).toList();
    final late = open.where((c) => c.status == 'atrasada').firstOrNull;
    // A escolhida pelo aluno na lista "Também em aberto"; senão, a mais urgente.
    final current = open.where((c) => c.id == _selected).firstOrNull ?? late ?? open.firstOrNull;
    final others = open.where((c) => c.id != current?.id).toList();
    final paid = item.charges.where((c) => c.isPaid).toList();
    final plan = item.plan;

    return finColumn([
      if (late != null)
        FinCallout(
          warn: true,
          badge: '!',
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Mensalidade de ${FinanceText.monthName(late.competence.month)} em aberto.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' Venceu em '),
                TextSpan(text: FinanceText.day(late.dueDate), style: monoInherit),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
      if (current != null) _hero(item, current),
      if (others.isNotEmpty)
        FinCard(
          title: 'Também em aberto',
          children: [
            for (final o in others)
              _row(
                o.description,
                [
                  TextSpan(text: o.status == 'atrasada' ? 'venceu ' : 'vence '),
                  TextSpan(text: FinanceText.day(o.dueDate), style: monoInherit),
                  if (o.paysInApp) const TextSpan(text: ' · pelo app'),
                ],
                o.paysInApp ? o.toPayCents : o.updatedCents,
                ChipButton(onPressed: () => _select(o), child: const Text('Pagar esta')),
              ),
          ],
        ),
      if (plan != null)
        FinCard(
          title: 'Seu plano',
          children: [
            FinKv('Plano', plan.name, valueMono: false),
            FinKv('Valor', '${FinanceText.money(plan.priceCents)}/${FinanceText.period(plan.period)}'),
            FinKv('Vence todo dia', '${plan.dueDay}'),
            if (plan.state == FinanceSubscriptionState.paused && plan.pausedUntil != null)
              FinKv('Pausado até', FinanceText.day(plan.pausedUntil!)),
            if (plan.includes.isNotEmpty) ...[
              const SizedBox(height: AppSpace.x1),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final i in plan.includes) FinPill(i, outlined: true)]),
            ],
          ],
        ),
      if (paid.isNotEmpty)
        FinCard(
          title: 'Pagamentos',
          children: [
            for (final p in paid)
              _row(
                p.description,
                [const TextSpan(text: 'pago '), TextSpan(text: FinanceText.day(p.paidOn!), style: monoInherit)],
                p.paidCents ?? p.netCents,
                null,
              ),
          ],
        ),
    ]);
  }

  Widget _hero(StudentFinance item, StudentCharge current) {
    final c = context.colors;
    final pro = FinanceText.firstName(item.professionalName);
    final pix = _pix;
    final m = monoInherit;
    final small = TextStyle(fontSize: 13, color: c.textMuted);
    final charges = current.fineCents + current.interestCents;

    final Widget sub = charges > 0
        ? Text.rich(
            TextSpan(
              style: small,
              children: [
                TextSpan(text: FinanceText.money(current.netCents), style: m),
                const TextSpan(text: ' + '),
                TextSpan(text: FinanceText.money(charges), style: m),
                const TextSpan(text: ' de multa e juros'),
              ],
            ),
          )
        : current.punctualCents < current.netCents && current.paysInApp
        ? Text.rich(
            TextSpan(
              style: small,
              children: [
                const TextSpan(text: 'Com desconto de pontualidade até '),
                TextSpan(text: FinanceText.day(current.dueDate), style: m),
                const TextSpan(text: ' (sem ele, '),
                TextSpan(text: FinanceText.money(current.netCents), style: m),
                const TextSpan(text: ')'),
              ],
            ),
          )
        : current.punctualCents < current.netCents
        ? Text.rich(
            TextSpan(
              style: small,
              children: [
                TextSpan(text: FinanceText.money(current.punctualCents), style: m),
                const TextSpan(text: ' se pagar até '),
                TextSpan(text: FinanceText.day(current.dueDate), style: m),
                const TextSpan(text: ' (desconto de pontualidade)'),
              ],
            ),
          )
        : Text.rich(
            TextSpan(
              style: small,
              children: [
                const TextSpan(text: 'Vence em '),
                TextSpan(text: FinanceText.day(current.dueDate), style: m),
              ],
            ),
          );

    final List<Widget> pay;
    if (current.paysInApp && item.paysByAsaas) {
      pay = [
        StudentPayView(
          key: ValueKey(current.id),
          api: _api,
          chargeId: current.id,
          onPaid: _paidAsaas,
          pollEvery: widget.pollEvery,
        ),
      ];
    } else if (current.paysInApp) {
      if (pix != null && pix.chargeId == current.id && !pix.isPaid) {
        final qr = _qrBytes(pix.qrData);
        pay = [
          if (qr != null)
            Center(
              child: Semantics(
                image: true,
                label: 'QR Code do PIX de ${FinanceText.money(pix.amountCents)}',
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
          const FinEyebrow('PIX copia e cola'),
          _copyRow(pix.brCode ?? ''),
          Text.rich(
            TextSpan(
              style: small,
              children: [
                const TextSpan(text: 'Aguardando o pagamento… a confirmação aparece aqui sozinha.'),
                if (pix.expiresAt != null) ...[
                  const TextSpan(text: ' Vale até '),
                  TextSpan(text: fmtTime(pix.expiresAt!), style: m),
                  const TextSpan(text: '.'),
                ],
              ],
            ),
          ),
        ];
      } else {
        pay = [
          AppButton.primary(label: 'Pagar com PIX', expand: true, onPressed: _busy ? null : () => _payPix(current)),
          Text('A baixa é automática.', style: small),
        ];
      }
    } else if ((item.pixKey ?? '').trim().isNotEmpty) {
      pay = [FinEyebrow('Pix de $pro'), _copyRow(item.pixKey!)];
    } else {
      pay = [Text('Combine o pagamento direto com $pro.', style: small)];
    }

    return Container(
      padding: const EdgeInsets.all(AppSpace.x3),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: finColumn(gap: AppSpace.x1, [
        Text(
          '${item.plan?.name ?? current.description} · com ${item.professionalName}',
          style: TextStyle(fontSize: 14, color: c.textMuted),
        ),
        Text(
          FinanceText.money(current.paysInApp ? current.toPayCents : current.updatedCents),
          style: mono(context, size: 32, weight: FontWeight.w700),
        ),
        sub,
        const SizedBox(height: AppSpace.x1),
        ...pay,
        // Pelo app a baixa é automática: não há "Avisar que paguei".
        if (!current.paysInApp)
          if (current.reportedPaid || _reported.contains(current.id))
            Text('Você avisou que pagou. $pro confirma e o recibo aparece aqui.', style: small)
          else
            AppButton.primary(
              label: 'Avisar que paguei',
              expand: true,
              onPressed: _busy ? null : () => _report(current),
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: FinLink('Falar com $pro sobre a data', onPressed: () => context.go('/solicitacoes')),
        ),
      ]),
    );
  }

  /// O QR vem em base64 do gateway; se vier quebrado, fica só o copia e cola.
  static Uint8List? _qrBytes(String? data) {
    if (data == null) return null;
    try {
      return base64Decode(data);
    } on FormatException {
      return null;
    }
  }

  Widget _copyRow(String text) => Row(
    children: [
      Expanded(child: SelectableText(text, style: mono(context, size: 13), maxLines: 3)),
      const SizedBox(width: AppSpace.x1),
      AppButton(label: _copied == text ? 'Copiado' : 'Copiar', onPressed: () => _copy(text)),
    ],
  );

  Widget _row(String title, List<InlineSpan> sub, int cents, Widget? action) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                ),
                Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                    children: sub,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FinMoney(cents, size: 14),
              if (action != null) ...[const SizedBox(height: 4), action],
            ],
          ),
        ],
      ),
    );
  }
}
