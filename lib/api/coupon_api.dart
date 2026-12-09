import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../auth/auth_api.dart' show readError;
import 'api_client.dart';
import 'api_result.dart';
import 'schedule_api.dart' show offsetIso;

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

/// `Coupon`: a vitrine usa o básico; o cadastro do admin (F9) lê o resto.
class Coupon {
  const Coupon({
    required this.id,
    required this.storeName,
    required this.title,
    this.description,
    this.code,
    this.destinationUrl,
    this.imageUrl,
    this.storeId = '',
    this.validFrom,
    this.expiresAt,
    this.published = false,
    this.sortOrder = 0,
    this.rules,
    this.visible = false,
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
        storeId: j['storeId'] as String? ?? '',
        validFrom: _date(j['validFrom']),
        expiresAt: _date(j['expiresAt']),
        published: j['published'] as bool? ?? false,
        sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
        rules: j['rules'] as String?,
        visible: j['visible'] as bool? ?? false,
      );

  final String id, storeName, title, storeId;
  final String? description, code, destinationUrl, imageUrl, rules;

  /// Instantes da API. [expiresAt] é a meia-noite do dia seguinte ao último dia que vale.
  final DateTime? validFrom, expiresAt;
  final bool published;
  final int sortOrder;

  /// Se aparece na vitrine agora — publicação e vigência já resolvidas pela API.
  final bool visible;
}

/// `SaveCouponRequest`. Datas são o dia escolhido no formulário (hora local zerada).
class SaveCouponRequest {
  const SaveCouponRequest({
    required this.storeId,
    required this.title,
    this.description,
    this.code,
    this.destinationUrl,
    this.validFrom,
    this.expiresOn,
    this.rules,
    this.sortOrder = 0,
    this.published = true,
  });

  final String storeId, title;
  final String? description, code, destinationUrl, rules;
  final DateTime? validFrom;

  /// Último dia em que o cupom vale. Vai como o fim desse dia: quem digita 31/07 espera o
  /// cupom valer durante o dia 31, não sumir à meia-noite que o abre.
  final DateTime? expiresOn;
  final int sortOrder;
  final bool published;

  Map<String, Object?> toJson() => {
        'storeId': storeId,
        'title': title,
        'description': description,
        'code': code,
        'destinationUrl': destinationUrl,
        'validFrom': validFrom == null ? null : offsetIso(validFrom!),
        'expiresAt':
            expiresOn == null ? null : offsetIso(DateTime(expiresOn!.year, expiresOn!.month, expiresOn!.day + 1)),
        'rules': rules,
        'sortOrder': sortOrder,
        'published': published,
      };
}

/// `PartnerStore`: loja dona dos cupons. [logoUrl] é assinada e expira.
class PartnerStore {
  PartnerStore.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        active = j['active'] as bool? ?? false,
        logoUrl = j['logoUrl'] as String?,
        couponCount = (j['couponCount'] as num?)?.toInt() ?? 0;

  final String id, name;
  final bool active;
  final String? logoUrl;
  final int couponCount;
}

/// `Playlist`: só o endereço para abrir no Spotify.
class Playlist {
  const Playlist(this.url);
  final String url;
}

Map<String, dynamic> _m(dynamic d) => d as Map<String, dynamic>;
List<Coupon> _coupons(dynamic d) => [for (final i in d as List) Coupon.fromJson(_m(i))];
String _playlistId(dynamic d) => _m(d)['playlistId'] as String? ?? '';

/// `CouponApi`: vitrine e playlist do início, e o cadastro do admin (lojas, cupons, playlist).
class CouponApi {
  const CouponApi(this._api);
  final ApiClient _api;

  Future<ApiResult<List<Coupon>>> listShowcase() =>
      _api.call('GET', 'api/coupons', parse: _coupons, fallbackError: 'Não foi possível carregar os cupons.');

  /// `null` = nenhuma playlist em destaque.
  Future<ApiResult<Playlist?>> getFeaturedPlaylist() => _api.call('GET', 'api/playlist',
      parse: (d) => Playlist(_m(d)['url'] as String),
      fallbackError: 'Não foi possível carregar a playlist.',
      allowNull: true);

