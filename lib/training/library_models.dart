import 'training_models.dart';

// `LibraryModels.cs`: pastas da Biblioteca de treinos, lugar do treino padrão e os
// Treinos Clutch (nativos). Os Treinos Clutch chegam como estão no arquivo do Aldemir
// (chaves em português).

class PlanFolder {
  const PlanFolder(this.id, this.name, this.isFixed, this.fixedKey);
  factory PlanFolder.fromJson(Json j) =>
      PlanFolder(j['id'] as String, j['name'] as String, j['isFixed'] as bool? ?? false, j['fixedKey'] as String?);
  final String id, name;
  final bool isFixed;
  final String? fixedKey;
}

class ClutchPrograms {
  const ClutchPrograms(this.versao, this.regras, this.treinos);
  factory ClutchPrograms.fromJson(Json j) =>
      ClutchPrograms(j['versao'] as String? ?? '', j['regras'], jsonList(j['treinos'], ClutchProgram.fromJson));
  final String versao;

  /// O `JsonElement` das regras, cru (mapa/lista decodificados). Ver [ClutchProgramMath.band].
  final Object? regras;
  final List<ClutchProgram> treinos;
}

class ClutchProgram {
  const ClutchProgram(this.id, this.nome, this.objetivo, this.folderId, this.folderKey, this.sex, this.niveis);
  factory ClutchProgram.fromJson(Json j) => ClutchProgram(
        j['id'] as String,
        j['nome'] as String,
        j['objetivo'] as String? ?? '',
        j['folderId'] as String,
        j['folderKey'] as String? ?? '',
        j['sex'] as String? ?? '',
        {for (final e in ((j['niveis'] as Json?) ?? const {}).entries) e.key: ClutchProgramLevel.fromJson(e.value as Json)},
      );
  final String id, nome, objetivo, folderId, folderKey, sex;
  final Map<String, ClutchProgramLevel> niveis;
}

class ClutchProgramLevel {
  const ClutchProgramLevel(this.disponivel, this.motivo, this.treinosPorSemana, this.duracaoEstimadaMin, this.cardioMinSemana,
      this.volumeSemanalPorGrupo, this.rotinas);
  factory ClutchProgramLevel.fromJson(Json j) => ClutchProgramLevel(
        j['disponivel'] as bool? ?? false,
        j['motivo'] as String?,
        j['treinosPorSemana'] as int?,
        j['duracaoEstimadaMin'] as int?,
        j['cardioMinSemana'] as int?,
        j['volumeSemanalPorGrupo'] == null
            ? null
            : {for (final e in (j['volumeSemanalPorGrupo'] as Json).entries) e.key: (e.value as num).toDouble()},
        j['rotinas'] == null ? null : jsonList(j['rotinas'], ClutchRoutine.fromJson),
      );
  final bool disponivel;
  final String? motivo;
  final int? treinosPorSemana, duracaoEstimadaMin, cardioMinSemana;
  final Map<String, double>? volumeSemanalPorGrupo;
  final List<ClutchRoutine>? rotinas;
}

class ClutchRoutine {
  const ClutchRoutine(this.nome, this.exercicios, this.core, this.cardio);
  factory ClutchRoutine.fromJson(Json j) => ClutchRoutine(j['nome'] as String, jsonList(j['exercicios'], ClutchExercise.fromJson),
      jsonList(j['core'], ClutchCore.fromJson), j['cardio'] == null ? null : ClutchCardio.fromJson(j['cardio'] as Json));
  final String nome;
  final List<ClutchExercise> exercicios;
  final List<ClutchCore> core;
  final ClutchCardio? cardio;
}

