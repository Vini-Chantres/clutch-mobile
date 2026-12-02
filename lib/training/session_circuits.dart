import '../app/guid.dart';
import 'workout_draft.dart';

/// `SessionCircuits.cs`: montar e desfazer circuitos durante o treino. Mexe só no rascunho
/// da sessão: a API não grava circuito da sessão, e o plano continua como estava.
abstract final class SessionCircuits {
  /// Exercícios que podem entrar no circuito de [anchor]: os que estão soltos.
  static List<DraftExercise> candidates(List<DraftExercise> exercises, DraftExercise anchor) =>
      exercises.where((e) => e.circuitId == null && !identical(e, anchor)).toList();

  /// Põe [other] no circuito de [anchor] (criando um, se ele estiver solto), logo depois do
  /// último do grupo — o circuito precisa ser contíguo.
  static String join(List<DraftExercise> exercises, DraftExercise anchor, DraftExercise other) {
    final id = anchor.circuitId ??= newGuid();
    exercises.remove(other);
    other.circuitId = id;
    exercises.insert(exercises.lastIndexWhere((e) => e.circuitId == id) + 1, other);
    // O tipo do plano (biset, pré-exaustão…) não vale mais com outra quantidade.
    for (final member in exercises.where((e) => e.circuitId == id)) {
      member.combinationType = null;
    }
    return id;
  }

  /// Solta todos os exercícios do circuito de [anchor], na ordem em que estão.
  static void split(Iterable<DraftExercise> exercises, DraftExercise anchor) {
    final id = anchor.circuitId;
    if (id == null) return;
    for (final member in exercises.where((e) => e.circuitId == id).toList()) {
      member.circuitId = null;
      member.combinationType = null;
    }
  }
}
