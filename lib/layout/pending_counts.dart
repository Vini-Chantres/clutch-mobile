import 'package:flutter/foundation.dart';

/// `PendingRequestsState` + `PendingAppointmentsState`: os badges de "Solicitações" e
/// "Consultas" no menu. Dois números separados de propósito — somá-los faria o usuário
/// abrir a tela errada atrás do que está pendente. O `MainShell` cria um por sessão e o
/// provê às telas, que acertam o número depois de cada ação.
class PendingCounts extends ChangeNotifier {
  int _requests = 0, _appointments = 0;

  int get requests => _requests;
  int get appointments => _appointments;

  /// Redesenhar o menu quando nada mudou é trabalho por nada.
  set requests(int v) {
    if (v == _requests) return;
    _requests = v;
    notifyListeners();
  }

  set appointments(int v) {
    if (v == _appointments) return;
    _appointments = v;
    notifyListeners();
  }
}
