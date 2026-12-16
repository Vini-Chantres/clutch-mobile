import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/season/season_builder.dart';
import 'package:clutch/pages/season/season_page.dart';
import 'package:clutch/pages/season/season_trainings.dart';
import 'package:clutch/season/season_models.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Periodização, fase 1: quem monta é o personal; aluno, nutricionista e gestor só veem.

String _d(DateTime d) => d.toIso8601String().substring(0, 10);
final _today = DateUtils.dateOnly(DateTime.now());

Map<String, Object?> _catalog() => {
  'categories': [
    {'id': 'end', 'name': 'Resistência'},
    {'id': 'gym', 'name': 'Academia'},
  ],
  'modalities': [
    {
      'id': 'corrida',
      'name': 'Corrida',
      'category': 'end',
      'family': 'end',
      'events': ['5 km', '10 km'],
      'available': true,
      'objectives': [
        {'id': 'geral', 'name': 'Condicionamento'},
        {'id': 'prova', 'name': 'Prova'},
      ],
      'needsEventFor': true,
    },
    {
      'id': 'musc',
      'name': 'Musculação',
      'category': 'gym',
      'family': 'estet',
      'events': <String>[],
      'available': true,
      'objectives': [
        {'id': 'hipert', 'name': 'Hipertrofia'},
      ],
      'needsEventFor': false,
    },
  ],
  'experiences': [
    {'id': 'ini', 'name': 'Iniciante'},
    {'id': 'int', 'name': 'Intermediário'},
  ],
  'sessions': [1, 2, 3, 4, 5, 6],
  'minutes': [30, 45, 60, 90, 120],
  'durations': [8, 12, 16, 24],
  'eventObjectives': ['end:prova'],
  'evidence': [
    {'finding': 'Polarizado rende mais.', 'rule': '80/20.', 'source': 'Seiler 2010'},
  ],
};

Map<String, Object?> _plan(String principal) {
  final start = _today.add(const Duration(days: 7));
  Map<String, Object?> week(int i) => {
    'index': i,
    'start': _d(start.add(Duration(days: (i - 1) * 7))),
    'end': _d(start.add(Duration(days: i * 7 - 1))),
    'phase': i < 3 ? 'base' : 'dev',
    'intensity': 2,
    'tag': '',
    'isLight': i == 2,
    'load': 600 + i * 100,
    'parts': [
      {'modalityId': principal, 'complementaryPhase': null, 'sessions': 3, 'load': 600 + i * 100},
    ],
  };
  Map<String, Object?> meso(String id, String name, String color, int from, int to) => {
    'phase': id,
    'name': name,
    'color': color,
    'forStudent': 'Construir o motor.',
    'from': from,
    'to': to,
    'start': _d(start.add(Duration(days: (from - 1) * 7))),
    'end': _d(start.add(Duration(days: to * 7 - 1))),
    'details': [
      {
        'modalityId': principal,
        'principal': true,
        'phaseName': name,
        'parameters': 'Volume sobe aos poucos',
        'why': 'Base larga.',
        'source': 'Seiler 2010',
        'typicalWeek': [
          {'name': 'Limiar', 'quality': true},
        ],
      },
    ],
    'notes': <Object>[],
  };
  return {
    'family': 'end',
    'summary': {
      'weeks': 3,
      'end': _d(start.add(const Duration(days: 20))),
      'averageLoad': 800,
      'peakWeek': 3,
      'averageSessions': 3.0,
      'evaluations': 1,
      'events': 1,
    },
    'weeks': [week(1), week(2), week(3)],
    'mesocycles': [meso('base', 'Base', 'good', 1, 2), meso('dev', 'Desenvolvimento', 'sand', 3, 3)],
    'marks': [
      {'week': 1, 'kind': 'aval', 'label': 'Avaliação'},
      {'week': 3, 'kind': 'prova', 'label': 'Prova · 10 km'},
    ],
    'warnings': <String>[],
  };
}

