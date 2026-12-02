import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `NewsArticle`: o app mostra o resumo do feed e leva ao site da fonte.
class NewsArticle {
  const NewsArticle({
    required this.id,
    required this.title,
    this.summary,
    this.imageUrl,
    required this.link,
    required this.publishedAt,
    required this.sourceName,
  });

  factory NewsArticle.fromJson(Map<String, dynamic> j) => NewsArticle(
        id: j['id'] as String,
        title: j['title'] as String,
        summary: j['summary'] as String?,
        imageUrl: j['imageUrl'] as String?,
        link: j['link'] as String,
        publishedAt: parseInstant(j['publishedAt']),
        sourceName: j['sourceName'] as String,
      );

  final String id, title, link, sourceName;
  final String? summary, imageUrl;
  final DateTime publishedAt;
}

class NewsPage {
  const NewsPage(this.items, this.page, this.pageSize, this.total);

  factory NewsPage.fromJson(Map<String, dynamic> j) => NewsPage(
        [for (final i in j['items'] as List) NewsArticle.fromJson(i as Map<String, dynamic>)],
        j['page'] as int,
        j['pageSize'] as int,
        j['total'] as int,
      );

  final List<NewsArticle> items;
  final int page, pageSize, total;
}

/// `NewsApi` (parte do usuário; o painel do admin entra na F9).
class NewsApi {
  const NewsApi(this._api);
  final ApiClient _api;

  static const _listError = 'Não foi possível carregar as notícias.';

  Future<ApiResult<List<NewsArticle>>> listLatest([int take = 5]) => _api.call('GET', 'api/news/latest?take=$take',
      parse: (d) => [for (final i in d as List) NewsArticle.fromJson(i as Map<String, dynamic>)],
      fallbackError: _listError);

  Future<ApiResult<NewsPage>> listPage(int page, int pageSize) => _api.call('GET', 'api/news?page=$page&pageSize=$pageSize',
      parse: (d) => NewsPage.fromJson(d as Map<String, dynamic>), fallbackError: _listError);

  Future<ApiResult<NewsArticle>> get(String id) => _api.call('GET', 'api/news/$id',
      parse: (d) => NewsArticle.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível carregar a notícia.');
}
