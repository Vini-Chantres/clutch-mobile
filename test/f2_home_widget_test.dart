import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/home/home_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/active_workout_state.dart';
import 'package:clutch/training/workout_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

/// API falsa com os painéis preenchidos; [role] decide qual vem no `/api/dashboard`.
MockClient _api(String role, {Map<String, dynamic>? endurance}) {
  final now = DateTime.now();
  String day(int offset) => DateTime(now.year, now.month, now.day + offset).toIso8601String().substring(0, 10);
  final instant = now.add(const Duration(hours: 1)).toUtc().toIso8601String();
  final past = now.subtract(const Duration(hours: 2)).toUtc().toIso8601String();
  return MockClient((req) async => switch (req.url.path) {
        '/api/dashboard' => _ok({
            'role': role,
            'nextEndurance': ?endurance,
            if (role == 'student')
              'student': {
                'week': [for (var i = 0; i < 7; i++) {'date': day(i - 3), 'trained': i.isEven}],
                'trainedThisWeek': 2,
                'next': {'routineId': 'r1', 'routineName': 'Treino A - Peito', 'planName': 'Plano', 'isFirstEver': false},
                'lastWorkoutAt': past,
                'workoutsPerWeek': 3,
                'weeksOnTarget': 2,
                'recentDays': [day(0), day(-8), day(-15)],
              },
            if (role == 'personal')
              'trainer': {
                'activeStudents': 4,
                'inAlert': 1,
                'sessionsThisWeek': 6,
                'alerts': [],
                'dailySessions': [for (var i = 0; i < 30; i++) {'date': day(i - 29), 'count': i % 4}],
                'recentActivity': [
                  {
                    'sessionId': 's', 'studentId': 'u1', 'studentName': 'Ana', 'routineName': 'Treino B', 'endedAt': past,
                    'exercises': 5, 'sets': 18, 'volume': 4210.5, 'perceivedEffort': 8, 'records': ['Supino 80 kg'],
                    'observation': 'Bom',
                  },
                ],
              },
            if (role == 'nutritionist')
              'nutritionist': {
                'patients': 7, 'loggedToday': 3, 'loggedYesterday': 4, 'withoutLog': 2, 'onTargetPercent': 60,
                'alerts': [{'patientId': 'p', 'name': 'Bia', 'kind': 'nolog', 'value': 4}],
                'dailyMeals': [for (var i = 0; i < 14; i++) {'date': day(i - 13), 'count': i}],
                'kcal': {'onTarget': 3, 'above': 1, 'below': 1, 'noLog': 2},
                'weights': [
                  {'patientId': 'p', 'name': 'Bia', 'deltaKg': -2.4},
                  {'patientId': 'q', 'name': 'Caio', 'deltaKg': 1.1},
                ],
              },
          }),
        '/api/achievements' => _ok([
            {
              'code': 'sessions-10', 'family': 'f', 'title': 'Dez', 'description': 'Dez treinos', 'current': 9,
              'target': 10, 'unit': 'treinos', 'unlocked': false, 'weightKg': 5,
            },
          ]),
        '/api/coupons' => _ok([
            {
              'id': 'c1', 'storeName': 'Loja Um', 'title': '10% off', 'description': 'Desc', 'code': 'CLUTCH10',
              'destinationUrl': 'https://loja.test', 'imageUrl': null,
            },
            {'id': 'c2', 'storeName': 'Loja Dois', 'title': 'Frete', 'imageUrl': null},
          ]),
        '/api/playlist' => _ok({'url': 'https://open.spotify.com/playlist/x'}),
        '/api/news/latest' => _ok([
            {'id': 'n1', 'title': 'Notícia', 'link': 'https://n.test', 'publishedAt': past, 'sourceName': 'Fonte'},
          ]),
        '/api/agenda' => _ok({
            'appointments': [
              {'studentName': 'Ana', 'status': 'confirmed', 'startsAt': instant, 'notes': null},
              {'studentName': 'Caio', 'status': 'proposed', 'startsAt': instant, 'notes': 'Avaliação'},
            ],
            'blocks': [],
          }),
        '/api/trainer/students' => _ok([
            {
              'studentId': 'u1', 'name': 'Ana', 'email': 'a',
              'weeks': [
                {'weekStart': day(-7), 'done': 1, 'target': 3, 'current': false},
                {'weekStart': day(0), 'done': 0, 'target': 3, 'current': true},
              ],
              'planId': 'p', 'planUpdatedAt': past, 'lastWorkoutAt': past,
              'lastAssessmentAt': DateTime(now.year, now.month, now.day - 85).toUtc().toIso8601String(),
            },
          ]),
        '/api/professional-preferences' => _ok({'alertAssessmentDays': 90}),
        '/api/trainer-student-links' => _ok([{'status': 'pending', 'studentName': 'Duda', 'awaitingMyResponse': true}]),
        '/api/invitations/students' => _ok([{'status': 'pending', 'name': 'Edu', 'channel': 'whatsapp'}]),
        '/api/body-metrics' => _ok([
            {'measuredAt': past, 'weight': 80.4, 'bodyFatTape': 18.2},
            {'measuredAt': now.subtract(const Duration(days: 30)).toUtc().toIso8601String(), 'weight': 82, 'bodyFatTape': 19},
          ]),
        '/api/avaliacoes' => _ok([]),
        '/api/avaliacoes/autoavaliacao' => _ok({'id': 'd'}),
        '/api/diets/current' => _ok({
            'content': {'calories': 2200, 'protein': 150, 'carbohydrates': 250, 'fat': 70, 'fiber': 30, 'meals': [{}, {}, {}]},
          }),
        '/api/diets/logs' => _ok([{'mealSortOrder': 1, 'calories': 600, 'protein': 40, 'carbohydrates': 70, 'fat': 20}]),
        '/api/trainer-student-links/meu-personal' =>
          _ok({'name': 'Rafa Lima', 'whatsappForLink': '5511999999999', 'linkedSince': past}),
        _ => _ok(null),
      });
}

