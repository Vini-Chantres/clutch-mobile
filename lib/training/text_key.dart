/// `TextKey.cs`: comparação de texto digitado, sem acento e sem diferença de maiúscula.
///
/// O Dart não tem normalização Unicode (FormD) na biblioteca padrão; a tabela cobre as
/// letras acentuadas do português e do espanhol, que é o que o catálogo usa. Cada
/// caractere vira exatamente um, então a posição no texto dobrado é a mesma do original
/// (o [TextKey.match] depende disso).
abstract final class TextKey {
  static const _from = 'áàâãäåéèêëíìîïóòôõöúùûüçñýÿÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ';
  static const _to = 'aaaaaaeeeeiiiiooooouuuucnyyaaaaaaeeeeiiiiooooouuuucny';
  static final Map<int, int> _map = {
    for (var i = 0; i < _from.length; i++) _from.codeUnitAt(i): _to.codeUnitAt(i),
  };

  /// Sem acento e em minúsculas.
  static String fold(String? value) {
    if (value == null || value.isEmpty) return '';
    return String.fromCharCodes(value.toLowerCase().codeUnits.map((c) => _map[c] ?? c));
  }

  static bool contains(String? text, String? query) =>
      query == null || query.trim().isEmpty || fold(text).contains(fold(query.trim()));

  /// Busca que perdoa erro de digitação (APP `391245e`): cada palavra digitada precisa
  /// aparecer no texto (sem acento) ou ficar a até 1 letra de distância de uma palavra dele
  /// (2 a partir de 8 letras), contando prefixo — "agachamnto" acha "Agachamento".
  /// Devolve null se não casa; 0 se casou exato; maior = mais erros (ordenar crescente).
  static int? fuzzyRank(String? text, String? query) {
    final terms = _words(query);
    if (terms.isEmpty) return 0;
    final folded = fold(text);
    final words = _words(folded);
    var rank = 0;
    for (final term in terms) {
      if (folded.contains(term)) continue;
      final allowed = term.length >= 8 ? 2 : term.length >= 4 ? 1 : 0;
      final best = allowed == 0 || words.isEmpty
          ? 1 << 30
          : words.map((w) => _prefixDistance(term, w)).reduce((a, b) => a < b ? a : b);
      if (best > allowed) return null;
      rank += best;
    }
    return rank;
  }

  static final _space = RegExp(r'\s+');
  static final _notLetterOrDigit = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  static List<String> _words(String? value) => fold(value)
      .split(_space)
      .map((w) => w.replaceAll(_notLetterOrDigit, ''))
      .where((w) => w.isNotEmpty)
      .toList();

  // Menor distância entre o termo e a palavra inteira ou um começo dela com tamanho
  // próximo ao do termo — quem digita ainda não terminou.
  static int _prefixDistance(String term, String word) {
    var best = _distance(term, word);
    final hi = word.length - 1 < term.length + 1 ? word.length - 1 : term.length + 1;
    for (var len = term.length - 1 < 1 ? 1 : term.length - 1; len <= hi; len++) {
      final d = _distance(term, word.substring(0, len));
      if (d < best) best = d;
    }
    return best;
  }

  /// Damerau (transposição conta 1), como o `TextKey.Distance` do APP.
  static int _distance(String a, String b) {
    final d = List.generate(a.length + 1, (i) => List<int>.filled(b.length + 1, 0));
    for (var i = 0; i <= a.length; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var v = d[i - 1][j] + 1;
        if (d[i][j - 1] + 1 < v) v = d[i][j - 1] + 1;
        if (d[i - 1][j - 1] + cost < v) v = d[i - 1][j - 1] + cost;
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && d[i - 2][j - 2] + 1 < v) {
          v = d[i - 2][j - 2] + 1;
        }
        d[i][j] = v;
      }
    }
    return d[a.length][b.length];
  }

  /// Onde a busca casa no texto original (início, tamanho), ignorando acento.
  static (int start, int length)? match(String? text, String? query) {
    if (text == null || text.isEmpty || query == null || query.trim().isEmpty) return null;
    // toLowerCase pode mudar o tamanho em raros casos (İ); dobra caractere a caractere.
    final folded = text.split('').map((c) {
      final f = fold(c);
      return f.length == 1 ? f : c.toLowerCase();
    }).join();
    final q = fold(query.trim());
    final index = folded.indexOf(q);
    return index < 0 ? null : (index, q.length);
  }
}
