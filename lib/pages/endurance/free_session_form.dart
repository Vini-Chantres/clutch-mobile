import 'package:material_ui/material_ui.dart';

import '../../api/endurance_api.dart';
import '../../app/guid.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/form.dart';
import '../home/home_widgets.dart' show unitSpan;
import 'editor/editor_parts.dart' show endAlert;

/// `FreeSessionForm` do APP (CA4.1): coletivo, luta, raquete e outras registram só minutos + esforço.
/// Vira uma atividade "Outro" que entra na carga feita da temporada. Com [workout], conclui o treino
/// planejado; sem ele, é a sessão de hoje fora do plano.
class FreeSessionForm extends StatefulWidget {
  const FreeSessionForm({super.key, required this.api, this.workout, required this.onSaved});

  static const maxMinutes = 600;

  final EnduranceApi api;
  final ScheduledWorkout? workout;
  final ValueChanged<String> onSaved;

  @override
  State<FreeSessionForm> createState() => _FreeSessionFormState();
}

class _FreeSessionFormState extends State<FreeSessionForm> {
  // O mesmo id numa nova tentativa: se a primeira chegou, a API devolve a mesma atividade.
  final _clientId = newGuid();
  final _minutes = TextEditingController();
  bool _open = false, _busy = false;
  int? _rpe;
  String? _error;

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final minutes = int.tryParse(_minutes.text.trim());
    if (minutes == null || minutes < 1 || minutes > FreeSessionForm.maxMinutes) {
      return setState(() => _error = 'Informe os minutos (de 1 a ${FreeSessionForm.maxMinutes}).');
    }
    if (_rpe == null) return setState(() => _error = 'Marque o esforço da sessão: é ele que conta na carga.');
    setState(() {
      _error = null;
      _busy = true;
    });
    final seconds = minutes * 60;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final w = widget.workout;
    // Treino de outro dia: meio-dia daquele dia; de hoje, terminou agora.
    final started = w != null && w.date.isBefore(today)
        ? DateTime(w.date.year, w.date.month, w.date.day, 12)
        : now.subtract(Duration(seconds: seconds));
    final result = await widget.api.recordActivity(RecordEnduranceActivityRequest(
      clientId: _clientId,
      scheduledWorkoutId: w?.id,
      sport: 'other',
      name: w?.name ?? 'Sessão livre',
      startedAt: started,
      timeZoneOffsetMinutes: now.timeZoneOffset.inMinutes,
      elapsedSeconds: seconds,
      movingSeconds: seconds,
      rpe: _rpe,
    ));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        _error = result.error;
      } else {
        _open = false;
      }
    });
    if (result.isSuccess) widget.onSaved(result.value!.activityId);
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return Align(
        alignment: Alignment.centerLeft,
        child: AppButton(
          label: widget.workout == null ? 'Registrar sessão livre' : 'Registrar sessão',
          icon: const AppIcon('check', size: 20),
          onPressed: () => setState(() => _open = true),
        ),
      );
    }
    final c = context.colors;
    return Semantics(
      container: true,
      label: 'Registrar sessão',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [
          AppTextField(label: 'Minutos', controller: _minutes, numeric: true, hint: '60'),
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
            Text.rich(TextSpan(style: TextStyle(color: c.textMuted, fontSize: 14), children: [
              const TextSpan(text: 'Esforço da sessão '),
              TextSpan(text: _rpe?.toString() ?? '—', style: mono(context, size: 14, color: c.textMuted)),
              unitSpan(context, '/10', 14),
            ])),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              for (var i = 1; i <= 10; i++)
                ChipButton(
                  selected: _rpe == i,
                  onPressed: () => setState(() => _rpe = i),
                  child: Text('$i', style: mono(context, size: 14)),
                ),
            ]),
          ]),
          if (_error != null) endAlert(context, _error!),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            AppButton.primary(label: _busy ? 'Salvando…' : 'Registrar', onPressed: _busy ? null : _save),
            AppButton(label: 'Cancelar', onPressed: _busy ? null : () => setState(() => _open = false)),
          ]),
        ],
      ),
    );
  }
}
