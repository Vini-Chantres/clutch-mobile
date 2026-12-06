import 'dart:convert';
import 'dart:math' as math;

import 'plan_editing.dart';
import 'text_key.dart';
import 'training_models.dart';
import 'training_volume.dart';

// `TrainingMethods.cs`: motor dos métodos de treino do editor. Tudo é cálculo puro sobre o
// rascunho: gerar a sugestão de um método, ajustar as séries quando a carga da matriz
// muda, copiar séries, combinar exercícios e achar exercícios parecidos. Regra fixa:
// nenhuma sugestão muda o descanso do personal (só a combinação zera o descanso entre os
// exercícios combinados).

typedef Increments = Map<String, double>;

class MethodParam {
  const MethodParam(this.key, this.label, this.options, this.defaultValue, this.unit);
  final String key, label, unit;
  final List<double> options;
  final double defaultValue;
}

class MethodDef {
  const MethodDef(this.key, this.label, this.studentText, this.professionalText, this.params);
  final String key, label, studentText, professionalText;
  final List<MethodParam> params;
}

class CombinationDef {
  const CombinationDef(this.key, this.label, this.min, this.max, this.studentText);
  final String key, label, studentText;
  final int min, max;
}

/// `TrainingMethods.MyDefault`: o "Meu padrão" das séries de um exercício novo.
class MyDefault {
  const MyDefault(this.sets, this.repsMin, this.repsMax, this.restSeconds, this.rir);
  final int sets, repsMin, repsMax, restSeconds;
  final String? rir;
}

class CopyTarget {
  const CopyTarget(this.exercise, this.equipment, this.zeroRest);
  final PlanExerciseDraft exercise;
  final String? equipment;
  final bool zeroRest;
}

class CustomStage {
  const CustomStage(this.label, this.pct, this.reps, this.pause);
  final String? label, reps;
  final double pct;
  final int pause;
}

class CustomSet {
  const CustomSet(this.pct, this.deltaReps);
  final double pct;
  final int deltaReps;
}

/// Regra de um método criado pelo personal (JSON camelCase guardado na API).
class CustomRule {
  const CustomRule(this.stages, this.sets);
  final List<CustomStage> stages;
  final List<CustomSet> sets;

  static CustomRule parse(String? json) {
    if (json == null || json.trim().isEmpty) return const CustomRule([], []);
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      return CustomRule(
        [
          for (final s in (j['stages'] as List?) ?? const [])
            CustomStage(s['label'] as String?, (s['pct'] as num).toDouble(), s['reps'] as String?, s['pause'] as int? ?? 0),
        ],
        [for (final s in (j['sets'] as List?) ?? const []) CustomSet((s['pct'] as num).toDouble(), s['deltaReps'] as int? ?? 0)],
      );
    } catch (_) {
      return const CustomRule([], []);
    }
  }

  String toJson() => jsonEncode({
        'stages': [
          for (final s in stages) {'label': s.label, 'pct': _num(s.pct), 'reps': s.reps, 'pause': s.pause},
        ],
        'sets': [
          for (final s in sets) {'pct': _num(s.pct), 'deltaReps': s.deltaReps},
        ],
      });
}

class SimilarExercise {
  const SimilarExercise(this.exercise, this.score, this.reason, this.inRoutine);
  final Exercise exercise;
  final double score;
  final String reason;
  final bool inRoutine;
}

/// Número inteiro sai sem ".0", como o `decimal` serializado pelo .NET.
Object _num(double v) => v == v.roundToDouble() ? v.toInt() : v;

abstract final class TrainingMethods {
  // ---------- arredondamento de carga ----------

  /// Passo de carga por equipamento do catálogo. 0 = sem carga (peso corporal).
  static final Increments defaultIncrements = caseInsensitiveMap<double>()
    ..addAll({
      'Barra': 2,
      'Halteres': 2,
      'Smith': 2,
      'Polia': 2.5,
      'Máquina': 5,
      'Peso corporal': 0,
      'Barra fixa': 0,
    });

