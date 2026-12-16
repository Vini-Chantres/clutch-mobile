/// `CircuitLayout.cs`: lugar de um exercício no circuito da rotina. "A2" é o segundo
/// exercício do primeiro circuito; as voltas são o maior número de séries do grupo.
class CircuitSlot {
  const CircuitSlot(this.circuitId, this.letter, this.position, this.count, this.rounds);

  final String circuitId, letter;
  final int position, count, rounds;

  String get label => '$letter$position';
  bool get isFirst => position == 1;
  bool get isLast => position == count;

  String get title => switch (count) {
        2 => 'Biset $letter',
        3 => 'Triset $letter',
        _ => 'Circuito $letter',
      };

  String get roundsText => rounds == 1 ? '1 volta' : '$rounds voltas';

  /// Classes do bloco no APP (`is-circuit circuit-first circuit-last`): o trilho liga os
  /// exercícios do mesmo grupo. A tela decide o desenho por [isFirst]/[isLast].
  String get cssClass => 'is-circuit${isFirst ? ' circuit-first' : ''}${isLast ? ' circuit-last' : ''}';
}

abstract final class CircuitLayout {
  /// Um lugar por item, na ordem da rotina (nulo fora de circuito). As letras seguem a
  /// ordem em que cada circuito aparece.
  static List<CircuitSlot?> forItems<T>(List<T> items, String? Function(T) circuitId, int Function(T) setCount) {
    final groups = <String, List<(int index, int sets)>>{};
    for (var i = 0; i < items.length; i++) {
      final id = circuitId(items[i]);
      if (id != null) (groups[id] ??= []).add((i, setCount(items[i])));
    }
    final slots = List<CircuitSlot?>.filled(items.length, null);
    var g = 0;
    for (final MapEntry(key: id, value: members) in groups.entries) {
      final letter = String.fromCharCode('A'.codeUnitAt(0) + g % 26);
      final rounds = members.map((m) => m.$2).reduce((a, b) => a > b ? a : b);
      for (var i = 0; i < members.length; i++) {
        slots[members[i].$1] = CircuitSlot(id, letter, i + 1, members.length, rounds);
      }
      g++;
    }
    return slots;
  }
}
