import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/dashboard_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/plans/clutch_widgets.dart';
import 'package:clutch/pages/plans/personal_plans_page.dart';
import 'package:clutch/pages/plans/student_activities_page.dart';
import 'package:clutch/pages/plans/student_history.dart';
import 'package:clutch/pages/plans/students_logic.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/plan_editing.dart';
import 'package:clutch/widgets/buttons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

String _iso(DateTime d) => d.toUtc().toIso8601String();

Future<void> _pump(WidgetTester tester, Widget child, MockClient mock, {String role = 'personal'}) async {
  tester.view.physicalSize = const Size(390 * 3, 1100 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('http://api.test/');
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: 'eu', email: 'p@p', username: 'Personal', role: role));
  final auth = AuthState(store);
  await auth.initialize();
  final api = ApiClient(
      baseUrl: base,
      auth: auth,
      authApi: AuthApi(base, mock),
      language: ExerciseLanguage(prefs),
      billing: BillingGate(),
      client: mock);
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    // PageTitle lê o GoRouterState: a tela roda dentro de um roteador de uma rota só.
    child: MaterialApp.router(
      theme: buildTheme(Brightness.dark),
      routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: child))]),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

StudentRosterItem _student({
  String name = 'Ana Lima',
  String? planId = 'p1',
  DateTime? planUpdatedAt,
  DateTime? lastWorkoutAt,
  DateTime? lastAssessmentAt,
  List<WeeklyAdherence> weeks = const [],
  int workoutsPerWeek = 3,
  String? whatsapp,
}) =>
    StudentRosterItem(
      studentId: 's1',
      name: name,
      planId: planId,
      planUpdatedAt: planUpdatedAt,
      lastWorkoutAt: lastWorkoutAt,
      lastAssessmentAt: lastAssessmentAt,
      weeks: weeks,
      workoutsPerWeek: workoutsPerWeek,
      whatsapp: whatsapp,
    );

