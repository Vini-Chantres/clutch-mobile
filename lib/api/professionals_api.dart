import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `ProfessionalCatalogItem`. Todo profissional ativo entra no catálogo, mas cidade,
/// descrição e contatos só vêm de quem publicou o perfil: os demais chegam em branco.
class ProfessionalCatalogItem {
  const ProfessionalCatalogItem({
    required this.userId,
    required this.role,
    required this.name,
    this.city = '',
    this.state = '',
    this.description = '',
    this.publicEmail = '',
    this.publicWhatsapp = '',
    this.publicWhatsappForLink,
    this.avatarUrl,
    this.averageRating,
    this.reviewCount = 0,
    this.rankingScore,
  });

  factory ProfessionalCatalogItem.fromJson(Map<String, dynamic> j) => ProfessionalCatalogItem(
        userId: j['userId'] as String,
        role: j['role'] as String,
        name: j['name'] as String,
        city: j['city'] as String? ?? '',
        state: j['state'] as String? ?? '',
        description: j['description'] as String? ?? '',
        publicEmail: j['publicEmail'] as String? ?? '',
        publicWhatsapp: j['publicWhatsapp'] as String? ?? '',
        publicWhatsappForLink: j['publicWhatsappForLink'] as String?,
        avatarUrl: j['avatarUrl'] as String?,
        averageRating: (j['averageRating'] as num?)?.toDouble(),
        reviewCount: j['reviewCount'] as int? ?? 0,
        rankingScore: (j['rankingScore'] as num?)?.toDouble(),
      );

  final String userId, role, name, city, state, description, publicEmail, publicWhatsapp;
  final String? publicWhatsappForLink, avatarUrl;
  final double? averageRating, rankingScore;
  final int reviewCount;

  String? get emailUrl => publicEmail.isEmpty ? null : 'mailto:$publicEmail';
  String? get whatsappUrl =>
      (publicWhatsappForLink ?? '').isEmpty ? null : 'https://wa.me/$publicWhatsappForLink';
  String? get location => city.isEmpty ? null : '$city/$state';
}

class ProfessionalCatalogPage {
  const ProfessionalCatalogPage(this.items, this.page, this.pageSize, this.total);

  factory ProfessionalCatalogPage.fromJson(Map<String, dynamic> j) => ProfessionalCatalogPage(
        [for (final i in j['items'] as List) ProfessionalCatalogItem.fromJson(i as Map<String, dynamic>)],
        j['page'] as int,
        j['pageSize'] as int,
        j['total'] as int,
      );

  final List<ProfessionalCatalogItem> items;
  final int page, pageSize, total;
}

