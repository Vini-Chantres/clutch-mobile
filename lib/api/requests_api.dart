import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `RequestReason`: os valores são os da API (Outro é o 0, o padrão das antigas).
enum RequestReason {
  other(0, 'Other'),
  workout(1, 'Workout'),
  diet(2, 'Diet'),
  billing(3, 'Billing'),
  assessment(4, 'Assessment'),
  scheduling(5, 'Scheduling');

  const RequestReason(this.value, this.apiName);
  final int value;
  final String apiName;

  /// O `System.Text.Json` do APP manda o número; aceita o nome também (Postel).
  static RequestReason parse(Object? v) => RequestReason.values.firstWhere(
        (r) => r.value == v || (v is String && r.apiName.toLowerCase() == v.toLowerCase()),
        orElse: () => RequestReason.other,
      );

  /// `RequestReasons.All`: na ordem do menu, "Outro motivo" por último.
  static const all = [
    (workout, 'Treino'),
    (diet, 'Dieta'),
    (billing, 'Mensalidade'),
    (assessment, 'Avaliação'),
    (scheduling, 'Agendamento'),
    (other, 'Outro motivo'),
  ];

  String get label => all.firstWhere((x) => x.$1 == this).$2;
}

class StudentRequestMessage {
  StudentRequestMessage.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        authorUserId = j['authorUserId'] as String,
        authorName = j['authorName'] as String? ?? '',
        authorRole = j['authorRole'] as String? ?? '',
        mine = j['mine'] as bool? ?? false,
        body = j['body'] as String? ?? '',
        createdAt = parseInstant(j['createdAt']);

  final String id, authorUserId, authorName, authorRole, body;
  final bool mine;
  final DateTime createdAt;
}

class StudentRequest {
  StudentRequest.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        studentId = j['studentId'] as String,
        studentName = j['studentName'] as String? ?? '',
        trainerName = j['trainerName'] as String?,
        nutritionistName = j['nutritionistName'] as String?,
        gymName = j['gymName'] as String?,
        status = j['status'] as String,
        awaitingMyAction = j['awaitingMyAction'] as bool? ?? false,
        canReply = j['canReply'] as bool? ?? false,
        createdAt = parseInstant(j['createdAt']),
        finishedByName = j['finishedByName'] as String?,
        messages = [for (final m in (j['messages'] as List? ?? const [])) StudentRequestMessage.fromJson(m as Map<String, dynamic>)],
        reason = RequestReason.parse(j['reason']),
        subjectId = j['subjectId'] as String?,
        subjectLabel = j['subjectLabel'] as String?;

  final String id, studentId, studentName, status;
  final String? trainerName, nutritionistName, gymName, finishedByName, subjectId, subjectLabel;

  /// Aberta e a última palavra não é minha — vale para os três papéis.
  final bool awaitingMyAction, canReply;
  final DateTime createdAt;
  final List<StudentRequestMessage> messages;
  final RequestReason reason;
}

/// `RequestsApi`: solicitações do aluno ao personal/nutricionista.
class RequestsApi {
  RequestsApi(this._api);
  final ApiClient _api;

  static StudentRequest _one(dynamic d) => StudentRequest.fromJson(d as Map<String, dynamic>);

  Future<ApiResult<List<StudentRequest>>> list() => _api.call('GET', 'api/solicitacoes',
      parse: (d) => [for (final r in (d as List? ?? const [])) _one(r)]);

  /// Quantas esperam uma palavra do usuário autenticado.
  Future<ApiResult<int>> countPending() => _api.call('GET', 'api/solicitacoes/pendentes', parse: (d) => d as int);

  Future<ApiResult<StudentRequest>> open(String message, {String? recipientUserId, RequestReason? reason}) =>
      _api.call('POST', 'api/solicitacoes',
          body: {'message': message, 'recipientUserId': recipientUserId, 'reason': reason?.value}, parse: _one);

  /// Acrescenta uma fala. Aluno, personal e gestor usam o mesmo endpoint.
  Future<ApiResult<StudentRequest>> reply(String id, String message) =>
      _api.call('POST', 'api/solicitacoes/$id/responder', body: {'message': message}, parse: _one);

  Future<ApiResult<StudentRequest>> finish(String id) =>
      _api.call('POST', 'api/solicitacoes/$id/finalizar', parse: _one);
}
