import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/achievement_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/training/plate_art.dart';

/// `ForgeDialog.razor`: ao concluir o treino, cada anilha nova é forjada — o molde enche do
/// progresso anterior até 100%, clarão, a anilha sai. Várias = uma por vez. "Colocar na
/// barra" passa para a próxima e, na última, abre Minhas conquistas com a anilha entrando.
Future<void> showForge(BuildContext context, List<AchievementUnlocked> items) async {
  if (items.isEmpty) return;
  final router = GoRouter.of(context);
  final done = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Anilha nova',
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.of(context, const Duration(milliseconds: 300)),
    pageBuilder: (_, _, _) => ForgeDialog(items: items),
  );
  // A barra parte do total antes da 1ª anilha da fila e anima a última.
  if (done == true) {
    final from = items.first.barBeforeKg;
    final fromText = from == from.roundToDouble() ? from.toStringAsFixed(0) : from.toString();
    router.go('/conquistas?nova=${Uri.encodeQueryComponent(items.last.code)}&de=$fromText');
  }
}

class ForgeDialog extends StatefulWidget {
  const ForgeDialog({super.key, required this.items});
  final List<AchievementUnlocked> items;

  @override
  State<ForgeDialog> createState() => _ForgeDialogState();
}

class _ForgeDialogState extends State<ForgeDialog> with SingleTickerProviderStateMixin {
  // Encher o molde (0–60%), clarão e a anilha saindo (60–100%).
  late final _forge = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  int _index = 0;

  AchievementUnlocked get _current => widget.items[_index];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_forge.status == AnimationStatus.dismissed) _start();
  }

  void _start() {
    if (AppMotion.reduced(context)) {
      _forge.value = 1;
    } else {
      _forge.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _forge.dispose();
    super.dispose();
  }

  void _place() {
    if (_index + 1 < widget.items.length) {
      setState(() => _index++);
      _start();
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _share() async {
    final a = _current;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Forjei a anilha de ${PlateArt.kg(a.weightKg)} kg “${a.title}” no Clutch. https://clutch.app.br',
        ),
      );
    } catch (_) {
      // Compartilhar é opcional: a forja segue.
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _current;
    return PopScope(
      // Voltar = "Colocar na barra", como o Esc do APP.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _place();
      },
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Anilha nova: ${a.title}',
        child: Container(
          // `.ach-cel`: fundo de forja (o APP usa um brilho radial aqui).
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.36),
              radius: 0.9,
              colors: [AchColors.forjaLuz, AchColors.forja],
              stops: [0, 0.55],
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x3),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AnimatedBuilder(
                      animation: _forge,
                      builder: (context, _) {
                        final t = _forge.value;
                        final fill = (t / 0.6).clamp(0.0, 1.0);
                        final cast = t >= 0.6;
                        // O molde enche em degraus (um SVG por degrau, não um por quadro).
                        final progress = a.progressBefore + (1 - a.progressBefore) * (fill * 10).floor() / 10;
                        final castT = ((t - 0.6) / 0.4).clamp(0.0, 1.0);
                        final textT = ((t - 0.7) / 0.3).clamp(0.0, 1.0);
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 200,
                              height: 224,
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.topCenter,
                                children: [
                                  if (!cast)
                                    Plate(code: a.code, kg: a.weightKg, progress: progress, earned: false, size: 200)
                                  else
                                    Transform.scale(
                                      scale: Curves.easeOutBack.transform(castT) * 0.15 + 0.85,
                                      child: Plate(code: a.code, kg: a.weightKg, progress: 1, earned: true, size: 200),
                                    ),
                                  // Clarão do molde aberto.
                                  if (cast && castT < 1)
                                    IgnorePointer(
                                      child: Opacity(
                                        opacity: (1 - castT) * 0.8,
                                        child: Container(
                                          width: 200,
                                          height: 200,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: AchColors.brasaLuz,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (!cast)
                                    Positioned(
                                      bottom: 0,
                                      child: Text(
                                        'FORJANDO…',
                                        style: mono(
                                          context,
                                          size: 11,
                                          weight: FontWeight.w700,
                                          color: AchColors.brasa,
                                        ).copyWith(letterSpacing: 1.1),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpace.x1),
                            Opacity(
                              opacity: textT,
                              child: Transform.translate(
                                offset: Offset(0, 10 * (1 - textT)),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          const TextSpan(text: 'ANILHA NOVA · '),
                                          TextSpan(text: PlateArt.kg(a.weightKg)),
                                          const TextSpan(text: ' KG'),
                                        ],
                                      ),
                                      style: mono(
                                        context,
                                        size: 11,
                                        weight: FontWeight.w700,
                                        color: AchColors.brasa,
                                      ).copyWith(letterSpacing: 0.9),
                                    ),
                                    const SizedBox(height: 2),
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        a.title,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w800,
                                          color: AchColors.forjaTexto,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      a.description,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 14, color: AchColors.forjaSub),
                                    ),
                                    const SizedBox(height: AppSpace.x1),
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(text: 'Sua barra: ${PlateArt.kg(a.barBeforeKg)} kg → '),
                                          TextSpan(
                                            text: '${PlateArt.kg(a.barAfterKg)} kg',
                                            style: const TextStyle(color: AchColors.brasa),
                                          ),
                                        ],
                                      ),
                                      style: mono(
                                        context,
                                        size: 13,
                                        weight: FontWeight.w700,
                                        color: AchColors.forjaTexto,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpace.x2),
                                    AppButton.primary(label: 'Colocar na barra', expand: true, onPressed: _place),
                                    const SizedBox(height: AppSpace.x1),
                                    _GhostButton(label: 'Compartilhar', onPressed: _share),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.ach-ghost`: contorno claro sobre a forja.
class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(kMinTouch, kMinTouch),
        foregroundColor: AchColors.forjaTexto,
        side: BorderSide(color: AchColors.forjaTexto.withValues(alpha: 0.3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
      child: Text(label),
    ),
  );
}