Map<String, Object?> _season(int currentWeek) => {
  'id': 's1',
  'ownerId': 'a1',
  'status': 'active',
  'version': 1,
  'objective': 'prova',
  'startDate': _d(_today.add(const Duration(days: 7))),
  'durationWeeks': 3,
  'deloadMode': 'auto',
  'distribution': 'pol',
  'firstPhaseSource': null,
  'studentWasNew': false,
  'modalities': [
    {'id': 'corrida', 'principal': true, 'experience': 'ini', 'sessions': 3, 'minutes': 60},
  ],
  'events': [
    {'name': 'Prova · 10 km', 'date': _d(_today.add(const Duration(days: 70))), 'endDate': null, 'distance': '10 km', 'priority': 'A'},
  ],
  'createdAt': '2026-12-12T10:00:00Z',
  'updatedAt': '2026-12-12T10:00:00Z',
  'endedAt': null,
  'plan': _plan('corrida'),
  'currentWeek': currentWeek,
  'canManage': true,
};

// ── Fase 2: treinos ──

Map<String, Object?> _session(String key, String modality, int index, int day, String title, bool gym, {String status = 'draft', bool released = false}) => {
  'key': key,
  'week': 1,
  'modalityId': modality,
  'modalityIndex': index,
  'day': day,
  'date': _d(_today.add(Duration(days: 7 + day))),
  'title': title,
  'quality': false,
  'gym': gym,
  'phase': 'Base',
  'status': status,
  'edited': false,
  'moved': false,
  'fromWeek': null,
  'released': released,
  'note': released ? 'Ritmo confortável' : null,
  'load': 100,
  'exercises': gym
      ? [
          {'exerciseId': 'e1', 'name': 'Agachamento No Smith', 'pattern': 'agachar', 'patternName': 'Agachar', 'sets': 3, 'reps': '8–12', 'rir': 2, 'percent1Rm': null, 'targetKg': null},
        ]
      : null,
  'blocks': gym
      ? null
      : [
          {'title': 'Contínuo', 'count': null, 'duration': 48, 'zone': 'Z1', 'rest': null, 'unit': 'min'},
        ],
};

Map<String, Object?> _week({bool approved = false, bool student = false}) {
  final run = _session('1|corrida|0', 'corrida', 0, 0, 'Rodagem leve', false, status: approved || student ? 'approved' : 'draft', released: approved || student);
  final gym = student
      ? {..._session('1|musc|0', 'musc', 1, 1, 'Força geral', true), 'exercises': null}
      : _session('1|musc|0', 'musc', 1, 1, 'Força geral', true, status: approved ? 'approved' : 'draft', released: approved);
  final sessions = [run, gym];
  return {
    'seasonId': 's1',
    'week': 1,
    'weeks': 3,
    'start': _d(_today.add(const Duration(days: 7))),
    'end': _d(_today.add(const Duration(days: 13))),
    'phase': 'base',
    'phaseName': 'Base',
    'light': false,
    'approvalMode': 'week',
    'due': _d(_today.add(const Duration(days: 4))),
    'plannedLoad': 1826,
    'generatedLoad': 1826,
    'pending': sessions.where((x) => x['status'] == 'draft').length,
    'approved': sessions.where((x) => x['status'] == 'approved').length,
    'raceDays': <int>[],
    'canManage': !student,
    'sessions': sessions,
  };
}

Map<String, Object?> _overview({bool approved = false}) => {
  'seasonId': 's1',
  'appliedAt': '2026-12-12T10:00:00Z',
  'approvalMode': 'week',
  'currentWeek': 1,
  'canManage': true,
  'weeks': [
    {'week': 1, 'start': _d(_today.add(const Duration(days: 7))), 'total': 2, 'approved': approved ? 2 : 0, 'pending': approved ? 0 : 2, 'skipped': 0},
  ],
};

Map<String, Object?> _current({required bool canManage, Map<String, Object?>? season, bool needsPlan = false}) => {
  'ownerId': 'a1',
  'ownerName': 'Marina Souza',
  'ownerAge': 34,
  'canManage': canManage,
  'isNewStudent': false,
  'currentPlanName': 'Hipertrofia A/B',
  'currentPlanSessions': 3,
  'season': season,
  'needsPlan': needsPlan,
};

