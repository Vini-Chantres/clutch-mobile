import 'dart:math' as math;

import 'training_models.dart';
import 'training_volume.dart';

/// `StudentRoutineCard.Summary`.
class RoutineCardSummary {
  const RoutineCardSummary({
    required this.title,
    required this.autoTitle,
    required this.technicalName,
    required this.minutes,
    required this.exerciseCount,
    required this.place,
    required this.needs,
    required this.moreNeeds,
    required this.intensity,
    required this.cover,
    required this.preview,
    required this.groups,
  });
  final String title, technicalName, place;
  final bool autoTitle;
  final int? minutes;
  final int exerciseCount, moreNeeds;
  final List<String> needs, groups;
  final String? intensity;
  final Exercise? cover;
  final List<Exercise> preview;
}

/// `StudentRoutineCard.cs`: o treino na linguagem do aluno — o que vai fazer, quanto tempo
/// leva, onde e o que levar. Usado pelo card "Hoje" do Início, por Meus treinos e pela
/// prévia do editor.
abstract final class StudentRoutineCard {
  // Multiarticulares (padrão de movimento do catálogo): a capa sai do primeiro deles.
  static const _compoundPatterns = {
    'agachamento', 'afundo', 'dobradica', 'empurrar_horizontal', 'empurrar_vertical', 'puxar_horizontal',
    'puxar_vertical', 'carregamento',
  };

  // Equipamento que não é "levar": o corpo e o que a academia já tem montado.
  static const _notNeeds = {'peso corporal', 'máquina', 'smith', 'polia', 'aparelho de cardio'};

  /// Nome de cada grupo do Desempenho para o aluno. Grupos que viram a mesma palavra se juntam.
  static const friendly = {
    'Peito': 'peito',
    'Costas': 'costas',
    'Ombros': 'ombros',
    'Bíceps': 'braços',
    'Tríceps': 'braços',
    'Antebraço': 'braços',
    'Quadríceps': 'pernas',
    'Posterior de coxa': 'posterior',
    'Glúteos': 'glúteo',
    'Adutores': 'pernas',
    'Panturrilha': 'panturrilha',
    'Abdômen / Core': 'abdômen',
  };

  /// Execução estimada por repetição, sem prescrição de tempo.
  static const secondsPerRep = 3;

  // ponytail: descanso padrão quando o personal não prescreveu; trocar pelo padrão do personal se ele existir.
  static const defaultRestSeconds = 60;

  static RoutineCardSummary build(RoutineView routine, List<Exercise> catalog, String? planName) {
    final byId = <String, Exercise>{};
    for (final e in catalog) {
      byId.putIfAbsent(e.id, () => e);
    }
    final ordered = [...routine.exercises]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    // Aquecimento = exercício só com séries de aquecimento: não ilustra nem dá título.
    final main = ordered.where((e) => e.sets.isEmpty || e.sets.any((s) => !TrainingVolume.isWarmup(s.setType))).toList();
    final mainCatalog = main.map((e) => byId[e.exerciseId]).whereType<Exercise>().toList();

    final items = main
        .map((e) => VolumeItem(e.exerciseId, e.exerciseName, e.muscleGroup,
            e.sets.where((s) => !TrainingVolume.isWarmup(s.setType)).length.toDouble()))
        .toList();
    final volume = TrainingVolume.compute(items, catalog, 1);
    final groups = _ranked(volume.byGroup);
    // O título olha só o músculo principal: com os secundários (½) duas peças já somavam
    // quatro regiões e virava "Corpo todo". O secundário fica no mapa.
    final primary = TrainingVolume.compute(items, catalog, 1, 0);

    final auto = autoTitle(_ranked(primary.byGroup), primary.byPart, _endsWithCircuit(ordered));
    final chosenCover = routine.coverExerciseId == null ? null : byId[routine.coverExerciseId];
    final cover = chosenCover?.imageUrl != null
        ? chosenCover
        : mainCatalog
                .where((e) => e.imageUrl != null && e.movementPattern != null && _compoundPatterns.contains(e.movementPattern!.toLowerCase()))
                .firstOrNull ??
            mainCatalog.where((e) => e.imageUrl != null).firstOrNull;

    final needs = mainCatalog
        .map((e) => e.equipment?.trim())
        .whereType<String>()
        .where((e) => e.isNotEmpty && !_notNeeds.contains(e.toLowerCase()))
        .map((e) => e.toLowerCase())
        .toSet()
        .toList();

    final studentTitle = routine.studentTitle;
    final hasStudentTitle = studentTitle != null && studentTitle.trim().isNotEmpty;
    return RoutineCardSummary(
      title: hasStudentTitle ? studentTitle.trim() : auto,
      autoTitle: !hasStudentTitle,
      technicalName: routine.name,
      minutes: estimateMinutes(ordered),
      exerciseCount: ordered.length,
      place: isHome(planName) ? 'em casa' : 'na academia',
      needs: needs.take(3).toList(),
      moreNeeds: math.max(0, needs.length - 3),
      intensity: intensity(ordered),
      cover: cover,
      preview: mainCatalog.where((e) => e.imageUrl != null).take(4).toList(),
      groups: groups.map((g) => g.key).toList(),
    );
  }

