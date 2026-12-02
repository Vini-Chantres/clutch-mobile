/// `LocalNavigation.Destination` do APP: o `returnUrl` só vale se for um caminho deste
/// app. Qualquer coisa que pareça endereço externo, mesmo codificada várias vezes, cai no
/// início.
String localDestination(String? value) {
  const fallback = '/inicio';
  if (value == null || value.trim().isEmpty) return fallback;

  var decoded = value.trim();
  for (var i = 0; i < 8; i++) {
    final String next;
    try {
      next = Uri.decodeComponent(decoded);
    } catch (_) {
      return fallback;
    }
    if (next == decoded) break;
    decoded = next;
    if (i == 7) return fallback;
  }

  if (decoded.contains(r'\') || decoded.startsWith('//') || decoded.runes.any((r) => r < 0x20 || r == 0x7f)) {
    return fallback;
  }
  final uri = Uri.tryParse(decoded);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return fallback;
  return decoded.startsWith('/') ? decoded : '/$decoded';
}
