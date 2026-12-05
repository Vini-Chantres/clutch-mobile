import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/achievement_models.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/plate_art.dart';
import '../system_pages.dart';
import 'progress_widgets.dart';

/// `.ach-eyebrow`: mono 11 em caixa alta.
Widget achEyebrow(BuildContext context, String text) => Text(
  text.toUpperCase(),
  style: mono(
    context,
    size: 11,
    weight: FontWeight.w700,
    color: context.colors.textMuted,
  ).copyWith(letterSpacing: 0.88),
);

/// `.ach-meter`: trilho em pílula com o preenchimento terracota (mínimo de 2%).
class AchMeter extends StatelessWidget {
  const AchMeter(this.progress, {super.key});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        height: 6,
        color: c.raise,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: math.max(progress, 0.02).clamp(0, 1).toDouble(),
          child: Container(
            decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
          ),
        ),
      ),
    );
  }
}

/// `Achievements.razor` (`/conquistas`): a barra, a anilha "no molde agora" e a grade por
/// grupo. `?nova=código&de=kg` vem da forja: a anilha entra e o total conta até o novo.
class AchievementsPage extends StatefulWidget {
  const AchievementsPage({super.key, this.nova, this.de});

  final String? nova;
  final double? de;

  /// A mais adiantada das que faltam (a do "No molde agora").
  static Achievement? next(List<Achievement> all) {
    final open = all.where((a) => !a.unlocked).toList();
    if (open.isEmpty) return null;
    return open.reduce((a, b) => b.progress > a.progress ? b : a);
  }

  @override
  State<AchievementsPage> createState() => _AchievementsPageState();
}

