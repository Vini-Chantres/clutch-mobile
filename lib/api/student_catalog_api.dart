import '../training/training_models.dart';
import 'api_client.dart';
import 'api_result.dart';
import 'links_api.dart';

class StudentCatalogItem {
  const StudentCatalogItem(this.studentId, this.name, this.avatarUrl);
  factory StudentCatalogItem.fromJson(Json j) =>
      StudentCatalogItem(j['studentId'] as String, j['name'] as String, j['avatarUrl'] as String?);
  final String studentId, name;
  final String? avatarUrl;
}

class StudentCatalogPage {
  const StudentCatalogPage(this.items, this.page, this.pageSize, this.total);
  factory StudentCatalogPage.fromJson(Json j) => StudentCatalogPage(
      jsonList(j['items'], StudentCatalogItem.fromJson), j['page'] as int, j['pageSize'] as int, j['total'] as int);
  final List<StudentCatalogItem> items;
  final int page, pageSize, total;
}

/// `StudentCatalogApi.cs`. O convite para academia (`InviteToGymAsync`) ficou de fora: as
/// academias estão desligadas no APP (papel desativado no route_table).
class StudentCatalogApi {
  const StudentCatalogApi(this._api);
  final ApiClient _api;

  Future<ApiResult<StudentCatalogPage>> search({String? name, String? email, String? whatsapp, String? gymId, required int page}) {
    final query = <String>[
      for (final (k, v) in [('name', name), ('email', email), ('whatsapp', whatsapp)])
        if (v != null && v.trim().isNotEmpty) '$k=${Uri.encodeComponent(v.trim())}',
      if (gymId != null) 'gymId=$gymId',
      'page=$page',
    ];
    return _api.call('GET', 'api/students/search?${query.join('&')}', parse: (d) => StudentCatalogPage.fromJson(d as Json));
  }

  /// Convida o aluno para o personal logado. Devolve o vínculo (`TrainerStudentLink`).
  Future<ApiResult<CareLink>> inviteToPersonal(String studentId) => _api.call(
      'POST', 'api/trainer-student-links/students/$studentId', parse: (d) => CareLink.fromJson(d as Json));
}
