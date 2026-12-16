import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/training/perf_parts.dart';
import 'endurance_activities_tab.dart';
import 'endurance_calendar_tab.dart';
import 'endurance_connections_tab.dart';
import 'endurance_zones_tab.dart';

/// `EnduranceHub.razor`: corpo do Endurance (seções + conteúdo), usado em /endurance, na aba
/// Endurance de "Meus treinos" e na ficha do aluno. Com [baseHref] as seções são rotas; sem
/// ele, trocam no lugar — na ficha, uma rota tiraria o personal do painel.
class EnduranceHub extends StatefulWidget {
  const EnduranceHub({
    super.key,
    this.ownerId,
    this.tab,
    this.baseHref,
    this.heading = true,
    this.ticket,
    this.callbackError,
  });

  /// Aluno que o personal está acompanhando; nulo = o próprio usuário.
  final String? ownerId;

  /// Seção vinda da rota; sem [baseHref] é só a inicial.
  final String? tab;

  /// Rota das seções (ex.: "/endurance"); nulo = troca no lugar.
  final String? baseHref;

  /// Título "Endurance" — some quando a tela já tem o próprio.
  final bool heading;

  /// Volta do OAuth do relógio: ticket cifrado e erro.
  final String? ticket, callbackError;

  /// A biblioteca do personal mora em "Biblioteca de treinos", aba Endurance.
  static const tabs = [('calendario', 'Calendário'), ('atividades', 'Atividades'), ('zonas', 'Zonas'), ('conexoes', 'Relógios')];

  @override
  State<EnduranceHub> createState() => _EnduranceHubState();
}

class _EnduranceHubState extends State<EnduranceHub> {
  String? _localTab;

  String get _current {
    final tab = widget.baseHref == null ? _localTab ?? widget.tab : widget.tab;
    return EnduranceHub.tabs.any((t) => t.$1 == tab) ? tab! : 'calendario';
  }

  String _href(String key) => '${widget.baseHref}/$key${widget.ownerId == null ? '' : '?aluno=${widget.ownerId}'}';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isPersonal = context.watch<AuthState>().currentUser?.role == Roles.personal;
    final owner = widget.ownerId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        if (widget.heading)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              PerfEyebrow(owner == null ? (isPersonal ? 'Seu treino' : 'Seus treinos') : 'Aluno'),
              Semantics(
                header: true,
                child: Text('Endurance', style: TextStyle(color: c.text, fontSize: 28, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        PerfSegmented<String>(
          label: 'Seções do Endurance',
          options: EnduranceHub.tabs,
          value: _current,
          onChanged: (key) => widget.baseHref == null ? setState(() => _localTab = key) : context.go(_href(key)),
        ),
        switch (_current) {
          'atividades' => EnduranceActivitiesTab(key: ValueKey('a$owner'), ownerId: owner),
          'zonas' => EnduranceZonesTab(key: ValueKey('z$owner'), ownerId: owner),
          'conexoes' => EnduranceConnectionsTab(
              key: ValueKey('c$owner'), ownerId: owner, ticket: widget.ticket, callbackError: widget.callbackError),
          _ => EnduranceCalendarTab(key: ValueKey('k$owner'), ownerId: owner, isPersonal: isPersonal),
        },
      ],
    );
  }
}
