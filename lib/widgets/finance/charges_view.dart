import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';
import '../buttons.dart';
import '../form.dart';
import '../pager.dart';
import 'finance_ui.dart';

/// `FinanceChargesView.razor` no celular (cartões): abre em "Precisam de atenção". Chip, busca e
/// página vão à API; a seleção em lote é só das abertas e vale para a página aberta. A barra do
/// lote fica fixa na página ([FinanceBatchBar]), por isso a seleção mora lá.
class FinanceChargesView extends StatefulWidget {
  const FinanceChargesView({
    super.key,
    required this.page,
    required this.today,
    required this.filter,
    required this.onFilter,
    required this.search,
    required this.onSearch,
    required this.onPage,
    required this.onCharge,
    required this.onPay,
    required this.onDetail,
    required this.selected,
    required this.onSelected,
  });

  /// Página já filtrada; nula enquanto carrega.
  final ChargePage? page;
  final DateTime today;
  final String filter;
  final ValueChanged<String> onFilter;
  final String search;
  final ValueChanged<String> onSearch;
  final ValueChanged<int> onPage;
  final ValueChanged<Charge> onCharge, onDetail;
  final ValueChanged<List<Charge>> onPay;
  final Set<String> selected;
  final ValueChanged<Set<String>> onSelected;

  static const filters = [
    ('atencao', 'Precisam de atenção'),
    ('atrasada', 'Atrasadas'),
    ('vence7', 'Vencem em 7 dias'),
    ('aberta', 'Em aberto'),
    ('paga', 'Pagas'),
    ('todas', 'Todas'),
  ];

  /// Último contato (ou como foi a baixa).
  static String contact(Charge c, [DateTime? now]) {
    if (c.isPaid) return c.mode == FinanceMode.clutch ? 'Baixa automática' : 'Baixa manual';
    final text = c.lastContact == null
        ? 'Nenhum ainda'
        : '${c.lastContact} · ${_ago(c.lastContactAt, now ?? DateTime.now())}';
    return c.reminderPaused ? '$text · régua pausada' : text;
  }

  static String _ago(DateTime? at, DateTime now) {
    if (at == null) return '';
    final days = FinanceText.daysBetween(at, now);
    return days <= 0
        ? 'hoje'
        : days == 1
        ? 'ontem'
        : 'há $days dias';
  }

  @override
  State<FinanceChargesView> createState() => _FinanceChargesViewState();
}

class _FinanceChargesViewState extends State<FinanceChargesView> {
  late final _search = TextEditingController(text: widget.search);
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      widget.onSelected({});
      widget.onSearch(text);
    });
  }

  void _toggle(String id) {
    final next = {...widget.selected};
    if (!next.remove(id)) next.add(id);
    widget.onSelected(next);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.page?.items ?? const <Charge>[];
    return finColumn([
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (key, label) in FinanceChargesView.filters) ...[
              ChipButton(
                selected: widget.filter == key,
                onPressed: () {
                  widget.onSelected({});
                  widget.onFilter(key);
                },
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$label '),
                      TextSpan(text: '${widget.page?.counts.of(key) ?? 0}', style: monoInherit),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.x1),
            ],
          ],
        ),
      ),
      AppTextField(
        controller: _search,
        hint: 'Buscar aluno',
        onChanged: _onSearch,
        textInputAction: TextInputAction.search,
        suffix: AppIcon('search', size: 18, color: context.colors.textMuted),
      ),
      if (list.isEmpty)
        FinCard(
          children: [
            FinNote(
              widget.filter == 'atencao'
                  ? 'Nada precisa de atenção hoje. Tudo em dia.'
                  : 'Nenhuma cobrança neste filtro.',
            ),
          ],
        )
      else ...[
        for (final c in list)
          _ChargeCard(
            key: ValueKey(c.id),
            charge: c,
            today: widget.today,
            selected: widget.selected.contains(c.id),
            onToggle: () => _toggle(c.id),
            onCharge: () => widget.onCharge(c),
            onPay: () => widget.onPay([c]),
            onDetail: () => widget.onDetail(c),
          ),
        // A paginação compartilhada não cabe em 342 px: reduz em vez de estourar.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Pager(
            page: widget.page!.page,
            pageSize: widget.page!.pageSize,
            total: widget.page!.total,
            label: 'Páginas de cobranças',
            onPage: (p) {
              widget.onSelected({});
              widget.onPage(p);
            },
          ),
        ),
      ],
    ]);
  }
}

class _ChargeCard extends StatelessWidget {
  const _ChargeCard({
    super.key,
    required this.charge,
    required this.today,
    required this.selected,
    required this.onToggle,
    required this.onCharge,
    required this.onPay,
    required this.onDetail,
  });

  final Charge charge;
  final DateTime today;
  final bool selected;
  final VoidCallback onToggle, onCharge, onPay, onDetail;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ch = charge;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x2),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: selected ? c.accent : c.border),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!ch.isPaid)
                SizedBox(
                  width: kMinTouch,
                  height: kMinTouch,
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => onToggle(),
                    semanticLabel: 'Selecionar ${ch.studentName}',
                    activeColor: c.accent,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ch.studentName,
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                    ),
                    Text(ch.description, style: TextStyle(fontSize: 13, color: c.textMuted)),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.x1),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FinMoney(ch.shownCents, weight: FontWeight.w700),
                  if (ch.isLate)
                    Text.rich(
                      TextSpan(
                        style: TextStyle(fontSize: 11, color: c.textMuted),
                        children: [
                          TextSpan(text: FinanceText.money(ch.netCents), style: monoInherit),
                          const TextSpan(text: ' + encargos'),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.x1),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: 4,
            children: [FinStatusPill(ch, today), FinPill(FinanceText.howPays(ch.mode, ch.method), outlined: true)],
          ),
          if (!ch.isPaid) ...[const SizedBox(height: AppSpace.x1), FinNote(FinanceChargesView.contact(ch))],
          const SizedBox(height: AppSpace.x1),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              if (ch.isPaid)
                AppButton(label: 'Ver', onPressed: onDetail)
              else ...[
                AppButton(label: 'Cobrar', onPressed: onCharge),
                AppButton(label: 'Recebi', onPressed: onPay),
                Semantics(
                  label: 'Mais opções de ${ch.studentName}',
                  button: true,
                  excludeSemantics: true,
                  child: AppButton(label: '', icon: const AppIcon('more-vert'), onPressed: onDetail),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// `.fin-batch`: barra fixa do lote, borda terracota.
class FinanceBatchBar extends StatelessWidget {
  const FinanceBatchBar({
    super.key,
    required this.chosen,
    required this.onClear,
    required this.onPay,
    required this.onCharge,
  });
  final List<Charge> chosen;
  final VoidCallback onClear, onPay, onCharge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = mono(context, size: 14, weight: FontWeight.w700);
    return Semantics(
      container: true,
      label: 'Cobranças selecionadas',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.accent),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              TextSpan(
                style: TextStyle(color: c.text, fontSize: 14),
                children: [
                  TextSpan(text: '${chosen.length}', style: m),
                  TextSpan(text: ' ${chosen.length == 1 ? 'selecionada' : 'selecionadas'} · '),
                  TextSpan(
                    text: FinanceText.money(chosen.fold(0, (t, ch) => t + ch.shownCents), withCents: false),
                    style: m,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.x1),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                AppButton(label: 'Limpar', onPressed: onClear),
                AppButton(label: 'Marcar como pagas', onPressed: onPay),
                AppButton.primary(label: 'Cobrar ${chosen.length}', onPressed: onCharge),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
