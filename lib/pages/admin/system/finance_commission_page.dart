import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/api_result.dart';
import '../../../api/finance_api.dart';
import '../../../app/format.dart';
import '../../../finance/finance_models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/finance/finance_ui.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../system_pages.dart';

/// `percent.ToString("0.##", pt-BR)`: até duas casas, vírgula decimal.
String formatCommissionPercent(double percent) {
  var s = percent.toStringAsFixed(2);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

/// A mesma conta da API: comissão arredondada para cima, em centavos de R$ 100,00.
int commissionOn100(double percent) => (10000 * percent / 100 - 1e-9).ceil();

/// `FinanceCommission.razor` (`/admin/comissao`): quanto o Clutch fica de cada PIX pago ao
/// profissional pelo app e o painel do mês (o que entrou, quem deve, saques a conferir).
class FinanceCommissionPage extends StatefulWidget {
  const FinanceCommissionPage({super.key, this.now});

  /// Relógio injetável (testes).
  final DateTime Function()? now;

  @override
  State<FinanceCommissionPage> createState() => _FinanceCommissionPageState();
}

class _FinanceCommissionPageState extends State<FinanceCommissionPage> {
  late final _api = FinanceApi(context.read<ApiClient>());
  final _input = TextEditingController();
  double? _current;
  bool _loading = true, _saving = false;
  String? _error, _info;

  late DateTime _month = _firstOfMonth(_today);
  ClutchOverview? _overview;
  String? _overviewError;

  DateTime get _today {
    final n = (widget.now ?? DateTime.now)();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime _firstOfMonth(DateTime d) => DateTime(d.year, d.month);
  bool get _isCurrentMonth => _month == _firstOfMonth(_today);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final result = await _api.commission();
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _loading = false;
        _error = result.error;
      });
      return;
    }
    _setCurrent(result.value!.percent);
    await _loadOverview();
    if (mounted) setState(() => _loading = false);
  }

  void _setCurrent(double? p) {
    _current = p;
    _input.text = p == null ? '' : formatCommissionPercent(p);
  }

  Future<void> _move(int months) async {
    setState(() => _month = DateTime(_month.year, _month.month + months));
    await _loadOverview();
  }

  Future<void> _loadOverview() async {
    final end = DateTime(_month.year, _month.month + 1, 0);
    final result = await _api.overview(_month, end.isBefore(_today) ? end : _today);
    if (!mounted) return;
    setState(() {
      _overview = result.isSuccess ? result.value : null;
      _overviewError = result.isSuccess ? null : result.error;
    });
  }

  Future<void> _save() async {
    final percent = FinanceText.parseDecimalPt(_input.text.replaceAll('%', ''));
    if (percent == null) {
      setState(() => _error = 'Informe a comissão em %, por exemplo 10 ou 7,5.');
      return;
    }
    await _set(percent, 'Comissão salva.');
  }

  Future<void> _clear() async {
    if (!await askConfirmation(context,
        title: 'Remover comissão',
        message: 'Sem comissão, nenhum profissional novo consegue ativar o recebimento pelo Clutch e os PIX '
            'deixam de ser gerados. Remover?',
        confirmLabel: 'Remover',
        cancelLabel: 'Voltar')) {
      return;
    }
    await _set(null, 'Comissão removida. Receber pelo app fica indisponível.');
  }

  Future<void> _set(double? percent, String message) async {
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final ApiResult<ClutchCommission> result = await _api.setCommission(percent);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _setCurrent(result.value!.percent);
      _info = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Comissão e repasses'),
        if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        if (_info != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_info!, kind: AlertKind.info)],
        const SizedBox(height: AppSpace.x2),
        if (_loading) const Skeleton(lines: 3) else ..._content(context),
      ],
    );
  }

  List<Widget> _content(BuildContext context) {
    final c = context.colors;
    final current = _current;
    final o = _overview;
    return [
      FinCard(children: [
        AppTextField(
          label: 'Comissão por PIX pago (%)',
          controller: _input,
          hint: 'Ex.: 10',
          decimal: true,
          numeric: true,
          enabled: !_saving,
        ),
        const SizedBox(height: AppSpace.x1),
        const FinNote('Vale para os próximos PIX gerados; os já gerados mantêm a divisão de quando foram criados. '
            'Inclui a taxa do PIX do gateway. Sem comissão definida, nenhum profissional consegue ativar '
            '"Receber pelo app".'),
        if (current != null) ...[
          const SizedBox(height: AppSpace.x1),
          Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: c.text), children: [
            const TextSpan(text: 'Atual: '),
            TextSpan(text: '${formatCommissionPercent(current)}%', style: mono(context, size: 13)),
            const TextSpan(text: ' · R\$ 100,00 pagos = '),
            TextSpan(text: FinanceText.money(10000 - commissionOn100(current)), style: mono(context, size: 13)),
            const TextSpan(text: ' para o profissional.'),
          ])),
        ],
        const SizedBox(height: AppSpace.x2),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton.primary(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
          if (current != null) ChipButton(onPressed: _saving ? null : _clear, child: const Text('Remover comissão')),
        ]),
      ]),
      const SizedBox(height: AppSpace.x3),
      Row(children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text('Movimento', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text)),
          ),
        ),
        Semantics(
          label: 'Mês anterior',
          child: ChipButton(onPressed: () => _move(-1), child: AppIcon('page-left', size: 20, color: c.textMuted)),
        ),
        const SizedBox(width: AppSpace.x1),
        Text('${_month.month.toString().padLeft(2, '0')}/${_month.year}', style: mono(context, color: c.text)),
        const SizedBox(width: AppSpace.x1),
        Semantics(
          label: 'Próximo mês',
          child: ChipButton(
            onPressed: _isCurrentMonth ? null : () => _move(1),
            child: AppIcon('page-right', size: 20, color: c.textMuted),
          ),
        ),
      ]),
      const SizedBox(height: AppSpace.x2),
      if (_overviewError != null)
        AlertBox(_overviewError!)
      else if (o != null) ...[
        _kpis(context, o),
        if (o.byMethod.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          FinCard(title: 'Pagos pelo Asaas', children: [
            for (final m in o.byMethod) ...[
              FinKv('${FinanceText.method(m.method)} (${m.count})', FinanceText.money(m.amountCents), strong: true),
              FinKv('Comissão', FinanceText.money(m.commissionCents)),
              FinKv('Taxa', FinanceText.money(m.feeCents)),
            ],
            Divider(height: AppSpace.x2, color: c.border),
            FinKv('Comissão que ainda vai cair', FinanceText.money(o.commissionToReceiveCents)),
            FinKv('Em contestação', '${o.disputedCount} · ${FinanceText.money(o.disputedCents)}'),
          ]),
        ],
        if (o.payoutsToReview.isNotEmpty) ...[
          const SizedBox(height: AppSpace.x2),
          FinCard(
            title: 'Saques para conferir',
            subtitle: 'Falharam nos últimos 30 dias ou estão em andamento há mais de 1 hora. '
                'O Clutch confere com o gateway a cada 10 minutos.',
            children: [
              finColumn([
                for (final p in o.payoutsToReview)
                  _Row(
                    name: p.name,
                    sub: Text(fmtDayMonthTime(p.createdAt), style: mono(context, size: 12, color: c.textMuted)),
                    cents: p.amountCents,
                    pill: p.status == FinancePayoutStatus.failed
                        ? FinPill('Falhou', bg: c.dangerBg, fg: c.dangerText)
                        : FinPill('Em andamento', bg: c.warningBg, fg: c.warningText),
                  ),
              ], gap: AppSpace.x1),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.x2),
        FinCard(title: 'Por profissional', children: [
          if (o.professionals.isEmpty)
            const FinNote('Nenhum PIX pago pelo Clutch neste mês.')
          else
            finColumn([
              for (final r in o.professionals)
                _Row(
                  name: r.name,
                  sub: Text.rich(TextSpan(style: TextStyle(fontSize: 12, color: c.textMuted), children: [
                    TextSpan(text: '${r.paidCount}', style: mono(context, size: 12)),
                    const TextSpan(text: ' PIX · comissão '),
                    TextSpan(text: FinanceText.money(r.commissionCents), style: mono(context, size: 12)),
                  ])),
                  cents: r.paidCents,
                  pill: r.debtCents > 0
                      ? FinPill('deve ${FinanceText.money(r.debtCents)}', bg: c.dangerBg, fg: c.dangerText)
                      : null,
                ),
            ], gap: AppSpace.x1),
        ]),
      ],
    ];
  }

  /// `.fin-kpis`: duas colunas no celular (`fin-kpis-2m`).
  Widget _kpis(BuildContext context, ClutchOverview o) {
    final items = <(String, Widget, List<InlineSpan>)>[
      ('Recebido pelo Clutch', FinMoney(o.paidCents, size: 20, weight: FontWeight.w700), [
        TextSpan(text: '${o.paidCount}', style: mono(context, size: 12)),
        TextSpan(text: o.paidCount == 1 ? ' PIX pago' : ' PIX pagos'),
      ]),
      ('Comissão bruta', FinMoney(o.commissionCents, size: 20, weight: FontWeight.w700),
          [const TextSpan(text: 'Antes da taxa do PIX do gateway')]),
      ('Repassado', FinMoney(o.professionalCents, size: 20, weight: FontWeight.w700),
          [const TextSpan(text: 'Foi para a subconta dos profissionais')]),
      ('Estornos e contestações', FinMoney(o.reversedCents, size: 20, weight: FontWeight.w700), [
        TextSpan(text: '${o.reversedCount}', style: mono(context, size: 12)),
        const TextSpan(text: ' no mês'),
      ]),
      ('Dívida em aberto', FinMoney(o.debtCents, size: 20, weight: FontWeight.w700),
          [const TextSpan(text: 'Sai dos próximos PIX de quem deve')]),
      ('Recebedores ativos', Text('${o.activeReceivers}', style: mono(context, size: 20, weight: FontWeight.w700)),
          [const TextSpan(text: 'Profissionais com subconta')]),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - AppSpace.x1) / 2;
      return Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        for (final (eyebrow, value, sub) in items)
          SizedBox(
            width: w,
            child: FinBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FinEyebrow(eyebrow),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: value),
                const SizedBox(height: 4),
                Text.rich(TextSpan(style: TextStyle(fontSize: 12, color: context.colors.textMuted), children: sub)),
              ]),
            ),
          ),
      ]);
    });
  }
}

/// `.fin-row`: nome e detalhe à esquerda, valor e selo à direita.
class _Row extends StatelessWidget {
  const _Row({required this.name, required this.sub, required this.cents, this.pill});
  final String name;
  final Widget sub;
  final int cents;
  final Widget? pill;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: TextStyle(fontWeight: FontWeight.w600, color: context.colors.text)),
            sub,
          ]),
        ),
        const SizedBox(width: AppSpace.x1),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          FinMoney(cents),
          if (pill != null) ...[const SizedBox(height: 4), pill!],
        ]),
      ]);
}
