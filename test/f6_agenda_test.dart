import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/schedule_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/layout/pending_counts.dart';
import 'package:clutch/pages/schedule/agenda_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _iso(DateTime local) => offsetIso(local);

Map<String, Object?> _appt(String id, DateTime at,
        {String status = 'proposed', bool awaiting = false, bool respond = false, bool cancel = false,
        String? series, List<Map<String, Object?>> proposals = const []}) =>
    {
      'id': id, 'trainerId': 't', 'trainerName': 'Rui', 'studentId': 's1', 'studentName': 'Ana', 'status': status,
      'startsAt': _iso(at), 'durationMinutes': 45, 'location': 'Sala 2', 'notes': null,
      'awaitingMyAction': awaiting, 'canRespond': respond, 'canCancel': cancel, 'confirmedAt': null,
      'closedAt': null, 'closedByUserId': null, 'closedByName': null, 'closureReason': null,
      'seriesId': series, 'seriesDescription': series == null ? null : 'Toda semana', 'proposals': proposals,
    };

void main() {
  test('grade de 42 dias começa na segunda e cadência lê a opção', () {
    final days = agendaGridDays(DateTime(2026, 12, 15));
    expect(days, hasLength(42));
    expect(days.first, DateTime(2026, 11, 30)); // 1/12/2026 é terça
    expect(days.first.weekday, DateTime.monday);
    expect(agendaCadence('2:Weeks'), (2, 'Weeks'));
    expect(agendaCadence(''), (0, ''));
    expect(parseAgendaWhen('2026-12-08T14:30'), DateTime(2026, 12, 8, 14, 30));
    expect(parseAgendaWhen('2026-02-31T10:00'), isNull);
    expect(offsetIso(DateTime(2026, 1, 2, 3, 4)), startsWith('2026-01-02T03:04:00.0000000'));
  });

  test('Appointment lê o JSON completo e o parcial do início', () {
    final a = Appointment.fromJson(_appt('a', DateTime(2026, 12, 8, 9), proposals: [
      {'id': 'p', 'authorUserId': 'u', 'authorName': 'Rui', 'mine': true, 'startsAt': _iso(DateTime(2026, 12, 8, 9)),
        'durationMinutes': 45, 'createdAt': _iso(DateTime(2026, 12, 1))},
    ]));
    expect(a.durationMinutes, 45);
    expect(a.proposals.single.mine, isTrue);
    expect(a.day, DateTime(2026, 12, 8));
    final partial = Appointment.fromJson({'studentName': 'Ana', 'status': 'confirmed', 'startsAt': _iso(DateTime(2026))});
    expect(partial.isOpen, isTrue);
  });

  group('agenda em 390 px', () {
    Future<(List<http.Request>, PendingCounts)> pump(WidgetTester tester, http.Response Function(http.Request) handler,
        {String role = 'personal', AgendaPage page = const AgendaPage()}) async {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Rui', role: role));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      final pending = PendingCounts();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          Provider.value(value: api),
          ChangeNotifierProvider.value(value: pending),
        ],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: page))]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return (calls, pending);
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    http.Response fail(int code, String error) => http.Response.bytes(
        utf8.encode(jsonEncode({'error': error})), code, headers: {'content-type': 'application/json'});

    Future<void> see(WidgetTester t, Finder f) =>
        t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    // Os avisos ficam no topo da tela, como no APP.
    Future<void> up(WidgetTester t, Finder f) =>
        t.scrollUntilVisible(f, -200, scrollable: find.byType(Scrollable).first);

    final today = DateTime.now();
    final at = DateTime(today.year, today.month, today.day, 23, 0);

    testWidgets('convite pendente aparece no painel, aceitar confirma e acerta o badge', (tester) async {
      var accepted = false;
      final (calls, pending) = await pump(
          tester,
          (r) => switch ((r.method, r.url.path)) {
                ('GET', '/api/agenda') => ok({
                    'appointments': [_appt('a1', at, awaiting: true, respond: true, cancel: true, series: 'sr1')],
                    'blocks': [
                      {'id': 'b1', 'startsAt': _iso(DateTime(at.year, at.month, at.day, 12)),
                        'endsAt': _iso(DateTime(at.year, at.month, at.day, 13)), 'reason': 'Almoço'},
                    ],
                  }),
                ('GET', '/api/agenda/pendentes') =>
                  ok(accepted ? [] : [_appt('a1', at, awaiting: true, respond: true, cancel: true)]),
                ('GET', '/api/trainer/students') => ok([
                    {'studentId': 's1', 'name': 'Ana', 'email': 'a@a'},
                  ]),
                ('POST', '/api/agenda/a1/aceitar') => () {
                    accepted = true;
                    return ok(_appt('a1', at, status: 'confirmed'));
                  }(),
                _ => fail(404, 'Não encontrado.'),
              });
      expect(find.text('Agenda'), findsOneWidget);
      expect(find.text(' convite aguarda você', findRichText: true), findsNothing);
      expect(find.textContaining('convite aguarda você', findRichText: true), findsOneWidget);
      expect(pending.appointments, 1);
      await see(tester, find.text('Almoço'));
      expect(find.text('Almoço'), findsOneWidget);
      expect(find.text('Aguarda você'), findsNWidgets(2)); // painel + lista do dia
      expect(find.text('↻ Toda semana'), findsOneWidget);
      await see(tester, find.text('Marcar consulta'));
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Aceitar').last);
      await tester.tap(find.text('Aceitar').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.where((c) => c.method == 'POST').single.url.path, '/api/agenda/a1/aceitar');
      await up(tester, find.text('Consulta confirmada.'));
      expect(pending.appointments, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('recusar pede o motivo antes e envia', (tester) async {
      final (calls, _) = await pump(
          tester,
          (r) => switch ((r.method, r.url.path)) {
                ('GET', '/api/agenda') => ok({'appointments': [_appt('a1', at, awaiting: true, respond: true)], 'blocks': []}),
                ('GET', '/api/agenda/pendentes') => ok([]),
                ('GET', '/api/trainer/students') => ok([]),
                ('POST', '/api/agenda/a1/recusar') => ok(_appt('a1', at, status: 'declined')),
                _ => fail(404, 'Não encontrado.'),
              });
      await see(tester, find.text('Recusar'));
      await tester.tap(find.text('Recusar'));
      await tester.pump();
      expect(find.text('Motivo (opcional)'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'Viagem');
      await tester.ensureVisible(find.text('Recusar consulta'));
      await tester.tap(find.text('Recusar consulta'));
      await tester.pump(const Duration(milliseconds: 300));
      final post = calls.singleWhere((c) => c.method == 'POST');
      expect(jsonDecode(post.body), {'reason': 'Viagem'});
      await up(tester, find.text('Horário recusado.'));
      await see(tester, find.text('Você ainda não tem alunos vinculados.'));
    });

    testWidgets('vindo de Meus alunos: fila, observação de avaliação e convite', (tester) async {
      final (calls, _) = await pump(
          tester,
          (r) => switch ((r.method, r.url.path)) {
                ('GET', '/api/agenda') => ok({'appointments': [], 'blocks': []}),
                ('GET', '/api/agenda/pendentes') => ok([]),
                ('GET', '/api/trainer/students') => ok([
                    {'studentId': 's1', 'name': 'Ana', 'email': 'a@a'},
                    {'studentId': 's2', 'name': 'Bia', 'email': 'b@b'},
                  ]),
                ('POST', '/api/agenda') => ok(_appt('n', at)),
                _ => fail(404, 'Não encontrado.'),
              },
          page: const AgendaPage(students: ['s1', 's2', 'x'], kind: 'avaliacao', when: '2026-12-20T10:00'));
      await see(tester, find.text('Convidar'));
      expect(find.textContaining('alunos faltam', findRichText: true), findsOneWidget);
      expect(find.text('Avaliação física'), findsOneWidget);
      expect(find.text('20/12/2026 10:00'), findsOneWidget);
      await tester.ensureVisible(find.text('Convidar'));
      await tester.tap(find.text('Convidar'));
      await tester.pump(const Duration(milliseconds: 300));
      final body = jsonDecode(calls.singleWhere((c) => c.method == 'POST').body) as Map;
      expect(body['studentId'], 's1');
      expect(body['notes'], 'Avaliação física');
      expect(body['durationMinutes'], 60);
      expect((body['startsAt'] as String).startsWith('2026-12-20T10:00:00'), isTrue);
      // O próximo da fila já vem escolhido, logo após o horário anterior.
      expect(find.textContaining('aluno falta', findRichText: true), findsOneWidget);
      expect(find.text('20/12/2026 11:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aluno não vê marcar consulta', (tester) async {
      await pump(
          tester,
          (r) => switch (r.url.path) {
                '/api/agenda' => ok({'appointments': [], 'blocks': []}),
                '/api/agenda/pendentes' => ok([]),
                _ => fail(404, 'Não encontrado.'),
              },
          role: 'student');
      expect(find.text('Marcar consulta'), findsNothing);
      await see(tester, find.text('Nada marcado neste dia.'));
      expect(tester.takeException(), isNull);
    });
  });
}
