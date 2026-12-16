import 'package:url_launcher/url_launcher.dart';

/// Formatos de data do APP (`ToString("dd/MM/yyyy HH:mm")`, sempre na hora local) e o
/// filtro `SafeExternalLink`. Sem `intl`: são poucos padrões fixos em pt-BR.
String _pad(int v) => v.toString().padLeft(2, '0');

/// Parse de `DateTimeOffset`/`DateTime` da API, convertido para a hora local.
DateTime parseInstant(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? parseInstantOrNull(Object? v) => v is String && v.isNotEmpty ? DateTime.parse(v).toLocal() : null;

/// `dd/MM`
String fmtDayMonth(DateTime d) => '${_pad(d.day)}/${_pad(d.month)}';

/// `dd/MM/yy`
String fmtShortDate(DateTime d) => '${fmtDayMonth(d)}/${_pad(d.year % 100)}';

/// `dd/MM/yyyy`
String fmtDate(DateTime d) => '${fmtDayMonth(d)}/${d.year.toString().padLeft(4, '0')}';

/// `HH:mm`
String fmtTime(DateTime d) => '${_pad(d.hour)}:${_pad(d.minute)}';

/// `dd/MM/yyyy HH:mm`
String fmtDateTime(DateTime d) => '${fmtDate(d)} ${fmtTime(d)}';

/// `dd/MM HH:mm`
String fmtDayMonthTime(DateTime d) => '${fmtDayMonth(d)} ${fmtTime(d)}';

const kWeekdaysPt = ['segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira', 'sábado', 'domingo'];
const kMonthsPt = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

/// `dddd` em pt-BR.
String weekdayPt(DateTime d) => kWeekdaysPt[d.weekday - 1];

/// `SafeExternalLink.Http`: só http(s) absoluto, com host, sem usuário/senha e sem
/// caractere de controle. `null` = não vira link.
String? safeHttpLink(String? value) {
  if (value == null || value.trim().isEmpty || value.length > 2048) return null;
  if (value.codeUnits.any((c) => c < 0x20 || (c >= 0x7f && c <= 0x9f))) return null;
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !uri.isAbsolute || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
  if (uri.host.trim().isEmpty || uri.userInfo.isNotEmpty) return null;
  return uri.toString();
}

/// Abre um link remoto fora do app (`target="_blank"`), só se passar no [safeHttpLink].
Future<bool> openExternal(String? value) async {
  final safe = safeHttpLink(value);
  if (safe == null) return false;
  return launchUrl(Uri.parse(safe), mode: LaunchMode.externalApplication);
}

/// `ContactFormat.Whatsapp`: o banco guarda só dígitos; a máscara é remontada para leitura.
/// Fora do padrão brasileiro sai como veio.
String formatWhatsapp(String? digits) {
  if (digits == null || digits.trim().isEmpty) return '—';
  var d = digits.trim();
  if (d.length == 13 && d.startsWith('55')) d = d.substring(2);
  return switch (d.length) {
    11 => '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}',
    10 => '(${d.substring(0, 2)}) ${d.substring(2, 6)}-${d.substring(6)}',
    _ => d,
  };
}

/// `Math.Round` do .NET (meio vai para o par): 3,5 → 4 e 2,5 → 2.
int roundHalfEven(double v) {
  final r = v.roundToDouble();
  if ((v - v.truncateToDouble()).abs() == 0.5 && r % 2 != 0) return (r - v.sign).toInt();
  return r.toInt();
}
