import 'package:flutter/foundation.dart';

/// Endereço da API, incorporado no build como o `ClutchApiBaseUrl` do MAUI:
/// `flutter run --dart-define=API_BASE_URL=https://...`.
/// Sem o define vale o padrão de desenvolvimento: `10.0.2.2` é o localhost do PC visto
/// pelo emulador Android (no simulador iOS, passe `http://localhost:5096`).
abstract final class Env {
  static const _raw = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:5096');

  /// Validado na inicialização: release sem HTTPS não sobe, como no csproj do MAUI.
  static Uri get apiBaseUrl {
    final uri = Uri.tryParse(_raw);
    if (uri == null || !uri.isAbsolute) {
      throw StateError('API_BASE_URL inválida: "$_raw".');
    }
    if (kReleaseMode && uri.scheme != 'https') {
      throw StateError('API_BASE_URL deve usar HTTPS em release.');
    }
    return uri;
  }
}