class ProfessionalReview {
  const ProfessionalReview({
    required this.id,
    required this.professionalId,
    required this.version,
    required this.rating,
    this.comment,
    required this.isCommentHidden,
    required this.reviewerName,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProfessionalReview.fromJson(Map<String, dynamic> j) => ProfessionalReview(
        id: j['id'] as String,
        professionalId: j['professionalId'] as String,
        version: j['version'] as int,
        rating: j['rating'] as int,
        comment: j['comment'] as String?,
        isCommentHidden: j['isCommentHidden'] as bool? ?? false,
        reviewerName: j['reviewerName'] as String,
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
      );

  final String id, professionalId, reviewerName;
  final int version, rating;
  final String? comment;
  final bool isCommentHidden;
  final DateTime createdAt, updatedAt;
}

class PublicProfessionalReview {
  const PublicProfessionalReview(this.id, this.rating, this.comment, this.reviewerName, this.createdAt, this.updatedAt);

  factory PublicProfessionalReview.fromJson(Map<String, dynamic> j) => PublicProfessionalReview(
        j['id'] as String,
        j['rating'] as int,
        j['comment'] as String?,
        j['reviewerName'] as String,
        parseInstant(j['createdAt']),
        parseInstant(j['updatedAt']),
      );

  final String id, reviewerName;
  final int rating;
  final String? comment;
  final DateTime createdAt, updatedAt;
}

class ProfessionalReviewPage {
  const ProfessionalReviewPage(this.items, this.page, this.pageSize, this.total);

  factory ProfessionalReviewPage.fromJson(Map<String, dynamic> j) => ProfessionalReviewPage(
        [for (final i in j['items'] as List) PublicProfessionalReview.fromJson(i as Map<String, dynamic>)],
        j['page'] as int,
        j['pageSize'] as int,
        j['total'] as int,
      );

  final List<PublicProfessionalReview> items;
  final int page, pageSize, total;
}

class MyProfessionalReviewState {
  const MyProfessionalReviewState(this.review, this.canCreate, this.canEdit, this.canDelete);

  factory MyProfessionalReviewState.fromJson(Map<String, dynamic> j) => MyProfessionalReviewState(
        j['review'] == null ? null : ProfessionalReview.fromJson(j['review'] as Map<String, dynamic>),
        j['canCreate'] as bool? ?? false,
        j['canEdit'] as bool? ?? false,
        j['canDelete'] as bool? ?? false,
      );

  final ProfessionalReview? review;
  final bool canCreate, canEdit, canDelete;
}

/// Query do `ProfessionalsApi.SearchAsync`: profissão e página sempre; o resto só se
/// preenchido, aparado.
String catalogQuery({
  String? name,
  String? city,
  String? state,
  required int page,
  String role = 'personal',
  int? minimumRating,
}) {
  final p = <String>['role=${Uri.encodeComponent(role)}', 'page=${page < 1 ? 1 : page}'];
  void add(String key, String? v) {
    if (v != null && v.trim().isNotEmpty) p.add('$key=${Uri.encodeComponent(v.trim())}');
  }

  add('name', name);
  add('city', city);
  add('state', state);
  if (minimumRating != null) p.add('minimumRating=$minimumRating');
  return 'api/professionals?${p.join('&')}';
}

/// `ProfessionalsApi` (catálogo) + `ProfessionalReviewsApi` (lado do cliente). O perfil
/// profissional (`api/professionals/me`) é da tela de Perfil; a moderação (admin) fica no fim.
class ProfessionalsApi {
  const ProfessionalsApi(this._api);
  final ApiClient _api;

  Future<ApiResult<ProfessionalCatalogPage>> search({
    String? name,
    String? city,
    String? state,
    required int page,
    String role = 'personal',
    int? minimumRating,
  }) =>
      _api.call('GET',
          catalogQuery(name: name, city: city, state: state, page: page, role: role, minimumRating: minimumRating),
          parse: (d) => ProfessionalCatalogPage.fromJson(d as Map<String, dynamic>),
          fallbackError: 'Não foi possível carregar o catálogo de profissionais.');

  Future<ApiResult<ProfessionalReviewPage>> listReviews(String professionalId, int page) => _api.call(
      'GET', 'api/professional-reviews/professionals/$professionalId?page=${page < 1 ? 1 : page}',
      parse: (d) => ProfessionalReviewPage.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível carregar as avaliações.');

  Future<ApiResult<MyProfessionalReviewState>> getMyReview(String professionalId) => _api.call(
      'GET', 'api/professional-reviews/professionals/$professionalId/mine',
      parse: (d) => MyProfessionalReviewState.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível consultar sua avaliação.');

  Future<ApiResult<ProfessionalReview>> createReview(String professionalId, int rating, String? comment) => _api.call(
      'POST', 'api/professional-reviews/professionals/$professionalId',
      body: {'rating': rating, 'comment': comment},
      parse: (d) => ProfessionalReview.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível publicar sua avaliação.');

  Future<ApiResult<ProfessionalReview>> updateReview(String id, int expectedVersion, int rating, String? comment) =>
      _api.call('PUT', 'api/professional-reviews/$id',
          body: {'expectedVersion': expectedVersion, 'rating': rating, 'comment': comment},
          parse: (d) => ProfessionalReview.fromJson(d as Map<String, dynamic>),
          fallbackError: 'Não foi possível atualizar sua avaliação.');

  Future<ApiResult<bool>> deleteReview(String id) => _api.callNoContent('DELETE', 'api/professional-reviews/$id',
      fallbackError: 'Não foi possível excluir sua avaliação.');

  // ── Moderação (admin) ──

  Future<ApiResult<ProfessionalReviewModerationPage>> listForModeration(int page) => _api.call(
      'GET', 'api/professional-reviews/admin?page=${page < 1 ? 1 : page}',
      parse: (d) => ProfessionalReviewModerationPage.fromJson(d as Map<String, dynamic>),
      fallbackError: 'Não foi possível carregar a fila de moderação.');

  Future<ApiResult<bool>> hideComment(String id, int expectedVersion) => _api.callNoContent(
      'POST', 'api/professional-reviews/$id/hide-comment',
      body: {'expectedVersion': expectedVersion}, fallbackError: 'Não foi possível ocultar o comentário.');
}

/// `ProfessionalReviewModerationItem`: comentário na fila do admin.
class ProfessionalReviewModerationItem {
  ProfessionalReviewModerationItem.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        professionalName = j['professionalName'] as String? ?? '',
        reviewerName = j['reviewerName'] as String? ?? '',
        rating = (j['rating'] as num).toInt(),
        comment = j['comment'] as String? ?? '',
        version = (j['version'] as num).toInt(),
        createdAt = parseInstant(j['createdAt']);

  final String id, professionalName, reviewerName, comment;
  final int rating, version;
  final DateTime createdAt;
}

class ProfessionalReviewModerationPage {
  ProfessionalReviewModerationPage.fromJson(Map<String, dynamic> j)
      : items = [
          for (final i in (j['items'] as List? ?? const []))
            ProfessionalReviewModerationItem.fromJson(i as Map<String, dynamic>)
        ],
        page = (j['page'] as num?)?.toInt() ?? 1,
        pageSize = (j['pageSize'] as num?)?.toInt() ?? 20,
        total = (j['total'] as num?)?.toInt() ?? 0;

  final List<ProfessionalReviewModerationItem> items;
  final int page, pageSize, total;
}
