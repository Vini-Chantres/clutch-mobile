// Portados de FinanceTests.cs e FinanceClutchTests.cs do APP (financeiro do profissional e do
// aluno), mais a lógica pura dos textos e do gráfico.
import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/finance_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/finance/finance_charts.dart';
import 'package:clutch/finance/finance_models.dart';
import 'package:clutch/pages/finance/finance_mine_page.dart';
import 'package:clutch/pages/finance/finance_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/buttons.dart';
import 'package:clutch/widgets/finance/charge_sheet.dart';
import 'package:clutch/widgets/finance/charges_view.dart';
import 'package:clutch/widgets/finance/mode_picker.dart';
import 'package:clutch/widgets/finance/new_charge.dart';
import 'package:clutch/widgets/finance/pay_sheet.dart';
import 'package:clutch/widgets/finance/receiver_view.dart';
import 'package:clutch/widgets/finance/regua_view.dart';
import 'package:clutch/widgets/side_drawer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _hoje = DateTime(2026, 11, 10);
String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Map<String, Object?> _cobranca(String nome, String status, int dias, {String? id}) => {
  'id': id ?? 'c-$nome',
  'studentId': 's-$nome',
  'studentName': nome,
  'studentWhatsapp': '11988887777',
  'subscriptionId': null,
  'planName': 'Mensal',
  'description': 'Mensal · novembro',
  'competence': '2026-11-01',
  'dueDate': _d(_hoje.subtract(Duration(days: dias))),
  'amountCents': 18000,
  'discountCents': 0,
  'netCents': 18000,
  'status': status,
  'daysLate': dias > 0 ? dias : 0,
  'fineCents': dias > 0 ? 360 : 0,
  'interestCents': dias > 0 ? 192 : 0,
  'updatedCents': dias > 0 ? 18552 : 18000,
  'mode': 0,
  'method': 0,
  'paidOn': null,
  'paidCents': null,
  'paidWithCharges': false,
  'note': null,
  'reminderPaused': false,
  'lastContact': null,
  'lastContactAt': null,
  'suggestedTemplate': 'final',
};

Map<String, Object?> _studentCharge(
  String id,
  String desc,
  String competence,
  int dueOffset,
  String status, {
  int daysLate = 0,
  int net = 18000,
  int fine = 0,
  int interest = 0,
  int? updated,
  int? punctual,
  int mode = 0,
}) => {
  'id': id,
  'description': desc,
  'competence': competence,
  'dueDate': _d(_hoje.add(Duration(days: dueOffset))),
  'status': status,
  'daysLate': daysLate,
  'netCents': net,
  'fineCents': fine,
  'interestCents': interest,
  'updatedCents': updated ?? net,
  'punctualCents': punctual ?? net,
  'paidOn': null,
  'paidCents': null,
  'reportedPaid': false,
  'mode': mode,
};

Map<String, Object?> _mine(List<Map<String, Object?>> charges, {Map<String, Object?>? plan}) => {
  'professionalId': 'p',
  'professionalName': 'Aldemir Souza',
  'pixKey': 'chave@pix',
  'plan': plan,
  'charges': charges,
};

T _parse<T>(Map<String, Object?> j, T Function(Map<String, dynamic>) f) =>
    f(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

/// Monta o app em 390 px com a API de mentira; devolve as chamadas feitas.
Future<(List<http.Request>, FinanceApi)> _pump(
  WidgetTester tester,
  http.Response Function(http.Request) handler,
  Widget Function(FinanceApi api) child,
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
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Ana Souza', role: 'personal'));
  final auth = AuthState(store);
  await auth.initialize();
  final client = ApiClient(
    baseUrl: base,
    auth: auth,
    authApi: AuthApi(base, mock),
    language: ExerciseLanguage(prefs),
    billing: BillingGate(),
    client: mock,
  );
  final api = FinanceApi(client);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        Provider.value(value: client),
      ],
      child: MaterialApp.router(
        theme: buildTheme(Brightness.dark),
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(body: child(api)),
            ),
          ],
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return (calls, api);
}

