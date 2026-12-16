import 'dart:convert';

import '../app/format.dart';

// `SelfAssessment.cs` + `PainEntry.cs`: catálogo, contas e rascunho da autoavaliação (PROMPT 6).
// A API recalcula o % pela fita.

/// Uma medida da fita. [essential]: "both" = essencial para os dois sexos, "F" = só para
/// mulher (quadril), nulo = extra. [side] marca o lado dos membros ("dir"/"esq").
class SelfMeasure {
  const SelfMeasure(this.key, this.name, this.trunk, this.essential, this.side, this.where, this.how, this.defaultValue);
  final String key, name;
  final bool trunk;
  final String? essential, side;
  final String where;
  final List<String> how;

  /// `Default` do C#.
  final double defaultValue;
}

abstract final class SelfAssessmentCatalog {
  static const measures = [
    SelfMeasure('pescoco', 'Pescoço', true, 'both', null, 'Logo abaixo do gogó, com a fita levemente inclinada para a frente.',
        ['Olhe para a frente, ombros soltos', 'Fita encostada, sem apertar a pele'], 35),
    SelfMeasure('cintura', 'Cintura', true, 'both', null, 'Na parte mais fina da barriga, entre a última costela e o umbigo.',
        ['Fita paralela ao chão', 'Solte o ar normalmente e meça', 'Não encolha a barriga'], 80),
    SelfMeasure('abdomen', 'Abdômen', true, 'both', null, 'Na altura do umbigo, com a barriga relaxada.',
        ['Fita paralela ao chão', 'Meça ao fim de uma expiração'], 88),
    SelfMeasure('quadril', 'Quadril', true, 'F', null, 'Na parte mais larga do bumbum, com os pés juntos.',
        ['Use um espelho de lado para conferir a fita', 'Fita paralela ao chão'], 100),
    SelfMeasure('peito', 'Peitoral', true, null, null, 'Na linha dos mamilos, braços soltos ao lado do corpo.',
        ['Meça ao fim de uma expiração normal'], 95),
    SelfMeasure('braco_d', 'Braço D', false, null, 'dir', 'No meio do braço direito, entre o ombro e o cotovelo.',
        ['Braço solto, sem contrair', 'Marque o meio com uma caneta na 1ª vez'], 30),
    SelfMeasure('braco_e', 'Braço E', false, null, 'esq', 'Agora o braço esquerdo, no mesmo ponto do direito.',
        ['Braço solto, sem contrair', 'Passe a fita com a mão direita'], 30),
    SelfMeasure('coxa_d', 'Coxa D', false, null, 'dir', 'Na coxa direita, logo abaixo do bumbum, na parte mais grossa.',
        ['Em pé, peso nas duas pernas'], 56),
    SelfMeasure('coxa_e', 'Coxa E', false, null, 'esq', 'Agora a coxa esquerda, na mesma altura da direita.',
        ['Em pé, peso nas duas pernas'], 56),
    SelfMeasure('pant_d', 'Panturrilha D', false, null, 'dir', 'Na parte mais grossa da panturrilha direita.',
        ['Em pé, peso nas duas pernas'], 37),
    SelfMeasure('pant_e', 'Panturrilha E', false, null, 'esq', 'Na parte mais grossa da panturrilha esquerda.',
        ['Em pé, peso nas duas pernas'], 37),
  ];

  static const goals = [
    (key: 'emag', label: 'Perder gordura'),
    (key: 'hiper', label: 'Ganhar massa'),
    (key: 'cond', label: 'Condicionamento'),
    (key: 'saude', label: 'Saúde e dor'),
  ];

  static bool isEssential(SelfMeasure m, bool female) => m.essential == 'both' || (female && m.essential == 'F');

  /// Essenciais primeiro, depois as extras, cada grupo na ordem do catálogo.
  static List<SelfMeasure> order(bool female) => [
        ...measures.where((m) => isEssential(m, female)),
        ...measures.where((m) => !isEssential(m, female)),
      ];

