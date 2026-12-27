import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// `StudentNav`: a ficha (gaveta de Meus alunos) tem endereço próprio, e o Voltar das telas do
/// aluno leva a ela, com a aba certa.
/// Aba: treinos, endurance, evolucao, estatisticas, dieta, avaliacao, historico ou financeiro.
String studentSheet(String studentId, [String tab = 'treinos']) => '/alunos?ficha=$studentId&aba=$tab';

/// Endereço aberto, com a query; nulo fora do roteador (testes de uma tela só).
String? currentAddress(BuildContext context) =>
    GoRouter.maybeOf(context)?.routerDelegate.currentConfiguration.uri.toString();

/// Guarda a rolagem por endereço e devolve ao voltar. O conteúdo carrega depois da tela: a posição
/// só é aplicada quando ele já tem altura para ela.
class KeepScroll extends StatefulWidget {
  const KeepScroll({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller) builder;

  static final _offsets = <String, double>{};

  /// Chegou a um endereço por um link (não pelo voltar): começa do topo.
  static void forget(String address) => _offsets.remove(address);

  @override
  State<KeepScroll> createState() => _KeepScrollState();
}

class _KeepScrollState extends State<KeepScroll> {
  final _controller = ScrollController();
  double? _wanted;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _wanted = KeepScroll._offsets[currentAddress(context)];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _restore() {
    final wanted = _wanted;
    if (wanted == null || !mounted || !_controller.hasClients || _controller.position.maxScrollExtent < wanted) return;
    _wanted = null;
    _controller.jumpTo(wanted);
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          if (_wanted != null && n.depth == 0) WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
          return false;
        },
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth != 0) return false;
            // Rolou com o dedo antes de o conteúdo chegar: vale a posição nova.
            if (n.dragDetails != null) _wanted = null;
            final address = currentAddress(context);
            if (_wanted == null && address != null) KeepScroll._offsets[address] = n.metrics.pixels;
            return false;
          },
          child: widget.builder(context, _controller),
        ),
      );
}
