import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/news_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/pager.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';

const _pagePadding = EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4);

/// `.admin-toolbar` com o chip de voltar.
Widget _backChip(BuildContext context, String label, String href) => Align(
      alignment: Alignment.centerLeft,
      child: ChipButton(onPressed: () => context.go(href), child: Text(label)),
    );

/// Imagem do publicador: pode sair do ar sem aviso, então o erro só some com o bloco.
Widget _remoteImage(BuildContext context, String url, {double? width, double? height, String? label}) => Semantics(
      image: true,
      label: label,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: context.colors.border)),
        child: Image.network(
          url,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox(width: width, height: height),
        ),
      ),
    );

/// `NewsList.razor` (`/noticias`): fora do menu, alcançada pelo bloco do início.
class NewsListPage extends StatefulWidget {
  const NewsListPage({super.key});

  @override
  State<NewsListPage> createState() => _NewsListPageState();
}

class _NewsListPageState extends State<NewsListPage> {
  static const _pageSize = 10;
  late final _api = NewsApi(context.read<ApiClient>());
  NewsPage? _page;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.listPage(page, _pageSize);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _page = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final page = _page;
    return ListView(
      padding: _pagePadding,
      children: [
        _backChip(context, '← Início', '/inicio'),
        const SizedBox(height: AppSpace.x2),
        const PageTitle('Notícias'),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (page == null || page.items.isEmpty)
          const EmptyState(
            iconName: 'task-square',
            title: 'Nenhuma notícia',
            description: 'Ainda não chegou nada dos feeds acompanhados.',
          )
        else ...[
          for (final article in page.items)
            Semantics(
              link: true,
              child: InkWell(
                onTap: () => context.go('/noticias/${article.id}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (article.imageUrl case final img?) ...[
                        _remoteImage(context, img, width: 112, height: 80, label: article.title),
                        const SizedBox(width: AppSpace.x2),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(article.sourceName.toUpperCase(),
                                style: TextStyle(color: c.textMuted, fontSize: 10.9, letterSpacing: 0.65)),
                            const SizedBox(height: 4),
                            Text(article.title,
                                style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700, height: 1.3)),
                            if ((article.summary ?? '').trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(article.summary!, style: TextStyle(color: c.textMuted, fontSize: 13.1, height: 1.4)),
                            ],
                            const SizedBox(height: 4),
                            Text(fmtShortDate(article.publishedAt), style: mono(context, size: 12, color: c.textMuted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpace.x2),
          if (Pager.totalPages(page.total, page.pageSize) > 1)
            Row(
              children: [
                ChipButton(
                  onPressed: page.page <= 1 ? null : () => _load(page.page - 1),
                  child: const Text('← Anteriores'),
                ),
                const SizedBox(width: AppSpace.x2),
                Text('${page.page} / ${Pager.totalPages(page.total, page.pageSize)}',
                    style: mono(context, color: c.textMuted)),
                const SizedBox(width: AppSpace.x2),
                ChipButton(
                  onPressed: page.page >= Pager.totalPages(page.total, page.pageSize) ? null : () => _load(page.page + 1),
                  child: const Text('Próximas →'),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

/// `NewsDetail.razor` (`/noticias/{id}`): o resumo do feed e o botão para a fonte. O texto
/// completo não é reproduzido — a matéria é de quem escreveu.
class NewsDetailPage extends StatefulWidget {
  const NewsDetailPage({super.key, required this.id});

  final String id;

  @override
  State<NewsDetailPage> createState() => _NewsDetailPageState();
}

class _NewsDetailPageState extends State<NewsDetailPage> {
  late final _api = NewsApi(context.read<ApiClient>());
  NewsArticle? _article;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Igual ao OnParametersSetAsync: outra notícia na mesma tela recarrega.
  @override
  void didUpdateWidget(NewsDetailPage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.get(widget.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _article = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final article = _article;
    return ListView(
      padding: _pagePadding,
      children: [
        _backChip(context, '← Notícias', '/noticias'),
        const SizedBox(height: AppSpace.x2),
        if (_loading)
          const Skeleton.cards(count: 1)
        else if (_error != null)
          AlertBox(_error!)
        else if (article != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text(article.sourceName.toUpperCase(),
                  style: TextStyle(color: c.textMuted, fontSize: 10.9, letterSpacing: 0.65)),
              PageTitle(article.title),
              Text(fmtDateTime(article.publishedAt), style: mono(context, size: 12.8, color: c.textMuted)),
              if (article.imageUrl case final img?)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: SizedBox(width: double.infinity, child: _remoteImage(context, img, label: article.title)),
                ),
              if ((article.summary ?? '').trim().isNotEmpty)
                Text(article.summary!, style: TextStyle(color: c.text, fontSize: 16, height: 1.6)),
              if (safeHttpLink(article.link) != null)
                AppButton.primary(label: 'Ler em ${article.sourceName}', onPressed: () => openExternal(article.link)),
              Text('A matéria completa abre no site da fonte, em outra aba.',
                  style: TextStyle(color: c.textMuted, fontSize: 12.5)),
            ],
          ),
      ],
    );
  }
}
