import 'package:material_ui/material_ui.dart';

import '../../api/schedule_api.dart';
import '../../app/format.dart';
import '../../pages/home/home_widgets.dart' show unitSpan;
import '../../pages/progress/progress_widgets.dart' show StatusPill;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';

/// `AppointmentCard.razor`: uma consulta com as ações de quem está olhando. Aparece na
/// lista do dia e no painel de convites pendentes; os formulários de contraproposta e
/// de encerramento entram em [child] quando abertos.
class AppointmentCard extends StatelessWidget {
  const AppointmentCard({
    super.key,
    required this.appointment,
    required this.isTrainer,
    this.showDate = false,
    this.busy = false,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
    required this.onCounter,
    required this.onEndSeries,
    this.child,
  });

  final Appointment appointment;
  final bool isTrainer;

  /// No painel de pendentes a data importa; na lista do dia ela é redundante.
  final bool showDate;
  final bool busy;
  final ValueChanged<String> onAccept, onDecline, onCancel, onEndSeries;
  final ValueChanged<Appointment> onCounter;
  final Widget? child;

  static String _by(Appointment a) => (a.closedByName ?? '').trim().isEmpty ? '' : ' por ${a.closedByName}';

  static String statusLabel(Appointment a) => switch (a.status) {
        'proposed' => a.awaitingMyAction ? 'Aguarda você' : 'Aguardando resposta',
        'confirmed' => 'Confirmada',
        'declined' => 'Recusada${_by(a)}',
        _ => 'Cancelada${_by(a)}',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = appointment;
    final note = TextStyle(color: c.textMuted, fontSize: 13.6);
    VoidCallback? act(VoidCallback f) => busy ? null : f;

    return Padding(
      padding: EdgeInsets.only(top: 12, bottom: 12, left: a.awaitingMyAction ? 12 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${showDate ? '${fmtDayMonth(a.startsAt)} ' : ''}${fmtTime(a.startsAt)}',
                  style: mono(context, size: 16.8, color: c.text)),
              Text(isTrainer ? a.studentName : a.trainerName,
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
              StatusPill(statusLabel(a), kind: switch (a.status) {
                'confirmed' => 'accepted',
                'proposed' => 'pending',
                _ => 'rejected',
              }),
              Text.rich(TextSpan(
                style: mono(context, color: c.textMuted),
                children: [TextSpan(text: '${a.durationMinutes}'), unitSpan(context, 'min', 14)],
              )),
            ],
          ),
          // Selo da recorrência: sem ele o aluno não entende por que a consulta apareceu sozinha.
          if ((a.seriesDescription ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('↻ ${a.seriesDescription}', style: note),
                  if (a.isOpen && a.seriesId != null)
                    // Ação destrutiva rara vira link, não chip (`.linkish`).
                    TextButton(
                      onPressed: act(() => onEndSeries(a.seriesId!)),
                      style: TextButton.styleFrom(
                        foregroundColor: c.textMuted,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, kMinTouch),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('encerrar recorrência',
                          style: TextStyle(decoration: TextDecoration.underline, fontSize: 13.6)),
                    ),
                ],
              ),
            ),
          if ((a.location ?? '').trim().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(a.location!, style: note)),
          if ((a.closureReason ?? '').trim().isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Motivo: ${a.closureReason}', style: note)),
          // Histórico da negociação: só quando houve mais de uma proposta.
          if (a.proposals.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final p in a.proposals)
                    Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 12.8), children: [
                      TextSpan(text: '${fmtDayMonth(p.startsAt)} ${fmtTime(p.startsAt)}', style: mono(context, size: 12.8)),
                      TextSpan(text: ' — ${p.mine ? 'você' : p.authorName}'),
                    ])),
                ],
              ),
            ),
          if (a.canRespond || a.canCancel)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Wrap(
                spacing: AppSpace.x1,
                runSpacing: AppSpace.x1,
                children: [
                  if (a.canRespond) ...[
                    ChipButton(onPressed: act(() => onAccept(a.id)), child: const Text('Aceitar')),
                    ChipButton(onPressed: act(() => onDecline(a.id)), child: const Text('Recusar')),
                  ],
                  if (a.isOpen) ChipButton(onPressed: act(() => onCounter(a)), child: const Text('Propor outro')),
                  if (a.canCancel) ChipButton(onPressed: act(() => onCancel(a.id)), child: const Text('Cancelar')),
                ],
              ),
            ),
          ?child,
        ],
      ),
    );
  }
}