void main() {
  group('regras do construtor', () {
    final catalog = SeasonCatalog.fromJson(jsonDecode(jsonEncode(_catalog())) as Map<String, dynamic>);
    final empty = SeasonDraft(
      objective: '',
      startDate: _today,
      durationWeeks: 12,
      deloadMode: 'auto',
      distribution: 'pol',
      firstPhaseSource: null,
      modalities: const [],
      events: const [],
    );

    test('a primeira modalidade vira principal e o objetivo cai no primeiro dela', () {
      final d = SeasonDraftRules.toggle(catalog, empty, catalog.find('corrida')!, false);
      expect(d.principal!.id, 'corrida');
      expect(d.objective, 'geral');
      expect(d.principal!.experience, 'int');
    });

    test('tirar a principal promove a próxima e limpa as provas', () {
      var d = SeasonDraftRules.toggle(catalog, empty, catalog.find('corrida')!, true).copyWith(objective: 'prova');
      d = SeasonDraftRules.addEvent(d, '10 km', _today);
      d = SeasonDraftRules.toggle(catalog, d, catalog.find('musc')!, true);
      expect(d.events.single.priority, 'A');
      expect(d.events.single.date, _today.add(const Duration(days: 112)));

      d = SeasonDraftRules.remove(catalog, d, 'corrida');
      expect(d.principal!.id, 'musc');
      expect(d.events, isEmpty);
      expect(d.objective, 'hipert');
      expect(d.principal!.sessions, 2, reason: 'academia começa em 2×');
    });

    test('a segunda prova entra como B, 10 semanas à frente', () {
      var d = SeasonDraftRules.toggle(catalog, empty, catalog.find('corrida')!, false).copyWith(objective: 'prova');
      d = SeasonDraftRules.addEvent(SeasonDraftRules.addEvent(d, '10 km', _today), '5 km', _today);
      expect(d.events.map((e) => e.priority), ['A', 'B']);
      expect(d.events.last.date, _today.add(const Duration(days: 70)));
      expect(d.events.last.name, 'Prova · 5 km');
    });
  });

  group('tela em 390 px', () {
    Future<List<http.Request>> pump(
      WidgetTester tester,
      String role,
      String? studentId,
      http.Response Function(http.Request) handler,
    ) async {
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
      final store = MemorySessionStore()..stored = StoredSession('A', 'R', AuthUser(id: '9', email: 'a@a', username: 'Conta', role: role));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
        baseUrl: base,
        auth: auth,
        authApi: AuthApi(base, mock),
        language: ExerciseLanguage(prefs),
        billing: BillingGate(),
        client: mock,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            Provider.value(value: api),
          ],
          child: MaterialApp.router(
            theme: buildTheme(Brightness.dark),
            routerConfig: GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (_, _) => Scaffold(body: SeasonPage(studentId: studentId)),
                ),
              ],
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    http.Response conflict() => http.Response.bytes(
      utf8.encode(jsonEncode({'error': 'A temporada mudou desde que você abriu. Recarregue e tente de novo.'})),
      409,
      headers: {'content-type': 'application/json'},
    );

    testWidgets('aluno sem temporada vê que o personal ainda não montou', (tester) async {
      await pump(tester, 'student', null, (r) => r.url.path.endsWith('/catalog') ? ok(_catalog()) : ok(_current(canManage: false)));
      expect(find.text('Seu personal ainda não montou a sua temporada.'), findsOneWidget);
      expect(find.text('Criar temporada'), findsNothing);
    });

    testWidgets('personal sem plano pago vê o aviso no lugar do construtor', (tester) async {
      await pump(
        tester,
        'personal',
        'a1',
        (r) => r.url.path.endsWith('/catalog') ? ok(_catalog()) : ok(_current(canManage: false, needsPlan: true)),
      );
      expect(find.textContaining('faz parte dos planos pagos'), findsOneWidget);
      expect(find.text('Ver planos'), findsOneWidget);
      expect(find.textContaining('Só o personal monta'), findsNothing);
      expect(find.text('Criar temporada'), findsNothing);
    });

    testWidgets('aluno vê a contagem até a prova e a fase, sem editar', (tester) async {
      await pump(
        tester,
        'student',
        null,
        (r) => r.url.path.endsWith('/catalog') ? ok(_catalog()) : ok(_current(canManage: false, season: _season(1))),
      );
      expect(find.text('Minha temporada'), findsOneWidget);
      expect((tester.widget(find.byKey(const ValueKey('season-count'))) as Text).data, '70');
      expect(find.text('Ajustar temporada'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nutricionista lê o macro e alterna para a visão do aluno', (tester) async {
      await pump(
        tester,
        'nutritionist',
        'a1',
        (r) => r.url.path.endsWith('/catalog') ? ok(_catalog()) : ok(_current(canManage: false, season: _season(2))),
      );
      expect(find.text('Carga semanal da temporada'), findsOneWidget);
      expect(find.text('Ajustar temporada'), findsNothing);
      expect(find.text('Ajustes finos'), findsNothing);
      await tester.tap(find.text('Como o aluno vê'));
      await tester.pump();
      expect(find.byKey(const ValueKey('season-count')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal monta com prévia e cria a temporada', (tester) async {
      Map<String, dynamic>? created;
      final calls = await pump(tester, 'personal', 'a1', (r) {
        if (r.url.path.endsWith('/catalog')) return ok(_catalog());
        if (r.url.path.endsWith('/current')) return ok(_current(canManage: true));
        if (r.url.path.endsWith('/preview')) return ok(_plan('corrida'));
        created = jsonDecode(r.body) as Map<String, dynamic>;
        return ok({..._season(0), 'objective': 'geral', 'events': <Object>[]});
      });
      expect(find.text('Escolha a modalidade principal'), findsOneWidget);

      await tester.tap(find.text('Corrida'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      final preview = jsonDecode(calls.lastWhere((r) => r.url.path.endsWith('/preview')).body) as Map<String, dynamic>;
      expect(preview['ownerId'], 'a1');
      expect((preview['season'] as Map)['objective'], 'geral');
      await tester.scrollUntilVisible(find.text('PRÉVIA · AINDA NÃO SALVA'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('PRÉVIA · AINDA NÃO SALVA'));
      await tester.pump();

      await tester.scrollUntilVisible(find.text('Criar temporada'), -200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Criar temporada'));
      await tester.pump();
      await tester.tap(find.text('Criar temporada'));
      await tester.pump();
      await tester.pump();
      expect(((created!['season'] as Map)['modalities'] as List).single['id'], 'corrida');
      await tester.scrollUntilVisible(find.text('Ajustar temporada'), -200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Ajustar temporada'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    Future<void> show(WidgetTester tester, String text) async {
      await tester.scrollUntilVisible(find.text(text), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text(text));
      await tester.pump();
    }

    testWidgets('personal gera os treinos e cai na aba Treinos', (tester) async {
      var applied = false;
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/current')) return ok(_current(canManage: true, season: _season(1)));
        if (r.method == 'POST' && path.endsWith('/s1/trainings')) {
          applied = true;
          return ok(_overview());
        }
        if (path.contains('/trainings/weeks/')) return ok(_week());
        return ok(_overview());
      });
      await tester.tap(find.text('Gerar os treinos'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(applied, isTrue);
      expect(find.text('TREINOS DA TEMPORADA · GERADOS COMO RASCUNHO'), findsOneWidget);
      await show(tester, 'Aprovar 2 sessões');
      expect(find.text('Rodagem leve'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal aprova a semana inteira', (tester) async {
      var approved = false;
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/current')) return ok(_current(canManage: true, season: {..._season(1), 'appliedAt': '2026-12-12T10:00:00Z'}));
        if (path.endsWith('/weeks/1/approve')) {
          approved = true;
          return ok(_week(approved: true));
        }
        if (path.contains('/trainings/weeks/')) return ok(_week(approved: approved));
        return ok(_overview(approved: approved));
      });
      await tester.tap(find.text('Treinos'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await show(tester, 'Aprovar 2 sessões');
      await tester.tap(find.text('Aprovar 2 sessões'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(approved, isTrue);
      expect(find.text('Semana aprovada'), findsOneWidget);
    });

    testWidgets('gaveta sem treino montado aprova com os exercícios gerados', (tester) async {
      Map<String, dynamic>? saved;
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/current')) return ok(_current(canManage: true, season: {..._season(1), 'appliedAt': '2026-12-12T10:00:00Z'}));
        if (r.method == 'PUT' && path.endsWith('/trainings/sessions')) {
          saved = jsonDecode(r.body) as Map<String, dynamic>;
          return ok(_week());
        }
        if (path.contains('/trainings/weeks/')) return ok(_week());
        return ok(_overview());
      });
      await tester.tap(find.text('Treinos'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await show(tester, 'Força geral');
      await tester.tap(find.text('Força geral'));
      await tester.pumpAndSettle();
      expect(find.text('Agachamento No Smith'), findsOneWidget);
      expect(find.text('3 × 8–12 · RIR 2'), findsOneWidget);
      expect(find.text('Montar treino'), findsOneWidget);
      final approve = find.descendant(of: find.byType(SeasonSessionEditor), matching: find.text('Aprovar'));
      await tester.ensureVisible(approve);
      await tester.pump();
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(saved!['action'], 'approve');
      expect(saved!['key'], '1|musc|0');
      expect(saved!['day'], 1);
      expect(((saved!['content'] as Map)['exercises'] as List).single['sets'], 3);
      expect((saved!['content'] as Map)['routine'], isNull);
      expect(saved!['applySwapsToNextWeeks'], isFalse);
      expect(find.byType(SeasonSessionEditor), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aluno vê esta semana pronta ou em preparo', (tester) async {
      await pump(tester, 'student', null, (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/current')) return ok(_current(canManage: false, season: {..._season(1), 'appliedAt': '2026-12-12T10:00:00Z'}));
        return ok(_week(student: true));
      });
      await show(tester, 'Esta semana');
      expect(find.text('Seg · Rodagem leve'), findsOneWidget);
      expect(find.text('“Ritmo confortável”'), findsOneWidget);
      expect(find.text('seu personal está ajustando'), findsOneWidget);
      expect(find.text('PRONTO'), findsOneWidget);
      expect(find.text('EM PREPARO'), findsOneWidget);
      expect(find.text('Registrar sessão livre'), findsNothing);
    });

    // Fase 4 (CA4.1): luta, coletivo ou raquete na temporada → o aluno registra a sessão livre.
    testWidgets('aluno com luta na temporada pode registrar sessão livre', (tester) async {
      final catalog = _catalog();
      catalog['modalities'] = [
        ...(catalog['modalities'] as List),
        {'id': 'jiu', 'name': 'Jiu-jitsu', 'category': 'comb', 'family': 'comb', 'events': ['Campeonato'], 'available': true,
          'objectives': [{'id': 'camp', 'name': 'Competição'}], 'needsEventFor': true},
      ];
      final season = {..._season(1), 'appliedAt': '2026-12-12T10:00:00Z'};
      season['modalities'] = [
        ...(season['modalities'] as List),
        {'id': 'jiu', 'principal': false, 'experience': 'int', 'sessions': 2, 'minutes': 60},
      ];
      await pump(tester, 'student', null, (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(catalog);
        if (path.endsWith('/current')) return ok(_current(canManage: false, season: season));
        return ok(_week(student: true));
      });
      await show(tester, 'Esta semana');
      expect(find.text('Registrar sessão livre'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('versão velha mostra o conflito e oferece recarregar', (tester) async {
      await pump(tester, 'personal', 'a1', (r) {
        if (r.url.path.endsWith('/catalog')) return ok(_catalog());
        if (r.url.path.endsWith('/current')) return ok(_current(canManage: true, season: _season(1)));
        if (r.url.path.endsWith('/preview')) return ok(_plan('corrida'));
        return conflict();
      });
      await tester.tap(find.text('Ajustar temporada'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Intermediário'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Intermediário'));
      await tester.pump();
      await tester.tap(find.text('Intermediário'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Salvar alterações'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.pump();
      await tester.tap(find.text('Salvar alterações'));
      await tester.pump();
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Outra pessoa salvou esta temporada antes de você.'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Outra pessoa salvou esta temporada antes de você.'));
      await tester.pump();
      expect(find.text('Recarregar'), findsOneWidget);
    });

    // ── Fase 3: acompanhamento ──

    Map<String, Object?> progress({Map<String, Object?>? signal, Map<String, Object?>? next}) => {
      'seasonId': 's1',
      'currentWeek': 2,
      'canManage': true,
      'weeks': [
        {'week': 1, 'start': _d(_today), 'planned': 700, 'done': 450, 'trainings': 3, 'withoutEffort': 1},
        {'week': 2, 'start': _d(_today), 'planned': 800, 'done': 120, 'trainings': 1, 'withoutEffort': 0},
        {'week': 3, 'start': _d(_today), 'planned': 900, 'done': null, 'trainings': 0, 'withoutEffort': 0},
      ],
      'signal': signal,
      'next': next,
    };

    testWidgets('personal vê feito × planejado e os treinos sem esforço à parte', (tester) async {
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/progress')) return ok(progress());
        return ok(_current(canManage: true, season: _season(2)));
      });
      await show(tester, 'Feito × planejado');
      await tester.tap(find.text('Feito × planejado'));
      await tester.pump();
      Finder label(String text) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == text);
      expect(label('Semana 1: feito 450 de 700 UA, 1 sem esforço'), findsOneWidget);
      expect(label('Semana 3: planejado 900 UA, ainda não começou'), findsOneWidget);
      expect(find.textContaining('Sem esforço informado', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal aceita o sinal de semana leve', (tester) async {
      Map<String, Object?>? decided;
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/light-weeks')) {
          decided = jsonDecode(r.body) as Map<String, Object?>;
          return ok(progress());
        }
        if (path.endsWith('/progress')) {
          return ok(progress(signal: {'week': 3, 'start': _d(_today), 'reasons': ['Esforço 9 e 10 nos 2 últimos treinos.']}));
        }
        return ok(_current(canManage: true, season: _season(2)));
      });
      expect(find.text('• Esforço 9 e 10 nos 2 últimos treinos.'), findsOneWidget);
      await show(tester, 'Deixar leve');
      await tester.tap(find.text('Deixar leve'));
      await tester.pump();
      await tester.pump();
      expect(decided, {'week': 3, 'accept': true});
    });

    testWidgets('proposta da próxima temporada mostra o antes × depois e começa a próxima', (tester) async {
      var ended = false;
      Map<String, Object?>? created;
      final season = _season(3);
      final draft = {...season, 'startDate': _d(_today.add(const Duration(days: 28)))};
      await pump(tester, 'personal', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/progress')) {
          return ok(progress(next: {
            'draft': {'ownerId': 'a1', 'season': draft},
            'plan': _plan('corrida'),
            'beforeAt': '2026-10-01T12:00:00Z',
            'afterAt': '2026-12-10T12:00:00Z',
            'compare': [
              {'label': 'Peso', 'unit': 'kg', 'before': 80, 'after': 77.5},
              {'label': 'Cintura', 'unit': 'cm', 'before': 90, 'after': null},
            ],
          }));
        }
        if (path.endsWith('/end')) {
          ended = true;
          return ok(season);
        }
        if (r.method == 'POST' && path.endsWith('/seasons')) {
          created = jsonDecode(r.body) as Map<String, Object?>;
          return ok(season);
        }
        return ok(_current(canManage: true, season: season));
      });
      await show(tester, 'Proposta da próxima temporada');
      expect(find.textContaining('−2,5', findRichText: true), findsOneWidget);
      await show(tester, 'Começar a próxima temporada');
      await tester.tap(find.text('Começar a próxima temporada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Começar'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(ended, isTrue);
      expect((created!['season'] as Map)['startDate'], _d(_today.add(const Duration(days: 28))));
    });

    testWidgets('nutricionista não vê sinal nem proposta', (tester) async {
      await pump(tester, 'nutritionist', 'a1', (r) {
        final path = r.url.path;
        if (path.endsWith('/catalog')) return ok(_catalog());
        if (path.endsWith('/progress')) {
          return ok({...progress(signal: {'week': 3, 'start': _d(_today), 'reasons': ['x']}), 'canManage': false});
        }
        return ok(_current(canManage: false, season: _season(2)));
      });
      expect(find.text('Sinal de semana leve'.toUpperCase()), findsNothing);
      expect(find.text('Deixar leve'), findsNothing);
    });
  });
}
