import '../app/format.dart';
import '../auth/models.dart';
import 'api_client.dart';
import 'api_result.dart';
import 'dashboard_api.dart' show StudentActivity;

typedef LinksJson = Map<String, dynamic>;

/// `InvitationDispatch`.
class InvitationDispatch {
  InvitationDispatch.fromJson(LinksJson j)
      : registrationRequired = j['registrationRequired'] as bool? ?? false,
        message = j['message'] as String? ?? '',
        whatsappUrl = j['whatsappUrl'] as String?,
        registrationUrl = j['registrationUrl'] as String?;

  final bool registrationRequired;
  final String message;
  final String? whatsappUrl, registrationUrl;
}

/// Os três vínculos (`TrainerStudentLink`, `PersonalNutritionistLink`, `NutritionistPatientLink`)
/// têm a mesma forma; cada um preenche só os nomes do seu par.
class CareLink {
  CareLink.fromJson(LinksJson j)
      : id = j['id'] as String,
        status = j['status'] as String,
        awaitingMyResponse = j['awaitingMyResponse'] as bool? ?? false,
        trainerName = j['trainerName'] as String? ?? '',
        personalName = j['personalName'] as String? ?? '',
        nutritionistName = j['nutritionistName'] as String? ?? '',
        patientName = j['patientName'] as String? ?? '',
        patientId = j['patientId'] as String?,
        studentId = j['studentId'] as String?,
        studentName = j['studentName'] as String? ?? '',
        nutritionistId = j['nutritionistId'] as String?,
        trainerId = j['trainerId'] as String?,
        createdAt = parseInstantOrNull(j['createdAt']);

  final String id, status, trainerName, personalName, nutritionistName, patientName, studentName;
  final bool awaitingMyResponse;
  final DateTime? createdAt;

  /// Do outro lado de cada tipo de vínculo (aluno do personal, nutricionista do personal).
  final String? patientId, studentId, nutritionistId, trainerId;
}

/// `MyTrainer` / `MyProfessional`: o cartão do profissional vinculado.
class MyProfessional {
  MyProfessional.fromJson(LinksJson j)
      : id = (j['professionalId'] ?? j['trainerId']) as String,
        name = j['name'] as String,
        email = j['email'] as String,
        whatsapp = j['whatsapp'] as String?,
        whatsappForLink = j['whatsappForLink'] as String?,
        avatarUrl = j['avatarUrl'] as String?,
        linkedSince = parseInstant(j['linkedSince']);

  final String id, name, email;
  final String? whatsapp, whatsappForLink, avatarUrl;
  final DateTime linkedSince;

  /// `wa.me` abre o WhatsApp nativo ou o Web.
  String? get whatsappUrl => whatsappForLink == null ? null : 'https://wa.me/$whatsappForLink';
}

class PatientRosterItem {
  PatientRosterItem.fromJson(LinksJson j)
      : patientId = j['patientId'] as String,
        name = j['name'] as String,
        patientRole = j['patientRole'] as String,
        avatarUrl = j['avatarUrl'] as String?;

  final String patientId, name, patientRole;
  final String? avatarUrl;
}

class AssistedRegistration {
  AssistedRegistration.fromJson(LinksJson j)
      : invitationId = j['invitationId'] as String,
        studentId = j['studentId'] as String?,
        name = j['name'] as String,
        email = j['email'] as String,
        status = j['status'] as String,
        createdAt = parseInstantOrNull(j['createdAt']),
        channel = j['channel'] as String? ?? 'email';

  final String invitationId, name, email, status, channel;
  final String? studentId;
  final DateTime? createdAt;
}

/// `ProfessionalCatalogItem` (só o que o catálogo das telas de vínculo mostra).
class CatalogProfessional {
  CatalogProfessional.fromJson(LinksJson j)
      : name = j['name'] as String,
        city = j['city'] as String? ?? '',
        state = j['state'] as String? ?? '',
        description = j['description'] as String? ?? '',
        publicEmail = j['publicEmail'] as String? ?? '',
        publicWhatsappForLink = j['publicWhatsappForLink'] as String?,
        avatarUrl = j['avatarUrl'] as String?;

