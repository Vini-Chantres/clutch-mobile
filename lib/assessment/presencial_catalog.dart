// `PresencialCatalog.cs`: listas fixas da avaliação presencial (PROMPT 8), na ordem e com os
// textos do protótipo. Nada de regra aqui: as contas são da API.

class PresencialSection {
  const PresencialSection(this.key, this.name, this.detail);
  final String key, name, detail;
}

class PresencialPreset {
  const PresencialPreset(this.key, this.name, this.sections);
  final String key, name;
  final List<String>? sections;
}

class SkinfoldSite {
  const SkinfoldSite(this.key, this.api, this.name, this.x, this.y, this.direction, this.where, [this.back = false]);

  /// Chave curta do app, nome na API, posição no boneco, direção e onde pinçar.
  final String key, api, name;
  final int x, y;
  final String direction, where;
  final bool back;
}

enum ProtocolKind { skinfold, bio, navy, external }

class Protocol {
  const Protocol(this.key, this.api, this.name, this.audience, this.minAge, this.maxAge, this.minutes, this.kind,
      this.maleSites, this.femaleSites, this.usesDensity);
  final String key, api, name, audience;
  final int minAge, maxAge, minutes;
  final ProtocolKind kind;
  final List<String> maleSites, femaleSites;
  final bool usesDensity;

  List<String> sitesFor(String? sex) => sex == 'M' ? maleSites : femaleSites;
}

/// Perímetro (chave, nome, y e x do traço no boneco, tronco?, par D↔E).
class PresencialMeasure {
  const PresencialMeasure(this.key, this.name, this.y, this.x1, this.x2, this.trunk, [this.pair]);
  final String key, name;
  final int y, x1, x2;
  final bool trunk;
  final String? pair;
  bool get isLeft => key.endsWith('_e');
}

class CardioTest {
  const CardioTest(this.key, this.api, this.name, this.audience, this.minutes, this.timerSeconds, this.usesHeartRate);
  final String key, api, name, audience;
  final int minutes;
  final int? timerSeconds;
  final bool usesHeartRate;
}

abstract final class PresencialCatalog {
  /// Ordem pelo esforço: repouso antes, cardio por último.
  static const sections = [
    PresencialSection('saude', 'Saúde e histórico', 'PAR-Q+, risco, lesões, rotina'),
    PresencialSection('hoje', 'Hoje e sinais vitais', 'Preparo, pressão, FC, SpO₂'),
    PresencialSection('comp', 'Composição corporal', 'Peso, dobras ou bioimpedância'),
    PresencialSection('med', 'Medidas', '14 circunferências, D e E'),
    PresencialSection('fotos', 'Fotos', 'Frente, lado, costas com grade'),
    PresencialSection('post', 'Postura e mobilidade', 'Sentar e alcançar, agachamento, postura'),
    PresencialSection('forca', 'Força e resistência', 'Preensão, flexão, abdominal, 1RM'),
    PresencialSection('cardio', 'Cardio e VO₂', 'Cooper, 6 min, banco, 3.000 m, ergoespirometria'),
  ];

  static String sectionName(String key) {
    for (final s in sections) {
      if (s.key == key) return s.name;
    }
    return key;
  }

  static List<PresencialPreset> presets(String? lastDate, List<String>? lastSections, List<String>? myDefault) => [
        if (lastDate != null && lastSections != null && lastSections.isNotEmpty)
          PresencialPreset('igual', 'Igual a $lastDate', lastSections),
        PresencialPreset('padrao', 'Meu padrão', myDefault ?? const ['saude', 'hoje', 'comp', 'med', 'fotos', 'post', 'forca']),
        const PresencialPreset('nutri', 'Nutri', ['saude', 'hoje', 'comp', 'med', 'fotos']),
        const PresencialPreset('comp', 'Só composição', ['comp', 'med', 'fotos']),
        PresencialPreset('todas', 'Completa', [for (final s in sections) s.key]),
      ];

  static const goals = [
    (key: 'emag', name: 'Perder gordura'),
    (key: 'hiper', name: 'Ganhar massa'),
    (key: 'cond', name: 'Condicionamento'),
    (key: 'saude', name: 'Saúde e dor'),
    (key: 'outro', name: 'Outro'),
  ];

  static const parq = [
    'Algum médico já disse que você tem problema no coração ou pressão alta?',
    'Sente dor no peito em repouso, no dia a dia ou quando se exercita?',
    'Perdeu o equilíbrio por tontura ou desmaiou nos últimos 12 meses?',
    'Tem outra doença crônica diagnosticada?',
    'Toma remédio para alguma doença crônica?',
    'Tem problema em osso, articulação ou músculo que piora com exercício?',
    'Algum médico disse para fazer só atividade supervisionada?',
  ];