  // ── Admin: lojas ──

  Future<ApiResult<List<PartnerStore>>> listStores() => _api.call('GET', 'api/admin/stores',
      parse: (d) => [for (final i in d as List) PartnerStore.fromJson(_m(i))],
      fallbackError: 'Não foi possível carregar as lojas.');

  /// Cria ([id] nulo) ou atualiza.
  Future<ApiResult<PartnerStore>> saveStore(String? id, String name, bool active) => _api.call(
      id == null ? 'POST' : 'PUT', id == null ? 'api/admin/stores' : 'api/admin/stores/$id',
      body: {'name': name, 'active': active},
      parse: (d) => PartnerStore.fromJson(_m(d)),
      fallbackError: 'Não foi possível salvar a loja.');

  Future<ApiResult<bool>> deleteStore(String id) =>
      _api.callNoContent('DELETE', 'api/admin/stores/$id', fallbackError: 'Não foi possível remover a loja.');

  Future<ApiResult<PartnerStore>> setStoreLogo(String id, Uint8List bytes, String contentType, String fileName) =>
      _sendFile('api/admin/stores/$id/logo', bytes, contentType, fileName, (d) => PartnerStore.fromJson(_m(d)),
          'Não foi possível enviar o logo.');

  // ── Admin: cupons ──

  Future<ApiResult<List<Coupon>>> listAll() =>
      _api.call('GET', 'api/admin/coupons', parse: _coupons, fallbackError: 'Não foi possível carregar os cupons.');

  /// Cria ([id] nulo) ou atualiza.
  Future<ApiResult<Coupon>> save(String? id, SaveCouponRequest request) => _api.call(
      id == null ? 'POST' : 'PUT', id == null ? 'api/admin/coupons' : 'api/admin/coupons/$id',
      body: request.toJson(),
      parse: (d) => Coupon.fromJson(_m(d)),
      fallbackError: 'Não foi possível salvar o cupom.');

  Future<ApiResult<bool>> delete(String id) =>
      _api.callNoContent('DELETE', 'api/admin/coupons/$id', fallbackError: 'Não foi possível remover o cupom.');

  Future<ApiResult<Coupon>> setImage(String id, Uint8List bytes, String contentType, String fileName) =>
      _sendFile('api/admin/coupons/$id/image', bytes, contentType, fileName, (d) => Coupon.fromJson(_m(d)),
          'Não foi possível enviar a imagem.');

  // ── Admin: playlist ── (`FeaturedPlaylistSettings.PlaylistId`; vazio = sem playlist)

  Future<ApiResult<String>> getPlaylistId() => _api.call('GET', 'api/admin/playlist',
      parse: _playlistId, fallbackError: 'Não foi possível carregar a configuração.');

  /// Aceita link, ID ou `spotify:playlist:`; devolve o ID já recortado pela API.
  Future<ApiResult<String>> setPlaylist(String? idOrUrl) => _api.call('PUT', 'api/admin/playlist',
      body: {'playlistId': idOrUrl}, parse: _playlistId, fallbackError: 'Não foi possível salvar a playlist.');

  /// Multipart com o campo "file" (o `IFormFile` do controller); a API valida e recodifica.
  Future<ApiResult<T>> _sendFile<T>(String path, Uint8List bytes, String contentType, String fileName,
      T Function(dynamic) parse, String fallbackError) async {
    try {
      final r = await _api.send(() => http.MultipartRequest('POST', _api.baseUrl.resolve(path))
        ..files.add(http.MultipartFile.fromBytes('file', bytes,
            filename: fileName, contentType: MediaType.parse(contentType))));
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? fallbackError);
      try {
        final data = _m(jsonDecode(utf8.decode(r.bodyBytes)))['data'];
        if (data != null) return ApiResult.ok(parse(data));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail('Não foi possível conectar ao servidor.');
    }
  }
}
