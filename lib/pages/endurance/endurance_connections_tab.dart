import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../endurance/endurance_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/side_drawer.dart';
import '../../widgets/surfaces.dart';
import 'endurance_ui.dart';

/// `EnduranceConnectionsTab.razor`: relógios do dono — conectar (com consentimento antes do
/// OAuth), preferências, histórico e desconectar. O profissional vê só o estado e a última
/// sincronização.
class EnduranceConnectionsTab extends StatefulWidget {
  const EnduranceConnectionsTab({super.key, this.ownerId, this.ticket, this.callbackError, this.openUrl});

  final String? ownerId;

  /// Ticket que o callback do provedor devolveu (`?concluir=`) e o erro (`?erro=`).
  final String? ticket, callbackError;

  /// Abre a página do provedor; injetável para os testes.
  final Future<void> Function(Uri url)? openUrl;

  /// Mesma versão do texto no servidor (`DeviceIntegrationService.ConsentVersion`).
  static const consentVersion = '2026-11-21';

  static String providerName(String provider) => switch (provider) { 'garmin' => 'Garmin', _ => provider };

  static String statusName(String status) => switch (status) {
        'active' => 'Conectado',
        'needsreauth' => 'Precisa reconectar',
        _ => 'Desconectado',
      };

  static String syncText(DateTime? at, [DateTime? now]) {
    if (at == null) return 'ainda não';
    final span = (now ?? DateTime.now()).difference(at);
    return span.inSeconds < 60
        ? 'agora'
        : span.inMinutes < 60
            ? 'há ${span.inMinutes} min'
            : span.inHours < 24
                ? 'há ${span.inHours} h'
                : 'há ${span.inDays} d';
  }

  @override
  State<EnduranceConnectionsTab> createState() => _EnduranceConnectionsTabState();
}

