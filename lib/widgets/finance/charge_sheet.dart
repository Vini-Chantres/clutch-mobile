import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/finance_api.dart';
import '../../finance/finance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../form.dart';
import '../surfaces.dart';
import 'finance_ui.dart';

/// `FinanceChargeSheet.razor`: "Cobrar" (e a fila de WhatsApp do dia, "1 de N"). WhatsApp abre
/// com o texto pronto e fica registrado como "WhatsApp aberto": o Clutch não sabe se foi
/// enviado, então nunca diz "enviado". App e e-mail saem na hora.
///
/// Vai dentro de `showSideDrawer`; fecha com `SheetOutcome(pay: c)` quando o "Recebi" é tocado.
class FinanceChargeSheet extends StatefulWidget {
  const FinanceChargeSheet({super.key, required this.api, this.charge, this.queue, this.settings, required this.today})
    : assert(charge != null || queue != null);

  final FinanceApi api;
  final Charge? charge;

  /// Fila do WhatsApp do dia: a janela passa de um em um ("Próximo ›").
  final List<WhatsAppQueueItem>? queue;
  final FinanceSettings? settings;
  final DateTime today;

  static const channels = [('WhatsApp', 'WhatsApp'), ('App', 'App'), ('Email', 'E-mail')];

  /// Telefone legível, ou nulo se não der para abrir o WhatsApp.
  static String? phone(String? whatsapp) {
    final d = (whatsapp ?? '').replaceAll(RegExp(r'\D'), '');
    if (d.length < 10) return null;
    return d.length == 11 ? '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}' : d;
  }

  @override
  State<FinanceChargeSheet> createState() => _FinanceChargeSheetState();
}

class _FinanceChargeSheetState extends State<FinanceChargeSheet> {
  final _text = TextEditingController();
  int _index = 0;
  String _channel = 'App';
  String _template = 'lembrete';
  String _subject = '';
  List<ChargeEvent> _events = const [];
  bool _reminderPaused = false;
  bool _busy = false;
  bool _copied = false;
  String? _error;