class _AchievementsPageState extends State<AchievementsPage> {
  List<Achievement>? _achievements;
  Set<String> _fresh = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = TrainingApi(context.read<ApiClient>());
    final result = await api.getAchievements();
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _achievements = result.value!;
      // NOVA fica até o aluno abrir a tela: guarda as de agora e já marca como vistas.
      _fresh = {
        for (final a in _achievements!)
          if (a.isNew) a.code,
      };
    });
    if (_fresh.isNotEmpty) api.markAchievementsSeen();
  }

  void _open(Achievement a) => showAchievementSheet(context, a, context.read<AuthState>().currentUser?.username ?? '');

  @override
  Widget build(BuildContext context) {
    final all = _achievements;
    return ListView(
      padding: pagePadding,
      children: [
        const PageTitle('Minhas conquistas'),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (all == null)
          if (_error == null) const Skeleton.cards(count: 4) else const SizedBox.shrink()
        else ...[
          _barCard(context, all),
          // Grupos na ordem em que a API manda.
          for (final family in {for (final a in all) a.family})
            ..._family(context, family, all.where((a) => a.family == family).toList()),
        ],
      ],
    );
  }

  Widget _barCard(BuildContext context, List<Achievement> all) {
    final c = context.colors;
    final next = AchievementsPage.next(all);
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          achEyebrow(context, 'Sua barra'),
          BarCard(achievements: all, entering: widget.nova, fromKg: widget.de),
          Text(
            all.any((a) => a.unlocked)
                ? 'Cada conquista põe um par de anilhas na barra. Barra cheia: 302,5 kg.'
                : 'Barra vazia (20 kg). Cada conquista põe um par de anilhas aqui.',
            style: TextStyle(fontSize: 12, color: c.textMuted),
          ),
          if (next != null)
            Material(
              color: c.surface2,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => _open(next),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Plate(code: next.code, kg: next.weightKg, progress: next.progress, earned: false, size: 72),
                      const SizedBox(width: AppSpace.x2),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 4,
                          children: [
                            achEyebrow(context, 'No molde agora'),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: '${next.title} · '),
                                  TextSpan(
                                    text: PlateArt.kg(next.weightKg),
                                    style: mono(context, weight: FontWeight.w800, color: c.text),
                                  ),
                                  const TextSpan(text: ' kg'),
                                ],
                              ),
                              style: TextStyle(fontWeight: FontWeight.w800, color: c.text),
                            ),
                            Text(next.description, style: TextStyle(fontSize: 12, color: c.textMuted)),
                            AchMeter(next.progress),
                            Text(
                              next.current > 0 ? PlateArt.left(next) : 'Sai com o próximo treino',
                              style: mono(context, size: 12, weight: FontWeight.w700, color: c.accentHover),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _family(BuildContext context, String family, List<Achievement> items) {
    final c = context.colors;
    final got = items.where((a) => a.unlocked).fold(0.0, (s, a) => s + a.weightKg);
    final total = items.fold(0.0, (s, a) => s + a.weightKg);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, AppSpace.x3, 2, AppSpace.x1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: achEyebrow(context, family)),
            Text('${PlateArt.kg(got)} de ${PlateArt.kg(total)} kg', style: mono(context, size: 12, color: c.textMuted)),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 2 * AppSpace.x1) / 3;
          return Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [for (final a in items) SizedBox(width: w, child: _cell(context, a))],
          );
        },
      ),
    ];
  }

  Widget _cell(BuildContext context, Achievement a) {
    final c = context.colors;
    final meta = a.unlocked
        ? '✓ ${a.unlockedAt == null ? '' : fmtDayMonth(a.unlockedAt!)}'
        : a.current > 0
        ? PlateArt.progress(a)
        : 'molde vazio';
    return Semantics(
      button: true,
      label:
          '${a.title}, anilha de ${PlateArt.kg(a.weightKg)} kg: ${a.unlocked ? 'conquistada' : PlateArt.progress(a)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => _open(a),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 4, 2, AppSpace.x1),
              child: Column(
                spacing: 4,
                children: [
                  SizedBox(
                    height: 104,
                    child: Center(
                      child: Plate(code: a.code, kg: a.weightKg, progress: a.progress, earned: a.unlocked),
                    ),
                  ),
                  Text(
                    a.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.25, color: c.text),
                  ),
                  Text(
                    meta,
                    textAlign: TextAlign.center,
                    style: mono(context, size: 11, color: a.unlocked ? c.good : c.textMuted),
                  ),
                ],
              ),
            ),
            if (_fresh.contains(a.code))
              Positioned(
                top: 0,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
                  child: Text(
                    'NOVA',
                    style: mono(
                      context,
                      size: 9,
                      weight: FontWeight.w700,
                      color: c.onAccent,
                    ).copyWith(letterSpacing: 0.54),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `AchievementSheet.razor`: folha que sobe. Conquistada vira ao toque (verso com nome,
/// data e conquista) e compartilha; aberta mostra o progresso e "Como forjar".
Future<void> showAchievementSheet(BuildContext context, Achievement a, String studentName) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      barrierColor: const Color(0xC7120E0C), // rgba(18,14,12,.78) do .ach-sheet-bg
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (_) => _AchievementSheet(a: a, studentName: studentName),
    );

class _AchievementSheet extends StatefulWidget {
  const _AchievementSheet({required this.a, required this.studentName});
  final Achievement a;
  final String studentName;

  @override
  State<_AchievementSheet> createState() => _AchievementSheetState();
}

class _AchievementSheetState extends State<_AchievementSheet> {
  bool _flipped = false;

  // Compartilhar nativo com texto + link, como o `achBar.share` do APP.
  Future<void> _share() async {
    final a = widget.a;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: 'Forjei a anilha de ${PlateArt.kg(a.weightKg)} kg “${a.title}” no Clutch. https://clutch.app.br',
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = widget.a;
    final close = Navigator.of(context).pop;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.x3, 12, AppSpace.x3, AppSpace.x3),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          label: a.title,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpace.x1,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
              if (a.unlocked) ...[
                Semantics(
                  button: true,
                  label: 'Virar a anilha',
                  child: GestureDetector(
                    onTap: () => setState(() => _flipped = !_flipped),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: _flipped ? math.pi : 0),
                      duration: AppMotion.of(context, const Duration(milliseconds: 800)),
                      curve: const Cubic(.3, 1.2, .4, 1),
                      builder: (context, angle, _) {
                        final back = angle > math.pi / 2;
                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 1 / 700)
                            ..rotateY(angle),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: back ? (Matrix4.identity()..rotateY(math.pi)) : Matrix4.identity(),
                            child: Plate(
                              code: a.code,
                              kg: a.weightKg,
                              progress: 1,
                              earned: true,
                              size: 170,
                              back: back
                                  ? (name: widget.studentName, date: a.unlockedAt ?? DateTime.now(), title: a.title)
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Text('toque para virar', style: mono(context, size: 11, color: c.textMuted)),
              ] else
                Plate(code: a.code, kg: a.weightKg, progress: a.progress, earned: false, size: 170),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${a.family} · anilha de '.toUpperCase()),
                    TextSpan(text: PlateArt.kg(a.weightKg)),
                    const TextSpan(text: ' KG'),
                  ],
                ),
                textAlign: TextAlign.center,
                style: mono(
                  context,
                  size: 11,
                  weight: FontWeight.w700,
                  color: c.textMuted,
                ).copyWith(letterSpacing: 0.88),
              ),
              Semantics(
                header: true,
                child: Text(
                  a.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.text),
                ),
              ),
              Text(
                a.description,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: c.textMuted),
              ),
              if (a.unlocked) ...[
                Text(
                  '✓ Na barra desde ${a.unlockedAt == null ? '' : fmtDayMonth(a.unlockedAt!)}',
                  style: mono(context, size: 12, weight: FontWeight.w700, color: c.good),
                ),
                Row(
                  spacing: AppSpace.x1,
                  children: [
                    Expanded(
                      child: AppButton(label: 'Fechar', expand: true, onPressed: close),
                    ),
                    Expanded(
                      child: AppButton.primary(label: 'Compartilhar', expand: true, onPressed: _share),
                    ),
                  ],
                ),
              ] else ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.x1,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(PlateArt.progress(a), style: mono(context, size: 12, color: c.textMuted)),
                        Text(
                          a.current > 0 ? 'forjando ${(a.progress * 100).round()}%' : 'molde vazio',
                          style: mono(context, size: 12, color: c.textMuted),
                        ),
                      ],
                    ),
                    AchMeter(a.progress),
                  ],
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        'COMO FORJAR',
                        style: mono(
                          context,
                          size: 11,
                          weight: FontWeight.w700,
                          color: c.textMuted,
                        ).copyWith(letterSpacing: 0.66),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: a.description),
                            if (a.current > 0)
                              TextSpan(
                                text: ' · ${PlateArt.left(a)}',
                                style: TextStyle(color: c.accentHover, fontWeight: FontWeight.w700, fontSize: 12),
                              ),
                          ],
                        ),
                        style: TextStyle(fontSize: 13, color: c.text),
                      ),
                    ],
                  ),
                ),
                AppButton(label: 'Fechar', expand: true, onPressed: close),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
