import 'api_client.dart';
import 'api_result.dart';

/// `Coupon` (parte da vitrine; o cadastro do admin entra na F9).
class Coupon {
  const Coupon({
    required this.id,
    required this.storeName,
    required this.title,
    this.description,
    this.code,
    this.destinationUrl,
    this.imageUrl,
  });

  factory Coupon.fromJson(Map<String, dynamic> j) => Coupon(
        id: j['id'] as String,
        storeName: j['storeName'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        code: j['code'] as String?,
        destinationUrl: j['destinationUrl'] as String?,
        // URL assinada e temporária: não persistir.
        imageUrl: j['imageUrl'] as String?,
      );

  final String id, storeName, title;
  final String? description, code, destinationUrl, imageUrl;
}

/// `Playlist`: só o endereço para abrir no Spotify.
class Playlist {
  const Playlist(this.url);
  final String url;
}

/// `CouponApi` (vitrine e playlist do início).
class CouponApi {
  const CouponApi(this._api);
  final ApiClient _api;

  Future<ApiResult<List<Coupon>>> listShowcase() => _api.call('GET', 'api/coupons',
      parse: (d) => [for (final i in d as List) Coupon.fromJson(i as Map<String, dynamic>)],
      fallbackError: 'Não foi possível carregar os cupons.');

  /// `null` = nenhuma playlist em destaque.
  Future<ApiResult<Playlist?>> getFeaturedPlaylist() => _api.call('GET', 'api/playlist',
      parse: (d) => Playlist((d as Map<String, dynamic>)['url'] as String),
      fallbackError: 'Não foi possível carregar a playlist.',
      allowNull: true);
}