class ClutchExercise {
  const ClutchExercise(this.nome, this.grupoPrincipal, this.secundarios, this.tipo, this.series, this.aquecimento, this.reps,
      this.rir, this.descansoSeg, this.metodoPorSerie, this.biset, this.proximoNivel);
  factory ClutchExercise.fromJson(Json j) => ClutchExercise(
        j['nome'] as String,
        j['grupoPrincipal'] as String? ?? '',
        jsonStrings(j['secundarios']) ?? const [],
        j['tipo'] as String? ?? '',
        j['series'] as int? ?? 0,
        j['aquecimento'] as int? ?? 0,
        j['reps'] as String? ?? '',
        j['rir'] as String? ?? '',
        j['descansoSeg'] as int? ?? 0,
        jsonStrings(j['metodoPorSerie']) ?? const [],
        j['biset'] == null ? null : ClutchBiset.fromJson(j['biset'] as Json),
        j['proximoNivel'] as String?,
      );
  final String nome, grupoPrincipal, tipo, reps, rir;
  final List<String> secundarios, metodoPorSerie;
  final int series, aquecimento, descansoSeg;
  final ClutchBiset? biset;
  final String? proximoNivel;
}

class ClutchBiset {
  const ClutchBiset(this.com, this.posicao);
  factory ClutchBiset.fromJson(Json j) => ClutchBiset(j['com'] as String, j['posicao'] as int);
  final String com;
  final int posicao;
}

class ClutchCore {
  const ClutchCore(this.nome, this.series, this.reps, this.rir, this.descansoSeg);
  factory ClutchCore.fromJson(Json j) => ClutchCore(j['nome'] as String, j['series'] as int? ?? 0, j['reps'] as String? ?? '',
      j['rir'] as String? ?? '', j['descansoSeg'] as int? ?? 0);
  final String nome, reps, rir;
  final int series, descansoSeg;
}

class ClutchCardio {
  const ClutchCardio(this.minutos, this.intensidade, this.observacao);
  factory ClutchCardio.fromJson(Json j) =>
      ClutchCardio(j['minutos'] as int? ?? 0, j['intensidade'] as String? ?? '', j['observacao'] as String?);
  final int minutos;
  final String intensidade;
  final String? observacao;
}

class ClutchApplyResult {
  const ClutchApplyResult(this.studentId, this.planId, this.error);
  factory ClutchApplyResult.fromJson(Json j) =>
      ClutchApplyResult(j['studentId'] as String, j['planId'] as String?, j['error'] as String?);
  final String studentId;
  final String? planId, error;
}

/// Os três níveis, na ordem em que aparecem na chave do card.
abstract final class ClutchLevels {
  static const all = [
    (key: 'iniciante', label: 'Iniciante'),
    (key: 'intermediario', label: 'Intermediário'),
    (key: 'avancado', label: 'Avançado'),
  ];

  static String label(String key) => all.where((x) => x.key == key).firstOrNull?.label ?? key;
}

/// Texto do painel "Como definimos os níveis" (`SistemaPersonal.Shared/Data/niveis-clutch.json`
/// no APP, embutido no assembly). No Flutter o arquivo precisa virar asset da tela.
class ClutchLevelGuide {
  const ClutchLevelGuide(this.titulo, this.subtitulo, this.niveis, this.notas, this.referencias);
  factory ClutchLevelGuide.fromJson(Json j) => ClutchLevelGuide(
        j['titulo'] as String,
        j['subtitulo'] as String? ?? '',
        {for (final e in (j['niveis'] as Json).entries) e.key: ClutchLevelGuideLevel.fromJson(e.value as Json)},
        jsonStrings(j['notas']) ?? const [],
        jsonStrings(j['referencias']) ?? const [],
      );
  final String titulo, subtitulo;
  final Map<String, ClutchLevelGuideLevel> niveis;
  final List<String> notas, referencias;
}

class ClutchLevelGuideLevel {
  const ClutchLevelGuideLevel(this.nome, this.faixa, this.quem, this.resumo, this.linhas);
  factory ClutchLevelGuideLevel.fromJson(Json j) => ClutchLevelGuideLevel(
        j['nome'] as String,
        [for (final v in (j['faixa'] as List?) ?? const []) v as int],
        j['quem'] as String? ?? '',
        j['resumo'] as String? ?? '',
        [for (final l in (j['linhas'] as List?) ?? const []) (item: l['item'] as String, texto: l['texto'] as String)],
      );
  final String nome, quem, resumo;
  final List<int> faixa;
  final List<({String item, String texto})> linhas;
}

