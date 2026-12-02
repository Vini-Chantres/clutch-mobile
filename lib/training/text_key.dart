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
