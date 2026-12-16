import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/active_workout_state.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/training_modal.dart';
import 'train_parts.dart';

/// `ActiveWorkoutBar.razor`: rodapé suspenso do treino em andamento, em qualquer tela que
/// não seja a do próprio treino. O treino vive no aparelho, então sobrevive a navegar e a
/// fechar o app. O shell o põe por cima do conteúdo, preso embaixo.
class ActiveWorkoutBar extends StatefulWidget {
  const ActiveWorkoutBar({super.key, required this.location});

  /// Caminho atual: na tela de treino o rodapé some (o relógio já está lá).
  final String location;

  @override
  State<ActiveWorkoutBar> createState() => _ActiveWorkoutBarState();
}

class _ActiveWorkoutBarState extends State<ActiveWorkoutBar> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    context.read<ActiveWorkoutState>().ensureLoaded();
    // Um tique por segundo só para o relógio andar.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && context.read<ActiveWorkoutState>().hasActiveWorkout) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String elapsedText(Duration span) {
    String two(int v) => v.toString().padLeft(2, '0');
    return span.inHours >= 1
        ? '${span.inHours}:${two(span.inMinutes % 60)}:${two(span.inSeconds % 60)}'
        : '${span.inMinutes}:${two(span.inSeconds % 60)}';
  }

  Future<void> _askDiscard(ActiveWorkoutState workout) async {
    final name = workout.draft?.routineName ?? '';
    // Descartar apaga séries registradas: confirma antes.
    if (await askConfirmation(
      context,
      title: 'Descartar treino',
      message:
          'O treino $name e as séries já registradas serão perdidos. Como ele ainda não foi concluído, nada disso foi salvo no seu histórico.',
      confirmLabel: 'Descartar',
      cancelLabel: 'Continuar treinando',
    )) {
      await workout.discard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final workout = context.watch<ActiveWorkoutState>();
    final draft = workout.draft;
    final visible = draft != null && !widget.location.toLowerCase().startsWith('/treinar/');
    final c = context.colors;
    return AnimatedSwitcher(
      duration: AppMotion.of(context, const Duration(milliseconds: 200)),
      switchInCurve: AppMotion.standard,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
          child: child,
        ),
      ),
      child: !visible
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Semantics(
              key: const ValueKey('bar'),
              container: true,
              label: 'Treino em andamento',
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 512),
                child: Container(
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.border),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BarButton(
                          label: 'Voltar ao treino',
                          onTap: () => context.go('/treinar/${draft.routineId}'),
                          child: AppIcon('arrow-up', size: 24, color: c.sidebarText),
                        ),
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Voltar ao treino',
                            excludeSemantics: true,
                            child: InkWell(
                              onTap: () => context.go('/treinar/${draft.routineId}'),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: AppSpace.x1, horizontal: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.only(right: 12),
                                      decoration: BoxDecoration(
                                        border: Border(right: BorderSide(color: c.border)),
                                      ),
                                      child: Text(
                                        elapsedText(workout.elapsed),
                                        style: mono(context, weight: FontWeight.w700),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        draft.routineName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w600, color: c.text),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        _BarButton(
                          label: 'Descartar treino',
                          onTap: () => _askDiscard(workout),
                          child: AppIcon('trash', size: 24, color: c.dangerText),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.label, required this.onTap, required this.child});
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      hoverColor: context.colors.surface2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
        child: Center(child: child),
      ),
    ),
  );
}

/// Sair com treino em andamento (`NavMenu.Logout`): finalizar (com esforço e observação)
/// ou descartar antes de sair. `true` = o treino foi resolvido e o logout pode seguir;
/// `false` = cancelou. Sem treino em andamento devolve `true` direto.
Future<bool> resolveWorkoutBeforeLogout(BuildContext context) async {
  final workout = context.read<ActiveWorkoutState>();
  await workout.ensureLoaded();
  if (!workout.hasActiveWorkout || !context.mounted) return true;
  final api = TrainingApi(context.read<ApiClient>());
  final result = await showTrainingModal<bool>(
    context,
    label: 'Treino em andamento',
    maxWidth: 480,
    builder: (dialog) =>
        _LogoutWorkoutPrompt(workout: workout, api: api, onDone: (proceed) => Navigator.of(dialog).pop(proceed)),
  );
  return result == true;
}

class _LogoutWorkoutPrompt extends StatefulWidget {
  const _LogoutWorkoutPrompt({required this.workout, required this.api, required this.onDone});
  final ActiveWorkoutState workout;
  final TrainingApi api;
  final ValueChanged<bool> onDone;

  @override
  State<_LogoutWorkoutPrompt> createState() => _LogoutWorkoutPromptState();
}

class _LogoutWorkoutPromptState extends State<_LogoutWorkoutPrompt> {
  int? _effort;
  final _observation = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _observation.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final request = widget.workout.toRequest(false, perceivedEffort: _effort, observation: _observation.text);
    if (request == null || widget.workout.draft?.hasAnyRecordedSet != true || _effort == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.api.createCompletedSession(request);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _error = result.error;
        _busy = false;
      });
      return;
    }
    await widget.workout.discard();
    widget.onDone(true);
  }

  Future<void> _discard() async {
    setState(() => _busy = true);
    await widget.workout.discard();
    widget.onDone(true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final draft = widget.workout.draft;
    final canFinish = draft?.hasAnyRecordedSet == true;
    return SingleChildScrollView(
      child: TrainModalBody(
        title: 'Treino em andamento',
        actions: [
          AppButton.primary(
            label: _busy ? 'Salvando...' : 'Finalizar e sair',
            expand: true,
            onPressed: _busy || !canFinish || _effort == null ? null : _finish,
          ),
          AppButton.danger(label: 'Descartar e sair', expand: true, onPressed: _busy ? null : _discard),
          AppButton(label: 'Cancelar', expand: true, onPressed: _busy ? null : () => widget.onDone(false)),
        ],
        body: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'O treino '),
                TextSpan(
                  text: draft?.routineName ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(
                  text: ' ainda está aberto. Finalize para salvar as séries registradas ou descarte antes de sair.',
                ),
              ],
            ),
            style: TextStyle(color: c.textMuted),
          ),
          const SizedBox(height: AppSpace.x2),
          if (!canFinish)
            Text('Registre ao menos uma série para poder finalizar.', style: TextStyle(color: c.textMuted))
          else ...[
            Text('De zero a dez, qual foi sua percepção de esforço?', style: TextStyle(color: c.text)),
            const SizedBox(height: AppSpace.x2),
            EffortScale(value: _effort, enabled: !_busy, onChanged: (v) => setState(() => _effort = v)),
            const SizedBox(height: AppSpace.x3),
            Text(
              'Observações sobre o treino',
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.x1),
            WorkoutObservationField(controller: _observation, enabled: !_busy),
          ],
          if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        ],
      ),
    );
  }
}

/// `textarea.workout-observation`: até 500 caracteres (fim do treino e logout).
class WorkoutObservationField extends StatelessWidget {
  const WorkoutObservationField({super.key, required this.controller, this.enabled = true, this.onChanged});
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: c.border),
    );
    return TextField(
      controller: controller,
      enabled: enabled,
      maxLength: 500,
      minLines: 4,
      maxLines: 6,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: 'Como você se sentiu? Algo incomodou ou merece atenção?',
        filled: true,
        fillColor: c.fieldBg,
        counterText: '',
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: BorderSide(color: c.focusRing)),
      ),
    );
  }
}
