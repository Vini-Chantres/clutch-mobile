import 'dart:convert';

import 'package:clutch/ai_plan/ai_plan_models.dart';
import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/ai_plan/plano_ia_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _availability({bool enabled = true, int used = 0, bool diet = true}) => {
      'enabled': enabled, 'trainingIncluded': true, 'dietIncluded': diet, 'hasBirthDate': true, 'isAdult': true,
      'monthlyLimit': 3, 'usedThisMonth': used * 3, 'usedStrength': used, 'usedEndurance': used, 'usedDiet': used,
      'hasRequestInProgress': false, 'consentVersion': '1',
    };

Map<String, Object?> _draft({Map<String, Object?>? availability, Map<String, Object?> answers = const {}, String? id}) => {
      'id': id,
      'answers': answers,
      'prefill': {'sex': 'female', 'age': 30, 'weightKg': 62.5, 'heightCm': 165, 'measuredAt': '2026-12-01T10:00:00Z'},
      'targets': {'basalKcal': 1400, 'maintenanceKcal': 2100, 'targetKcal': 1750, 'proteinGrams': 110},
      'availability': availability ?? _availability(),
      'updatedAt': null,
    };

void main() {
  group('regras do plano com IA', () {
    test('horários sugeridos espaçados a partir das 7h', () {
      expect(aiPlanMealTimes(null, 4), ['07:00', '11:40', '16:20', '21:00']);
      expect(aiPlanMealTimes(null, 5), ['07:00', '10:30', '14:00', '17:30', '21:00']);
      expect(aiPlanMealTimes(['08:00', '12:00', '16:00', '20:00'], 3), ['08:00', '12:00', '16:00']);
    });

    test('escopo, cota e trava de saúde', () {
      final a = AiPlanAnswers()..scope = 'both';
      expect(a.wantsStrength, isTrue); // sem tipos = musculação
      expect(a.quotaUnits, 2);
      a.trainingTypes = ['strength', 'endurance'];
      expect(a.quotaUnits, 3);
      expect(a.healthBlocked, isFalse);
      a.conditions = ['pregnancy'];
      expect(a.healthBlocked, isTrue);
      a
        ..conditions = null
        ..parq = [false, false, true, false, false, false, false];
      expect(a.healthBlocked, isTrue);
    });

    test('cota por item: cada item tem o próprio limite', () {
      final av = AiPlanAvailability.fromJson({..._availability(), 'usedStrength': 3, 'usedEndurance': 1, 'usedDiet': 0});
      expect(av.quotaText, 'musculação 0 · endurance 2 · dieta 3');
      expect(av.allItemsUsed, isFalse);
      final a = AiPlanAnswers()..scope = 'both';
      expect(av.itemOverLimit(a), 'musculação'); // sem tipos = musculação
      a.trainingTypes = ['endurance'];
      expect(av.itemOverLimit(a), isNull);
      // Só os itens do plano contam: sem dieta, esgotar treino já bloqueia o mês.
      final semDieta = AiPlanAvailability.fromJson(_availability(used: 3, diet: false));
      expect(semDieta.quotaText, 'musculação 0 · endurance 0');
      expect(semDieta.allItemsUsed, isTrue);
      // Sem os campos novos (API antiga), nada é consumido.
      final antiga = AiPlanAvailability.fromJson({..._availability()}..removeWhere((k, _) => k.startsWith('used')));
      expect(antiga.quotaText, 'musculação 3 · endurance 3 · dieta 3');
    });

    test('o que falta em cada fase', () {
      final a = AiPlanAnswers()..scope = 'training';
      String? miss(int step, {List<bool?>? parq, int used = 0, bool consent = true}) => aiPlanMissing(
          step, a, parq ?? List.filled(7, false),
          needsSex: false, availability: AiPlanAvailability.fromJson(_availability(used: used)), consent: consent);
      expect(miss(1), 'Escolha musculação, endurance ou os dois');
      a.trainingTypes = ['endurance'];
      expect(miss(1), 'Escolha um objetivo');
      a
        ..goal = 'health'
        ..trainingHistory = 'never'
        ..level = 'beginner'
        ..weightKg = 70
        ..heightCm = 170;
      expect(miss(1), isNull);
      a
        ..sessionMinutes = 45
        ..enduranceSports = ['run', 'swim']
        ..enduranceGoal = 'fitness'
        ..enduranceDaysPerWeek = 1;
      expect(miss(2), 'Um dia ao menos por modalidade');
      a
        ..enduranceDaysPerWeek = 3
        ..enduranceWeeklyMinutes = 0
        ..runVariant = 'road'
        ..swimVariant = 'pool';
      expect(miss(2), 'Escolha o tamanho da piscina');
      a.poolLengthMeters = 25;
      expect(miss(2), isNull);
      expect(miss(3, parq: [null, ...List.filled(6, false)]), 'Responda as 7 perguntas');
      expect(miss(3, parq: [true, ...List.filled(6, false)]), 'Não é possível gerar com essas respostas');
      expect(miss(6, used: 3), 'Você já usou as 3 gerações de endurance do mês');
      expect(miss(6, consent: false), 'Autorize o envio para gerar');
    });

    test('respostas vão em camelCase com a data da prova sem hora', () {
      final a = AiPlanAnswers.fromJson({'scope': 'both', 'raceDate': '2027-03-14', 'avoidFoodIds': ['f1'], 'weightKg': 70.5});
      final json = a.toJson();
      expect(json['raceDate'], '2027-03-14');
      expect(json['avoidFoodIds'], ['f1']);
      expect(json['weightKg'], 70.5);
      expect(json['parq'], isNull);
    });
  });

  group('plano com IA em 390 px', () {
    Future<List<http.Request>> pump(WidgetTester tester, http.Response Function(http.Request) handler) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <http.Request>[];
      final mock = MockClient((r) async {
        calls.add(r);
        return handler(r);
      });
      final base = Uri.parse('http://api.test/');
      final store = MemorySessionStore()
        ..stored = StoredSession('A', 'R', const AuthUser(id: '1', email: 'a@a', username: 'Maria Silva', role: 'student'));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => const Scaffold(body: PlanoIaPage())),
          ]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

    testWidgets('IA desligada mostra a trava, sem questionário', (tester) async {
      await pump(tester, (_) => ok(_draft(availability: _availability(enabled: false))));
      expect(find.text('Chegando em breve'), findsOneWidget);
      expect(find.text('Voltar ao início'), findsOneWidget);
      expect(find.text('Começar'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('abertura, objetivo e o rascunho salvo ao avançar', (tester) async {
      final calls = await pump(tester, (r) => ok(_draft(answers: r.method == 'PUT' ? (jsonDecode(r.body) as Map)['answers'] as Map<String, Object?> : const {})));
      expect(find.text('Seu plano de treino e dieta, montado por IA'), findsOneWidget);
      await tester.tap(find.text('Começar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Qual é o seu objetivo?'), findsOneWidget);
      expect(find.text('Escolha o que gerar'), findsOneWidget); // o rodapé diz o que falta
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.tap(f);
        await tester.pump();
      }

      await tap(find.text('Só treino'));
      expect(find.text('Escolha musculação, endurance ou os dois'), findsOneWidget);
      await tap(find.text('Musculação'));
      await tap(find.text('Ganhar massa').first); // o bloco do objetivo principal
      await tap(find.text('Mais de 2 anos'));
      await tap(find.text('Avançado'));
      // Os três campos da fase: peso, altura e % de gordura, nessa ordem.
      await tester.ensureVisible(find.text('% gordura'));
      await tester.enterText(find.byType(TextField).at(0), '72,5');
      await tester.enterText(find.byType(TextField).at(1), '178');
      await tester.pump();
      expect(find.text('Continuar'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pump(const Duration(milliseconds: 300));
      final put = calls.lastWhere((r) => r.method == 'PUT');
      expect(put.url.path, '/api/ai-plans/current');
      final answers = (jsonDecode(put.body) as Map)['answers'] as Map;
      expect(answers['scope'], 'training');
      expect(answers['trainingTypes'], ['strength']);
      expect(answers['goal'], 'gain_muscle');
      expect(answers['weightKg'], 72.5);
      expect(answers['heightCm'], 178);
      expect(find.text('Como é a sua rotina?'), findsOneWidget);
      expect(find.text('Fase 2 de 6'.toUpperCase()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retoma o rascunho e o PAR-Q com Sim trava a geração', (tester) async {
      const answers = {
        'scope': 'training', 'trainingTypes': ['strength'], 'goal': 'health', 'trainingHistory': 'never',
        'level': 'beginner', 'weightKg': 70, 'heightCm': 170, 'daysPerWeek': 3, 'sessionMinutes': 45,
        'location': 'full_gym',
      };
      await pump(tester, (_) => ok(_draft(id: 'd1', answers: answers)));
      await tester.tap(find.text('Continuar de onde parei'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Continuar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Como é a sua rotina?'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Sua saúde'), findsOneWidget);
      expect(find.text('Responda as 7 perguntas'), findsOneWidget);
      await tester.tap(find.text('Sim').first);
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Pedir um treino ao personal'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('falar com um médico', findRichText: true), findsOneWidget);
      expect(find.text('Responda as 7 perguntas'), findsOneWidget); // as outras 6 ainda em aberto
      expect(tester.takeException(), isNull);
    });

    testWidgets('pedido em andamento acompanha até ficar pronto', (tester) async {
      var polls = 0;
      await pump(tester, (r) {
        if (r.url.path == '/api/ai-plans/current') {
          return ok(_draft(availability: {..._availability(), 'hasRequestInProgress': true}));
        }
        if (r.url.path == '/api/ai-plans') {
          return ok([
            {'id': 'r1', 'status': 'processing', 'createdAt': '2026-12-08T10:00:00Z', 'submittedAt': '2026-12-08T10:01:00Z'},
          ]);
        }
        polls++;
        return ok({
          'id': 'r1', 'status': 'completed', 'createdAt': '2026-12-08T10:00:00Z', 'workoutPlanId': 'p1', 'dietId': 'd1',
          'enduranceWorkoutCount': 0, 'notes': {'justificativa': 'Porque sim.', 'alertas': ['Cuidado com o joelho.']},
        });
      });
      expect(find.text('Montando seu plano…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(polls, 1);
      expect(find.text('Seu plano está pronto'), findsOneWidget);
      expect(find.text('Ver treino'), findsOneWidget);
      expect(find.text('Ver dieta'), findsOneWidget);
      expect(find.text('Cuidado com o joelho.'), findsOneWidget);
      expect(find.text('Porque sim.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(polls, 1); // parou de perguntar
      expect(tester.takeException(), isNull);
    });
  });
}