class LevelStats {
  const LevelStats(this.daysPerWeek, this.frequencyPerGroup, this.exercisesPerRoutine, this.minutes);
  final int daysPerWeek;
  final double frequencyPerGroup, exercisesPerRoutine;
  final int? minutes;
}

/// Números e textos derivados dos Treinos Clutch, mostrados no card e na gaveta.
abstract final class ClutchProgramMath {
  static const omsMinCardioMinutes = 150;
  static const omsMaxCardioMinutes = 300;

  /// Nível que o card abre: o primeiro disponível na ordem dos níveis.
  static String defaultLevel(ClutchProgram program) =>
      ClutchLevels.all.map((l) => l.key).where((k) => program.niveis[k]?.disponivel ?? false).firstOrNull ?? 'intermediario';

  static LevelStats? stats(ClutchProgramLevel level) {
    final routines = level.rotinas;
    if (!level.disponivel || routines == null || routines.isEmpty) return null;
    final days = level.treinosPorSemana ?? routines.length;
    // Quantas vezes por semana cada grupo é o principal de algum exercício.
    final pairs = <(String, int)>{
      for (var i = 0; i < routines.length; i++)
        for (final e in routines[i].exercicios) (e.grupoPrincipal, i),
    };
    final counts = <String, int>{};
    for (final (group, _) in pairs) {
      counts[group] = (counts[group] ?? 0) + 1;
    }
    final groups = counts.values.map((c) => c * days / routines.length).toList();
    final frequency = groups.isEmpty ? 0.0 : roundHalfAway(groups.reduce((a, b) => a + b) / groups.length, 1);
    final exercises =
        roundHalfAway(routines.map((r) => r.exercicios.length).reduce((a, b) => a + b) / routines.length, 1);
    return LevelStats(days, frequency, exercises, level.duracaoEstimadaMin);
  }

  /// "2 aquec. + 3 normais + 1 até a falha", na ordem em que as séries acontecem.
  static String methodSummary(ClutchExercise exercise) {
    final parts = <String>[];
    if (exercise.aquecimento > 0) parts.add('${exercise.aquecimento} aquec.');
    final methods = exercise.metodoPorSerie;
    var i = 0;
    while (i < methods.length) {
      var j = i;
      while (j < methods.length && methods[j] == methods[i]) {
        j++;
      }
      final count = j - i;
      parts.add('$count ${methods[i] == 'Normal' ? (count == 1 ? 'normal' : 'normais') : methods[i].toLowerCase()}');
      i = j;
    }
    return parts.join(' + ');
  }

  /// Faixa de séries por grupo na semana do nível (regras do arquivo).
  static (double min, double max)? band(Object? rules, String level) {
    if (rules is! Map) return null;
    final bands = rules['faixaSeriesPorGrupoSemana'];
    if (bands is! Map) return null;
    final b = bands[level];
    if (b is! List || b.length < 2) return null;
    return ((b[0] as num).toDouble(), (b[1] as num).toDouble());
  }

  /// Minutos de cardio da semana contra a meta da OMS/ACSM (150–300 min moderados).
  static String cardioNote(int? minutesPerWeek) {
    if (minutesPerWeek == null) return 'Sem cardio no treino.';
    final minutes = minutesPerWeek;
    if (minutes >= omsMinCardioMinutes) {
      return '$minutes min de cardio na semana: dentro da meta OMS/ACSM ($omsMinCardioMinutes–$omsMaxCardioMinutes min moderados).';
    }
    return '$minutes min de cardio na semana. Faltam ${omsMinCardioMinutes - minutes} min para a meta mínima da OMS/ACSM ($omsMinCardioMinutes min moderados): complete em outros dias.';
  }

  static String number(double value) => formatDecimalPt(value, 1);
}