  /// Os passos padrão com os do personal por cima (JSON {"Máquina":5,…} das preferências).
  static Increments increments(String? preferencesJson) {
    final merged = caseInsensitiveMap<double>()..addAll(defaultIncrements);
    if (preferencesJson == null || preferencesJson.trim().isEmpty) return merged;
    try {
      final parsed = {
        for (final e in (jsonDecode(preferencesJson) as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble(),
      };
      for (final e in parsed.entries) {
        if (e.value >= 0) merged[e.key] = e.value;
      }
    } catch (_) {
      // Tabela inválida nas preferências não pode travar o editor: fica o padrão.
    }
    return merged;
  }

  /// Carga arredondada ao passo do equipamento, nunca abaixo de um passo. Equipamento sem
  /// passo conhecido arredonda de 1 em 1; meio passo sobe.
  static double? round(double? load, String? equipment, [Increments? increments]) {
    if (load == null) return null;
    final table = increments ?? defaultIncrements;
    final step = equipment != null && table.containsKey(equipment) ? table[equipment]! : 1.0;
    if (step == 0) return null;
    final rounded = roundHalfAway(load / step) * step;
    return math.max(step, roundHalfAway(rounded, 4));
  }

  // ---------- catálogo de métodos ----------

  /// Métodos escolhidos na série. As chaves casam com o SetType da API.
  static const setMethods = [
    MethodDef('normal', 'Normal', 'Faça as repetições indicadas com a carga indicada.', 'Série de trabalho comum.', []),
    MethodDef('warmup', 'Aquecimento', 'Série leve de preparação. Não conta como série de trabalho.',
        'Aproximação com parte da carga da série seguinte e 8 reps. Não entra no volume.', [
      MethodParam('pct', '% da série seguinte', [40, 50, 60], 50, '%'),
    ]),
    MethodDef('failure', 'Até a falha', 'Continue a série até não conseguir outra repetição completa com a técnica correta.',
        'Mantém carga e descanso. A faixa de reps vira referência; o aluno vai até a falha.', []),
    MethodDef('amrap', 'AMRAP', 'Máximo de repetições possível com esta carga. Anote quantas fez.',
        'Mantém a carga. Bom como última série ou como teste.', []),
    MethodDef('dropset', 'Drop set', 'Chegou na falha? Tire o peso indicado e continue na hora, sem descanso.',
        'Série matriz até a falha e reduções de carga sem pausa. O descanso continua o seu.', [
      MethodParam('red', 'Reduções', [1, 2, 3], 2, ''),
      MethodParam('pct', 'Redução', [20, 25, 30], 30, '%'),
    ]),
    MethodDef('restpause', 'Rest-pause', 'Na falha, descanse o tempo indicado e faça mais repetições com o mesmo peso.',
        'Mesma carga e mini-séries depois de pausas curtas. Reps estimadas em ~40% e ~25% da série matriz.', [
      MethodParam('mini', 'Mini-séries', [1, 2, 3], 2, ''),
      MethodParam('pausa', 'Pausa', [10, 15, 20], 15, 's'),
    ]),
    MethodDef('myoreps', 'Myo-reps', 'Série de ativação longa. Depois, mini-séries curtas com 3 a 5 respirações de pausa.',
        'Ativação de 12–15 reps perto da falha e mini-séries de 3–5 reps com ~15 s de pausa, mesma carga.', [
      MethodParam('mini', 'Mini-séries', [3, 4, 5], 4, ''),
      MethodParam('reps', 'Reps por mini-série', [3, 4, 5], 4, ''),
    ]),
    MethodDef('cluster', 'Cluster', 'Faça a série em blocos curtos com pausa entre eles. Mantenha o peso alto.',
        'A série vira blocos de poucas reps com pausa curta, para usar ~10% mais carga com boa técnica.', [
      MethodParam('blocos', 'Blocos', [3, 4, 5], 4, ''),
      MethodParam('pausa', 'Pausa', [15, 20, 30], 20, 's'),
    ]),
    MethodDef('forcedreps', 'Repetições forçadas', 'Na falha, o parceiro ajuda em mais 2 repetições.',
        'Série até a falha e +2 reps com ajuda.', []),
    MethodDef('partials', 'Parciais', 'Na falha, continue com repetições curtas na parte mais alongada do movimento.',
        'Série até a falha e mais reps parciais, sem pausa.', []),
  ];

  /// Métodos escolhidos na observação do exercício: recalculam as séries a partir da matriz.
  static const exerciseMethods = [
    MethodDef('retas', 'Séries retas', '', 'Padrão: as séries seguem a matriz só quando tinham o mesmo valor.', []),
    MethodDef('pir_cresc', 'Pirâmide crescente', 'Aumente a carga e diminua as repetições a cada série.',
        'Carga sobe a cada série e as reps caem 2 por série, a partir da série matriz.', [
      MethodParam('passo', 'Passo', [5, 10, 15], 10, '%'),
    ]),
    MethodDef('pir_decr', 'Pirâmide decrescente',
        'Comece com a carga mais pesada e tire peso a cada série, fazendo mais repetições.',
        'A série matriz é a mais pesada. Cada série seguinte tira carga e soma 2 reps.', [
      MethodParam('passo', 'Passo', [5, 10, 15], 10, '%'),
    ]),
    MethodDef('topset', 'Top set + back-off',
        'Uma série pesada primeiro. Nas próximas, use a carga mais leve indicada e faça mais repetições.',
        'Série matriz pesada; as demais com carga reduzida e +2 reps.', [
      MethodParam('pct', 'Redução', [10, 15, 20], 15, '%'),
    ]),
    MethodDef('cadencia', 'Cadência 3-1-1', 'Desça em 3 segundos, pause 1 s embaixo e suba em 1 s.',
        'Não muda séries nem cargas. Vira observação para o aluno.', []),
    MethodDef('excentrica', 'Excêntrica enfatizada', 'Desça devagar, em 4 segundos, em todas as repetições.',
        'Sugere ~10% menos carga em todas as séries para manter as reps.', []),
    MethodDef('m21', 'Método 21', '7 repetições na metade de baixo, 7 na metade de cima e 7 completas, sem parar.',
        'Cada série vira 7+7+7 com ~20% menos carga.', []),
  ];

  static const combinations = [
    CombinationDef('biset', 'Biset', 2, 2, 'Um exercício atrás do outro, sem pausa. O descanso é o do último, ao fim de cada volta.'),
    CombinationDef('pre', 'Pré-exaustão', 2, 2, 'Faça o isolado e vá direto para o próximo, sem descanso. Descanse ao fim da volta.'),
    CombinationDef('pos', 'Pós-exaustão', 2, 2, 'Termine o multiarticular e vá direto para o isolado, sem descanso.'),
    CombinationDef('triset', 'Triset', 3, 3, 'Três exercícios em sequência, sem pausa. Descanse ao fim de cada volta.'),
    CombinationDef('circuito', 'Circuito', 4, 20, 'Faça todos em sequência, sem pausa. Descanse ao fim de cada volta.'),
  ];

  static MethodDef? setMethod(String? key) => setMethods.where((m) => m.key == key).firstOrNull;
  static MethodDef? exerciseMethod(String? key) => exerciseMethods.where((m) => m.key == key).firstOrNull;
  static CombinationDef? combination(String? key) => combinations.where((c) => c.key == key).firstOrNull;

  /// O que é o método do exercício ou a combinação, para o aluno que toca no nome no treino.
  static String? explain(String? key) => switch (key) {
        'pir_cresc' =>
          'Você começa mais leve, com mais repetições, e ganha carga a cada série. Assim o músculo aquece no próprio exercício e chega preparado à série mais pesada.',
        'pir_decr' =>
          'A série mais pesada vem primeiro, quando você está descansado. Depois a carga cai para caberem mais repetições: força no início, volume no fim.',
        'topset' =>
          'Uma única série pesada, a principal do dia, seguida de séries mais leves (back-off) que somam volume sem repetir o esforço máximo.',
        'cadencia' => 'Controla o tempo de cada fase do movimento. Mais tempo com o músculo sob tensão e menos impulso para ajudar.',
        'excentrica' =>
          'Dá ênfase à descida do movimento (fase excêntrica), que gera muito estímulo no músculo. Por isso a carga costuma ser um pouco menor.',
        'm21' =>
          'Divide a série em três partes de 7 repetições, sem pausa entre elas. O músculo trabalha por mais tempo em cada trecho do movimento.',
        'biset' => 'Dois exercícios feitos em sequência, sem descanso entre eles. Economiza tempo e deixa o treino mais intenso.',
        'pre' =>
          'Pré-exaustão: um exercício isolado cansa o músculo antes do multiarticular, para que ele seja o limite no exercício seguinte.',
        'pos' => 'Pós-exaustão: depois do multiarticular, um exercício isolado leva o mesmo músculo até a fadiga.',
        'triset' => 'Três exercícios em sequência, sem descanso entre eles. Mais treino em menos tempo.',
        'circuito' =>
          'Quatro ou mais exercícios em sequência, sem descanso entre eles, repetidos em voltas. Trabalha também o condicionamento.',
        _ => null,
      };

  /// Tipo padrão de uma combinação pelo número de exercícios.
  static String defaultCombination(int count) => switch (count) { 2 => 'biset', 3 => 'triset', _ => 'circuito' };

  static Map<String, double> defaults(MethodDef method) => {for (final p in method.params) p.key: p.defaultValue};

  // ---------- série matriz ----------

  /// A 1ª série de trabalho do exercício (a primeira que não é aquecimento).
  static PlanSetDraft? matrix(PlanExerciseDraft exercise) => exercise.sets.where((s) => !s.isWarmup).firstOrNull;

  static Iterable<PlanSetDraft> _working(PlanExerciseDraft exercise) => exercise.sets.where((s) => !s.isWarmup);

  /// Carga de referência da matriz (a matriz pode ter fator, como no método 21).
  static double? _baseLoad(PlanSetDraft matrix) {
    final f = matrix.factor;
    return matrix.targetLoad == null ? null : matrix.targetLoad! / (f != null && f > 0 ? f : 1);
  }

  static double? _times(double? a, double b) => a == null ? null : a * b;

  // ---------- métodos da série ----------

  /// Aplica a sugestão do método na série: preenche reps, carga e etapas. Não toca no descanso.
  static void applySetMethod(PlanExerciseDraft exercise, PlanSetDraft set, String key, Map<String, double> p,
      String? equipment, [Increments? increments]) {
    final index = exercise.sets.indexOf(set);
    final next = index + 1 < exercise.sets.length ? exercise.sets[index + 1] : null;
    set.setType = key;
    set.methodKey = null;
    set.stages = [];
    double param(String name, double fallback) => p[name] ?? fallback;
    final repsMax = set.targetRepsMax ?? set.targetReps;

    switch (key) {
      case 'warmup':
        final pct = param('pct', 50) / 100;
        set.targetLoad = round(_times(next?.targetLoad ?? set.targetLoad, pct), equipment, increments);
        set.targetReps = set.targetRepsMax = 8;
        set.factor = pct;
        set.lockedManual = false;
      case 'dropset':
        var factor = 1.0;
        for (var i = 0; i < param('red', 2).toInt(); i++) {
          factor *= 1 - param('pct', 30) / 100;
          set.stages.add(PlanStageDraft(
            label: 'Redução ${i + 1} · −${roundHalfAway(param('pct', 30)).toInt()}%',
            factor: factor,
            load: round(_times(set.targetLoad, factor), equipment, increments),
            reps: 'falha',
          ));
        }
      case 'restpause':
        final reps = repsMax ?? 10;
        const fractions = [0.4, 0.25, 0.2];
        for (var i = 0; i < param('mini', 2).toInt(); i++) {
          set.stages.add(PlanStageDraft(
            label: 'Mini-série ${i + 1}',
            factor: 1,
            load: set.targetLoad,
            reps: '~${math.max(2, roundHalfAway(reps * fractions[math.min(i, 2)]).toInt())}',
            pauseSeconds: param('pausa', 15).toInt(),
          ));
        }
      case 'myoreps':
        set.targetReps = math.max(12, set.targetReps ?? 0);
        set.targetRepsMax = math.max(15, set.targetRepsMax ?? 0);
        for (var i = 0; i < param('mini', 4).toInt(); i++) {
          set.stages.add(PlanStageDraft(
            label: 'Mini-série ${i + 1}',
            factor: 1,
            load: set.targetLoad,
            reps: '${param('reps', 4).toInt()}',
            pauseSeconds: 15,
          ));
        }
      case 'cluster':
        final blocks = param('blocos', 4).toInt();
        final perBlock = math.max(2, roundHalfAway((repsMax ?? 8) / blocks).toInt());
        set.targetLoad = round(_times(set.targetLoad, 1.1), equipment, increments);
        set.targetReps = set.targetRepsMax = perBlock;
        for (var i = 0; i < blocks - 1; i++) {
          set.stages.add(PlanStageDraft(
            label: 'Bloco ${i + 2}',
            factor: 1,
            load: set.targetLoad,
            reps: '$perBlock',
            pauseSeconds: param('pausa', 20).toInt(),
          ));
        }
      case 'forcedreps':
        set.stages.add(PlanStageDraft(label: 'Com ajuda', factor: 1, load: set.targetLoad, reps: '+2'));
      case 'partials':
        set.stages.add(PlanStageDraft(label: 'Parciais', factor: 1, load: set.targetLoad, reps: '4–6'));
    }
  }

  /// "Manter meus valores": só marca o método, sem mexer em números nem etapas.
  static void markSetMethod(PlanSetDraft set, String key) {
    set.setType = key;
    set.methodKey = null;
  }

  /// Método do personal na série: etapas com % da carga, reps e pausa da regra.
  static void applyCustomSetMethod(PlanSetDraft set, String methodKey, CustomRule rule, String? equipment,
      [Increments? increments]) {
    set.setType = 'normal';
    set.methodKey = methodKey;
    set.stages = [
      for (var i = 0; i < rule.stages.length; i++)
        PlanStageDraft(
          label: (rule.stages[i].label?.trim().isEmpty ?? true) ? 'Etapa ${i + 1}' : rule.stages[i].label!,
          factor: rule.stages[i].pct / 100,
          load: round(_times(set.targetLoad, rule.stages[i].pct / 100), equipment, increments),
          reps: rule.stages[i].reps,
          pauseSeconds: rule.stages[i].pause,
        ),
    ];
  }

  // ---------- métodos do exercício ----------

  /// Fator e variação de reps da k-ésima série de trabalho (0 = matriz).
  static (double factor, int deltaReps, int? fixedReps) plan(String key, int k, Map<String, double> p) {
    double param(String name, double fallback) => p[name] ?? fallback;
    return switch (key) {
      'pir_cresc' => (1 + param('passo', 10) / 100 * k, -2 * k, null),
      'pir_decr' => (1 - param('passo', 10) / 100 * k, 2 * k, null),
      'topset' => k == 0 ? (1.0, 0, null) : (1 - param('pct', 15) / 100, 2, null),
      'excentrica' => (0.9, 0, null),
      'm21' => (0.8, 0, 21),
      _ => (1.0, 0, null),
    };
  }

  /// Aplica o método do exercício: cada série de trabalho ganha fator e variação de reps
  /// sobre a matriz e passa a acompanhá-la. Séries retas e cadência só marcam o método.
  static void applyExerciseMethod(PlanExerciseDraft exercise, String key, Map<String, double> p, String? equipment,
      [Increments? increments]) {
    exercise.exerciseMethod = key == 'retas' ? null : key;
    exercise.methodParams = p.isEmpty ? null : jsonEncode({for (final e in p.entries) e.key: _num(e.value)});
    if (key == 'retas' || key == 'cadencia') {
      for (final set in _working(exercise)) {
        set.factor = null;
      }
      return;
    }
    _applyPlan(exercise, (k) => plan(key, k, p), equipment, increments);
  }

  /// Método do exercício criado pelo personal: % de carga e reps por série.
  static void applyCustomExerciseMethod(PlanExerciseDraft exercise, String methodKey, CustomRule rule, String? equipment,
      [Increments? increments]) {
    exercise.exerciseMethod = methodKey;
    exercise.methodParams = null;
    if (rule.sets.isEmpty) return;
    _applyPlan(exercise, (k) {
      final step = rule.sets[math.min(k, rule.sets.length - 1)];
      return (step.pct / 100, step.deltaReps, null);
    }, equipment, increments);
  }

  static void _applyPlan(PlanExerciseDraft exercise, (double, int, int?) Function(int k) plan, String? equipment,
      Increments? increments) {
    final m = matrix(exercise);
    if (m == null) return;
    final baseLoad = m.targetLoad;
    final baseMin = m.targetReps, baseMax = m.targetRepsMax ?? m.targetReps;
    var k = 0;
    for (final set in _working(exercise).toList()) {
      final (factor, delta, fixedReps) = plan(k++);
      set.factor = factor;
      set.deltaReps = delta;
      set.lockedManual = false;
      set.targetLoad = round(_times(baseLoad, factor), equipment, increments);
      if (fixedReps != null) {
        set.targetReps = set.targetRepsMax = fixedReps;
      } else {
        set.targetReps = baseMin == null ? null : math.max(1, baseMin + delta);
        set.targetRepsMax = baseMax == null ? null : math.max(1, baseMax + delta);
      }
      recalcStages(set, equipment, increments);
    }
  }

  // ---------- ajuste proporcional ----------

  /// Etapas não editadas à mão acompanham a carga da série.
  static void recalcStages(PlanSetDraft set, String? equipment, [Increments? increments]) {
    for (final stage in set.stages.where((s) => !s.lockedManual)) {
      stage.load = round(_times(set.targetLoad, stage.factor), equipment, increments);
    }
  }

  /// A carga de uma série mudou. Na matriz, as séries ligadas (com fator) recalculam, as
  /// retas que tinham o mesmo valor antigo acompanham e o aquecimento segue na proporção.
  /// Numa série ligada ou no aquecimento, a edição à mão trava a série.
  static void onLoadChanged(PlanExerciseDraft exercise, PlanSetDraft set, double? value, String? equipment,
      [Increments? increments]) {
    final m = matrix(exercise);
    final old = set.targetLoad;
    set.targetLoad = value;
    if (identical(set, m)) {
      final baseLoad = _baseLoad(m!);
      for (final other in _working(exercise).where((o) => !identical(o, m))) {
        final f = other.factor;
        if (f != null && !other.lockedManual) {
          other.targetLoad = round(_times(baseLoad, f), equipment, increments);
        } else if (f == null && !other.lockedManual && other.targetLoad == old) {
          other.targetLoad = value;
        }
        recalcStages(other, equipment, increments);
      }
      for (final warmup in exercise.sets.where((s) => s.isWarmup && !s.lockedManual)) {
        final pct = warmup.factor;
        warmup.targetLoad = pct != null
            ? round(_times(value, pct), equipment, increments)
            : old != null && old > 0
                ? round(warmup.targetLoad == null || value == null ? null : warmup.targetLoad! * value / old, equipment, increments)
                : warmup.targetLoad;
      }
    } else if (set.factor != null || set.isWarmup) {
      set.lockedManual = true;
    }
    recalcStages(set, equipment, increments);
  }

  /// Descanso da matriz leva junto as séries de trabalho que tinham o mesmo valor (aquecimento fica).
  static void onRestChanged(PlanExerciseDraft exercise, PlanSetDraft set, int? value) {
    final old = set.restSeconds;
    set.restSeconds = value;
    if (!identical(set, matrix(exercise))) return;
    for (final other in _working(exercise).where((o) => !identical(o, set) && o.restSeconds == old)) {
      other.restSeconds = value;
    }
  }

  /// Etapa editada à mão para de acompanhar a carga da série.
  static void onStageLoadChanged(PlanStageDraft stage, double? value) {
    stage.load = value;
    stage.lockedManual = true;
  }

  /// "Voltar a acompanhar": a série (ou o aquecimento) volta a seguir a matriz.
  static void relink(PlanExerciseDraft exercise, PlanSetDraft set, String? equipment, [Increments? increments]) {
    set.lockedManual = false;
    final m = matrix(exercise);
    if (m == null || identical(m, set)) return;
    final f = set.factor;
    set.targetLoad = set.isWarmup && f != null
        ? round(_times(m.targetLoad, f), equipment, increments)
        : f != null
            ? round(_times(_baseLoad(m), f), equipment, increments)
            : m.targetLoad;
    for (final stage in set.stages) {
      stage.lockedManual = false;
    }
    recalcStages(set, equipment, increments);
  }

  static void relinkStage(PlanSetDraft set, PlanStageDraft stage, String? equipment, [Increments? increments]) {
    stage.lockedManual = false;
    stage.load = round(_times(set.targetLoad, stage.factor), equipment, increments);
  }

  // ---------- copiar séries ----------

  /// Copia número de séries, reps, descanso, RIR e métodos da origem. Cada destino mantém a
  /// própria carga (proporção sobre a matriz dele) e as etapas recalculam. Destino que está
  /// num combinado e não é o último fica com descanso 0.
  static void copySets(PlanExerciseDraft source, Iterable<CopyTarget> targets, [Increments? increments]) {
    final m = matrix(source)?.targetLoad;
    final sourceMatrix = m != null && m > 0 ? m : 1.0;
    for (final target in targets) {
      final exercise = target.exercise;
      final baseLoad = matrix(exercise)?.targetLoad;
      final warmupLoad = exercise.sets.where((s) => s.isWarmup).firstOrNull?.targetLoad;
      exercise.sets = [
        for (var i = 0; i < source.sets.length; i++)
          () {
            final s = source.sets[i];
            final copy = s.copy()..setNumber = i + 1;
            final ratio = s.targetLoad != null ? s.targetLoad! / sourceMatrix : 1.0;
            final scaled = baseLoad != null && baseLoad > 0 ? round(baseLoad * ratio, target.equipment, increments) : null;
            copy.targetLoad = s.isWarmup ? warmupLoad ?? scaled : scaled;
            if (target.zeroRest) copy.restSeconds = 0;
            recalcStages(copy, target.equipment, increments);
            return copy;
          }(),
      ];
      exercise.exerciseMethod = source.exerciseMethod;
      exercise.methodParams = source.methodParams;
    }
  }

  // ---------- combinar ----------

  /// Iguala as voltas (copia a última série onde faltar) e zera o descanso de todos menos o último.
  static void combine(List<PlanExerciseDraft> exercises) {
    if (exercises.length < 2) return;
    final rounds = exercises.map((e) => _working(e).length).reduce(math.max);
    for (var i = 0; i < exercises.length; i++) {
      final exercise = exercises[i];
      while (_working(exercise).length < rounds && exercise.sets.isNotEmpty) {
        exercise.sets.add(exercise.sets.last.copy()..setNumber = exercise.sets.length + 1);
      }
      if (i < exercises.length - 1) {
        for (final set in exercise.sets) {
          set.restSeconds = 0;
        }
      }
    }
  }

  // ---------- meu padrão ----------

  /// Séries de um exercício novo no formato do "Meu padrão" (sem carga).
  static List<PlanSetDraft> defaultSets(MyDefault d) => [
        for (var n = 1; n <= math.max(1, d.sets); n++)
          PlanSetDraft(
            setNumber: n,
            targetReps: d.repsMin,
            targetRepsMax: d.repsMax != d.repsMin ? d.repsMax : null,
            restSeconds: d.restSeconds,
            rir: d.rir,
            setType: 'normal',
          ),
      ];

  /// "★ Usar como meu padrão": o formato das séries de trabalho do exercício.
  static MyDefault fromExercise(PlanExerciseDraft exercise, MyDefault fallback) {
    final working = _working(exercise).toList();
    if (working.isEmpty) return fallback;
    final m = working.first;
    return MyDefault(working.length, m.targetReps ?? fallback.repsMin, m.targetRepsMax ?? m.targetReps ?? fallback.repsMax,
        m.restSeconds ?? fallback.restSeconds, m.rir);
  }

  // ---------- parecidos (Trocar) ----------

  /// Até [take] exercícios parecidos: mesmo padrão de movimento +3, mesmo músculo principal
  /// +2, secundário em comum +1, mesma categoria +1, vídeo oficial +0,5 e equipamento
  /// diferente +0,2. O que já está na rotina vem por último, marcado.
  static List<SimilarExercise> similars(Exercise current, Iterable<Exercise> catalog, Set<String> inRoutine,
      [int take = 6]) {
    bool same(String? a, String? b) => (a ?? '').toLowerCase() == (b ?? '').toLowerCase();
    final secondary = {for (final s in current.secondaryMuscles ?? const <String>[]) s.toLowerCase()};
    final list = catalog.where((c) => c.id != current.id).map((c) {
      final samePattern = c.movementPattern != null && c.movementPattern == current.movementPattern;
      final sameMuscle = (c.muscleGroup?.trim().isNotEmpty ?? false) && same(c.muscleGroup, current.muscleGroup);
      final score = (samePattern ? 3 : 0) +
          (sameMuscle ? 2 : 0) +
          ((c.secondaryMuscles ?? const []).any((s) => secondary.contains(s.toLowerCase())) ? 1 : 0) +
          ((c.bodyPart?.trim().isNotEmpty ?? false) && same(c.bodyPart, current.bodyPart) ? 1 : 0) +
          (c.hasOfficialVideo ? 0.5 : 0) +
          (!same(c.equipment, current.equipment) ? 0.2 : 0);
      final reason = samePattern ? 'mesmo movimento' : sameMuscle ? 'mesmo músculo' : '';
      return SimilarExercise(c, roundHalfAway(score.toDouble(), 4), reason, inRoutine.contains(c.id));
    }).where((x) => x.score >= 2).toList()
      ..sort((a, b) {
        if (a.inRoutine != b.inRoutine) return a.inRoutine ? 1 : -1;
        final s = b.score.compareTo(a.score);
        return s != 0 ? s : TextKey.fold(a.exercise.name).compareTo(TextKey.fold(b.exercise.name));
      });
    return list.take(take).toList();
  }

  /// Texto curto de carga para a prévia e a visão do aluno.
  static String loadText(double? load) => load != null && load > 0 ? '${formatDecimalPt(load)} kg' : 'peso corporal';
}
