/// A escala de PSE (0–10): nome, como se sente, as séries e o fôlego de cada número.
/// Fonte única (espelha `EffortScale.cs` do site): fim do treino, histórico e visão do
/// personal leem daqui. O valor salvo continua sendo só o inteiro.
class EffortLevel {
  const EffortLevel(this.value, this.name, this.feels, this.sets, this.breath);
  final int value;
  final String name, feels, sets, breath;
}

abstract final class EffortLevels {
  static const all = [
    EffortLevel(0, 'Repouso', 'Nenhum esforço. Como ficar sentado no sofá.', '—', 'Normal'),
    EffortLevel(1, 'Muito, muito leve', 'Quase não sentiu. Como arrumar a casa devagar.', 'Sobrava muito mais do que 6 reps', 'Normal, conversa à vontade'),
    EffortLevel(2, 'Leve', 'Fez sem pensar. O corpo aqueceu, e só.', 'Sobravam 6 reps ou mais', 'Conversa à vontade'),
    EffortLevel(3, 'Moderado', 'Sentiu o treino, mas foi confortável do começo ao fim.', 'Sobravam 4 a 5 reps', 'Um pouco mais rápido, conversa fácil'),
    EffortLevel(4, 'Um pouco difícil', 'Começou a cansar, mas sobrou bastante energia.', 'Sobravam 3 a 4 reps', 'Fala frases inteiras'),
    EffortLevel(5, 'Difícil', 'Precisou de foco. Os músculos queimaram nas últimas reps.', 'Sobravam umas 3 reps', 'Fala frases curtas'),
    EffortLevel(6, 'Bem difícil', 'Cansativo. Terminou sentindo que trabalhou de verdade.', 'Sobravam 2 a 3 reps', 'Poucas palavras entre as respirações'),
    EffortLevel(7, 'Muito difícil', 'Pesado. Várias séries bem perto do limite.', 'Sobravam 1 a 2 reps', 'Difícil falar logo depois da série'),
    EffortLevel(8, 'Muito, muito difícil', 'Muito pesado. Usou todo o descanso e pensou em parar em algumas séries.', 'Sobrava 1 rep, às vezes nenhuma', 'Quase só respira'),
    EffortLevel(9, 'Quase máximo', 'Bem perto do seu limite. Mal conseguiria fazer mais uma série.', 'Muitas séries até a falha', 'Sem fôlego para falar'),
    EffortLevel(10, 'Máximo', 'O treino mais duro que você já fez. Não daria para fazer mais nada.', 'Tudo até a falha', 'Exaustão total'),
  ];

  /// As 5 zonas de cor: (primeiro número, último número, nome).
  static const zones = [(0, 2, 'Leve'), (3, 4, 'Moderado'), (5, 6, 'Difícil'), (7, 8, 'Muito difícil'), (9, 10, 'Máximo')];

  /// Zona de 0 a 4 (índice de `effort` nos tokens).
  static int zone(int v) => v <= 2 ? 0 : v <= 4 ? 1 : v <= 6 ? 2 : v <= 8 ? 3 : 4;

  static String name(int v) => all[v.clamp(0, 10)].name;

  /// "6 · Bem difícil".
  static String label(int v) => '$v · ${name(v)}';

  /// Aviso de realismo; não bloqueia o salvamento.
  static String? realismWarning(int v, int workSets) => v == 10
      ? '10 é o seu limite absoluto: não daria para fazer nem mais uma série. Se ainda sobrava alguma energia, 8 ou 9 descreve melhor.'
      : v <= 1 && workSets > 0
      ? '0 e 1 são quase sem esforço. Se você sentiu os músculos trabalhando, 2 ou 3 descreve melhor.'
      : null;
}
