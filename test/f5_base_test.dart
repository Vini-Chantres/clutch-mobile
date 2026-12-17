import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/assessment_api.dart';
import 'package:clutch/assessment/assessment_models.dart';
import 'package:clutch/assessment/presencial_catalog.dart';
import 'package:clutch/assessment/presencial_session.dart';
import 'package:clutch/assessment/self_assessment.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/assessment/photo_cropper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

Future<ApiClient> _client(MockClient mock) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('https://clutch.test/');
  final auth = AuthState(MemorySessionStore());
  await auth.initialize();
  return ApiClient(
      baseUrl: base,
      auth: auth,
      authApi: AuthApi(base, mock),
      language: ExerciseLanguage(prefs),
      billing: BillingGate(),
      client: mock);
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

Avaliacao _avaliacao({
  String? objetivo,
  bool contraindicacao = false,
  required DateTime assessedAt,
  List<String> patologias = const [],
  List<MedicamentoView> medicamentos = const [],
  List<DorView> dores = const [],
  CompositionView? composition,
  PresencialView? presencial,
  int version = 1,
}) =>
    Avaliacao(
      id: 'a1',
      version: version,
      ownerId: 'o1',
      createdById: 'c1',
      createdByName: 'Maria',
      objetivo: objetivo,
      contraindicacaoMedica: contraindicacao,
      assessedAt: assessedAt,
      patologias: patologias,
      medicamentos: medicamentos,
      dores: dores,
      composition: composition,
      presencial: presencial,
    );

