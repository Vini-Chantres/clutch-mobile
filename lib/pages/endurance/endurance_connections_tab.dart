import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../endurance/endurance_models.dart';
import '../../endurance/phone_health.dart';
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
  const EnduranceConnectionsTab({super.key, this.ownerId, this.ticket, this.callbackError, this.provider, this.openUrl, this.phoneHealth});

  final String? ownerId;

  /// Ticket que o callback do provedor devolveu (`?concluir=`) e o erro (`?erro=`).
  final String? ticket, callbackError;

  /// Marca do ticket (`?provedor=`); a API antiga não manda e só tinha Garmin.
  final String? provider;

  /// Abre a página do provedor; injetável para os testes.
  final Future<void> Function(Uri url)? openUrl;

  /// Leitura do Health Connect / Apple Saúde; injetável para os testes.
  final PhoneHealthSync? phoneHealth;

  /// Mesma versão do texto no servidor (`DeviceIntegrationService.ConsentVersion`).
  static const consentVersion = '2026-11-21';

  static String providerName(String provider) => switch (provider) { 'garmin' => 'Garmin', 'polar' => 'Polar', 'wahoo' => 'Wahoo', _ => provider };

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
  late final _phone = widget.phoneHealth ?? PhoneHealthSync(_api);
  bool? _phoneOn;
  DateTime? _phoneLast;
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
      final done = await _api.completeDeviceConnection(widget.provider ?? 'garmin', ticket);
      if (!mounted) return;
      if (done.isSuccess) {
        _note = 'Relógio conectado. As atividades chegam sozinhas nos próximos minutos.';
      } else {
        _error = done.error;
      }
    }
    await _load();
  }

  Future<void> _load() async {
    final providers = await _api.listDeviceProviders();
    final connections = await _api.listDeviceConnections(widget.ownerId);
    final phoneOn = widget.ownerId == null ? await _phone.isEnabled() : false;
    final phoneLast = phoneOn ? await _phone.lastSync() : null;
    if (!mounted) return;
    setState(() {
      _phoneOn = phoneOn;
      _phoneLast = phoneLast;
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

  bool get _hasGarmin => (_connections ?? const []).any((x) => x.provider == 'garmin' && x.status == 'active');

  Future<void> _phoneSync() => _run(() async {
        setState(() => _error = _note = null);
        final r = await _phone.sync(skipGarmin: _hasGarmin);
        if (!mounted) return;
        setState(() {
          if (r.error != null) {
            _error = r.error;
          } else {
            _note = r.imported == 0
                ? 'Nenhum treino novo no ${_phone.name}.'
                : r.imported == 1
                    ? '1 treino novo trazido do ${_phone.name}.'
                    : '${r.imported} treinos novos trazidos do ${_phone.name}.';
          }
        });
        await _load();
      });

  Future<void> _phoneConnect() => _run(() async {
        if (!await _phone.isAvailable()) {
          if (!mounted) return;
          setState(() => _error = 'Instale o Health Connect para o Clutch ler os treinos do seu relógio.');
          await _phone.install();
          return;
        }
        final ok = await _phone.connect();
        if (!mounted) return;
        if (!ok) return setState(() => _error = 'Sem a permissão de leitura, o Clutch não vê os treinos do ${_phone.name}.');
        setState(() => _busy = false);
        await _phoneSync();
      });

  Future<void> _phoneDisconnect() => _run(() async {
        await _phone.disconnect();
        if (!mounted) return;
        setState(() => _note = 'O Clutch parou de ler o ${_phone.name}. Os treinos já trazidos continuam nas suas atividades.');
        await _load();
      });

  void _openPhoneConsent() {
    setState(() => _error = null);
    var accepted = false;
    final name = _phone.name;
    showSideDrawer<void>(
      context,
      title: 'Ler do $name',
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
              TextSpan(text: 'Para relógios sem integração direta (Haylou, Samsung, Amazfit, Xiaomi, Apple Watch...): o app do relógio grava no $name e o Clutch lê de lá os '),
              const TextSpan(text: 'treinos', style: b),
              const TextSpan(text: ' (modalidade, horário, duração, distância, calorias e passos) e a '),
              const TextSpan(text: 'frequência cardíaca', style: b),
              const TextSpan(text: ' durante eles.'),
            ]), style: body),
            Text.rich(const TextSpan(children: [
              TextSpan(text: 'Para quê:', style: b),
              TextSpan(text: ' montar sua planilha, calcular carga e zonas e comparar o planejado com o realizado.'),
            ]), style: body),
            Text.rich(const TextSpan(children: [
              TextSpan(text: 'Quem vê:', style: b),
              TextSpan(
                  text: ' você e os profissionais com vínculo aceito por você (personal, gestor da academia e nutricionista, só leitura). '
                      'Nada é vendido nem compartilhado com terceiros.'),
            ]), style: body),
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'Como parar:', style: b),
              TextSpan(text: ' toque em "Parar de ler" aqui ou tire a permissão do Clutch no $name.'),
            ]), style: body),
            Text('Sono, peso e outros dados de saúde não são lidos. Em caso de dúvida sobre sua saúde, procure um profissional.',
                style: TextStyle(color: c.textFaint, fontSize: 13)),
            _check(drawer, accepted, (v) => set(() => accepted = v),
                'Li e autorizo o tratamento desses dados de saúde para essas finalidades.'),
            AppButton.primary(
              label: 'Continuar no $name',
              onPressed: !accepted || _busy
                  ? null
                  : () {
                      Navigator.of(drawer).pop();
                      _phoneConnect();
                    },
            ),
          ],
        );
      }),
    );
  }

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
          for (final p in providers) _providerCard(context, p, connections.where((x) => x.provider == p.provider).firstOrNull),
          _phoneCard(context),
          EndCard(
            head: cardHead(context, 'Sem integração? Use arquivo FIT'),
            children: [
              Text(
                  'Qualquer relógio exporta o arquivo da atividade. Envie pela aba Atividades do Endurance; o treino vai para o relógio pelo botão '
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

  Widget _phoneCard(BuildContext context) {
    final c = context.colors;
    final on = _phoneOn == true;
    return EndCard(
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          cardHead(
            context,
            'Outros relógios (${_phone.name})',
            eyebrow: on ? 'Lendo do celular' : 'Não conectado',
            lead: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: AppIcon('watch', size: 20, color: c.sand),
            ),
          ),
          if (!on)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton.primary(
                label: 'Conectar',
                icon: const AppIcon('link', size: 20),
                onPressed: _busy ? null : _openPhoneConsent,
              ),
            ),
        ],
      ),
      children: [
        if (!on)
          Text('Haylou, Samsung, Amazfit, Xiaomi, Apple Watch e outros: o Clutch lê os treinos que o app do relógio grava no ${_phone.name}.',
              style: TextStyle(color: c.textMuted, fontSize: 14))
        else ...[
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Última leitura: '),
            TextSpan(text: EnduranceConnectionsTab.syncText(_phoneLast), style: mono(context, size: 14, color: c.textMuted)),
          ]), style: TextStyle(color: c.textMuted, fontSize: 14)),
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'Lê os treinos dos últimos '),
            TextSpan(text: '30', style: mono(context, size: 13, color: c.textFaint)),
            const TextSpan(text: ' dias sempre que você abre o app. O treino não vai para o relógio por este caminho.'),
          ]), style: TextStyle(color: c.textFaint, fontSize: 13)),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              AppButton(
                label: 'Sincronizar agora',
                icon: const AppIcon('rotate-right', size: 20),
                onPressed: _busy ? null : _phoneSync,
              ),
              AppButton(label: 'Parar de ler', onPressed: _busy ? null : _phoneDisconnect),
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