Future<void> _pumpHome(WidgetTester tester, String role, {Map<String, dynamic>? endurance}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('http://api.test/');
  final mock = _api(role, endurance: endurance);
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Maria Souza', role: role));
  final auth = AuthState(store);
  await auth.initialize();
  final authApi = AuthApi(base, mock);
  final api = ApiClient(
      baseUrl: base, auth: auth, authApi: authApi, language: ExerciseLanguage(prefs), billing: BillingGate(), client: mock);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      Provider.value(value: api),
      ChangeNotifierProvider(create: (_) => ActiveWorkoutState(MemoryWorkoutDraftStore())),
    ],
    child: MaterialApp(theme: buildTheme(Brightness.dark), home: const Scaffold(body: HomePage())),
  ));
  // A carga é assíncrona e o carrossel anima sem parar: sem pumpAndSettle.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('início em 390 px', () {
    testWidgets('aluno', (tester) async {
      await _pumpHome(tester, 'student');
      expect(find.text('Olá, Maria'), findsOneWidget);
      expect(find.text('Começar treino'), findsOneWidget);
      expect(find.text('Dieta de hoje'), findsOneWidget);
      expect(find.text('Autoavaliação pela metade'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Rafa Lima'), 300, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Conquistas'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Conquistas'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('NO MOLDE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal', (tester) async {
      await _pumpHome(tester, 'personal');
      expect(find.text('Cupons dos parceiros'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Agenda da semana'), 300, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(find.text('Convites'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Avaliações a vencer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nutricionista', (tester) async {
      await _pumpHome(tester, 'nutritionist');
      expect(find.text('Sem registrar refeição há 4 dias'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Evolução de peso dos pacientes'), 300, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
    });

    testWidgets('endurance de hoje aparece para qualquer papel, com a posição no dia', (tester) async {
      await _pumpHome(tester, 'manager', endurance: {
        'id': 'e1', 'name': 'Rodagem leve', 'sport': 'run', 'variant': 'road', 'plannedStartTime': '06:30:00',
        'estimatedDurationSeconds': 2700, 'estimatedDistanceMeters': 8000, 'position': 2, 'totalToday': 3,
        'hasStructure': true,
      });
      expect(find.text('Rodagem leve'), findsOneWidget);
      expect(find.text('ENDURANCE DE HOJE · CORRIDA · 06:30 · 2 DE 3'), findsOneWidget);
      expect(find.text('Iniciar no app'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('treino livre único: sem contagem e sem iniciar no app', (tester) async {
      await _pumpHome(tester, 'student', endurance: {
        'id': 'e1', 'name': 'Pedal livre', 'sport': 'ride', 'variant': 'road', 'plannedStartTime': null,
        'estimatedDurationSeconds': 3600, 'estimatedDistanceMeters': null, 'position': 1, 'totalToday': 1,
        'hasStructure': false,
      });
      expect(find.text('ENDURANCE DE HOJE · BIKE'), findsOneWidget);
      expect(find.text('Iniciar no app'), findsNothing);
      expect(find.text('Ver no calendário'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem endurance pendente, sem card', (tester) async {
      await _pumpHome(tester, 'student');
      expect(find.text('Ver no calendário'), findsNothing);
    });

    testWidgets('gestor vê a capa da marca', (tester) async {
      await _pumpHome(tester, 'manager');
      await tester.scrollUntilVisible(find.text('FERRO FUNDIDO. CIMENTO. PRESSÃO.'), 300, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull);
    });
  });
}
