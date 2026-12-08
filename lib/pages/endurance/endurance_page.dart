import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'endurance_hub.dart';

/// `Endurance.razor` (`/endurance`, `/endurance/{tab}`). O treino próprio mora na aba Endurance
/// de "Meus treinos" e a biblioteca do personal na de "Biblioteca de treinos": esta rota só
/// redireciona, para os links que já apontam para cá (editor, atividade, volta do OAuth do
/// relógio) seguirem valendo. Fica de pé só o calendário de um aluno (`?aluno=`).
class EndurancePage extends StatefulWidget {
  const EndurancePage({super.key, this.tab, this.aluno, this.concluir, this.erro});

  final String? tab;

  /// Aluno que o personal acompanha (`?aluno=`); nulo = o próprio usuário.
  final String? aluno;

  /// Volta do OAuth do relógio: ticket cifrado (`?concluir=`) ou erro (`?erro=`).
  final String? concluir, erro;

  /// Para onde a rota manda; nulo = fica (calendário do aluno).
  static String? redirectFor(String? tab, String? aluno, String query) => tab == 'biblioteca'
      ? '/biblioteca-treinos/endurance'
      : aluno == null
          ? '/treinos/endurance/${tab ?? 'calendario'}${query.isEmpty ? '' : '?$query'}'
          : null;

  @override
  State<EndurancePage> createState() => _EndurancePageState();
}

class _EndurancePageState extends State<EndurancePage> {
  String? get _redirect => EndurancePage.redirectFor(widget.tab, widget.aluno, GoRouterState.of(context).uri.query);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = _redirect;
    if (target != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? context.go(target) : null);
  }

  @override
  Widget build(BuildContext context) {
    if (_redirect != null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        EnduranceHub(ownerId: widget.aluno, tab: widget.tab, baseHref: '/endurance', ticket: widget.concluir, callbackError: widget.erro),
      ],
    );
  }
}
