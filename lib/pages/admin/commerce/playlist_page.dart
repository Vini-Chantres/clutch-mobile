import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/coupon_api.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/finance/finance_ui.dart' show openHttps;
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../profile/profile_widgets.dart' show SectionTitle;
import '../../system_pages.dart';
import 'commerce_widgets.dart';

/// `Admin/PlaylistAdmin.razor` (`/admin/playlist`): a playlist do Spotify mostrada no início.
class PlaylistAdminPage extends StatefulWidget {
  const PlaylistAdminPage({super.key});

  @override
  State<PlaylistAdminPage> createState() => _PlaylistAdminPageState();
}

class _PlaylistAdminPageState extends State<PlaylistAdminPage> {
  late final _api = CouponApi(context.read<ApiClient>());
  final _input = TextEditingController();
  bool _saving = false;
  String? _error, _info;

  String get _url => 'https://open.spotify.com/playlist/${_input.text}';

  @override
  void initState() {
    super.initState();
    _api.getPlaylistId().then((r) {
      if (!mounted) return;
      setState(() => r.isSuccess ? _input.text = r.value ?? '' : _error = r.error);
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    setState(() {
      _saving = true;
      _error = _info = null;
    });
    final result = await _api.setPlaylist(_input.text);
    if (!mounted) return false;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        // Guarda o ID já recortado pela API, para o campo mostrar o que vale de fato.
        _input.text = result.value ?? '';
        _info = 'Playlist salva.';
      } else {
        _error = result.error;
      }
    });
    return result.isSuccess;
  }

  Future<void> _clear() async {
    if (!await askConfirmation(context,
        title: 'Remover playlist', message: 'Confirma a remoção da playlist exibida no início?')) {
      return;
    }
    _input.clear();
    if (await _save() && mounted) setState(() => _info = 'Playlist removida do início.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final has = _input.text.trim().isNotEmpty;
    return adminList(gapped([
      const PageTitle('Playlist em destaque'),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton(label: 'Cupons', onPressed: () => context.go('/admin/cupons')),
        AppButton(label: 'Lojas', onPressed: () => context.go('/admin/lojas')),
      ]),
      if (_error != null) AlertBox(_error!),
      if (_info != null) AlertBox(_info!, kind: AlertKind.info),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x2,
          children: [
            AppTextField(
              label: 'Playlist do Spotify',
              controller: _input,
              hint: 'Cole o link da playlist',
              keyboardType: TextInputType.url,
              enabled: !_saving,
              onChanged: (_) => setState(() {}),
            ),
            // Cola-se o link, não o ID: é o que o botão Compartilhar do Spotify entrega.
            // A API recorta o identificador.
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Aceita o link de compartilhamento, o ID puro ou o formato '),
                const TextSpan(text: 'spotify:playlist:', style: monoInherit),
                const TextSpan(
                    text: '. O app só guarda o endereço e mostra um botão no início — não lê nome, capa nem faixas, '
                        'então basta que a playlist esteja acessível para quem for abrir.'),
              ]),
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            ),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
              if (has) ChipButton(onPressed: _saving ? null : _clear, child: const Text('Remover playlist')),
            ]),
          ],
        ),
      ),
      // O link montado a partir do id salvo: a conferência de que o endereço aponta para a
      // playlist certa, que é o único jeito de errar aqui.
      if (has)
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
            const SectionTitle('Link salvo'),
            ChipButton(onPressed: () => openHttps(_url), child: const Text('Abrir no Spotify')),
          ]),
        ),
    ]));
  }
}