  bool get _inQueue => (widget.queue?.length ?? 0) > 0;
  Charge get _charge => _inQueue ? widget.queue![_index].charge : widget.charge!;
  String? get _phone => FinanceChargeSheet.phone(_charge.studentWhatsapp);
  String get _fine => FinanceText.decimal(widget.settings?.finePercent ?? 2, 2);

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final c = _charge;
    _error = null;
    _copied = false;
    _reminderPaused = c.reminderPaused;
    _channel = _phone != null && (_inQueue || c.isLate) ? 'WhatsApp' : 'App';
    _template = _inQueue
        ? widget.queue![_index].template
        : c.suggestedTemplate == 'recibo'
        ? 'lembrete'
        : c.suggestedTemplate;
    await _loadText();
    final detail = await widget.api.charge(c.id);
    if (mounted && c.id == _charge.id) setState(() => _events = detail.value?.events ?? const []);
  }

  Future<void> _loadText() async {
    final preview = await widget.api.preview(_charge.id, _template);
    if (!mounted) return;
    setState(() {
      if (!preview.isSuccess) {
        _error = preview.error;
        return;
      }
      _text.text = preview.value!.text;
      _subject = preview.value!.emailSubject;
    });
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.sendNotice(_charge.id, SendNoticeRequest(_channel, _template, _text.text));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    if (_channel == 'WhatsApp') await openHttps(result.value!.whatsAppUrl);
    if (!mounted) return;
    setState(() => _events = [result.value!.event, ..._events]);
    if (_inQueue) {
      _next();
    } else if (_channel != 'WhatsApp') {
      Navigator.pop(context);
    }
  }

  void _next() {
    if (_index + 1 >= widget.queue!.length) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _index++;
      _events = const [];
    });
    _load();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text.text));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _toggleReminder() async {
    setState(() => _busy = true);
    final subs = await widget.api.subscriptions();
    final sub = subs.value?.where((s) => s.id == _charge.subscriptionId).firstOrNull;
    if (!mounted) return;
    if (sub == null) {
      setState(() {
        _busy = false;
        _error = subs.error ?? 'Assinatura não encontrada.';
      });
      return;
    }
    final saved = await widget.api.updateSubscription(
      sub.id,
      UpdateFinanceSubscriptionRequest(sub.planId, sub.priceCents, sub.dueDay, sub.method, !_reminderPaused),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved.isSuccess) {
        _reminderPaused = saved.value!.reminderPaused;
      } else {
        _error = saved.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ch = _charge;
    final phone = _phone;
    return finColumn([
      if (_inQueue)
        FinCallout(
          badge: '${_index + 1}',
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Fila de WhatsApp: '),
                TextSpan(text: '${_index + 1}', style: monoInherit),
                const TextSpan(text: ' de '),
                TextSpan(text: '${widget.queue!.length}', style: monoInherit),
                TextSpan(text: ' · ${widget.queue![_index].stepName}. Envie e toque em Próximo.'),
              ],
            ),
          ),
        ),
      FinBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                FinAvatar(ch.studentName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ch.studentName,
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                      ),
                      Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                          children: [
                            TextSpan(text: phone ?? 'sem WhatsApp', style: monoInherit),
                            if (ch.planName != null) TextSpan(text: ' · ${ch.planName}'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.x1),
            Align(alignment: Alignment.centerLeft, child: FinStatusPill(ch, widget.today)),
            const SizedBox(height: AppSpace.x1),
            FinKv(ch.description, FinanceText.money(ch.netCents)),
            if (ch.isLate) ...[
              FinKv(
                'Multa $_fine% + juros ${ch.daysLate} ${ch.daysLate == 1 ? 'dia' : 'dias'}',
                FinanceText.money(ch.fineCents + ch.interestCents),
              ),
              FinKv('Valor atualizado', FinanceText.money(ch.updatedCents), strong: true),
            ],
            FinKv('Como paga', FinanceText.howPays(ch.mode, ch.method), valueMono: false),
          ],
        ),
      ),
      _chips('Canal', [
        for (final (key, label) in FinanceChargeSheet.channels)
          ChipButton(
            selected: _channel == key,
            onPressed: key == 'WhatsApp' && phone == null ? null : () => setState(() => _channel = key),
            child: Text(label),
          ),
      ]),
      _chips('Mensagem', [
        for (final (key, label) in FinanceText.templates)
          ChipButton(
            selected: _template == key,
            onPressed: () {
              setState(() => _template = key);
              _loadText();
            },
            child: Text('$label${key == ch.suggestedTemplate ? ' · sugerida' : ''}'),
          ),
      ]),
      AppTextField(label: 'Texto (pode editar só para esta vez)', controller: _text, maxLines: 7, minLines: 5),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FinEyebrow('Como ${FinanceText.firstName(ch.studentName)} vai ver'),
          const SizedBox(height: AppSpace.x1),
          _preview(),
        ],
      ),
      if (_events.isNotEmpty) FinHistory(_events),
      if (ch.subscriptionId != null)
        FinSwitchRow(
          title: 'Pausar a régua para ${FinanceText.firstName(ch.studentName)}',
          subtitle: 'Ex.: combinaram outra data. Você ainda pode cobrar à mão.',
          value: _reminderPaused,
          onChanged: _busy ? null : (_) => _toggleReminder(),
        ),
      if (_error != null) AlertBox(_error!),
      AppButton.primary(
        expand: true,
        label: _channel == 'WhatsApp'
            ? 'Abrir no WhatsApp'
            : _channel == 'App'
            ? 'Enviar no app'
            : 'Enviar e-mail',
        onPressed: _busy || (_channel == 'WhatsApp' && phone == null) ? null : _send,
      ),
      Row(
        children: [
          Expanded(
            child: AppButton(label: _copied ? 'Copiado' : 'Copiar texto', onPressed: _copy, expand: true),
          ),
          const SizedBox(width: AppSpace.x1),
          if (_inQueue)
            Expanded(
              child: AppButton(
                label: _index + 1 < widget.queue!.length ? 'Próximo ›' : 'Concluir',
                onPressed: _next,
                expand: true,
              ),
            )
          else if (!ch.isPaid)
            Expanded(
              child: AppButton(
                label: 'Recebi',
                onPressed: () => Navigator.pop(context, SheetOutcome(pay: ch)),
                expand: true,
              ),
            ),
        ],
      ),
    ]);
  }

  Widget _chips(String label, List<Widget> chips) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FinEyebrow(label),
      const SizedBox(height: AppSpace.x1),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: chips),
    ],
  );

  /// `.fin-pv`: bolha do WhatsApp, notificação do app ou e-mail.
  Widget _preview() {
    final c = context.colors;
    final text = _text.text;
    final box = BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.lg));
    return switch (_channel) {
      'WhatsApp' => Container(
        padding: const EdgeInsets.all(12),
        decoration: box,
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Text(text, style: TextStyle(fontSize: 14, color: c.text)),
          ),
        ),
      ),
      'App' => Container(
        padding: const EdgeInsets.all(12),
        decoration: box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Clutch',
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                  ),
                  Text(text.split('\n').first, style: TextStyle(fontSize: 13, color: c.textMuted)),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.x1),
            const FinNote('No sino do app; ao tocar, abre Financeiro.'),
          ],
        ),
      ),
      _ => Container(
        padding: const EdgeInsets.all(12),
        decoration: box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _subject,
              style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: AppSpace.x1),
            Text(text, style: TextStyle(fontSize: 14, color: c.text)),
          ],
        ),
      ),
    };
  }
}
