import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../assessment/assessment_models.dart';
import '../auth/auth_api.dart' show readError;
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `AssessmentActing.cs`: avaliação física retroativa (admin). Enquanto o admin preenche, as
/// chamadas de avaliação levam o id dela no cabeçalho `X-Clutch-Retroativa` e a API age em nome
/// do autor. Único no app, como o singleton do APP.
class AssessmentActingContext {
  AssessmentActingContext._();
  static final instance = AssessmentActingContext._();

  static const header = 'X-Clutch-Retroativa';

  String? retroactiveId;

  Map<String, String>? get headers => retroactiveId == null ? null : {header: retroactiveId!};
}

/// `AssessmentApi.cs`: avaliação física, presencial por seções e autoavaliação.
class AssessmentApi {
  AssessmentApi(this._api, [AssessmentActingContext? acting]) : _acting = acting ?? AssessmentActingContext.instance;
  final ApiClient _api;
  final AssessmentActingContext _acting;

  static Avaliacao _avaliacao(dynamic d) => Avaliacao.fromJson(d as Json);

  Future<ApiResult<T>> _call<T>(String method, String path, T Function(dynamic) parse,
          {Object? body, bool allowNull = false}) =>
      _api.call(method, path, body: body, parse: parse, allowNull: allowNull, headers: _acting.headers);

  /// O `DeleteAsync` do APP: erro da API como veio; falha de rede vira [error].
  Future<ApiResult<bool>> _delete(String path, String error) async {
    try {
      final r = await _api.send(
          () => http.Request('DELETE', _api.baseUrl.resolve(path))..headers.addAll(_acting.headers ?? const {}));
      return r.statusCode >= 200 && r.statusCode < 300
          ? const ApiResult.ok(true)
          : ApiResult.fail(readError(r) ?? ApiClient.defaultError);
    } catch (_) {
      return ApiResult.fail(error);
    }
  }

  Future<ApiResult<List<AvaliacaoSummary>>> list([String? studentId]) => _call('GET',
      studentId == null ? 'api/avaliacoes' : 'api/avaliacoes?studentId=$studentId',
      (d) => jsonList(d, AvaliacaoSummary.fromJson));

  Future<ApiResult<Avaliacao>> get(String id) => _call('GET', 'api/avaliacoes/$id', _avaliacao);

  /// Última avaliação do aluno (valor nulo quando ainda não há nenhuma).
  Future<ApiResult<Avaliacao?>> getLatest(String studentId) =>
      _call('GET', 'api/avaliacoes/latest?studentId=$studentId', _avaliacao, allowNull: true);

  Future<ApiResult<Avaliacao>> create(CreateAvaliacaoRequest request) =>
      _call('POST', 'api/avaliacoes', _avaliacao, body: request.toJson());

  Future<ApiResult<Avaliacao>> update(String id, UpdateAvaliacaoRequest request) =>
      _call('PUT', 'api/avaliacoes/$id', _avaliacao, body: request.toJson());

  /// Baixa o laudo em PDF. Sem corpo: as fotos do laudo são as guardadas na avaliação, então
  /// o laudo de uma avaliação antiga sai igual ao original.
  Future<ApiResult<Uint8List>> downloadPdf(String id) async {
    try {
      final r = await _api.send(() {
        final request = http.Request('POST', _api.baseUrl.resolve('api/avaliacoes/$id/pdf'));
        request.headers.addAll(_acting.headers ?? const {});
        return request;
      });
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? ApiClient.defaultError);
      return ApiResult.ok(r.bodyBytes);
    } catch (_) {
      return const ApiResult.fail('Não foi possível gerar o PDF.');
    }
  }

  /// Anexa uma foto (multipart: "file", "grupo" e "legenda").
  Future<ApiResult<AvaliacaoFoto>> addFoto(
    String avaliacaoId,
    Uint8List content,
    String contentType,
    String fileName,
    String grupo,
    String? legenda,
  ) async {
    const error = 'Não foi possível enviar a foto.';
    try {
      final r = await _api.send(() {
        final request = http.MultipartRequest('POST', _api.baseUrl.resolve('api/avaliacoes/$avaliacaoId/fotos'))
          ..headers.addAll(_acting.headers ?? const {})
          ..fields['grupo'] = grupo;
        if (legenda != null && legenda.trim().isNotEmpty) request.fields['legenda'] = legenda;
        MediaType? type;
        try {
          type = MediaType.parse(contentType);
        } catch (_) {}
        request.files.add(http.MultipartFile.fromBytes('file', content, filename: fileName, contentType: type));
        return request;
      });
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? error);
      try {
        final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['data'];
        if (data != null) return ApiResult.ok(AvaliacaoFoto.fromJson(data as Json));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail(error);
    }
  }

  Future<ApiResult<bool>> removeFoto(String avaliacaoId, String fotoId) =>
      _delete('api/avaliacoes/$avaliacaoId/fotos/$fotoId', 'Não foi possível remover a foto.');

  /// Apaga a avaliação (a API só deixa quem a criou).
  Future<ApiResult<bool>> delete(String id) => _delete('api/avaliacoes/$id', 'Não foi possível apagar a avaliação.');

  /// Comenta uma avaliação (o outro lado é avisado no sino).
  Future<ApiResult<AvaliacaoComentario>> addComentario(String avaliacaoId, String text) => _call(
      'POST', 'api/avaliacoes/$avaliacaoId/comentarios', (d) => AvaliacaoComentario.fromJson(d as Json),
      body: {'text': text});

  // --- Presencial por seções (PROMPT 8) ---

  /// A presencial em andamento do profissional para o aluno (valor nulo quando não há).
  Future<ApiResult<Avaliacao?>> getPresencialDraft(String studentId) =>
      _call('GET', 'api/avaliacoes/presencial?studentId=$studentId', _avaliacao, allowNull: true);

  /// Abre ou retoma a presencial em andamento.
  Future<ApiResult<Avaliacao>> startPresencial(String studentId) =>
      _call('POST', 'api/avaliacoes/presencial', _avaliacao, body: {'ownerId': studentId});

  /// Números ao vivo, sem gravar (a API usa o mesmo cálculo da finalização).
  Future<ApiResult<PresencialPreview>> previewPresencial(PresencialPreviewRequest request) => _call(
      'POST', 'api/avaliacoes/presencial/calcular', (d) => PresencialPreview.fromJson(d as Json),
      body: request.toJson());

  // --- Autoavaliação (não finalizada = rascunho do próprio usuário) ---

  /// O rascunho aberto, sem criar (valor nulo quando não há).
  Future<ApiResult<Avaliacao?>> getSelfDraft() =>
      _call('GET', 'api/avaliacoes/autoavaliacao', _avaliacao, allowNull: true);

  /// Retoma o rascunho aberto ou cria um.
  Future<ApiResult<Avaliacao>> startSelfAssessment() => _call('POST', 'api/avaliacoes/autoavaliacao', _avaliacao);

  Future<ApiResult<Avaliacao>> saveDraft(String id, String draftData) =>
      _call('PUT', 'api/avaliacoes/$id/rascunho', _avaliacao, body: {'draftData': draftData});

  Future<ApiResult<bool>> discardDraft(String id) =>
      _delete('api/avaliacoes/$id/rascunho', 'Não foi possível descartar a autoavaliação.');
}
