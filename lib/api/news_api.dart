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

/// `NewsSource`: feed RSS/Atom cadastrado pelo admin.
class NewsSource {
  const NewsSource({
    required this.id,
    required this.name,
    required this.feedUrl,
    required this.active,
    this.lastFetchedAt,
    this.lastError,
    required this.articleCount,
  });

  factory NewsSource.fromJson(Map<String, dynamic> j) => NewsSource(
        id: j['id'] as String,
        name: j['name'] as String,
        feedUrl: j['feedUrl'] as String,
        active: j['active'] as bool? ?? false,
        lastFetchedAt: parseInstantOrNull(j['lastFetchedAt']),
        lastError: j['lastError'] as String?,
        articleCount: j['articleCount'] as int? ?? 0,
      );

  final String id, name, feedUrl;
  final bool active;
  final DateTime? lastFetchedAt;
  final String? lastError;
  final int articleCount;
}

/// `IngestionResult`: o que a leitura na hora trouxe.
class IngestionResult {
  const IngestionResult(this.sourcesRead, this.imported, this.failed, [this.removed = 0]);

  factory IngestionResult.fromJson(Map<String, dynamic> j) => IngestionResult(
      j['sourcesRead'] as int? ?? 0, j['imported'] as int? ?? 0, j['failed'] as int? ?? 0, j['removed'] as int? ?? 0);

  final int sourcesRead, imported, failed, removed;
}

/// `NewsApi`: parte do usuário e o cadastro de fontes do admin.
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

  // ── Admin (api/admin/news) ──

  static const _saveSourceError = 'Não foi possível salvar a fonte.';

  Future<ApiResult<List<NewsSource>>> listSources() => _api.call('GET', 'api/admin/news/sources',
      parse: (d) => [for (final i in d as List) NewsSource.fromJson(i as Map<String, dynamic>)],
      fallbackError: 'Não foi possível carregar as fontes.');

  Future<ApiResult<NewsSource>> createSource(String name, String feedUrl, bool active) => _api.call(
      'POST', 'api/admin/news/sources',
      body: {'name': name, 'feedUrl': feedUrl, 'active': active},
      parse: (d) => NewsSource.fromJson(d as Map<String, dynamic>),
      fallbackError: _saveSourceError);

  Future<ApiResult<NewsSource>> updateSource(String id, String name, String feedUrl, bool active) => _api.call(
      'PUT', 'api/admin/news/sources/$id',
      body: {'name': name, 'feedUrl': feedUrl, 'active': active},
      parse: (d) => NewsSource.fromJson(d as Map<String, dynamic>),
      fallbackError: _saveSourceError);

  Future<ApiResult<bool>> deleteSource(String id) => _api.callNoContent('DELETE', 'api/admin/news/sources/$id',
      fallbackError: 'Não foi possível remover a fonte.');

  /// Sem corpo: o disparo não tem parâmetro, quem manda o que ler é o cadastro.
  Future<ApiResult<IngestionResult>> ingest() => _api.call('POST', 'api/admin/news/ingest',
      parse: (d) => IngestionResult.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível atualizar as notícias.');
}