  final String name, city, state, description, publicEmail;
  final String? publicWhatsappForLink, avatarUrl;

  String? get emailUrl => publicEmail.isEmpty ? null : 'mailto:$publicEmail';
  String? get whatsappUrl =>
      (publicWhatsappForLink ?? '').isEmpty ? null : 'https://wa.me/$publicWhatsappForLink';
  String? get location => city.isEmpty ? null : '$city/$state';
}

class CatalogPage<T> {
  CatalogPage(this.items, this.page, this.pageSize, this.total);
  final List<T> items;
  final int page, pageSize, total;

  int get totalPages => total == 0 ? 1 : (total / pageSize).ceil();
}

/// `LinksApi` + `CareLinksApi` (só o que as telas de vínculo usam) e a busca do catálogo.
class LinksApi {
  const LinksApi(this._api);
  final ApiClient _api;

  List<T> Function(dynamic) _list<T>(T Function(LinksJson) f) => (d) => [for (final i in d as List) f(i as LinksJson)];

  Future<ApiResult<T>> _get<T>(String path, T Function(dynamic) parse) => _api.call('GET', path, parse: parse);
  Future<ApiResult<T>> _post<T>(String path, T Function(dynamic) parse, [Object? body]) =>
      _api.call('POST', path, body: body, parse: parse);
  Future<ApiResult<CareLink>> _act(String path) => _post(path, (d) => CareLink.fromJson(d as LinksJson));
  Future<ApiResult<InvitationDispatch>> _invite(String path, String email) =>
      _post(path, (d) => InvitationDispatch.fromJson(d as LinksJson), {'targetEmail': email});

  // Aluno ↔ personal
  Future<ApiResult<List<CareLink>>> listTrainerStudent() =>
      _get('api/trainer-student-links', _list(CareLink.fromJson));
  Future<ApiResult<MyProfessional>> myTrainer() =>
      _get('api/trainer-student-links/meu-personal', (d) => MyProfessional.fromJson(d as LinksJson));
  Future<ApiResult<InvitationDispatch>> inviteTrainerStudent(String email, {String? targetName, String? atendimento}) =>
      _post('api/trainer-student-links', (d) => InvitationDispatch.fromJson(d as LinksJson),
          {'targetEmail': email, 'targetName': ?targetName, 'atendimento': ?atendimento});

  /// `SetAtendimentoAsync`: presencial/online/híbrido (nulo limpa) para um ou vários alunos;
  /// devolve quantos mudaram.
  Future<ApiResult<int>> setAtendimento(List<String> studentIds, String? atendimento) => _api.call(
      'PUT', 'api/trainer/students/atendimento',
      body: {'studentIds': studentIds, 'atendimento': atendimento}, parse: (d) => (d as LinksJson)['updated'] as int);

  /// `ListStudentActivitiesAsync`: treinos concluídos dos alunos nos últimos 30 dias.
  Future<ApiResult<List<StudentActivity>>> listStudentActivities({String? studentId}) => _get(
      studentId == null ? 'api/trainer/activities' : 'api/trainer/activities?studentId=$studentId',
      _list(StudentActivity.fromJson));

  /// `SendStudentMessageAsync`: sino e e-mail para vários alunos; devolve quantos receberam.
  Future<ApiResult<int>> sendStudentMessage(List<String> studentIds, String text) => _post(
      'api/trainer/students/messages', (d) => (d as LinksJson)['sent'] as int, {'studentIds': studentIds, 'text': text});
  Future<ApiResult<CareLink>> trainerStudent(String id, String action) => _act('api/trainer-student-links/$id/$action');

  // Personal ↔ nutricionista
  Future<ApiResult<List<CareLink>>> listPersonalNutritionist() =>
      _get('api/personal-nutritionist-links', _list(CareLink.fromJson));
  Future<ApiResult<CareLink>> invitePersonalNutritionist(String email) =>
      _post('api/personal-nutritionist-links', (d) => CareLink.fromJson(d as LinksJson), {'targetEmail': email});
  Future<ApiResult<CareLink>> personalNutritionist(String id, String action) =>
      _act('api/personal-nutritionist-links/$id/$action');
  Future<ApiResult<MyProfessional>> myPersonal() =>
      _get('api/personal-nutritionist-links/meu-personal', (d) => MyProfessional.fromJson(d as LinksJson));