  static const risks = [
    'Infarto ou morte súbita na família', 'Fuma ou parou há < 6 meses', 'Pressão alta', 'Colesterol alto',
    'Glicemia alta ou pré-diabetes', 'Outros',
  ];

  static const riskFamily = [
    'Pai antes dos 55', 'Irmão antes dos 55', 'Mãe antes dos 65', 'Irmã antes dos 65', 'Depois dessas idades',
  ];

  static const conditions = [
    'Hipertensão', 'Diabetes', 'Doença do coração', 'Doença renal', 'Asma', 'Hérnia de disco', 'Tireoide',
    'Ansiedade ou depressão', 'Osteoporose', 'Gestante', 'Pós-parto', 'Outra',
  ];

  static const medicines = [
    (name: 'Anti-hipertensivo', example: 'Losartana 50 mg'),
    (name: 'Betabloqueador', example: 'Atenolol 25 mg'),
    (name: 'Insulina ou antidiabético', example: 'Metformina 850 mg'),
    (name: 'Antidepressivo', example: 'Sertralina 50 mg'),
    (name: 'Hormônio da tireoide', example: 'Levotiroxina 75 mcg'),
    (name: 'Anticoncepcional ou TRH', example: 'Yasmin'),
    (name: 'Anti-inflamatório contínuo', example: 'Ibuprofeno 400 mg'),
    (name: 'Outro', example: 'Omeprazol 20 mg'),
  ];

  /// Pontos do mapa de dor (chave, rótulo, x, y no boneco 120×256).
  static const painPoints = [
    (key: 'pescoco', name: 'Pescoço', x: 60, y: 38),
    (key: 'ombroD', name: 'Ombro D', x: 37, y: 50),
    (key: 'ombroE', name: 'Ombro E', x: 83, y: 50),
    (key: 'costas', name: 'Costas', x: 60, y: 66),
    (key: 'lombar', name: 'Lombar', x: 60, y: 100),
    (key: 'punhoD', name: 'Cotovelo/punho D', x: 23, y: 108),
    (key: 'punhoE', name: 'Cotovelo/punho E', x: 97, y: 108),
    (key: 'quadril', name: 'Quadril', x: 44, y: 132),
    (key: 'joelhoD', name: 'Joelho D', x: 48, y: 192),
    (key: 'joelhoE', name: 'Joelho E', x: 72, y: 192),
    (key: 'tornD', name: 'Tornozelo D', x: 49, y: 238),
    (key: 'tornE', name: 'Tornozelo E', x: 71, y: 238),
  ];

  static String painName(String key) {
    for (final p in painPoints) {
      if (p.key == key) return p.name;
    }
    return key;
  }

  /// Preparo do dia: só as exceções, cada uma com os números que afeta.
  static const today = [
    (key: 'comeu', name: 'Comeu há < 3 h', effect: 'bioimpedância menos confiável'),
    (key: 'cafe', name: 'Cafeína hoje', effect: 'PA e FC podem subir'),
    (key: 'treinou', name: 'Treinou nas últimas 24 h', effect: 'medidas, dobras e força podem mudar'),
    (key: 'sono', name: 'Dormiu < 6 h', effect: 'força e cardio podem cair'),
    (key: 'alcool', name: 'Bebeu álcool ontem', effect: 'bioimpedância e FC alteradas'),
    (key: 'doente', name: 'Gripado ou doente', effect: 'adiar testes de esforço'),
    (key: 'ciclo', name: 'Menstruada ou TPM', effect: 'retenção: peso e medidas'),
  ];

  static const posture = [
    (view: 'Frente', items: ['Ombro D elevado', 'Ombro E elevado', 'Joelho valgo', 'Joelho varo', 'Pé plano', 'Pé cavo']),
    (
      view: 'Lado',
      items: [
        'Cabeça anteriorizada', 'Ombros protusos', 'Hipercifose torácica', 'Hiperlordose lombar',
        'Retificação lombar', 'Pelve antevertida', 'Joelho hiperestendido',
      ]
    ),
    (view: 'Costas', items: ['Escoliose aparente', 'Escápula alada', 'Pelve desnivelada']),
  ];

  static const squat = ['Joelho valgo D', 'Joelho valgo E', 'Calcanhar sobe', 'Tronco inclina', 'Braços caem', 'Quadril desloca'];

