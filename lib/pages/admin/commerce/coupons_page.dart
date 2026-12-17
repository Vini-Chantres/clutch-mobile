import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/coupon_api.dart';
import '../../../app/format.dart';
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

/// Vigência como a tabela do APP mostra: o fim guardado é a meia-noite do dia seguinte, a tela
/// mostra o último dia em que o cupom ainda vale (o que foi digitado).
String couponWindow(Coupon c) {
  final from = c.validFrom == null ? '—' : fmtShortDate(c.validFrom!);
  final end = c.expiresAt;
  final to = end == null ? '—' : fmtShortDate(DateTime(end.year, end.month, end.day - 1));
  return '$from → $to';
}

/// `Admin/Coupons.razor` (`/admin/cupons`). A tabela vira cartões no celular.
class CouponsPage extends StatefulWidget {
  const CouponsPage({super.key, this.pickImage = pickGalleryImage});

  final ImagePick pickImage;

  @override
  State<CouponsPage> createState() => _CouponsPageState();
}

class _CouponsPageState extends State<CouponsPage> {
  late final _api = CouponApi(context.read<ApiClient>());
  List<Coupon>? _coupons;
  List<PartnerStore>? _stores;
  String? _error, _uploadingId;

  // Formulário (`CouponForm`); aberto quando [_editing] não é nulo. Id vazio = cupom novo.
  String? _editing;
  late String _storeId;
  final _title = TextEditingController(),
      _code = TextEditingController(),
      _url = TextEditingController(),
      _sort = TextEditingController(),
      _description = TextEditingController(),
      _rules = TextEditingController();
  DateTime? _validFrom, _expiresOn;
  bool _published = true, _saving = false;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_title, _code, _url, _sort, _description, _rules]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final storesF = _api.listStores();
    final couponsF = _api.listAll();
    final stores = await storesF;
    final coupons = await couponsF;
    if (!mounted) return;
    setState(() {
      _error = coupons.error ?? stores.error;
      if (stores.isSuccess) _stores = stores.value;
      if (coupons.isSuccess) _coupons = coupons.value;
    });
  }

  String? _blank(String s) => s.trim().isEmpty ? null : s.trim();

  void _open(Coupon? c) => setState(() {
        _editing = c?.id ?? '';
        _storeId = c?.storeId ?? _stores!.first.id;
        _title.text = c?.title ?? '';
        _code.text = c?.code ?? '';
        _url.text = c?.destinationUrl ?? '';
        _description.text = c?.description ?? '';
        _rules.text = c?.rules ?? '';
        _sort.text = '${c?.sortOrder ?? 0}';
        // O formulário trabalha em data; a API guarda instante (o fim é o dia seguinte).
        _validFrom = c?.validFrom == null ? null : DateUtils.dateOnly(c!.validFrom!);
        final end = c?.expiresAt;
        _expiresOn = end == null ? null : DateTime(end.year, end.month, end.day - 1);
        _published = c?.published ?? true;
        _titleError = null;
      });

  Future<void> _save() async {
    final title = _title.text.trim();
    final error = title.isEmpty ? 'Informe o título.' : title.length > 140 ? 'Máximo de 140 caracteres.' : null;
    setState(() => _titleError = error);
    if (error != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final request = SaveCouponRequest(
      storeId: _storeId,
      title: title,
      description: _blank(_description.text),
      code: _blank(_code.text),
      destinationUrl: _blank(_url.text),
      validFrom: _validFrom,
      expiresOn: _expiresOn,
      rules: _blank(_rules.text),
      sortOrder: int.tryParse(_sort.text.trim()) ?? 0,
      published: _published,
    );
    final result = await _api.save(_editing!.isEmpty ? null : _editing, request);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        _editing = null;
      } else {
        _error = result.error;
      }
    });
    if (result.isSuccess) await _load();
  }

  Future<void> _delete(Coupon c) async {
    if (!await askConfirmation(context, title: 'Excluir cupom', message: 'Confirma a exclusão de ${c.title}?')) return;
    setState(() => _error = null);
    final result = await _api.delete(c.id);
    if (!mounted) return;
    result.isSuccess ? await _load() : setState(() => _error = result.error);
  }

  Future<void> _image(Coupon c) async {
    setState(() => _error = null);
    final image = await widget.pickImage();
    if (image == null || !mounted) return;
    if (image.bytes.length > kMaxUploadBytes) {
      setState(() => _error = 'Imagem muito grande.');
      return;
    }
    setState(() => _uploadingId = c.id);
    final result = await _api.setImage(c.id, image.bytes, image.contentType, image.fileName);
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
    final coupons = _coupons;
    return adminList(gapped([
      const PageTitle('Cupons'),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        AppButton(label: 'Novo cupom', onPressed: stores == null || stores.isEmpty ? null : () => _open(null)),
        AppButton(label: 'Lojas', onPressed: () => context.go('/admin/lojas')),
      ]),
      if (_error != null) AlertBox(_error!),
      if (stores != null && stores.isEmpty)
        AppCard(
          child: EmptyState(
            title: 'Nenhuma loja cadastrada',
            description: 'O cupom pertence a uma loja: cadastre a loja antes.',
            action: AppButton(label: 'Cadastrar loja', onPressed: () => context.go('/admin/lojas')),
          ),
        ),
      if (_editing != null) _formCard(context),
      if (coupons == null && _error == null)
        const Skeleton.cards(count: 3)
      else if (coupons != null)
        for (final c in coupons)
          AdminItemCard(
            leading: AdminThumb(url: c.imageUrl, alt: 'Imagem de ${c.title}'),
            title: c.title,
            facts: [
              ('Loja', Text(c.storeName)),
              ('Vigência', Text(couponWindow(c), style: mono(context, size: 14))),
              ('Na vitrine', Text(c.visible ? 'Sim' : 'Não')),
            ],
            actions: [
              ChipButton(onPressed: () => _open(c), child: const Text('Editar')),
              ChipButton(
                onPressed: _uploadingId == c.id ? null : () => _image(c),
                child: Text(_uploadingId == c.id ? 'Enviando...' : 'Imagem'),
              ),
              ChipButton(onPressed: () => _delete(c), child: const Text('Excluir')),
            ],
          ),
    ]));
  }

  Widget _formCard(BuildContext context) {
    final c = context.colors;
    final enabled = !_saving;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x2,
        children: [
          SectionTitle(_editing!.isEmpty ? 'Novo cupom' : 'Editar: ${_title.text}'),
          AppSelect<String>(
            label: 'Loja',
            value: _storeId,
            options: [for (final s in _stores ?? const <PartnerStore>[]) (s.id, s.name)],
            onChanged: enabled ? (v) => setState(() => _storeId = v) : null,
          ),
          AppTextField(label: 'Título', controller: _title, enabled: enabled, error: _titleError),
          AppTextField(label: 'Código', controller: _code, hint: 'CLUTCH20', monoText: true, enabled: enabled),
          AppTextField(
              label: 'Link de destino',
              controller: _url,
              hint: 'https://...',
              keyboardType: TextInputType.url,
              enabled: enabled),
          OptionalDateField(
              label: 'Vigência a partir de',
              value: _validFrom,
              enabled: enabled,
              onChanged: (d) => setState(() => _validFrom = d)),
          OptionalDateField(
              label: 'Expira em', value: _expiresOn, enabled: enabled, onChanged: (d) => setState(() => _expiresOn = d)),
          AppTextField(label: 'Ordem no carrossel', controller: _sort, numeric: true, enabled: enabled),
          FinSwitchRow(
              title: 'Publicado',
              value: _published,
              onChanged: enabled ? (v) => setState(() => _published = v) : null),
          AppTextField(label: 'Descrição', controller: _description, maxLines: 3, minLines: 2, enabled: enabled),
          AppTextField(
              label: 'Regras e restrições',
              controller: _rules,
              hint: 'Válido para compras acima de...',
              maxLines: 3,
              minLines: 2,
              enabled: enabled),
          // Vigência e publicação são coisas diferentes; sem essa frase o admin
          // precisaria descobrir na tentativa por que o cupom não apareceu.
          Text('Datas em branco = vale desde já e não expira. Fora da vigência ou não publicado, o cupom não aparece na vitrine.',
              style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: enabled ? _save : null),
            ChipButton(onPressed: enabled ? () => setState(() => _editing = null) : null, child: const Text('Cancelar')),
          ]),
        ],
      ),
    );
  }
}