  // Nutricionista ↔ paciente
  Future<ApiResult<List<CareLink>>> listNutritionistPatient() =>
      _get('api/nutritionist-patient-links', _list(CareLink.fromJson));
  Future<ApiResult<InvitationDispatch>> inviteNutritionistPatient(String email) =>
      _invite('api/nutritionist-patient-links', email);
  Future<ApiResult<CareLink>> nutritionistPatient(String id, String action) =>
      _act('api/nutritionist-patient-links/$id/$action');
  Future<ApiResult<MyProfessional>> myNutritionist() =>
      _get('api/nutritionist-patient-links/meu-nutricionista', (d) => MyProfessional.fromJson(d as LinksJson));
  Future<ApiResult<List<PatientRosterItem>>> listPatients() =>
      _get('api/nutritionist-patient-links/patients', _list(PatientRosterItem.fromJson));

  // Cadastro assistido e convite público
  Future<ApiResult<String>> registerStudent({
    required String email,
    required String username,
    required String password,
    required String passwordConfirmation,
    required String whatsapp,
    DateTime? dateOfBirth,
    String? biologicalSex,
    String? atendimento,
  }) =>
      _post('api/invitations/students', (d) => (d as LinksJson)['message'] as String, {
        'email': email,
        'username': username,
        'password': password,
        'passwordConfirmation': passwordConfirmation,
        'whatsapp': whatsapp,
        'dateOfBirth': dateOfBirth == null ? null : formatDateOnly(dateOfBirth),
        'biologicalSex': biologicalSex,
        'atendimento': atendimento,
      });
  Future<ApiResult<List<AssistedRegistration>>> listAssistedRegistrations() =>
      _get('api/invitations/students', _list(AssistedRegistration.fromJson));
  Future<ApiResult<bool>> cancelAssistedInvitation(String id) =>
      _api.callNoContent('POST', 'api/invitations/students/$id/cancel',
          fallbackError: 'Não foi possível cancelar o convite.');
  Future<ApiResult<String>> resendVerification(String email) =>
      _post('api/auth/resend-code', (d) => (d as LinksJson)['message'] as String, {'email': email});
  Future<ApiResult<InvitationDispatch>> createPublicInvitation() =>
      _post('api/invitations/public-link', (d) => InvitationDispatch.fromJson(d as LinksJson));

  /// `ProfessionalsApi.SearchAsync`. [role]: `personal` ou `nutritionist`.
  Future<ApiResult<CatalogPage<CatalogProfessional>>> searchProfessionals(
      {String? name, String? city, String? state, required int page, required String role}) {
    final q = ['role=${Uri.encodeQueryComponent(role)}', 'page=${page < 1 ? 1 : page}'];
    for (final (k, v) in [('name', name), ('city', city), ('state', state)]) {
      if (v != null && v.trim().isNotEmpty) q.add('$k=${Uri.encodeQueryComponent(v.trim())}');
    }
    return _api.call('GET', 'api/professionals?${q.join('&')}',
        parse: (d) {
          final j = d as LinksJson;
          return CatalogPage(_list(CatalogProfessional.fromJson)(j['items']), j['page'] as int, j['pageSize'] as int,
              j['total'] as int);
        },
        fallbackError: 'Não foi possível carregar o catálogo de profissionais.');
  }

  /// Menu do nutricionista (`NavMenu.razor`): "Meu personal" só aparece com vínculo
  /// personal↔nutricionista pendente ou aceito. Falha conta como "não mostra".
  Future<bool> nutritionistHasPersonal() async {
    final r = await listPersonalNutritionist();
    return r.isSuccess && r.value!.any((l) => l.status == 'pending' || l.status == 'accepted');
  }
}