class _EnduranceConnectionsTabState extends State<EnduranceConnectionsTab> {
  late final _api = EnduranceApi(context.read<ApiClient>());
  List<DeviceProviderInfo>? _providers;
  List<DeviceConnectionInfo>? _connections;
  bool _busy = false;
  String? _error, _note;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final err = widget.callbackError;
    if (err != null) _error = err == 'negado' ? 'A conexão foi cancelada no relógio.' : 'O pedido de conexão expirou. Tente de novo.';
    final ticket = widget.ticket;
    if (ticket != null && ticket.isNotEmpty) {
      // O provedor vem no próprio ticket do servidor; hoje só há Garmin.
      final done = await _api.completeDeviceConnection('garmin', ticket);
      if (!mounted) return;
      if (done.isSuccess) {
        _note = 'Relógio conectado. As atividades dos últimos 90 dias chegam nos próximos minutos.';
      } else {
        _error = done.error;
      }
    }
    await _load();
  }

  Future<void> _load() async {
    final providers = await _api.listDeviceProviders();
    final connections = await _api.listDeviceConnections(widget.ownerId);
    if (!mounted) return;
    setState(() {
      _providers = providers.value ?? const [];
      _connections = connections.value ?? const [];
      if (!connections.isSuccess) _error ??= connections.error;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await action();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _connect(DeviceProviderInfo provider) => _run(() async {
        final start = await _api.connectDevice(provider.provider, EnduranceConnectionsTab.consentVersion);
        if (!mounted) return;
        if (!start.isSuccess) {
          setState(() => _error = start.error);
          return;
        }
        // Página do provedor; a volta chega em /endurance/conexoes?concluir=...
        final url = Uri.parse(start.value!.authorizeUrl);
        await (widget.openUrl ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication))(url);
      });

  Future<void> _toggle(DeviceConnectionInfo c, {bool? receive, bool? send}) => _run(() async {
        final result = await _api.updateDeviceConnection(c.id, receiveActivities: receive, sendWorkouts: send);
        if (!mounted) return;
        if (!result.isSuccess) return setState(() => _error = result.error);
        await _load();
      });

  Future<void> _backfill(DeviceConnectionInfo c) => _run(() async {
        final result = await _api.backfillDevice(c.id, 90);
        if (!mounted) return;
        setState(() => result.isSuccess
            ? _note = 'Pedido enviado. O histórico chega aos poucos nos próximos minutos.'
            : _error = result.error);
      });

  Future<void> _disconnect(DeviceConnectionInfo c, bool deleteImported) => _run(() async {
        final result = await _api.disconnectDevice(c.id, deleteImported);
        if (!mounted) return;
        if (!result.isSuccess) return setState(() => _error = result.error);
        setState(() => _note = deleteImported ? 'Relógio desconectado e atividades importadas apagadas.' : 'Relógio desconectado.');
        await _load();
      });

  void _openConsent(DeviceProviderInfo p) {
    setState(() => _error = null);
    var accepted = false;
    showSideDrawer<void>(
      context,
      title: 'Conectar ${p.name}',
      eyebrow: 'Consentimento',
      builder: (drawer) => StatefulBuilder(builder: (drawer, set) {
        final c = drawer.colors;
        final body = TextStyle(color: c.text, fontSize: 14, height: 1.5);
        const b = TextStyle(fontWeight: FontWeight.w700);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: 'Ao conectar, o Clutch passa a receber do ${p.name} as '),
              const TextSpan(text: 'atividades', style: b),
              const TextSpan(
                  text: ' que você registrar: tempo, distância, ritmo, frequência cardíaca, potência, cadência e o percurso gravado no arquivo.'),
            ]), style: body),
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Para quê:', style: b),
              TextSpan(
                  text: ' montar sua planilha, calcular carga e comparar o planejado com o realizado'
                      '${p.sendWorkouts ? ', e enviar ao relógio os treinos agendados' : ''}.'),
            ]), style: body),
            Text.rich(const TextSpan(children: [
              TextSpan(text: 'Quem vê:', style: b),
              TextSpan(
                  text: ' você e os profissionais com vínculo aceito por você (personal, gestor da academia e nutricionista, só leitura). '
                      'Nada é vendido nem compartilhado com terceiros.'),
            ]), style: body),
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Como parar:', style: b),
              TextSpan(
                  text: ' desconecte aqui ou no app do ${p.name} quando quiser. Ao desconectar, você escolhe se as atividades '
                      'importadas ficam ou são apagadas.'),
            ]), style: body),
            Text('Pedimos só atividades${p.sendWorkouts ? ' e importação de treinos' : ''}: sono, estresse e outros dados de saúde não são lidos.',
                style: TextStyle(color: c.textFaint, fontSize: 13)),
            _check(drawer, accepted, (v) => set(() => accepted = v),
                'Li e autorizo o tratamento desses dados de saúde para essas finalidades.'),
            AppButton.primary(
              label: 'Continuar no ${p.name}',
              onPressed: !accepted || _busy
                  ? null
                  : () {
                      Navigator.of(drawer).pop();
                      _connect(p);
                    },
            ),
          ],
        );
      }),
    );
  }

  void _openDisconnect(DeviceConnectionInfo c) {
    final name = EnduranceConnectionsTab.providerName(c.provider);
    var deleteImported = false;
    showSideDrawer<void>(
      context,
      title: 'Desconectar $name',
      eyebrow: 'Relógio',
      builder: (drawer) => StatefulBuilder(
        builder: (drawer, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text('O Clutch para de receber atividades e de enviar treinos. O acesso é revogado também no $name.',
                style: TextStyle(color: drawer.colors.text, fontSize: 14, height: 1.5)),
            _check(drawer, deleteImported, (v) => set(() => deleteImported = v), 'Apagar também as atividades que vieram só do $name'),
            AppButton.primary(
              label: 'Desconectar',
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(drawer).pop();
                      _disconnect(c, deleteImported);
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _check(BuildContext context, bool value, ValueChanged<bool> onChanged, String text) => CheckboxListTile(
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: Text(text, style: TextStyle(color: context.colors.text, fontSize: 14)),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final providers = _providers, connections = _connections;
    final faint = TextStyle(color: c.textFaint, fontSize: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        if (_note != null) endNote(context, _note!),
        if (_error != null) AlertBox(_error!),
        if (providers == null || connections == null)
          const Skeleton()
        else if (widget.ownerId != null)
          EndCard(
            head: cardHead(context, 'Relógios do aluno'),
            children: [
              if (connections.isEmpty) Text('Nenhum relógio conectado. As atividades chegam por arquivo FIT.', style: faint),
              for (final x in connections)
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppIcon('watch', size: 20, color: c.sand),
                    Text(EnduranceConnectionsTab.providerName(x.provider), style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                    EndBadge(status: x.status == 'active' ? 'completed' : 'missed', child: Text(EnduranceConnectionsTab.statusName(x.status))),
                    Text(EnduranceConnectionsTab.syncText(x.lastSyncAt), style: mono(context, size: 13, color: c.textMuted)),
                  ],
                ),
            ],
          )
        else ...[
          if (providers.isEmpty)
            EndCard(children: [Text('Nenhum relógio disponível para conexão direta por enquanto.', style: faint)]),
          for (final p in providers) _providerCard(context, p, connections.where((x) => x.provider == p.provider).firstOrNull),
          EndCard(
            head: cardHead(context, 'Sem integração? Use arquivo FIT'),
            children: [
              Text(
                  'Qualquer relógio exporta o arquivo da atividade. Envie pela aba Atividades; o treino vai para o relógio pelo botão '
                  '"Baixar para o relógio (FIT)".',
                  style: TextStyle(color: c.textMuted, fontSize: 14)),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  label: 'Enviar atividade',
                  icon: const AppIcon('upload', size: 20),
                  onPressed: () => context.go('/endurance/atividades'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _providerCard(BuildContext context, DeviceProviderInfo p, DeviceConnectionInfo? x) {
    final c = context.colors;
    final faint = TextStyle(color: c.textFaint, fontSize: 13);
    return EndCard(
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          cardHead(
            context,
            p.name,
            eyebrow: x == null ? 'Não conectado' : EnduranceConnectionsTab.statusName(x.status),
            lead: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: AppIcon('watch', size: 20, color: c.sand),
            ),
          ),
          if (x == null || x.status == 'needsreauth')
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton.primary(
                label: x == null ? 'Conectar' : 'Conectar de novo',
                icon: const AppIcon('link', size: 20),
                onPressed: _busy ? null : () => _openConsent(p),
              ),
            ),
        ],
      ),
      children: [
        if (x != null) ...[
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Última sincronização: '),
            TextSpan(text: EnduranceConnectionsTab.syncText(x.lastSyncAt), style: mono(context, size: 14, color: c.textMuted)),
          ]), style: TextStyle(color: c.textMuted, fontSize: 14)),
          if ((x.lastError ?? '').isNotEmpty) AlertBox(x.lastError!),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              ChipButton(
                selected: x.receiveActivities == true,
                onPressed: _busy ? null : () => _toggle(x, receive: !(x.receiveActivities ?? false)),
                child: const Text('Receber atividades'),
              ),
              if (p.sendWorkouts)
                ChipButton(
                  selected: x.sendWorkouts == true,
                  onPressed: _busy || x.canSendWorkouts != true ? null : () => _toggle(x, send: !(x.sendWorkouts ?? false)),
                  child: const Text('Enviar treinos'),
                ),
            ],
          ),
          if (p.sendWorkouts && x.canSendWorkouts != true)
            Text('Para receber os treinos no relógio, autorize "importar treinos" ao conectar no ${p.name}.', style: faint)
          else if (p.sendWorkouts)
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Os treinos dos próximos '),
              TextSpan(text: '14', style: mono(context, size: 13, color: c.textFaint)),
              const TextSpan(text: ' dias vão para o relógio na próxima sincronização dele.'),
            ]), style: faint),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              if (p.backfill)
                AppButton(
                  label: 'Trazer últimos 90 dias',
                  icon: const AppIcon('download', size: 20),
                  onPressed: _busy ? null : () => _backfill(x),
                ),
              AppButton(label: 'Desconectar', onPressed: _busy ? null : () => _openDisconnect(x)),
            ],
          ),
        ],
      ],
    );
  }
}