  static const skinfolds = [
    SkinfoldSite('pe', 'Peitoral', 'Peitoral', 47, 55, 'diagonal',
        'Metade da distância entre a axila e o mamilo (homem) ou 1/3 dela (mulher).'),
    SkinfoldSite('ax', 'AxilarMedia', 'Axilar média', 37, 74, 'vertical', 'Na linha axilar média, na altura do processo xifoide.'),
    SkinfoldSite('tr', 'Triceps', 'Tríceps', 28, 70, 'vertical', 'Atrás do braço, no meio entre acrômio e olécrano.', true),
    SkinfoldSite('bi', 'Biceps', 'Bíceps', 30, 82, 'vertical', 'Na frente do braço, na mesma altura do tríceps.'),
    SkinfoldSite('sb', 'Subescapular', 'Subescapular', 72, 62, 'oblíqua', '2 cm abaixo do ângulo inferior da escápula, a 45°.', true),
    SkinfoldSite('ab', 'Abdominal', 'Abdominal', 54, 106, 'vertical', '2 cm à direita do umbigo.'),
    SkinfoldSite('si', 'Suprailiaca', 'Suprailíaca', 43, 118, 'oblíqua', 'Logo acima da crista ilíaca, na linha axilar anterior.'),
    SkinfoldSite('cx', 'Coxa', 'Coxa', 48, 166, 'vertical', 'Na frente da coxa, no meio entre a prega inguinal e a patela.'),
    SkinfoldSite('pa', 'PanturrilhaMedial', 'Panturrilha medial', 55, 212, 'vertical', 'Na face interna da perna, na maior circunferência.'),
  ];

  static SkinfoldSite skinfold(String key) => skinfolds.firstWhere((s) => s.key == key);

  static const protocols = [
    Protocol('p7', 'Pollock7', 'Pollock 7 dobras', 'Adultos de 18 a 61 anos, ativos ou atletas', 18, 61, 6,
        ProtocolKind.skinfold, ['pe', 'ax', 'tr', 'sb', 'ab', 'si', 'cx'], ['pe', 'ax', 'tr', 'sb', 'ab', 'si', 'cx'], true),
    Protocol('p3', 'Pollock3', 'Pollock 3 dobras', 'Adultos de 18 a 61 anos, população geral', 18, 61, 3,
        ProtocolKind.skinfold, ['pe', 'ab', 'cx'], ['tr', 'si', 'cx'], true),
    Protocol('pet', 'Petroski', 'Petroski 4 dobras', 'Brasileiros de 18 a 66 anos, validado no Brasil', 18, 66, 4,
        ProtocolKind.skinfold, ['sb', 'tr', 'si', 'pa'], ['ax', 'si', 'cx', 'pa'], true),
    Protocol('gue', 'Guedes', 'Guedes 3 dobras', 'Brasileiros de 17 a 27 anos (universitários)', 17, 27, 3,
        ProtocolKind.skinfold, ['tr', 'si', 'ab'], ['cx', 'si', 'sb'], true),
    Protocol('dw', 'DurninWomersley', 'Durnin & Womersley', '17 a 72 anos · sobrepeso e idosos', 17, 72, 4,
        ProtocolKind.skinfold, ['bi', 'tr', 'sb', 'si'], ['bi', 'tr', 'sb', 'si'], true),
    Protocol('fau', 'Faulkner', 'Faulkner 4 dobras', 'Atletas e praticantes muito ativos', 18, 60, 4,
        ProtocolKind.skinfold, ['tr', 'sb', 'si', 'ab'], ['tr', 'sb', 'si', 'ab'], false),
    Protocol('sla', 'Slaughter', 'Slaughter 2 dobras', 'Crianças e adolescentes de 8 a 18 anos', 8, 18, 2,
        ProtocolKind.skinfold, ['tr', 'pa'], ['tr', 'pa'], false),
    Protocol('bio', 'Bioimpedancia', 'Bioimpedância', 'Todos, com preparo: jejum de 4 h, sem treino há 12 h, bexiga vazia',
        5, 99, 2, ProtocolKind.bio, [], [], false),
    Protocol('navy', 'MarinhaEua', 'Fita · Marinha dos EUA', 'Sem adipômetro, ou dobra difícil de pinçar (obesidade)',
        17, 99, 2, ProtocolKind.navy, [], [], false),
    Protocol('ext', 'LaudoExterno', 'Laudo externo', 'DEXA, Bod Pod ou pesagem hidrostática já feitos', 0, 99, 1,
        ProtocolKind.external, [], [], false),
  ];

  static Protocol? protocolByKey(String? key) {
    for (final p in protocols) {
      if (p.key == key) return p;
    }
    return null;
  }

  static Protocol? protocolByApi(String? api) {
    if (api == null) return null;
    for (final p in protocols) {
      if (p.api.toLowerCase() == api.toLowerCase()) return p;
    }
    return null;
  }