  /// Par do outro lado (braco_d ↔ braco_e), para o aviso de lados diferentes.
  static String? pairOf(String key) => key.endsWith('_d')
      ? '${key.substring(0, key.length - 1)}e'
      : key.endsWith('_e')
          ? '${key.substring(0, key.length - 1)}d'
          : null;

  /// Faixas de % de gordura (ACE). O último limite só fecha a barra.
  static List<({double from, double to, String label})> zones(bool female) => female
      ? const [
          (from: 8, to: 14, label: 'Essencial'), (from: 14, to: 21, label: 'Atleta'), (from: 21, to: 25, label: 'Fitness'),
          (from: 25, to: 32, label: 'Média'), (from: 32, to: 45, label: 'Alta'),
        ]
      : const [
          (from: 2, to: 6, label: 'Essencial'), (from: 6, to: 14, label: 'Atleta'), (from: 14, to: 18, label: 'Fitness'),
          (from: 18, to: 25, label: 'Média'), (from: 25, to: 36, label: 'Alta'),
        ];

  static String zoneOf(double fat, bool female) {
    final z = zones(female);
    for (final x in z) {
      if (fat >= x.from && fat < x.to) return x.label;
    }
    return fat < z.first.from ? z.first.label : z.last.label;
  }

  /// RFM: mulher 76 − 20·altura/cintura; homem 64 − 20·altura/cintura. Só referência.
  /// `Math.Round(x, 1)` do .NET (meio vai para o par).
  static double? relativeFatMass(bool female, double? height, double? waist) {
    if (height == null || height <= 0 || waist == null || waist <= 0) return null;
    return roundHalfEven(((female ? 76 : 64) - 20 * height / waist) * 10) / 10;
  }

  /// Versão do texto de consentimento da estimativa pela foto (vai para a API ao finalizar).
  static const photoConsentVersion = '2026-10-25';

  static const photoConsentText =
      'Autorizo enviar minhas fotos de frente e de lado a um serviço de análise de imagem, só para estimar meu % de gordura. Elas não são usadas para mais nada.';

  /// Dia ruim, para o personal: energia ≤ 3, dor muscular ≥ 7 ou sono abaixo de 5 h.
  static bool badDay(int energy, int soreness, double sleep) => energy <= 3 || soreness >= 7 || sleep < 5;
}

/// Estado mutável de uma dor no mapa corporal. Vira `DorInput` ao salvar.
class PainEntry {
  PainEntry({this.region = '', this.label = '', this.intensity = 0, this.note});
  String region, label;
  int intensity;
  String? note;

  Map<String, dynamic> toJson() => {'Region': region, 'Label': label, 'Intensity': intensity, 'Note': note};
  factory PainEntry.fromJson(Map<String, dynamic> j) => PainEntry(
      region: j['Region'] as String? ?? '',
      label: j['Label'] as String? ?? '',
      intensity: (j['Intensity'] as num?)?.toInt() ?? 0,
      note: j['Note'] as String?);
}

/// Estado do passo a passo, guardado como rascunho na avaliação não finalizada. O APP grava com o
/// `JsonSerializer` sem opções: chaves em PascalCase e leitura que diferencia maiúsculas.
/// Medida só vale depois de "Próxima" ou de mexer: [done]; pulada em [skipped].
class SelfAssessmentDraft {
  int step = 0;
  String? measureKey;

  String? goal;
  List<PainEntry> pains = [];
  List<String> conditions = [];
  bool medico = false;
  bool remedio = false;
  String? remedioText;
  bool cirurgia = false;
  String? cirurgiaText;
  bool mudou = false;
  String? mudouText;

  String? sex;
  double weight = 70;
  double height = 170;
  Map<String, double> measures = {};
  Set<String> done = {};
  Set<String> skipped = {};

