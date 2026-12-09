import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/coupon_api.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/finance/finance_ui.dart' show FinSwitchRow;
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../profile/profile_widgets.dart' show SectionTitle;
import '../../system_pages.dart';
import 'commerce_widgets.dart';

/// `Admin/Stores.razor` (`/admin/lojas`): lojas parceiras donas dos cupons.
class StoresPage extends StatefulWidget {
  const StoresPage({super.key, this.pickImage = pickGalleryImage});

  final ImagePick pickImage;

  @override
  State<StoresPage> createState() => _StoresPageState();
}

class _StoresPageState extends State<StoresPage> {
  late final _api = CouponApi(context.read<ApiClient>());
  List<PartnerStore>? _stores;
  bool _loaded = false;

  /// Formulário aberto: id nulo = loja nova.
  ({String? id})? _form;
  final _name = TextEditingController();
  bool _active = true, _saving = false;
  String? _nameError, _uploadingId, _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.listStores();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _error = result.error;
      if (result.isSuccess) _stores = result.value;
    });
  }

  void _open(PartnerStore? store) => setState(() {
        _form = (id: store?.id);
        _name.text = store?.name ?? '';
        _active = store?.active ?? true;
        _nameError = null;
      });

  Future<void> _save() async {
    final name = _name.text.trim();
    // `[Required]` e `[MaxLength(120)]` do StoreForm.
    final error = name.isEmpty ? 'Informe o nome da loja.' : name.length > 120 ? 'Máximo de 120 caracteres.' : null;
    setState(() => _nameError = error);
    if (error != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await _api.saveStore(_form!.id, name, _active);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        _form = null;
      } else {
        _error = result.error;
      }
    });
    if (result.isSuccess) await _load();
  }

  Future<void> _delete(PartnerStore store) async {
    if (!await askConfirmation(context, title: 'Excluir loja', message: 'Confirma a exclusão de ${store.name}?')) return;
    setState(() => _error = null);
    final result = await _api.deleteStore(store.id);
    if (!mounted) return;
    result.isSuccess ? await _load() : setState(() => _error = result.error);
  }

  Future<void> _logo(PartnerStore store) async {
    setState(() => _error = null);
    final image = await widget.pickImage();
    if (image == null || !mounted) return;
    if (image.bytes.length > kMaxUploadBytes) {
      setState(() => _error = 'Imagem muito grande.');
      return;
    }
    setState(() => _uploadingId = store.id);
    final result = await _api.setStoreLogo(store.id, image.bytes, image.contentType, image.fileName);
    if (!mounted) return;
    setState(() {
      _uploadingId = null;
      _error = result.error;
    });
    if (result.isSuccess) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final stores = _stores;
    return adminList(gapped([
      const PageTitle('Lojas parceiras'),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton(label: 'Nova loja', onPressed: () => _open(null)),
        AppButton(label: 'Cupons', onPressed: () => context.go('/admin/cupons')),
      ]),
      if (_error != null) AlertBox(_error!),
      if (_form != null) _formCard(context),
      if (!_loaded)
        const Skeleton.cards(count: 3)
      else if (stores != null && stores.isEmpty)
        const AppCard(
            child: EmptyState(title: 'Nenhuma loja', description: 'Cadastre a primeira loja parceira acima.'))
      else if (stores != null)
        for (final store in stores)
          AdminItemCard(
            leading: AdminThumb(url: store.logoUrl, alt: 'Logo de ${store.name}'),
            title: store.name,
            facts: [
              ('Cupons', Text('${store.couponCount}', style: mono(context, size: 14))),
              ('Ativa', Text(store.active ? 'Sim' : 'Não')),
            ],
            actions: [
              ChipButton(onPressed: () => _open(store), child: const Text('Editar')),
              ChipButton(
                onPressed: _uploadingId == store.id ? null : () => _logo(store),
                child: Text(_uploadingId == store.id ? 'Enviando...' : 'Logo'),
              ),
              ChipButton(onPressed: () => _delete(store), child: const Text('Excluir')),
            ],
          ),
    ]));
  }

  Widget _formCard(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.x2,
          children: [
            SectionTitle(_form!.id == null ? 'Nova loja' : 'Editar: ${_name.text}'),
            AppTextField(label: 'Nome', controller: _name, enabled: !_saving, error: _nameError),
            FinSwitchRow(
              title: 'Ativa',
              // Loja inativa some da vitrine junto com os cupons dela — vale avisar,
              // porque o efeito não é óbvio a partir do rótulo.
              subtitle: 'Loja inativa esconde os cupons dela da vitrine.',
              value: _active,
              onChanged: _saving ? null : (v) => setState(() => _active = v),
            ),
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
              ChipButton(onPressed: _saving ? null : () => setState(() => _form = null), child: const Text('Cancelar')),
            ]),
          ],
        ),
      );
}