  // ponytail: "domiciliar" sai do nome do plano (não há campo de local no plano).
  static bool isHome(String? planName) {
    final n = planName?.toLowerCase();
    return n != null && (n.contains('domicil') || n.contains('em casa'));
  }

  /// Título automático: os 2 ou 3 grupos com mais séries no músculo principal, na palavra
  /// do aluno. Quatro regiões ou mais com peso real viram "Corpo todo"; circuito no fim
  /// acrescenta ", com circuito no fim".
  static String autoTitle(List<MapEntry<String, double>> groups, Map<String, double> byPart, bool circuitAtEnd) {
    final suffix = circuitAtEnd ? ', com circuito no fim' : '';
    if (groups.isEmpty) return 'Treino$suffix';

    String word(String g) => friendly[g] ?? g.toLowerCase();
    final total = groups.fold(0.0, (sum, g) => sum + g.value);
    final regions = groups.where((g) => g.value >= total * 0.15).map((g) => word(g.key)).toSet();
    if (regions.length >= 4) return 'Corpo todo$suffix';

    final top = groups.first.value;
    var words = groups.where((g) => g.value >= top * 0.5).map((g) => word(g.key)).toSet().take(3).toList();

    // Abdômen com lombar (eretores) é a dupla do "Abdômen e lombar" da tabela.
    if (words[0] == 'abdômen' && (byPart['Eretores da espinha'] ?? 0) > 0) words = ['abdômen', 'lombar'];
    if (words.length == 2 && words.contains('pernas') && words.contains('glúteo')) words = ['pernas', 'glúteo'];

    final text = switch (words.length) {
      1 => words[0],
      2 => '${words[0]} e ${words[1]}',
      _ => '${words.take(words.length - 1).join(', ')} e ${words.last}',
    };
    return '${text[0].toUpperCase()}${text.substring(1)}$suffix';
  }

  static List<MapEntry<String, double>> _ranked(Map<String, double> byGroup) =>
      byGroup.entries.where((g) => g.value > 0 && g.key != TrainingVolume.otherGroup).toList()
        ..sort((a, b) => b.value.compareTo(a.value));

  static bool _endsWithCircuit(List<RoutineExerciseView> ordered) {
    final id = ordered.isEmpty ? null : ordered.last.circuitId;
    return ordered.length > 1 && id != null && ordered.where((e) => e.circuitId == id).length > 1;
  }

  /// Σ por série de execução (reps × 3 s, ou o tempo prescrito) e descanso prescrito. Em
  /// biset/circuito o descanso conta uma vez por volta (o do último do grupo). Arredonda
  /// para 5 min; nulo sem exercício.
  static int? estimateMinutes(List<RoutineExerciseView> ordered) {
    if (ordered.isEmpty) return null;
    var seconds = 0;
    for (var i = 0; i < ordered.length; i++) {
      final ex = ordered[i];
      final c = ex.circuitId;
      final lastOfGroup = c == null || i == ordered.length - 1 || ordered[i + 1].circuitId != c;
      final sets = ex.sets.isEmpty ? <PlannedSet?>[null] : ex.sets;
      for (final set in sets) {
        final d = set?.targetDurationSeconds;
        seconds += d != null && d > 0 ? d : (set?.targetReps ?? 10) * secondsPerRep;
        if (lastOfGroup) seconds += set?.restSeconds ?? defaultRestSeconds;
      }
    }
    return math.max(5, (seconds / 300).round() * 5);
  }

  /// Média do RIR prescrito: ≤ 1 forte, 2–3 moderada, ≥ 4 leve. Sem RIR, nulo.
  static String? intensity(List<RoutineExerciseView> ordered) {
    final values = ordered
        .expand((e) => e.sets)
        .where((s) => !TrainingVolume.isWarmup(s.setType))
        .map((s) => _rirValue(s.rir))
        .whereType<double>()
        .toList();
    if (values.isEmpty) return null;
    final avg = values.reduce((a, b) => a + b) / values.length;
    return avg < 1.5 ? 'forte' : avg < 3.5 ? 'moderada' : 'leve';
  }

  // "2" → 2; "1–2" → 1,5. Texto sem número, nulo.
  static double? _rirValue(String? rir) {
    if (rir == null || rir.trim().isEmpty) return null;
    final numbers =
        RegExp(r'\d+([.,]\d+)?').allMatches(rir).map((m) => double.parse(m.group(0)!.replaceAll(',', '.'))).toList();
    return numbers.isEmpty ? null : numbers.reduce((a, b) => a + b) / numbers.length;
  }
}
