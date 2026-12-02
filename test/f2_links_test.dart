import 'package:clutch/app/format.dart';
import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/links_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/links/patients_page.dart';
import 'package:clutch/pages/links/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _base = Uri.parse('http://api.test/');

Future<LinksApi> _api(MockClient mock) async {
  SharedPreferences.setMockInitialValues({});
  final authApi = AuthApi(_base, mock);
  return LinksApi(ApiClient(
    baseUrl: _base,
    auth: AuthState(MemorySessionStore(), authApi),
    authApi: authApi,
    language: ExerciseLanguage(await SharedPreferences.getInstance()),
    billing: BillingGate(),
    client: mock,
  ));
}

void main() {
  test('máscara do WhatsApp igual ao ContactFormat', () {
    expect(formatWhatsapp(null), '—');
    expect(formatWhatsapp('5511988887777'), '(11) 98888-7777');
    expect(formatWhatsapp('1133334444'), '(11) 3333-4444');
    expect(formatWhatsapp('123'), '123');
  });

  test('Vínculos redireciona pelo papel', () {
    expect(MyLinksPage.targetFor(Roles.nutritionist), '/pacientes');
    expect(MyLinksPage.targetFor(Roles.personal), '/alunos');
    expect(MyLinksPage.targetFor(Roles.student), '/meu-personal');
  });

  test('rótulo do cadastro assistido', () {
    expect(AssistedRegistrationList.statusLabel('pending'), 'Aguardando validação');
    expect(AssistedRegistrationList.statusLabel('qualquer'), 'Validação expirada');
  });

  test('"Meu personal" do nutricionista só com vínculo pendente ou aceito', () async {
    Future<bool> withStatuses(List<String> statuses) async {
      final api = await _api(MockClient((r) async => http.Response(
          jsonEncode({
            'data': [
              for (final (i, s) in statuses.indexed) {'id': '$i', 'status': s, 'awaitingMyResponse': false}
            ]
          }),
          200)));
      return api.nutritionistHasPersonal();
    }

    expect(await withStatuses(['ended', 'rejected']), isFalse);
    expect(await withStatuses(['ended', 'pending']), isTrue);
    expect(await withStatuses(['accepted']), isTrue);
    final failing = await _api(MockClient((r) async => http.Response('', 500)));
    expect(await failing.nutritionistHasPersonal(), isFalse);
  });

  test('busca do catálogo monta a query como o ProfessionalsApi', () async {
    late Uri seen;
    final api = await _api(MockClient((r) async {
      seen = r.url;
      return http.Response(jsonEncode({'data': {'items': [], 'page': 1, 'pageSize': 12, 'total': 0}}), 200);
    }));
    final r = await api.searchProfessionals(name: ' Ana ', city: '', state: 'SP', page: 0, role: 'nutritionist');
    expect(r.isSuccess, isTrue);
    expect(seen.path, '/api/professionals');
    expect(seen.queryParameters, {'role': 'nutritionist', 'page': '1', 'name': 'Ana', 'state': 'SP'});
    expect(r.value!.totalPages, 1);
  });
}