Widget _scroll(Widget child) => SingleChildScrollView(padding: const EdgeInsets.all(16), child: child);

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  group('textos e números', () {
    test('dinheiro lê e escreve em reais', () {
      expect(FinanceText.parseCents('R\$ 1.234,56'), 123456);
      expect(FinanceText.parseCents('180'), 18000);
      expect(FinanceText.parseCents('180,5'), 18050);
      expect(FinanceText.parseCents('abc'), isNull);
      expect(FinanceText.parseCents('0'), isNull);
      expect(FinanceText.money(18552), 'R\$ 185,52');
      expect(FinanceText.money(123450), 'R\$ 1.234,50');
      expect(FinanceText.money(123450, withCents: false), 'R\$ 1.235');
      expect(FinanceText.amount(15390), '153,90');
      expect(FinanceText.matches('Júlia Pires', 'julia'), isTrue);
    });

    test('percentual, status e histórico em português', () {
      expect(FinanceText.percent(null), '—');
      expect(FinanceText.percent(12.34), '+12,3%');
      expect(FinanceText.percent(-4), '−4%');
      expect(FinanceText.decimal(2), '2');
      expect(FinanceText.decimal(0.033, 2), '0,03');
      final late = _parse(_cobranca('Eduardo Lima', 'atrasada', 32), Charge.fromJson);
      expect(FinanceText.statusLabel(late, _hoje), 'Atrasada 32 dias');
      final soon = _parse({..._cobranca('Ana', 'aberta', -1)}, Charge.fromJson);
      expect(FinanceText.statusLabel(soon, _hoje), 'Vence em 1 dia');
      expect(FinanceText.initials('Eduardo da Silva Lima'), 'EL');
      expect(
        FinanceText.describe(ChargeEvent(ChargeEventType.noticeSent, _hoje, channels: 'App,Email', byReminder: true)),
        'Aviso · App + E-mail · régua',
      );
      expect(FinanceText.describe(ChargeEvent(ChargeEventType.whatsAppOpened, _hoje)), 'Mensagem · WhatsApp aberto');
    });

    test('contadores por chip e o eixo do gráfico', () {
      const counts = ChargeCounts(attention: 2, late: 1, next7: 2, open: 3, paid: 1, all: 4);
      expect(['atencao', 'atrasada', 'vence7', 'aberta', 'paga', 'todas'].map(counts.of), [2, 1, 2, 3, 1, 4]);
      expect(FinanceCharts.niceMax(0), 10000);
      expect(FinanceCharts.niceMax(1800000), 2000000);
      expect(FinanceCharts.niceMax(2100000), 2500000);
      expect(FinanceCharts.niceMax(4200000), 5000000);
      expect(FinanceCharts.thousands(0), '0');
      expect(FinanceCharts.thousands(1250000), '12,5 mil');
      expect(FinanceCharts.thousands(1250000, compact: true), '12,5k');
      // Alternados somem contando do último; o atual nunca.
      expect([for (var i = 0; i < 5; i++) FinanceCharts.hiddenOnMobile(i, 5)], [false, true, false, true, false]);
      expect(FinanceCharts.hiddenOnMobile(3, 5, isNow: true), isFalse);
    });

    test('enums viajam como número e o PIX tira o prefixo data:', () {
      final c = _parse({
        ..._cobranca('Ana', 'paga', 0),
        'mode': 1,
        'method': 2,
        'paidOn': '2026-11-10',
      }, Charge.fromJson);
      expect(c.mode, FinanceMode.clutch);
      expect(c.method, FinanceMethod.cash);
      expect(FinanceText.howPays(c.mode, c.method), 'Clutch · Dinheiro');
      final req = CreateChargeRequest(
        's',
        'x',
        100,
        DateTime(2026, 11, 17),
        FinanceMethod.card,
        null,
        FinanceMode.outside,
      ).toJson();
      expect((req['method'], req['mode'], req['dueDate'], req['planId']), (1, 0, '2026-11-17', null));
      const pix = StudentPix('c', 'aberta', 100, 'br', 'data:image/png;base64,AAAA', null);
      expect(pix.qrData, 'AAAA');
    });

    test('prévia da régua troca as variáveis como a API', () {
      final text = FinanceReguaView.fill(
        'Oi {nome}, {valor} vence {vencimento}. {pagamento} {profissional}',
        professionalName: 'Rafa Lima',
        pixKey: '',
        today: _hoje,
      );
      expect(text, 'Oi Ana, R\$ 180,00 vence 10/11. Combine o pagamento direto com Rafa. Rafa');
      expect(FinanceReguaView.when(-3), 'D−3');
      expect(FinanceReguaView.when(0), 'D0');
      expect(FinanceReguaView.when(7), 'D+7');
    });
  });

  group('tela em 390 px', () {
    testWidgets('cobranças mostram a página da API com valores atualizados e contadores', (tester) async {
      final page = _parse({
        'items': [_cobranca('Eduardo Lima', 'atrasada', 32), _cobranca('Juliana Pires', 'hoje', 0)],
        'page': 1,
        'pageSize': 50,
        'total': 2,
        'counts': {'attention': 2, 'late': 1, 'next7': 2, 'open': 3, 'paid': 1, 'all': 4},
      }, ChargePage.fromJson);
      await _pump(tester, (_) => http.Response('', 404), (_) => _scroll(_charges(page)));

      expect(find.text('Eduardo Lima'), findsOneWidget);
      expect(find.text('Juliana Pires'), findsOneWidget);
      expect(find.text('R\$ 185,52'), findsOneWidget);
      expect(find.textContaining('Precisam de atenção 2', findRichText: true), findsOneWidget);
      expect(find.textContaining('Todas 4', findRichText: true), findsOneWidget);
      expect(find.textContaining(' / '), findsNothing, reason: 'uma página só não mostra paginação');
    });

    testWidgets('cobranças pedem à API filtro, busca e página', (tester) async {
      final page = _parse({
        'items': [for (var i = 1; i <= 50; i++) _cobranca('Aluno ${i.toString().padLeft(2, '0')}', 'atrasada', i)],
        'page': 1,
        'pageSize': 50,
        'total': 120,
        'counts': {'attention': 120, 'late': 120, 'next7': 0, 'open': 120, 'paid': 0, 'all': 120},
      }, ChargePage.fromJson);
      String? filter, search;
      int? asked;
      await _pump(
        tester,
        (_) => http.Response('', 404),
        (_) =>
            _scroll(_charges(page, onFilter: (f) => filter = f, onSearch: (s) => search = s, onPage: (n) => asked = n)),
      );

      expect(find.text('1 / 3'), findsOneWidget);
      await tester.ensureVisible(find.text('Próximos →'));
      await tester.tap(find.text('Próximos →'));
      expect(asked, 2);

      await tester.ensureVisible(find.textContaining('Pagas', findRichText: true));
      await tester.tap(find.textContaining('Pagas', findRichText: true));
      expect(filter, 'paga');

      await tester.enterText(find.byType(TextField).first, 'julia');
      await tester.pump(const Duration(milliseconds: 300));
      expect(search, 'julia');
    });

    testWidgets('aluno vê o valor atualizado, a chave Pix e avisa que pagou', (tester) async {
      final (calls, _) = await _pump(tester, (r) {
        if (r.method == 'POST' && r.url.path.endsWith('/avisar-pagamento')) return http.Response('', 204);
        return r.url.path == '/api/financeiro/meu'
            ? _ok([
                _mine(
                  [
                    _studentCharge(
                      'c1',
                      'Mensal · outubro',
                      '2026-10-01',
                      -32,
                      'atrasada',
                      daysLate: 32,
                      fine: 360,
                      interest: 192,
                      updated: 18552,
                    ),
                  ],
                  plan: {
                    'name': 'Mensal',
                    'priceCents': 18000,
                    'period': 0,
                    'dueDay': 8,
                    'includes': ['Treino'],
                    'state': 0,
                    'pausedUntil': null,
                  },
                ),
              ])
            : http.Response('', 404);
      }, (_) => const FinanceMinePage());

      expect(find.textContaining('Mensalidade de outubro em aberto', findRichText: true), findsOneWidget);
      expect(find.text('R\$ 185,52'), findsOneWidget);
      expect(find.text('chave@pix'), findsOneWidget);
      await tester.ensureVisible(_button('Avisar que paguei'));
      await tester.tap(_button('Avisar que paguei'));
      await tester.pump();
      await tester.pump();

      expect(calls.where((r) => r.url.path == '/api/financeiro/meu/cobrancas/c1/avisar-pagamento'), hasLength(1));
      expect(find.textContaining('Você avisou que pagou'), findsOneWidget);
    });

    testWidgets('nova cobrança escolhe um plano que preenche descrição e valor', (tester) async {
      Map<String, dynamic>? body;
      Charge? created;
      Map<String, Object?> plan(String id, String name, bool active) => {
        'id': id,
        'name': name,
        'priceCents': 123450,
        'period': 3,
        'dueDay': null,
        'includes': <String>[],
        'defaultMode': 0,
        'recurringCard': false,
        'active': active,
        'activeStudents': 0,
      };
      await _pump(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/financeiro/cobrancas') {
            body = jsonDecode(r.body) as Map<String, dynamic>;
            return _ok(_cobranca('Ana', 'aberta', -7));
          }
          return http.Response('', 404);
        },
        (api) => Builder(
          builder: (context) => TextButton(
            onPressed: () async => created = await showSideDrawer<Charge>(
              context,
              title: 'Nova cobrança',
              builder: (_) => FinanceNewCharge(
                api: api,
                students: const [FinanceStudent('s-ana', 'Ana')],
                plans: [
                  _parse(plan('p1', 'Pacote 10 aulas', true), FinancePlan.fromJson),
                  _parse(plan('p2', 'Antigo', false), FinancePlan.fromJson),
                ],
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Escolha…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sem plano (avulsa)'));
      await tester.pumpAndSettle();
      expect(find.text('Antigo'), findsNothing);
      await tester.tap(find.text('Pacote 10 aulas · R\$ 1.234,50').last);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Pacote 10 aulas'), findsOneWidget);
      await tester.ensureVisible(_button('Criar cobrança'));
      await tester.tap(_button('Criar cobrança'));
      await tester.pump();

      expect(body!['planId'], 'p1');
      expect(body!['amountCents'], 123450);
      expect(body!['description'], 'Pacote 10 aulas');
      expect(body!['studentId'], 's-ana');
      await tester.pumpAndSettle();
      expect(created?.studentName, 'Ana', reason: 'a janela fecha com a cobrança criada');
    });

    Map<String, Object?> clutchStudent() =>
        _mine([_studentCharge('c1', 'Mensal · novembro', '2026-11-01', 5, 'breve', punctual: 17100, mode: 1)]);

    testWidgets('aluno paga pelo Clutch por PIX dentro do app', (tester) async {
      await _pump(tester, (r) {
        if (r.url.path == '/api/financeiro/meu') return _ok([clutchStudent()]);
        if (r.method == 'POST' && r.url.path == '/api/financeiro/meu/cobrancas/c1/pix') {
          return _ok({
            'chargeId': 'c1',
            'status': 'aberta',
            'amountCents': 17100,
            'brCode': '00020126-codigo',
            'qrBase64': 'iVBORw0KGgo=',
            'expiresAt': '2026-11-10T15:00:00Z',
          });
        }
        return http.Response('', 404);
      }, (_) => const FinanceMinePage(pollEvery: Duration(hours: 1)));

      expect(find.text('R\$ 171,00'), findsOneWidget, reason: 'até o vencimento vale o desconto de pontualidade');
      expect(find.text('Avisar que paguei'), findsNothing);
      expect(find.text('chave@pix'), findsNothing);
      await tester.tap(_button('Pagar com PIX'));
      await tester.pump();
      await tester.pump();

      expect(find.bySemanticsLabel(RegExp('QR Code do PIX de R')), findsOneWidget);
      expect(find.text('00020126-codigo'), findsOneWidget);
      expect(find.textContaining('Aguardando o pagamento', findRichText: true), findsOneWidget);
      await tester.pumpWidget(const SizedBox()); // para a consulta do PIX
    });

    testWidgets('PIX já pago mostra a confirmação', (tester) async {
      await _pump(tester, (r) {
        if (r.url.path == '/api/financeiro/meu') return _ok([clutchStudent()]);
        if (r.method == 'POST') {
          return _ok({
            'chargeId': 'c1',
            'status': 'paga',
            'amountCents': 17100,
            'brCode': null,
            'qrBase64': null,
            'expiresAt': null,
          });
        }
        return http.Response('', 404);
      }, (_) => const FinanceMinePage());

      await tester.tap(_button('Pagar com PIX'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Pagamento de R\$ 171,00 confirmado'), findsOneWidget);
    });

    testWidgets('aluno vê todas as abertas e escolhe qual pagar', (tester) async {
      await _pump(tester, (r) {
        if (r.url.path == '/api/financeiro/meu') {
          return _ok([
            _mine([
              _studentCharge(
                'late',
                'Mensal · outubro',
                '2026-10-01',
                -9,
                'atrasada',
                daysLate: 9,
                fine: 360,
                interest: 54,
                updated: 18414,
              ),
              _studentCharge('clutch', 'Avaliação física', '2026-11-01', 5, 'breve', net: 9000, mode: 1),
            ]),
          ]);
        }
        return http.Response('', 404);
      }, (_) => const FinanceMinePage());

      expect(find.text('R\$ 184,14'), findsOneWidget, reason: 'a atrasada vem primeiro');
      expect(find.text('Também em aberto'), findsOneWidget);
      await tester.ensureVisible(find.text('Pagar esta'));
      await tester.tap(find.text('Pagar esta'));
      await tester.pump();

      expect(find.text('R\$ 90,00'), findsOneWidget);
      expect(_button('Pagar com PIX'), findsOneWidget);
      expect(find.text('Mensal · outubro'), findsOneWidget, reason: 'a atrasada continua na lista');
    });

    Map<String, Object?> receiver({required bool active, int? available, int debt = 0}) => {
      'available': true,
      'commissionPercent': 10,
      'active': active,
      'name': active ? 'Ana Souza' : null,
      'taxIdMasked': active ? '***.444.777-**' : null,
      'availableCents': available,
      'blockedCents': active ? 0 : null,
      'debtCents': debt,
      'payouts': <Object>[],
    };

    testWidgets('profissional ativa o recebimento', (tester) async {
      FinanceReceiver? current;
      Map<String, dynamic>? body;
      await _pump(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/financeiro/receber-pelo-clutch') {
            body = jsonDecode(r.body) as Map<String, dynamic>;
            return _ok(receiver(active: true, available: 0));
          }
          return http.Response('', 404);
        },
        (api) => _scroll(
          FinanceReceiverView(
            api: api,
            receiver: _parse(receiver(active: false), FinanceReceiver.fromJson),
            professionalName: 'Ana Souza',
            onChanged: (r) => current = r,
            onMessage: (_) {},
          ),
        ),
      );

      expect(find.textContaining('10%', findRichText: true), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '111.444.777-35');
      await tester.ensureVisible(_button('Ativar recebimento'));
      await tester.tap(_button('Ativar recebimento'));
      await tester.pump();

      expect(body, {'name': 'Ana Souza', 'taxId': '111.444.777-35'});
      expect(current!.active, isTrue);
      expect(current!.name, 'Ana Souza');
    });

    testWidgets('recebedor ativo saca e vê o aviso da dívida', (tester) async {
      Map<String, dynamic>? body;
      await _pump(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/financeiro/receber-pelo-clutch/saques') {
            body = jsonDecode(r.body) as Map<String, dynamic>;
            return _ok({
              'id': 'w',
              'amountCents': 15390,
              'feeCents': null,
              'status': 1,
              'receiptUrl': null,
              'createdAt': '2026-11-10T12:00:00Z',
            });
          }
          if (r.url.path == '/api/financeiro/receber-pelo-clutch') return _ok(receiver(active: true, available: 0));
          return http.Response('', 404);
        },
        (api) => _scroll(
          FinanceReceiverView(
            api: api,
            receiver: _parse(receiver(active: true, available: 15390, debt: 2000), FinanceReceiver.fromJson),
            onChanged: (_) {},
            onMessage: (_) {},
          ),
        ),
      );

      expect(find.text('R\$ 153,90'), findsOneWidget);
      expect(find.textContaining('R\$ 20,00', findRichText: true), findsOneWidget);
      await tester.ensureVisible(_button('Sacar'));
      await tester.tap(_button('Sacar'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Sacar').last); // confirma
      await tester.pumpAndSettle();

      expect(body, {'amountCents': 15390});
    });

    testWidgets('financeiro do profissional abre as cinco áreas sem estourar', (tester) async {
      final late = _cobranca('Eduardo Lima', 'atrasada', 32);
      final soon = _cobranca('Juliana Pires', 'aberta', -3);
      final summary = {
        'today': '2026-11-10',
        'receivedCents': 540000,
        'toReceiveCents': 180000,
        'toReceiveCount': 10,
        'lateThisMonthCents': 36000,
        'lateCents': 55200,
        'lateStudents': 3,
        'delinquencyPercent': 4.2,
        'expectedThisMonthCents': 756000,
        'mrrCents': 720000,
        'mrrGrowth12Percent': 18.5,
        'payingStudents': 40,
        'averageTicketCents': 18000,
        'vsLastMonthPercent': -2.1,
        'nextMonthForecastCents': 730000,
        'months': [
          for (var i = 0; i < 15; i++)
            {
              'year': 2026,
              'month': (i % 12) + 1,
              'kind': i < 12
                  ? 'past'
                  : i == 12
                  ? 'now'
                  : 'forecast',
              'receivedCents': i > 12 ? 0 : 500000 + i * 10000,
              'lateCents': i == 12 ? 36000 : 0,
              'toReceiveCents': i >= 12 ? 180000 : 0,
            },
        ],
        'late': [late],
        'next7Days': [soon],
        'revenueByPlan': [
          {'name': 'Mensal', 'monthlyCents': 540000, 'students': 30},
        ],
        'oneOffThisMonthCents': 30000,
        'growth': [
          for (var i = 0; i < 12; i++) {'year': 2026, 'month': i + 1, 'payingStudents': 28 + i},
        ],
        'newThisMonth': 3,
        'endedThisMonth': 1,
        'whatsAppQueue': 2,
      };
      final plan = {
        'id': 'p1',
        'name': 'Mensal',
        'priceCents': 18000,
        'period': 0,
        'dueDay': 5,
        'includes': ['Treino'],
        'defaultMode': 0,
        'recurringCard': false,
        'active': true,
        'activeStudents': 1,
      };
      final sub = {
        'id': 'a1',
        'studentId': 's',
        'studentName': 'Eduardo Lima',
        'planId': 'p1',
        'planName': 'Mensal',
        'period': 0,
        'priceCents': 18000,
        'dueDay': 5,
        'mode': 0,
        'method': 0,
        'startDate': '2026-01-05',
        'state': 0,
        'pausedUntil': null,
        'endedOn': null,
        'endReason': null,
        'reminderPaused': false,
        'nextDue': '2026-12-05',
      };
      final settings = {
        'finePercent': 2,
        'interestPercentPerMonth': 1,
        'punctualityDiscountPercent': 5,
        'pixKey': null,
        'sendHour': 9,
        'sendOnSunday': false,
        'autoReceipt': true,
        'steps': [
          for (final (o, n, t) in [
            (-3, 'Lembrete', 'lembrete'),
            (0, 'Vence hoje', 'hoje'),
            (7, 'Aviso final', 'final'),
          ])
            {
              'offset': o,
              'name': n,
              'on': true,
              'channels': ['App'],
              'template': t,
            },
        ],
        'templates': {'lembrete': 'Oi {nome}, {valor} vence {vencimento}.', 'hoje': 'Hoje', 'final': 'Final'},
      };
      final sent = <String>[];
      await _pump(tester, (r) {
        final path = r.url.path;
        if (path.endsWith('/mensagem')) {
          return _ok({
            'template': 'final',
            'text': 'Oi Eduardo, a mensalidade venceu.\nPix: chave',
            'whatsAppUrl': 'https://wa.me/5511988887777',
            'emailSubject': 'Mensalidade',
          });
        }
        if (path.endsWith('/avisos')) {
          sent.add((jsonDecode(r.body) as Map<String, dynamic>)['channel'] as String);
          return _ok({
            'text': 'x',
            'whatsAppUrl': null,
            'event': {
              'type': 1,
              'at': '2026-11-10T12:00:00Z',
              'step': null,
              'channels': 'App',
              'detail': 'Aviso final',
              'byReminder': false,
            },
          });
        }
        if (RegExp(r'^/api/financeiro/cobrancas/c-[^/]+$').hasMatch(path)) {
          return _ok({
            'charge': late,
            'events': [
              {
                'type': 0,
                'at': '2026-10-09T12:00:00Z',
                'step': null,
                'channels': null,
                'detail': null,
                'byReminder': true,
              },
            ],
          });
        }
        return switch (path) {
          '/api/financeiro/resumo' => _ok(summary),
          '/api/financeiro/cobrancas' => _ok({
            'items': [late, soon],
            'page': 1,
            'pageSize': 50,
            'total': 2,
            'counts': {'attention': 1, 'late': 1, 'next7': 1, 'open': 2, 'paid': 0, 'all': 2},
          }),
          '/api/financeiro/planos' => _ok([plan]),
          '/api/financeiro/assinaturas' => _ok([sub]),
          '/api/financeiro/regua' => _ok(settings),
          '/api/financeiro/receber-pelo-clutch' => _ok({
            'available': true,
            'commissionPercent': 10,
            'active': false,
            'name': null,
            'taxIdMasked': null,
            'availableCents': null,
            'blockedCents': null,
            'debtCents': 0,
            'payouts': <Object>[],
          }),
          _ => _ok(const <Object>[]),
        };
      }, (_) => const FinancePage());

      expect(find.text('FINANCEIRO · NOVEMBRO 2026'), findsOneWidget);
      expect(find.text('R\$ 5.400'), findsNWidgets(2)); // recebido no mês e receita do plano
      expect(find.byType(FinanceBarsChart), findsOneWidget);

      // "Cobrar" de quem está atrasado abre no WhatsApp (tem telefone) com o modelo sugerido.
      await tester.ensureVisible(_button('Cobrar').first);
      await tester.pumpAndSettle();
      await tester.tap(_button('Cobrar').first);
      await tester.pumpAndSettle();
      expect(_button('Abrir no WhatsApp'), findsOneWidget);
      expect(find.textContaining('Aviso final · sugerida'), findsOneWidget);
      expect(find.text('Cobrança criada · régua'), findsOneWidget);
      await tester.tap(find.text('App').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_button('Enviar no app'));
      await tester.tap(_button('Enviar no app'));
      await tester.pumpAndSettle();
      expect(sent, ['App']);
      expect(find.byType(FinanceChargeSheet), findsNothing, reason: 'app e e-mail fecham a janela');

      for (final (label, title) in [
        ('Cobranças', 'Mensalidades e avulsos de todos os alunos'),
        ('Planos', 'O que você vende e quem assina cada plano'),
        ('Régua', 'O que sai sozinho antes e depois do vencimento'),
        ('Receber', 'PIX no app, baixa automática e saque para a sua conta'),
      ]) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        if (label == 'Cobranças') {
          // O "⋯" abre o detalhe com as ações.
          await tester.ensureVisible(find.bySemanticsLabel('Mais opções de Eduardo Lima'));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel('Mais opções de Eduardo Lima'));
          await tester.pumpAndSettle();
          expect(find.text('Vencimento'), findsOneWidget);
          expect(_button('Mudar vencimento'), findsOneWidget);
          await tester.tap(_button('Registrar pagamento'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Com multa e juros', findRichText: true), findsOneWidget);
          Navigator.of(tester.element(find.byType(FinancePaySheet))).pop();
          await tester.pumpAndSettle();
        }
        if (label == 'Planos') {
          await tester.ensureVisible(find.text('Editar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Editar'));
          await tester.pumpAndSettle();
          expect(find.text('Editar plano'), findsOneWidget);
          Navigator.of(tester.element(find.text('Nome do plano'))).pop();
          await tester.pumpAndSettle();
          await tester.ensureVisible(_button('Gerenciar'));
          await tester.pumpAndSettle();
          await tester.tap(_button('Gerenciar'));
          await tester.pumpAndSettle();
          expect(_button('Pausar (férias, lesão)'), findsOneWidget);
          Navigator.of(tester.element(find.text('Régua de cobrança').last)).pop();
          await tester.pumpAndSettle();
        }
      }
      expect(find.text('Receba pelo app'), findsOneWidget);
    });

    testWidgets('mineFor separa o financeiro de um profissional', (tester) async {
      late FinanceApi api;
      await _pump(tester, (r) => _ok([_mine(const [])]), (a) {
        api = a;
        return const SizedBox();
      });
      final found = await tester.runAsync(() => api.mineFor('p'));
      final none = await tester.runAsync(() => api.mineFor('outro'));
      expect(found!.value!.professionalName, 'Aldemir Souza');
      expect(none!.isSuccess, isTrue);
      expect(none.value, isNull);
    });

    testWidgets('Pelo Clutch fica travado até ativar o recebimento', (tester) async {
      var mode = FinanceMode.outside;
      await _pump(
        tester,
        (_) => http.Response('', 404),
        (_) => _scroll(
          Column(
            children: [
              FinanceModePicker(mode: mode, clutchActive: false, onChanged: (m) => mode = m),
              FinanceModePicker(mode: FinanceMode.clutch, clutchActive: true, onChanged: (_) {}),
            ],
          ),
        ),
      );

      final chips = tester.widgetList<ChipButton>(find.byType(ChipButton)).toList();
      expect(chips[0].onPressed, isNull);
      expect(find.textContaining('ative o recebimento na aba Receber'), findsOneWidget);
      expect(chips[2].onPressed, isNotNull);
      expect(chips[2].selected, isTrue);
    });
  });
}

Widget _charges(
  ChargePage page, {
  ValueChanged<String>? onFilter,
  ValueChanged<String>? onSearch,
  ValueChanged<int>? onPage,
}) => StatefulBuilder(
  builder: (context, setState) {
    return FinanceChargesView(
      page: page,
      today: _hoje,
      filter: 'atencao',
      onFilter: onFilter ?? (_) {},
      search: '',
      onSearch: onSearch ?? (_) {},
      onPage: onPage ?? (_) {},
      onCharge: (_) {},
      onPay: (_) {},
      onDetail: (_) {},
      selected: const {},
      onSelected: (_) {},
    );
  },
);
