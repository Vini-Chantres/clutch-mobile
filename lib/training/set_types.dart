/// `SetTypes.cs`: tipos de série. Os valores casam com o enum SetType da API (nome em
/// minúsculas, sem separador).
abstract final class SetTypes {
  static const all = [
    (value: 'normal', label: 'Normal'),
    (value: 'warmup', label: 'Aquecimento'),
    (value: 'dropset', label: 'Drop set'),
    (value: 'restpause', label: 'Rest-pause'),
    (value: 'failure', label: 'Até a falha'),
    (value: 'amrap', label: 'AMRAP'),
    (value: 'myoreps', label: 'Myo-reps'),
    (value: 'cluster', label: 'Cluster'),
    (value: 'forcedreps', label: 'Repetições forçadas'),
    (value: 'partials', label: 'Parciais'),
  ];

  static String label(String? value) {
    for (final t in all) {
      if (t.value == value) return t.label;
    }
    return value ?? 'Normal';
  }

  static String? description(String? value) => switch (value) {
        'normal' => 'Execute a série com a carga e a faixa de repetições indicadas, mantendo a técnica correta.',
        'warmup' => 'Série preparatória com carga mais leve, usada para ativar a musculatura e preparar o movimento.',
        'dropset' => 'Após concluir as repetições, reduza a carga e continue o exercício com pouco ou nenhum descanso.',
        'restpause' =>
          'Faça as repetições, descanse por um intervalo curto e continue com a mesma carga até completar o método indicado.',
        'failure' => 'Continue a série até não conseguir realizar outra repetição completa mantendo a técnica correta.',
        'amrap' =>
          'Realize o maior número possível de repetições com boa técnica, respeitando o limite definido pelo profissional.',
        'myoreps' =>
          'Uma série de ativação longa, perto da falha, seguida de mini-séries curtas com a mesma carga e poucas respirações de pausa.',
        'cluster' =>
          'A série é dividida em blocos de poucas repetições com pausa curta entre eles, para manter uma carga mais alta com boa técnica.',
        'forcedreps' => 'Ao chegar na falha, o parceiro ajuda em mais algumas repetições, só o suficiente para completar o movimento.',
        'partials' => 'Ao chegar na falha, continue com repetições curtas na parte mais alongada do movimento, sem pausa.',
        _ => null,
      };
}
