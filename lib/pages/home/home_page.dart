import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/coupon_api.dart';
import '../../api/dashboard_api.dart';
import '../../api/news_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/feedback.dart';
import 'coupon_carousel.dart';
import 'endurance_today_card.dart';
import 'home_widgets.dart';
import 'nutritionist_panel.dart';
import 'student_panel.dart';
import 'trainer_panel.dart';

/// `Home.razor` (`/inicio`): cumprimento, cupons, painel do papel, playlist, notícias e,
/// para admin e gestor, a capa da marca.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  /// Painel é cumprimento, não cadastro: só o primeiro nome.
  static String firstName(String username) => firstWord(username);

  /// O aluno vê o painel dele quando não é também personal.
  static bool showsStudentPanel(Dashboard? d) => d != null && d.student != null && d.trainer == null;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Dashboard? _dashboard;
  List<Achievement> _achievements = const [];
  List<Coupon> _coupons = const [];
  List<NewsArticle> _news = const [];
  Playlist? _playlist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = context.read<ApiClient>();
    final dashboardApi = DashboardApi(client);
    final couponApi = CouponApi(client);
    // Cupom, playlist e notícia falham em silêncio: são enfeite, o início fica de pé.
    final dashboardF = dashboardApi.getDashboard();
    final couponsF = couponApi.listShowcase();
    final playlistF = couponApi.getFeaturedPlaylist();
    final newsF = NewsApi(client).listLatest(5);

    final dashboard = (await dashboardF).value;
    // Conquistas só para o painel do aluno; a chamada também grava as recém-desbloqueadas.
    final achievements =
        HomePage.showsStudentPanel(dashboard) ? (await dashboardApi.getAchievements()).value : null;
    final coupons = (await couponsF).value;
    final playlist = (await playlistF).value;
    final news = (await newsF).value;

    if (!mounted) return;
    setState(() {
      _dashboard = dashboard;
      _achievements = achievements ?? const [];
      _coupons = coupons ?? const [];
      _playlist = playlist;
      _news = news ?? const [];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().currentUser;
    if (user == null) return const SizedBox.shrink();
    final c = context.colors;
    final now = DateTime.now();
    final d = _dashboard;
    final showsStudent = HomePage.showsStudentPanel(d);
    final weekday = weekdayPt(now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        Semantics(
          header: true,
          child: Text('Olá, ${HomePage.firstName(user.username)}',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
        ),
        const SizedBox(height: AppSpace.x1),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '${weekday[0].toUpperCase()}${weekday.substring(1)}, '),
            monoSpan(context, fmtDayMonth(now), size: 13.6, color: c.textMuted),
          ]),
          style: muted(context, 13.6),
        ),
        const SizedBox(height: AppSpace.x2),
        if (_loading)
          const Skeleton.cards(count: 2)
        else ...[
          // Cupons primeiro: é o bloco que vende, e vale para todos os papéis.
          if (_coupons.isNotEmpty && !showsStudent) CouponCarousel(coupons: _coupons),
          // Endurance de hoje vale para qualquer papel; some quando todos os do dia foram feitos.
          if (d?.nextEndurance != null) ...[EnduranceTodayCard(workout: d!.nextEndurance!), const SizedBox(height: AppSpace.x3)],
          // Personal vê o painel do profissional primeiro: é o que ele abre o app para ver.
          if (d?.trainer != null) ...[TrainerPanel(trainer: d!.trainer!), const SizedBox(height: AppSpace.x3)],
          if (d?.nutritionist != null) ...[NutritionistPanel(nutri: d!.nutritionist!), const SizedBox(height: AppSpace.x3)],
          if (d?.student != null && d?.trainer == null) ...[
            StudentPanel(student: d!.student!, playlist: _playlist, achievements: _achievements, coupons: _coupons),
            const SizedBox(height: AppSpace.x3),
          ],
          if (_playlist != null && !showsStudent)
            HomeBlock(title: 'Playlist do treino', children: [PlaylistPanel(playlist: _playlist!)]),
          // Notícias depois do treino: é leitura, não o motivo de abrir o app.
          if (_news.isNotEmpty) HomeBlock(title: 'Notícias', children: [_newsStrip(context), const LinkChip('Ver todas', '/noticias')]),
          // Admin e gestor não têm painel: a capa da marca é o início deles.
          if (d?.student == null && d?.trainer == null && d?.nutritionist == null) _brandCover(context),
        ],
      ],
    );
  }

  Widget _newsStrip(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 196,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _news.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final article = _news[i];
            return Semantics(
              link: true,
              label: article.title,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => context.go('/noticias/${article.id}'),
                child: Container(
                  width: 192,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (article.imageUrl != null)
                        Image.network(article.imageUrl!,
                            height: 104,
                            fit: BoxFit.cover,
                            // A imagem é do publicador e pode sair do ar: o lugar fica vazio.
                            errorBuilder: (_, _, _) => Container(height: 104, color: c.surface2)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Text(article.title,
                            maxLines: article.imageUrl != null ? 3 : 7,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.3, color: c.text)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _brandCover(BuildContext context) {
    final c = context.colors;
    final material = mono(context, size: 12, color: c.textMuted).copyWith(letterSpacing: 1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandMark(size: 80),
          const SizedBox(height: AppSpace.x3),
          Text('CLUTCH',
              style: TextStyle(fontSize: 64, height: 0.95, letterSpacing: -2.9, fontWeight: FontWeight.w800, color: c.text)),
          const SizedBox(height: 12),
          Text('Sob pressão, os melhores aparecem.',
              style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w400, color: c.text)),
          Container(width: 64, height: 1, color: c.text, margin: const EdgeInsets.symmetric(vertical: AppSpace.x3)),
          Text('FERRO FUNDIDO. CIMENTO. PRESSÃO.', style: material),
        ],
      ),
    );
  }
}
