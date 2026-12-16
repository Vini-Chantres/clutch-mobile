import 'package:clutch/training/text_key.dart';
import 'package:flutter_test/flutter_test.dart';

// Os mesmos casos do `TextKeyFuzzyTests.cs` do APP (391245e).
void main() {
  const matches = [
    ('Agachamento Livre', 'agachamento', 0),
    ('Rosca Bíceps', 'biceps', 0),
    ('Rosca Bíceps', 'rosc', 0),
    ('Agachamento Livre', 'agachamnto', 1),
    ('Elevação Pélvica', 'elevcao pelvica', 1),
    ('Supino Inclinado', 'supnio', 1),
    ('Desenvolvimento com Halteres', 'desenvolvimneto haltres', 2),
  ];
  for (final (text, query, rank) in matches) {
    test('"$query" acha "$text" com rank $rank', () => expect(TextKey.fuzzyRank(text, query), rank));
  }

  const rejects = [('Agachamento Livre', 'supino'), ('Remada Baixa', 'rsa'), ('', 'supino')];
  for (final (text, query) in rejects) {
    test('"$query" não acha "$text"', () => expect(TextKey.fuzzyRank(text, query), isNull));
  }
}
