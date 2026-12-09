import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `AdminUser`: conta vista pelo admin.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.username,
    required this.role,
    required this.emailVerified,
    required this.isActive,
    required this.createdAt,
  });

  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(
        id: j['id'] as String,
        email: j['email'] as String? ?? '',
        username: j['username'] as String? ?? '',
        role: j['role'] as String? ?? '',
        emailVerified: j['emailVerified'] as bool? ?? false,
        isActive: j['isActive'] as bool? ?? false,
        createdAt: parseInstant(j['createdAt']),
      );

  final String id, email, username, role;
  final bool emailVerified, isActive;
  final DateTime createdAt;
}

/// `AdminUserFilter`: busca, papéis e os três filtros sim/não (`null` = tanto faz).
class AdminUserFilter {
  const AdminUserFilter({this.search, this.roles = const [], this.active, this.verified, this.access});

  final String? search;
  final List<String> roles;
  final bool? active, verified, access;
}

class AdminUserPage {
  const AdminUserPage(this.items, this.page, this.pageSize, this.total);

  factory AdminUserPage.fromJson(Map<String, dynamic> j) => AdminUserPage(
        [for (final u in (j['items'] as List? ?? const [])) AdminUser.fromJson(u as Map<String, dynamic>)],
        (j['page'] as num?)?.toInt() ?? 1,
        (j['pageSize'] as num?)?.toInt() ?? 50,
        (j['total'] as num?)?.toInt() ?? 0,
      );

  final List<AdminUser> items;
  final int page, pageSize, total;
}

/// `RetroactiveProfessional`: personal ou nutricionista com vínculo ativo com o aluno.
class RetroactiveProfessional {
  const RetroactiveProfessional(this.id, this.name, this.role);
  final String id, name, role;
}

/// `RetroactiveContext`: só os profissionais (os dados do aluno a autoavaliação busca sozinha).
class RetroactiveContext {
  const RetroactiveContext(this.professionals);

  factory RetroactiveContext.fromJson(Map<String, dynamic> j) => RetroactiveContext([
        for (final p in (j['professionals'] as List? ?? const []))
          RetroactiveProfessional(
              (p as Map<String, dynamic>)['id'] as String, p['name'] as String? ?? '', p['role'] as String? ?? ''),
      ]);

  final List<RetroactiveProfessional> professionals;
}

/// `RetroactiveDraft`: rascunho aberto em nome do autor (aluno ou profissional).
class RetroactiveDraft {
  const RetroactiveDraft(this.id, this.origem, this.authorRole);

  factory RetroactiveDraft.fromJson(Map<String, dynamic> j) =>
      RetroactiveDraft(j['id'] as String, j['origem'] as String? ?? '', j['authorRole'] as String? ?? '');

  final String id, origem, authorRole;
}

/// Query do `ListUsersAsync`: um `role=` por papel, sim/não como `true`/`false`.
String adminUsersQuery(AdminUserFilter f, int page, int pageSize) {
  final q = <String>['page=$page', 'pageSize=$pageSize'];
  final search = f.search?.trim() ?? '';
  if (search.isNotEmpty) q.add('search=${Uri.encodeComponent(search)}');
  for (final r in f.roles) {
    q.add('role=${Uri.encodeComponent(r)}');
  }
  if (f.active case final v?) q.add('active=$v');
  if (f.verified case final v?) q.add('verified=$v');
  if (f.access case final v?) q.add('access=$v');
  return 'api/admin/users?${q.join('&')}';
}

/// `AdminApi.cs` (parte de contas e avaliação retroativa; academias seguem adiadas).
class AdminUsersApi {
  const AdminUsersApi(this._api);
  final ApiClient _api;

  static AdminUser _user(dynamic d) => AdminUser.fromJson(d as Map<String, dynamic>);

  Future<ApiResult<AdminUserPage>> list(AdminUserFilter filter, {int page = 1, int pageSize = 50}) =>
      _api.call('GET', adminUsersQuery(filter, page, pageSize),
          parse: (d) => AdminUserPage.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<AdminUser>> get(String id) => _api.call('GET', 'api/admin/users/$id', parse: _user);

  Future<ApiResult<AdminUser>> create(String email, String username, String password, String role) => _api.call(
      'POST', 'api/admin/users',
      body: {'email': email, 'username': username, 'password': password, 'role': role}, parse: _user);

  Future<ApiResult<AdminUser>> update(String id, String email, String username, String role, bool isActive) =>
      _api.call('PUT', 'api/admin/users/$id',
          body: {'email': email, 'username': username, 'role': role, 'isActive': isActive}, parse: _user);

  Future<ApiResult<bool>> resetPassword(String id, String newPassword) =>
      _api.callNoContent('POST', 'api/admin/users/$id/reset-password', body: {'newPassword': newPassword});

  Future<ApiResult<bool>> delete(String id) => _api.callNoContent('DELETE', 'api/admin/users/$id');

  Future<ApiResult<RetroactiveContext>> retroactiveContext(String userId) => _api.call(
      'GET', 'api/admin/users/$userId/avaliacao-retroativa',
      parse: (d) => RetroactiveContext.fromJson(d as Map<String, dynamic>));

  /// [assessedAt] já com o fuso: meio-dia de Brasília, para a data não virar de dia.
  Future<ApiResult<RetroactiveDraft>> startRetroactive(String studentId, String? professionalId, String assessedAt) =>
      _api.call('POST', 'api/admin/avaliacoes/retroativas',
          body: {'studentId': studentId, 'professionalId': professionalId, 'assessedAt': assessedAt},
          parse: (d) => RetroactiveDraft.fromJson(d as Map<String, dynamic>));
}