void main() {
  // Port do SelfAssessmentCatalogTests do APP.
  group('autoavaliação', () {
    test('quadril é essencial só para mulher e as essenciais vêm primeiro', () {
      expect(SelfAssessmentCatalog.order(true).take(4).map((m) => m.key), ['pescoco', 'cintura', 'abdomen', 'quadril']);
      // Homem: o quadril vira extra e vai para depois das essenciais.
      expect(SelfAssessmentCatalog.order(false).take(4).map((m) => m.key), ['pescoco', 'cintura', 'abdomen', 'quadril']);
      expect(SelfAssessmentCatalog.isEssential(SelfAssessmentCatalog.measures.singleWhere((m) => m.key == 'quadril'), false),
          isFalse);
    });

    test('faixas seguem o ACE', () {
      expect(SelfAssessmentCatalog.zoneOf(27.9, true), 'Média');
      expect(SelfAssessmentCatalog.zoneOf(10, true), 'Essencial');
      expect(SelfAssessmentCatalog.zoneOf(15, false), 'Fitness');
      expect(SelfAssessmentCatalog.zoneOf(40, false), 'Alta');
    });

    test('dia ruim para o personal', () {
      expect(SelfAssessmentCatalog.badDay(3, 2, 7), isTrue);
      expect(SelfAssessmentCatalog.badDay(7, 7, 7), isTrue);
      expect(SelfAssessmentCatalog.badDay(7, 2, 4.5), isTrue);
      expect(SelfAssessmentCatalog.badDay(7, 6, 5), isFalse);
    });

    test('pares direito e esquerdo; RFM', () {
      expect(SelfAssessmentCatalog.pairOf('braco_d'), 'braco_e');
      expect(SelfAssessmentCatalog.pairOf('pant_e'), 'pant_d');
      expect(SelfAssessmentCatalog.pairOf('cintura'), isNull);
      expect(SelfAssessmentCatalog.relativeFatMass(true, 165, 75), 32);
      expect(SelfAssessmentCatalog.relativeFatMass(false, null, 75), isNull);
    });

    test('rascunho usa as chaves PascalCase do JsonSerializer do APP', () {
      final d = SelfAssessmentDraft()
        ..step = 3
        ..pains = [PainEntry(region: 'lombar', label: 'Lombar', intensity: 5)]
        ..measures = {'cintura': 80}
        ..done = {'cintura'};
      final json = jsonDecode(d.serialize()) as Map<String, dynamic>;
      expect(json['Step'], 3);
      expect((json['Pains'] as List).single['Region'], 'lombar');
      final back = SelfAssessmentDraft.tryParse(d.serialize())!;
      expect(back.measured('cintura'), 80);
      expect(back.measured('pescoco'), isNull);
      expect(back.pains.single.intensity, 5);
      expect(SelfAssessmentDraft.tryParse('{quebrado'), isNull);
    });
  });

  // Port do PresencialSessionTests do APP.
  group('presencial', () {
    PresencialSession session([String? sex = 'F']) => PresencialSession()
      ..avaliado = AvaliadoView('Danielle Souza', sex, 34, 165)
      ..draft.sel = ['comp', 'med', 'forca']
      ..draft.method = 'p3';

    void type(PresencialSession s, String digits) {
      for (final ch in digits.split('')) {
        s.key(ch);
      }
    }

    test('campo de 1 casa avança ao digitar a decimal', () {
      final s = session()..currentSection = 'comp';
      s.meta['peso'] = const FieldMeta('Peso', 'kg', 1);
      s.activate('peso');
      type(s, '68,4');
      expect(s.numOf('peso'), 68.4);
      expect(s.activeKey, 'altura', reason: 'o próximo campo vazio da seção');
    });

    test('dobras em rodízio antes da 2ª leitura; 3ª só com diferença > 5%', () {
      final s = session()
        ..currentSection = 'comp'
        ..setNum('peso', 68.4)
        ..setNum('altura', 165);
      final order = PresencialFields.order(s, 'comp');
      expect(order.where((k) => k.startsWith('sf_')), ['sf_tr_1', 'sf_si_1', 'sf_cx_1', 'sf_tr_2', 'sf_si_2', 'sf_cx_2']);
      s
        ..setNum('sf_tr_1', 20)
        ..setNum('sf_tr_2', 22);
      expect(PresencialFields.order(s, 'comp'), contains('sf_tr_3'));
      expect(PresencialFields.siteValue(s, 'tr'), 21);
      s.setNum('sf_tr_3', 20.5);
      expect(PresencialFields.siteValue(s, 'tr'), 20.5, reason: 'mediana das 3');
    });

    test('OK grava; C e X esvaziam', () {
      final s = session()..currentSection = 'forca';
      s.meta['push'] = const FieldMeta('Flexões', 'reps', 0);
      s.activate('push');
      type(s, '18');
      s.key('OK');
      expect(s.numOf('push'), 18);
      s
        ..activate('push')
        ..key('C')
        ..key('X');
      expect(s.numOf('push'), isNull);
    });

    test('o pedido leva só o que foi preenchido', () {
      final s = session()
        ..draft.obj = 'emag'
        ..setNum('peso', 68.4)
        ..setNum('sf_tr_1', 20)
        ..setNum('sf_tr_2', 20)
        ..setNum('sf_si_1', 16)
        ..setNum('m_cintura', 74)
        ..setNum('push', 18);
      s.draft.lesoes['joelhoE'] = 'antiga';
      s.draft.metas.add('Cintura abaixo de 72 cm');
      s.draft.proxSemanas = 8;

      final r = PresencialFields.toUpdate(s, 3);
      expect(r.expectedVersion, 3);
      expect(r.finalize, isTrue);
      expect(r.objetivo, 'Perder gordura');
      expect(r.composition!.weight, 68.4);
      expect(r.composition!.waist, 74);
      expect(r.dores.single.region, 'joelhoE');
      expect(r.dores.single.antiga, isTrue);
      final p = r.presencial!;
      expect(p.metodo, 'Pollock3');
      expect(p.densidade, 'Siri');
      expect(p.dobras.map((d) => d.site), ['Triceps', 'Suprailiaca']);
      expect(p.dobras[1].second, isNull);
      expect(p.testes.where((t) => t.tipo == 'flexao').single.valores['reps'], 18);
      expect(p.secoes, ['comp', 'med', 'forca']);
      expect(p.secoesPuladas, isEmpty);
      expect(p.proximaAvaliacaoEm, _today().add(const Duration(days: 56)));
      expect((p.dadosClinicos!['parq'] as List).length, 7);
      // O JSON que sai é o contrato da API.
      final json = r.toJson();
      expect((json['presencial'] as Map)['proximaAvaliacaoEm'], isA<String>());
      expect(jsonEncode(json), isNotEmpty);
    });

    test('seção marcada sem dado vai como pulada', () {
      final s = session()..setNum('peso', 70);
      expect(PresencialFields.toUpdate(s, 1).presencial!.secoesPuladas, ['med', 'forca']);
    });

    test('diferença grande para a última avaliação', () {
      final s = session()
        ..last = _avaliacao(
          assessedAt: DateTime.now().subtract(const Duration(days: 60)),
          composition: const CompositionView(weight: 70, height: 165, waist: 80, bodyFatPercent: 25),
        )
        ..setNum('peso', 72)
        ..setNum('m_cintura', 75.5);
      expect(s.bigChange('peso'), isFalse, reason: '2 kg não passa de 3');
      expect(s.bigChange('m_cintura'), isTrue, reason: 'tronco: mais de 4 cm');
      expect(s.lastValue('m_cintura'), 80);
    });

    test('presencial salva reabre e salva de volta os mesmos dados', () {
      final clinico = {
        'v': 1, 'parq': [false, true, false, false, false, false, false], 'status': 'ativo', 'freq': 3,
        'objetivo': 'emag', 'treino': 'musc', 'sono': 'bom', 'estresse': 4, 'preparo': ['jejum'],
        'mobilidade': {'ombro': 'ok'}, 'postura': ['Ombro alto D'], 'agachamento': ['Calcanhar sobe'],
        'rmExercicio': 'Supino', 'cardio': 'c3k',
      };
      TesteView teste(String tipo, Map<String, dynamic> valores) => TesteView('t', tipo, valores, null, null);
      final presencial = PresencialView(
        secoes: const ['saude', 'comp', 'med', 'forca', 'cardio'],
        predefinicao: 'padrao',
        metas: const ['Perder 4 kg'],
        recado: 'Bom trabalho',
        proximaAvaliacaoEm: DateTime(2026, 9, 29),
        dobras: const [
          DobraView('Triceps', 20, 22, 21, 21, false),
          DobraView('Suprailiaca', 15, 15, null, 15, false),
          DobraView('Coxa', 25, null, null, 25, false),
        ],
        testes: [
          teste('pa', {'s1': 120, 'd1': 80, 's2': 118, 'd2': 78}),
          teste('flexao', {'reps': 12, 'joelhos': 1}),
          teste('rm', {'carga': 60, 'reps': 5, 'texto': 'Supino'}),
          teste('corrida3000', {'segundos': 905, 'fc': 170}),
        ],
        dadosClinicos: clinico,
      );
      final a = _avaliacao(
        version: 3,
        objetivo: 'Perder gordura',
        contraindicacao: true,
        assessedAt: DateTime.utc(2026, 9, 1, 12).toLocal(),
        patologias: const ['Hipertensão', 'Enxaqueca'],
        medicamentos: const [MedicamentoView('m', 'Anti-hipertensivo', 'Losartana 50 mg', null)],
        dores: const [DorView('d1', 'lombar', 'Lombar', 6, 'piora sentado'), DorView('d2', 'joelhoD', 'Joelho D', 0, null, true)],
        composition: const CompositionView(
            weight: 68.4, height: 165, neck: 32, waist: 74, hip: 98, armRight: 29, thighRight: 55,
            bodyFatMethod: 'Pollock3', densityFormula: 'Brozek'),
        presencial: presencial,
      );

      final s = PresencialSession()
        ..avaliado = const AvaliadoView('Danielle Souza', 'F', 34, 165)
        ..date = DateTime(2026, 9, 1);
      s.draft = PresencialFields.fromAvaliacao(a);
      final r = PresencialFields.toUpdate(s, a.version);

      expect(r.expectedVersion, 3);
      expect(r.objetivo, 'Perder gordura');
      expect(r.contraindicacaoMedica, isTrue);
      expect(r.patologias, unorderedEquals(['Hipertensão', 'Enxaqueca']));
      expect(r.medicamentos.single.nome, 'Anti-hipertensivo');
      expect(r.medicamentos.single.dosagem, 'Losartana 50 mg');
      expect([for (final d in r.dores) d.toJson()], [
        DorInput('lombar', PresencialCatalog.painName('lombar'), 6, 'piora sentado', false).toJson(),
        DorInput('joelhoD', PresencialCatalog.painName('joelhoD'), 0, null, true).toJson(),
      ]);
      expect(r.composition!.weight, 68.4);
      expect(r.composition!.waist, 74);
      expect(r.composition!.hip, 98);
      expect(r.composition!.armRight, 29);
      expect(r.physical!.bloodPressure, '119/79');

      final p = r.presencial!;
      expect(p.secoes, ['saude', 'comp', 'med', 'forca', 'cardio']);
      expect(p.metodo, 'Pollock3');
      expect(p.densidade, 'Brozek');
      expect(p.metas, ['Perder 4 kg']);
      expect(p.recado, 'Bom trabalho');
      expect(p.proximaAvaliacaoEm, DateTime(2026, 9, 29), reason: 'a próxima conta da data da avaliação, não de hoje');
      expect([for (final d in p.dobras) d.toJson()], [
        const DobraInput('Triceps', 20, 22, 21).toJson(),
        const DobraInput('Suprailiaca', 15, 15, null).toJson(),
        const DobraInput('Coxa', 25, null, null).toJson(),
      ]);
      expect(p.testes.singleWhere((t) => t.tipo == 'flexao').valores['joelhos'], 1);
      expect(p.testes.singleWhere((t) => t.tipo == 'rm').texto, 'Supino');
      expect(p.testes.singleWhere((t) => t.tipo == 'corrida3000').valores['segundos'], 905);
      expect(p.testes.singleWhere((t) => t.tipo == 'pa').valores, hasLength(4));
      final doc = p.dadosClinicos!;
      expect(doc['status'], 'ativo');
      expect(doc['freq'], 3);
      expect((doc['parq'] as List)[1], isTrue);
      expect((doc['postura'] as List).first, 'Ombro alto D');
      expect((doc['mobilidade'] as Map)['ombro'], 'ok');
      expect(doc['cardio'], 'c3k');
    });

    test('rascunho em JSON camelCase ida e volta (o mesmo do site)', () {
      final s = PresencialSession()
        ..setNum('peso', 70.5)
        ..draft.pa2 = true
        ..draft.parq[2] = true
        ..draft.eva['lombar'] = 4;
      final json = s.draft.serialize();
      expect(json, contains('"pa2":true'));
      final back = PresencialDraft.tryParse(json)!;
      expect(back.num['peso'], 70.5);
      expect(back.parq, [false, false, true, false, false, false, false]);
      expect(back.eva['lombar'], 4);
      expect(PresencialDraft.tryParse('[]'), isNull);
    });

    test('formato pt-BR do teclado', () {
      expect(PresencialSession.format(68.4, 1), '68,4');
      expect(PresencialSession.format(70, 1), '70');
      expect(PresencialSession.format(18.5, 0), '19');
    });
  });

  group('API', () {
    test('modelos leem o JSON da API', () {
      final a = Avaliacao.fromJson({
        'id': 'a', 'version': 2, 'ownerId': 'o', 'createdById': 'c', 'createdByName': 'Bia',
        'assessedAt': '2026-11-01T10:00:00+00:00', 'patologias': ['Asma / DPOC'],
        'medicamentos': [], 'dores': [], 'vo2Stages': [], 'fotos': [
          {'id': 'f', 'grupo': 'frente', 'legenda': null, 'url': 'https://x', 'sortOrder': 0},
        ],
        'createdByRole': 'nutritionist', 'origem': 'autoavaliacao', 'canEdit': true,
        'composition': {'weight': 70, 'bodyFatPercent': 18.4, 'bodyFatMethod': 'Pollock7'},
        'presencial': {
          'secoes': ['comp'], 'secoesPuladas': [], 'metas': [], 'dobras': [], 'riscosAutomaticos': [], 'zonasFc': [],
          'proximaAvaliacaoEm': '2026-12-01', 'betabloqueador': false,
          'testes': [{'id': 't', 'tipo': 'cooper', 'valores': {'metros': 2400}, 'resultado': 42.1, 'classificacao': 'Boa',
            'percentil': {'valor': 62, 'rotulo': '62', 'fonte': 'ACSM', 'populacao': 'Homens 30–39'}}],
        },
      });
      expect(a.createdByLabel, 'Criada por Bia · Nutricionista');
      expect(a.isSelfAssessment, isTrue);
      expect(a.composition!.bodyFatPercent, 18.4);
      expect(a.fotos.single.grupo, 'frente');
      expect(a.presencial!.proximaAvaliacaoEm, DateTime(2026, 12, 1));
      expect(a.presencial!.teste('cooper')!.valor('metros'), 2400);
      expect(a.presencial!.teste('cooper')!.percentil!.rotulo, '62');
    });

    test('retroativa vai no cabeçalho; PDF volta em bytes; latest aceita data nula', () async {
      final seen = <http.BaseRequest>[];
      final client = await _client(MockClient((req) async {
        seen.add(req);
        if (req.url.path.endsWith('/pdf')) return http.Response.bytes([37, 80, 68, 70], 200);
        if (req.url.path.endsWith('/latest')) return _ok(null);
        return http.Response('', 204);
      }));
      final acting = AssessmentActingContext.instance;
      final api = AssessmentApi(client);
      acting.retroactiveId = 'r1';
      final pdf = await api.downloadPdf('a1');
      expect(pdf.value, [37, 80, 68, 70]);
      expect(seen.last.method, 'POST');
      expect(seen.last.headers[AssessmentActingContext.header], 'r1');
      acting.retroactiveId = null;
      final latest = await api.getLatest('s1');
      expect(latest.isSuccess, isTrue);
      expect(latest.value, isNull);
      expect(seen.last.headers.containsKey(AssessmentActingContext.header), isFalse);
      expect(seen.last.url.query, 'studentId=s1');
      expect((await api.discardDraft('a1')).isSuccess, isTrue);
      expect(seen.last.method, 'DELETE');
    });
  });

  group('enquadrar foto', () {
    test('quadro 3:4; abre cobrindo; zoom vai de caber inteira a 4x cobrir; girar recentra', () {
      expect(kCropOutWidth * 4, kCropOutHeight * 3);
      final t = CropTransform(4000, 3000)..frame = const Size(300, 400);
      t.fill();
      expect(t.s, closeTo(400 / 3000, 1e-9), reason: 'paisagem cobre o quadro pela altura');
      t.zoom = 0;
      expect(t.s, closeTo(300 / 4000, 1e-9));
      t.zoom = 100;
      expect(t.s, closeTo(4 * 400 / 3000, 1e-9));
      t
        ..tx = 99999
        ..clamp();
      expect(t.tx, (4000 * t.s - 300).abs() / 2);
      t.rotate();
      expect((t.rot, t.tx, t.ty), (90, 0.0, 0.0));
      expect(t.s, closeTo(300 / 3000, 1e-9), reason: 'deitada, o lado de 3000 vira a largura');
    });

    testWidgets('corte sai em 960×1280', (tester) async {
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 30), Paint()..color = const Color(0xFF808080));
        final img = await rec.endRecording().toImage(40, 30);
        final t = CropTransform(40, 30)..frame = const Size(300, 400);
        t.fill();
        final bytes = await renderCrop(img, t, const Color(0xFF262120));
        final decoded = await (await ui.instantiateImageCodec(bytes!)).getNextFrame();
        expect((decoded.image.width, decoded.image.height), (kCropOutWidth, kCropOutHeight));
      });
    });

    testWidgets('foto ilegível não pode ser usada', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: PhotoCropper(source: Uint8List.fromList([1, 2, 3]), title: 'frente')),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('Não foi possível ler a foto.'), findsOneWidget);
      expect(find.text('Enquadrar · frente'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