  bool scale = false;
  double? scaleFat, scaleMuscle, scaleWater;
  int? scaleVisceral;

  int energy = 7;
  int fatigue = 4;
  int soreness = 3;
  double sleep = 7;
  String? note;

  bool photoEstimate = false;
  bool photoConsent = false;

  double? measured(String key) => done.contains(key) ? measures[key] : null;

  Map<String, dynamic> toJson() => {
        'Step': step, 'MeasureKey': measureKey, 'Goal': goal,
        'Pains': [for (final p in pains) p.toJson()],
        'Conditions': conditions, 'Medico': medico, 'Remedio': remedio, 'RemedioText': remedioText,
        'Cirurgia': cirurgia, 'CirurgiaText': cirurgiaText, 'Mudou': mudou, 'MudouText': mudouText,
        'Sex': sex, 'Weight': weight, 'Height': height, 'Measures': measures,
        'Done': [...done], 'Skipped': [...skipped],
        'Scale': scale, 'ScaleFat': scaleFat, 'ScaleMuscle': scaleMuscle, 'ScaleWater': scaleWater,
        'ScaleVisceral': scaleVisceral,
        'Energy': energy, 'Fatigue': fatigue, 'Soreness': soreness, 'Sleep': sleep, 'Note': note,
        'PhotoEstimate': photoEstimate, 'PhotoConsent': photoConsent,
      };

  String serialize() => jsonEncode(toJson());

  /// JSON quebrado ou de outro formato = sem rascunho.
  static SelfAssessmentDraft? tryParse(String? json) {
    if (json == null || json.trim().isEmpty) return null;
    try {
      final j = jsonDecode(json);
      if (j is! Map<String, dynamic>) return null;
      List<String> strs(Object? v) => [for (final x in (v as List?) ?? const []) if (x is String) x];
      double? dn(Object? v) => (v as num?)?.toDouble();
      int? i(Object? v) => (v as num?)?.toInt();
      return SelfAssessmentDraft()
        ..step = i(j['Step']) ?? 0
        ..measureKey = j['MeasureKey'] as String?
        ..goal = j['Goal'] as String?
        ..pains = [for (final p in (j['Pains'] as List?) ?? const []) PainEntry.fromJson(p as Map<String, dynamic>)]
        ..conditions = strs(j['Conditions'])
        ..medico = j['Medico'] as bool? ?? false
        ..remedio = j['Remedio'] as bool? ?? false
        ..remedioText = j['RemedioText'] as String?
        ..cirurgia = j['Cirurgia'] as bool? ?? false
        ..cirurgiaText = j['CirurgiaText'] as String?
        ..mudou = j['Mudou'] as bool? ?? false
        ..mudouText = j['MudouText'] as String?
        ..sex = j['Sex'] as String?
        ..weight = dn(j['Weight']) ?? 70
        ..height = dn(j['Height']) ?? 170
        ..measures = {
          for (final e in ((j['Measures'] as Map?) ?? const {}).entries)
            if (e.value is num) e.key as String: (e.value as num).toDouble(),
        }
        ..done = strs(j['Done']).toSet()
        ..skipped = strs(j['Skipped']).toSet()
        ..scale = j['Scale'] as bool? ?? false
        ..scaleFat = dn(j['ScaleFat'])
        ..scaleMuscle = dn(j['ScaleMuscle'])
        ..scaleWater = dn(j['ScaleWater'])
        ..scaleVisceral = i(j['ScaleVisceral'])
        ..energy = i(j['Energy']) ?? 7
        ..fatigue = i(j['Fatigue']) ?? 4
        ..soreness = i(j['Soreness']) ?? 3
        ..sleep = dn(j['Sleep']) ?? 7
        ..note = j['Note'] as String?
        ..photoEstimate = j['PhotoEstimate'] as bool? ?? false
        ..photoConsent = j['PhotoConsent'] as bool? ?? false;
    } catch (_) {
      return null;
    }
  }
}