  static const measures = [
    PresencialMeasure('pescoco', 'Pescoço', 38, 54, 66, true),
    PresencialMeasure('ombros', 'Ombros', 47, 31, 89, true),
    PresencialMeasure('peito', 'Peitoral', 62, 36, 84, true),
    PresencialMeasure('cintura', 'Cintura', 92, 40, 80, true),
    PresencialMeasure('abdomen', 'Abdômen', 106, 41, 79, true),
    PresencialMeasure('quadril', 'Quadril', 127, 36, 84, true),
    PresencialMeasure('braco_d', 'Braço D', 76, 22, 35, false, 'braco_e'),
    PresencialMeasure('braco_e', 'Braço E', 76, 85, 98, false),
    PresencialMeasure('antebraco_d', 'Antebraço D', 104, 18, 31, false, 'antebraco_e'),
    PresencialMeasure('antebraco_e', 'Antebraço E', 104, 89, 102, false),
    PresencialMeasure('coxa_d', 'Coxa D', 152, 37, 59, false, 'coxa_e'),
    PresencialMeasure('coxa_e', 'Coxa E', 152, 61, 83, false),
    PresencialMeasure('pant_d', 'Panturrilha D', 206, 42, 55, false, 'pant_e'),
    PresencialMeasure('pant_e', 'Panturrilha E', 206, 65, 78, false),
  ];

  static const cardio = [
    CardioTest('cooper', 'cooper', 'Cooper 12 min', 'Ativos e jovens · pista ou esteira', 14, 720, false),
    CardioTest('tc6', 'caminhada6', 'Caminhada 6 min', 'Idosos, sedentários e cardiopatas', 8, 360, false),
    CardioTest('rock', 'rockport', 'Rockport 1.609 m caminhando', 'Sedentários e iniciantes', 16, null, true),
    CardioTest('banco', 'banco', 'Banco 3 min (Queens College)', 'Pouco espaço ou grupos', 5, 180, true),
    CardioTest('c3k', 'corrida3000', 'Corrida 3.000 m', 'Corredores e ativos · pace e zonas de treino', 18, null, false),
    CardioTest('erg', 'ergo', 'Ergoespirometria ou teste na esteira', 'Atletas ou quem tem laudo', 2, null, false),
  ];

  static const rmExercises = ['Agachamento', 'Supino', 'Leg press', 'Terra', 'Remada'];

  /// Metas sugeridas pelo objetivo (chips no resultado).
  static List<String> goalSuggestions(String? goal) => switch (goal) {
        'emag' => const ['−2 pontos de gordura', 'Cintura −3 cm', 'Manter massa magra', '4 treinos por semana'],
        'hiper' => const ['+1 kg de massa magra', 'Braço +1 cm', '1RM +10%', 'Proteína todo dia'],
        'cond' => const ['VO₂ +3', 'Correr 5 km', 'FC de repouso −5 bpm', '3 cardios por semana'],
        'saude' => const ['Dor abaixo de 3', 'Mobilidade de quadril normal', 'Pressão abaixo de 130/80', 'Dormir 7 h'],
        _ => const ['4 treinos por semana', 'Dormir 7 h', 'Beber 2 L de água'],
      };

  /// Silhueta do boneco (viewBox 0 0 120 256), igual à do protótipo. O `class="shape"` do APP
  /// é pintado pelo CSS; aqui quem desenha aplica a cor (ex.: `flutter_svg` com `colorFilter`).
  static const bodyPaths =
      '<circle class="shape" cx="60" cy="20" r="13"/><path class="shape" d="M54 32 L54 42 L66 42 L66 32 Z"/>'
      '<path class="shape" d="M41 42 C50 39 70 39 79 42 L86 49 L85 76 C81 90 77 98 79 110 C82 120 85 128 85 136 L35 136 C35 128 38 120 41 110 C43 98 39 90 35 76 L34 49 Z"/>'
      '<path class="shape" d="M34 49 C27 53 25 68 23 88 C21 106 19 118 19 130 L25 131 C27 119 31 104 33 90 L36 76 Z"/>'
      '<path class="shape" d="M86 49 C93 53 95 68 97 88 C99 106 101 118 101 130 L95 131 C93 119 89 104 87 90 L84 76 Z"/>'
      '<path class="shape" d="M35 136 C35 162 38 190 42 220 L43 250 L55 250 L55 220 C56 190 58 160 59 140 Z"/>'
      '<path class="shape" d="M85 136 C85 162 82 190 78 220 L77 250 L65 250 L65 220 C64 190 62 160 61 140 Z"/>';

  static const sidePaths =
      '<circle cx="60" cy="20" r="12"/><path d="M55 32 C66 38 72 58 70 88 C68 110 74 124 72 140 C70 170 66 210 66 250 L54 250 C54 210 50 170 50 140 C48 120 45 100 47 80 C48 60 50 44 55 32 Z"/>';
}