void main() {
  final today = DateTime(2026, 12, 2);
  const prefs = ProfessionalPreferences();

  group('alertas de Meus alunos (StudentAlerts)', () {
    test('sem plano pesa 5 e o atalho é montar treino', () {
      final s = evaluateRoster(_student(planId: null), prefs, today);
      expect(s.alerts.map((a) => a.text), ['Sem plano', 'Sem avaliação']);
      expect(s.alerts.map((a) => a.code), ['∅', 'AV']);
      expect(s.score, 6);
      expect(s.needsAttention, isTrue);
      expect(s.shortcut?.text, 'Montar treino');
      expect(s.weekTarget, 0);
    });

    test('parado com WhatsApp chama no WhatsApp; sem WhatsApp passa à próxima regra', () {
      final parado = _student(
        lastWorkoutAt: today.subtract(const Duration(days: 9)),
        planUpdatedAt: today.subtract(const Duration(days: 50)),
        lastAssessmentAt: today.subtract(const Duration(days: 10)),
      );
      final semZap = evaluateRoster(parado, prefs, today);
      expect(semZap.alerts.map((a) => a.text), ['Parado há 9 dias', 'Plano há 7 semanas']);
      // PROMPT 13: o código curto da tabela.
      expect(semZap.alerts.map((a) => a.code), ['9d', '7s']);
      expect(semZap.shortcut?.text, 'Atualizar treino');

      final comZap = evaluateRoster(
          _student(lastWorkoutAt: today.subtract(const Duration(days: 9)), whatsapp: '(11) 98888-7777'), prefs, today);
      expect(comZap.shortcut?.kind, ShortcutKind.whatsapp);
      expect(rosterWhatsappLink(comZap), startsWith('https://wa.me/5511988887777?text=Oi%2C%20Ana!%20Senti'));
    });

    test('adesão olha a semana fechada e o "Plano há N semanas" arredonda o meio para o par', () {
      final s = evaluateRoster(
        _student(
          lastWorkoutAt: today.subtract(const Duration(days: 1)),
          planUpdatedAt: today.subtract(const Duration(days: 42)), // 6 semanas
          lastAssessmentAt: today.subtract(const Duration(days: 100)),
          weeks: const [WeeklyAdherence(1, 4), WeeklyAdherence(2, 3)],
        ),
        prefs,
        today,
      );
      expect(s.alerts.map((a) => a.text), ['Adesão baixa', 'Plano há 6 semanas', 'Avaliação vencida']);
      expect(s.weekDone, 2);
      expect(s.weekTarget, 3);
      expect(s.has(RosterAlertKind.lowAdherence), isTrue);
    });

    test('nunca treinou só depois do limite do plano novo', () {
      final novo = evaluateRoster(_student(planUpdatedAt: today.subtract(const Duration(days: 1))), prefs, today);
      expect(novo.has(RosterAlertKind.inactive), isFalse);
      final velho = evaluateRoster(_student(planUpdatedAt: today.subtract(const Duration(days: 3))), prefs, today);
      expect(velho.alerts.first.text, 'Nunca treinou');
    });

    test('pagamento atrasado a partir de 3 dias', () {
      expect(evaluateRoster(_student(), prefs, today, latePaymentDays: 2).has(RosterAlertKind.latePayment), isFalse);
      expect(evaluateRoster(_student(), prefs, today, latePaymentDays: 3).alerts.last.text, 'Pagamento atrasado 3 dias');
    });
  });

  test('helpers: ago, iniciais, janela de páginas e marcação do guia', () {
    expect([ago(null), ago(0), ago(1), ago(5)], ['—', 'hoje', 'há 1 dia', 'há 5 dias']);
    expect(rosterInitials('ana maria lima'), 'AM');
    expect(pageWindow(1, 3), [1, 2, 3]);
    expect(pageWindow(9, 10), [6, 7, 8, 9, 10]);
    expect(pageWindow(5, 10), [3, 4, 5, 6, 7]);
    final span = markupSpan('<b>2–3</b>, corpo <i>inteiro</i>') as TextSpan;
    expect(span.children!.map((s) => (s as TextSpan).text), ['2–3', ', corpo ', 'inteiro']);
    expect((span.children![0] as TextSpan).style!.fontWeight, FontWeight.w700);
  });

  // StudentPlanHistoryTests.cs
  testWidgets('histórico de planos: só os meus, do mais novo ao mais antigo, com a data de arquivo', (tester) async {
    final now = DateTime.now();
    Map<String, Object?> plan(String name, DateTime start, String creator, {DateTime? end}) => {
          'id': name,
          'name': name,
          'ownerId': 's1',
          'ownerName': 'Aluno',
          'startDate': _iso(start),
          'active': end == null,
          'routineCount': 1,
          'endDate': end == null ? null : _iso(end),
          'createdById': creator,
        };
    await _pump(
      tester,
      const StudentPlanHistory(studentId: 's1'),
      MockClient((req) async => req.url.path == '/api/workout-plans'
          ? _ok([
              plan('Antigo', now.subtract(const Duration(days: 60)), 'eu', end: now.subtract(const Duration(days: 30))),
              plan('De outro personal', now.subtract(const Duration(days: 10)), 'outro'),
              plan('Atual', now.subtract(const Duration(days: 30)), 'eu'),
            ])
          : _ok(null)),
    );
    final names = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).where((d) => d == 'Atual' || d == 'Antigo' || d == 'De outro personal');
    expect(names, ['Atual', 'Antigo']);
    expect(find.text('Ativo'), findsOneWidget);
    expect(find.text('Arquivado'), findsOneWidget);
    final archived = now.subtract(const Duration(days: 30));
    final dd = '${archived.day.toString().padLeft(2, '0')}/${archived.month.toString().padLeft(2, '0')}/${(archived.year % 100).toString().padLeft(2, '0')}';
    expect(find.textContaining(' · arquivado em $dd', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // StudentWorkoutHistoryTests.cs
  testWidgets('treinos finalizados: PSE, tempo, médias e páginas numeradas', (tester) async {
    final end = DateTime.utc(2026, 10, 27, 18);
    final requested = <int>[];
    await _pump(
      tester,
      const SingleChildScrollView(child: StudentWorkoutHistory(studentId: 's1')),
      MockClient((req) async {
        if (req.url.path != '/api/workout-sessions/history') return _ok(null);
        final page = int.parse(req.url.queryParameters['page']!);
        requested.add(page);
        return _ok({
          'items': [
            {
              'id': 'w$page',
              'routineName': 'Treino $page',
              'startedAt': _iso(end.subtract(const Duration(minutes: 52))),
              'endedAt': _iso(end),
              'perceivedEffort': 8,
              'sets': 12,
              'tonnage': 4800,
            },
          ],
          'page': page,
          'pageSize': 20,
          'total': 45,
          'averageEffort': 7.5,
          'averageMinutes': 50,
        });
      }),
    );
    expect(find.textContaining('45', findRichText: true), findsWidgets);
    expect(find.textContaining('7,5', findRichText: true), findsOneWidget);
    expect(find.text('Treino 1'), findsOneWidget);
    expect(find.textContaining('4,8 t', findRichText: true), findsOneWidget);
    expect(find.textContaining('52', findRichText: true), findsWidgets);

    // 45 treinos = 3 páginas; a atual fica marcada.
    final numbers = find.descendant(of: find.byType(NumberPager), matching: find.byType(ChipButton));
    expect(numbers, findsNWidgets(5)); // ← 1 2 3 →
    expect(tester.widget<ChipButton>(numbers.at(1)).selected, isTrue);

    await tester.tap(find.text('3'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(requested, [1, 3]);
    expect(find.text('Treino 3'), findsOneWidget);
    expect(tester.widget<ChipButton>(numbers.last).onPressed, isNull);
  });

  testWidgets('Meus alunos em 390 px: linha do aluno, atalho e convites', (tester) async {
    final now = DateTime.now();
    await _pump(
      tester,
      const PersonalPlansPage(),
      MockClient((req) async => switch (req.url.path) {
            '/api/trainer/students' => _ok([
                {
                  'studentId': 's1',
                  'name': 'Ana Lima',
                  'email': 'ana@a',
                  'objetivo': 'Hipertrofia',
                  'weeks': const [],
                  'planId': null,
                  'linkId': 'l1',
                },
                {
                  'studentId': 's2',
                  'name': 'Bruno Costa',
                  'email': 'b@b',
                  'weeks': [
                    {'weekStart': '2026-11-23', 'done': 3, 'target': 3, 'current': false},
                    {'weekStart': '2026-11-30', 'done': 1, 'target': 3, 'current': true},
                  ],
                  'planId': 'p2',
                  'planName': 'Hipertrofia A/B',
                  'planUpdatedAt': _iso(now.subtract(const Duration(days: 3))),
                  'workoutsPerWeek': 3,
                  'lastWorkoutAt': _iso(now.subtract(const Duration(days: 1))),
                  'lastAssessmentAt': _iso(now.subtract(const Duration(days: 20))),
                },
              ]),
            '/api/trainer-student-links' => _ok([
                {
                  'id': 'i1',
                  'status': 'pending',
                  'awaitingMyResponse': true,
                  'studentName': 'Carla',
                  'createdAt': _iso(now),
                },
              ]),
            '/api/personal-nutritionist-links' || '/api/invitations/students' => _ok(const []),
            _ => _ok(null),
          }),
    );
    expect(find.text('Ana Lima'), findsOneWidget);
    // PROMPT 13: alertas em código curto (o texto fica na dica) e o atalho no ⋯.
    expect(find.text('∅'), findsOneWidget);
    expect(find.byTooltip('Sem plano'), findsOneWidget);
    expect(find.byTooltip('Em dia'), findsOneWidget);
    expect(find.text('ontem'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Mais ações para Ana Lima'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mais ações para Ana Lima'));
    await tester.pumpAndSettle();
    expect(find.text('Montar treino'), findsOneWidget);
    expect(find.text('Agendar avaliação'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    // ensureVisible alinha ao topo: o título não fica sob a barra fixa do rodapé.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Convites'), 300, scrollable: list);
    await tester.ensureVisible(find.text('Convites'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Convites'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Aguardando sua resposta'), 300, scrollable: list);
    expect(find.textContaining('Carla', findRichText: true), findsOneWidget);
    expect(find.text('Aguardando sua resposta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('atendimento em Meus alunos (PROMPT 13)', () {
    Map<String, Object?> aluno(String id, String name, {String? atendimento, String? planId = 'p', int? parado}) => {
          'studentId': id,
          'name': name,
          'email': '$id@a',
          'weeks': const [],
          'planId': planId,
          'planUpdatedAt': _iso(DateTime.now()),
          'lastWorkoutAt': _iso(DateTime.now().subtract(Duration(days: parado ?? 1))),
          'lastAssessmentAt': _iso(DateTime.now()),
          'linkId': 'l$id',
          'atendimento': atendimento,
        };

    Future<List<http.Request>> open(WidgetTester tester) async {
      final calls = <http.Request>[];
      await _pump(
        tester,
        const PersonalPlansPage(),
        MockClient((req) async {
          calls.add(req);
          return switch (req.url.path) {
            '/api/trainer/students' => _ok([
                aluno('a', 'Ana Em Dia', atendimento: 'Online'),
                aluno('b', 'Bruno Sem Plano', planId: null),
                aluno('c', 'Carla Parada', atendimento: 'Presencial', parado: 10),
              ]),
            '/api/trainer/students/atendimento' =>
              _ok({'updated': (jsonDecode(req.body)['studentIds'] as List).length}),
            '/api/trainer-student-links' || '/api/personal-nutritionist-links' || '/api/invitations/students' =>
              _ok(const []),
            _ => _ok(null),
          };
        }),
      );
      return calls;
    }

    Finder mode(String label) => find.textContaining(label, findRichText: true);
    Text count(WidgetTester tester, String label) => tester
        .widgetList<Text>(find.descendant(
            of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first, matching: find.byType(Text)))
        .last;

    testWidgets('filtro de atendimento combina com os chips de atenção', (tester) async {
      await open(tester);
      expect(count(tester, 'Todos').data, '3');
      expect(count(tester, 'Presencial').data, '1');
      expect(count(tester, 'Sem atendimento').data, '1');

      await tester.tap(find.text('Sem atendimento'));
      await tester.pump();
      expect(find.text('Bruno Sem Plano'), findsOneWidget);
      expect(find.text('Ana Em Dia'), findsNothing);

      await tester.tap(find.text('Presencial').first);
      await tester.pump();
      await tester.tap(find.textContaining('Atenção', findRichText: true).first);
      await tester.pump();
      expect(find.text('Carla Parada'), findsOneWidget);
      expect(find.text('Bruno Sem Plano'), findsNothing);
      expect(find.byTooltip('Parado há 10 dias'), findsOneWidget);
      // Tocar no chip ativo volta a "todos" (dentro do atendimento escolhido).
      await tester.tap(find.textContaining('Atenção', findRichText: true).first);
      await tester.pump();
      expect(find.text('Carla Parada'), findsOneWidget);
      await tester.scrollUntilVisible(mode('lados diferentes'), 200, scrollable: find.byType(Scrollable).first);
      expect(mode('lados diferentes'), findsOneWidget);
    });

    testWidgets('lote marca o atendimento dos selecionados e troca só o campo', (tester) async {
      final calls = await open(tester);
      for (final name in ['Ana Em Dia', 'Bruno Sem Plano']) {
        await tester.ensureVisible(find.bySemanticsLabel('Selecionar $name'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Selecionar $name'));
        await tester.pump();
      }
      await tester.tap(find.text('Marcar híbrido'));
      await tester.pump(const Duration(milliseconds: 300));
      final put = calls.singleWhere((c) => c.method == 'PUT');
      expect(jsonDecode(put.body), {
        'studentIds': ['a', 'b'],
        'atendimento': 'Hibrido'
      });
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('Atendimento marcado em 2 alunos.'), findsOneWidget);
      expect(count(tester, 'Híbrido').data, '2');
      expect(calls.where((c) => c.url.path == '/api/trainer/students'), hasLength(1), reason: 'não recarrega a lista');
    });
  });

  testWidgets('Atividades dos alunos: 20 com o detalhe, mostra mais e filtra por aluno (PROMPT 13)', (tester) async {
    final asked = <String?>[];
    Map<String, Object?> treino(String id, String name, int i) => {
          'studentId': id,
          'studentName': name,
          'routineName': 'Treino $i',
          'endedAt': _iso(DateTime.now().subtract(Duration(hours: i))),
          'exercises': 5,
          'sets': 15,
          'volume': 1200,
          'perceivedEffort': 7,
          'records': i == 1 ? ['Supino 40 kg × 10'] : const [],
        };
    await _pump(
      tester,
      const StudentActivitiesPage(),
      MockClient((req) async {
        if (req.url.path == '/api/trainer/students') {
          return _ok([
            {'studentId': 'b', 'name': 'Bia', 'email': 'b@b', 'weeks': const []},
            {'studentId': 'a', 'name': 'Ana', 'email': 'a@a', 'weeks': const []},
          ]);
        }
        final student = req.url.queryParameters['studentId'];
        asked.add(student);
        return _ok(student == 'b' ? [treino('b', 'Bia', 2)] : [for (var i = 1; i <= 23; i++) treino('a', 'Ana', i)]);
      }),
    );
    expect(find.text('Ana'), findsNWidgets(20));
    expect(find.textContaining('PSE', findRichText: true), findsWidgets);
    expect(find.text('Supino 40 kg × 10'), findsOneWidget);
    await tester.ensureVisible(find.text('Mostrar mais 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar mais 3'));
    await tester.pump();
    expect(find.textContaining('Treino 23 ·', findRichText: true), findsOneWidget);
    expect(find.text('Mostrar mais 3'), findsNothing);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todos os alunos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bia').last);
    await tester.pumpAndSettle();
    expect(asked, [null, 'b']);
    expect(find.textContaining('Treino 2 ·', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
