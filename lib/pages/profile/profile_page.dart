import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/user_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../auth/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../system_pages.dart';
import 'profile_widgets.dart';

/// O arquivo sobe inteiro (o servidor precisa do EXIF e dos pixels originais): o teto
/// é o mesmo da API.
const kMaxPhotoBytes = 10 * 1024 * 1024;

/// `Content-Type` da foto pela extensão; sem extensão conhecida, JPEG (como o APP).
String photoContentType(String fileName, [String? mimeType]) {
  if (mimeType != null && mimeType.isNotEmpty) return mimeType;
  final ext = fileName.split('.').last.toLowerCase();
  return switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', 'gif' => 'image/gif', _ => 'image/jpeg' };
}

String sexLabel(String? sex) => switch (sex) { 'male' => 'Masculino', 'female' => 'Feminino', _ => 'Não informado' };

/// `Profile.razor` (/perfil): abre em leitura; a edição é uma escolha explícita.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final UserApi _api = UserApi(context.read<ApiClient>());

  AuthUser? _user;
  String _sex = '';
  DateTime? _dateOfBirth;
  final _height = TextEditingController();
  final _whatsapp = TextEditingController();
  final _username = TextEditingController();
  final _socialLinks = TextEditingController();
  final _dateText = TextEditingController();
  bool _editing = false, _saving = false, _uploading = false;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_height, _whatsapp, _username, _socialLinks, _dateText]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.getMe();
    if (!mounted) return;
    setState(() => result.isSuccess ? _apply(result.value!) : _error = result.error);
  }

  void _apply(AuthUser user) {
    _user = user;
    _sex = user.biologicalSex ?? '';
    _setDate(user.dateOfBirth);
    _height.text = user.height == null ? '' : user.height!.round().toString();
    _whatsapp.text = user.whatsapp ?? '';
    _username.text = user.username;
    _socialLinks.text = user.socialLinks ?? '';
  }

  void _setDate(DateTime? d) {
    _dateOfBirth = d;
    _dateText.text = d == null ? '' : fmtDate(d);
  }

  void _startEdit() => setState(() {
        _info = null;
        _error = null;
        _editing = true;
      });

  // Cancelar devolve os campos ao salvo: sem isso, o rascunho abandonado voltaria.
  void _cancelEdit() => setState(() {
        if (_user != null) _apply(_user!);
        _editing = false;
        _info = null;
        _error = null;
      });

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      initialDate: _dateOfBirth != null && !_dateOfBirth!.isAfter(today) ? _dateOfBirth! : today,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (picked != null) setState(() => _setDate(picked));
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _error = null;
      _info = null;
    });
    final XFile? file;
    try {
      // Sem maxWidth/qualidade: reduzir aqui reescreveria a imagem e apagaria o EXIF,
      // que traz a orientação. O servidor orienta, reduz e recodifica.
      file = await ImagePicker().pickImage(source: ImageSource.gallery);
    } catch (_) {
      return;
    }
    if (file == null || !mounted) return;

    if (await file.length() > kMaxPhotoBytes) {
      setState(() => _error = 'Imagem muito grande.');
      return;
    }

    setState(() => _uploading = true);
    final bytes = await file.readAsBytes();
    final result = await _api.updatePhoto(bytes, photoContentType(file.name, file.mimeType), file.name);
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (result.isSuccess) {
        _apply(result.value!);
        _info = 'Foto atualizada.';
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _removePhoto() async {
    if (!await askConfirmation(context, title: 'Remover foto', message: 'Confirma a remoção da foto do perfil?')) {
      return;
    }
    setState(() {
      _error = null;
      _info = null;
      _uploading = true;
    });
    final result = await _api.removePhoto();
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (result.isSuccess) {
        _apply(result.value!);
        _info = 'Foto removida.';
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _info = null;
      _saving = true;
    });
    String? orNull(String s) => s.trim().isEmpty ? null : s;
    final result = await _api.updateProfile(
      biologicalSex: _sex.isEmpty ? null : _sex,
      dateOfBirth: _dateOfBirth,
      whatsapp: orNull(_whatsapp.text),
      username: orNull(_username.text),
      socialLinks: orNull(_socialLinks.text),
      height: parseDecimal(_height.text),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        _apply(result.value!);
        _editing = false;
        _info = 'Perfil atualizado.';
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return ListView(
      padding: kPagePadding,
      children: [
        PageHead(
          title: const PageTitle('Meu perfil'),
          trailing: user != null && !_editing ? EditIconButton(label: 'Editar perfil', onPressed: _startEdit) : null,
        ),
        const SizedBox(height: AppSpace.x2),
        ...statusBoxes(error: _error, info: _info),
        if (user == null)
          const Skeleton(lines: 4)
        else ...[
          SectionCard(children: [
            _photoRow(user),
            const SizedBox(height: AppSpace.x3),
            if (_editing) ..._form(user) else _facts(user),
          ]),
          AddressEditor(user: user, api: _api, onUpdated: (u) => setState(() => _apply(u))),
          if (user.role == Roles.personal || user.role == Roles.nutritionist)
            ProfessionalProfileEditor(api: _api, address: user.address),
        ],
      ],
    );
  }

  Widget _photoRow(AuthUser user) {
    final c = context.colors;
    final initials = Text(initialsOf(user.username),
        style: mono(context, size: 28, weight: FontWeight.w700, color: c.textMuted));
    // Exceção assumida à regra 1: só a foto DESTA tela é redonda.
    final photo = Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(color: c.surface2, shape: BoxShape.circle, border: Border.all(color: c.border)),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: user.photoUrl == null
          ? initials
          : Image.network(user.photoUrl!,
              width: 96,
              height: 96,
              fit: BoxFit.cover,
              semanticLabel: 'Foto de ${user.username}',
              errorBuilder: (_, _, _) => initials),
    );
    if (!_editing) return Align(alignment: Alignment.centerLeft, child: photo);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        photo,
        const SizedBox(width: AppSpace.x2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppButton(
                label: _uploading ? 'Enviando...' : user.photoUrl == null ? 'Escolher foto' : 'Trocar foto',
                onPressed: _uploading ? null : _pickPhoto,
              ),
              if (user.photoUrl != null) ...[
                const SizedBox(height: AppSpace.x1),
                AppButton.danger(label: 'Remover', onPressed: _uploading ? null : _removePhoto),
              ],
              const SizedBox(height: AppSpace.x1),
              const MutedText('JPEG, PNG ou WebP.', size: 12.5),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _form(AuthUser user) => [
        AppTextField(label: 'Nome', controller: _username, enabled: !_saving),
        const SizedBox(height: AppSpace.x2),
        // E-mail bloqueado: é a identidade de login e trocá-lo exige reverificar a conta.
        AppTextField(label: 'E-mail', controller: TextEditingController(text: user.email), enabled: false),
        const SizedBox(height: AppSpace.x2),
        AppSelect<String>(
          label: 'Gênero',
          value: _sex,
          options: const [('', 'Não informado'), ('male', 'Masculino'), ('female', 'Feminino')],
          onChanged: _saving ? null : (v) => setState(() => _sex = v),
        ),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
          label: 'Data de nascimento',
          controller: _dateText,
          readOnly: true,
          monoText: true,
          hint: 'dd/mm/aaaa',
          enabled: !_saving,
          onTap: _saving ? null : _pickDate,
          suffix: _dateOfBirth == null
              ? null
              : IconButton(
                  tooltip: 'Limpar data',
                  icon: AppIcon('xmark', size: 20, color: context.colors.textMuted),
                  onPressed: _saving ? null : () => setState(() => _setDate(null)),
                ),
        ),
        const SizedBox(height: AppSpace.x2),
        Row(children: [
          const FieldLabel('Altura '),
          Text('cm', style: mono(context, size: 11, color: context.colors.textMuted)),
        ]),
        const SizedBox(height: 6),
        AppTextField(controller: _height, numeric: true, hint: '170', enabled: !_saving, maxLength: 3),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
          label: 'WhatsApp',
          controller: _whatsapp,
          monoText: true,
          keyboardType: TextInputType.phone,
          hint: '(11) 98888-7777',
          enabled: !_saving,
        ),
        const SizedBox(height: AppSpace.x2),
        AppTextField(
          label: 'Redes sociais',
          controller: _socialLinks,
          maxLines: 3,
          minLines: 3,
          maxLength: 500,
          keyboardType: TextInputType.multiline,
          hint: 'Instagram, LinkedIn, TikTok ou outros links',
          enabled: !_saving,
        ),
        const SizedBox(height: 4),
        const MutedText('Você pode informar uma rede por linha.', size: 12.5),
        const SizedBox(height: 12),
        // Regra 2: o item "Perfil" do menu já é o ponto terracota desta rota.
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
          ChipButton(onPressed: _saving ? null : _cancelEdit, child: const Text('Cancelar')),
        ]),
      ];

  Widget _facts(AuthUser user) => FactList([
        ('Nome', Text(user.username)),
        ('E-mail', Text(user.email)),
        ('Gênero', Text(sexLabel(user.biologicalSex))),
        ('Data de nascimento', monoFact(context, user.dateOfBirth == null ? '—' : fmtDate(user.dateOfBirth!))),
        ('Altura', monoFact(context, user.height == null ? '—' : '${user.height!.round()} cm')),
        ('WhatsApp', monoFact(context, formatWhatsapp(user.whatsapp))),
        (
          'Redes sociais',
          Text((user.socialLinks ?? '').trim().isEmpty ? 'Não informado' : user.socialLinks!, softWrap: true),
        ),
      ]);
}

/// Erros do formulário de endereço (`AddressForm` com DataAnnotations), por campo.
Map<String, String> validateAddress({
  required String postalCode,
  required String street,
  required String number,
  required String complement,
  required String neighborhood,
  required String city,
  required String state,
}) {
  final e = <String, String>{};
  String? max(String v, int n) => v.length > n ? 'Máximo de $n caracteres.' : null;
  if (postalCode.trim().isEmpty) {
    e['postalCode'] = 'Informe o CEP.';
  } else if (!RegExp(r'^\D*(\d\D*){8}$').hasMatch(postalCode)) {
    e['postalCode'] = 'CEP inválido.';
  }
  void req(String key, String v, String msg, int n) {
    if (v.trim().isEmpty) {
      e[key] = msg;
    } else if (max(v, n) case final m?) {
      e[key] = m;
    }
  }

  req('street', street, 'Informe o logradouro.', 150);
  req('number', number, 'Informe o número.', 20);
  if (max(complement, 100) case final m?) e['complement'] = m;
  req('neighborhood', neighborhood, 'Informe o bairro.', 100);
  req('city', city, 'Informe a cidade.', 100);
  if (state.isEmpty) e['state'] = 'Informe a UF.';
  return e;
}

/// `UserAddressEditor`: endereço privado, com busca no ViaCEP ao sair do campo de CEP.
class AddressEditor extends StatefulWidget {
  const AddressEditor({super.key, required this.user, required this.api, required this.onUpdated});

  final AuthUser user;
  final UserApi api;
  final ValueChanged<AuthUser> onUpdated;

  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  final _postal = TextEditingController();
  final _street = TextEditingController();
  final _number = TextEditingController();
  final _complement = TextEditingController();
  final _neighborhood = TextEditingController();
  final _city = TextEditingController();
  String _state = '';
  final _postalFocus = FocusNode();

  UserAddress? _address;
  bool _editing = false, _saving = false, _finding = false, _submitted = false;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _address = widget.user.address;
    _reset();
    _postalFocus.addListener(() {
      if (!_postalFocus.hasFocus) _findPostalCode();
    });
  }

  @override
  void didUpdateWidget(AddressEditor old) {
    super.didUpdateWidget(old);
    if (_editing) return;
    _address = widget.user.address;
    _reset();
  }

  @override
  void dispose() {
    for (final c in [_postal, _street, _number, _complement, _neighborhood, _city]) {
      c.dispose();
    }
    _postalFocus.dispose();
    super.dispose();
  }

  void _reset() {
    final a = _address;
    _postal.text = a == null ? '' : formatPostalCode(a.postalCode);
    _street.text = a?.street ?? '';
    _number.text = a?.number ?? '';
    _complement.text = a?.complement ?? '';
    _neighborhood.text = a?.neighborhood ?? '';
    _city.text = a?.city ?? '';
    _state = a?.state ?? '';
    _submitted = false;
  }

  Map<String, String> get _errors => validateAddress(
        postalCode: _postal.text,
        street: _street.text,
        number: _number.text,
        complement: _complement.text,
        neighborhood: _neighborhood.text,
        city: _city.text,
        state: _state,
      );

  void _startEdit() => setState(() {
        _reset();
        _editing = true;
        _error = null;
        _info = null;
      });

  void _cancelEdit() => setState(() {
        _reset();
        _editing = false;
        _error = null;
        _info = null;
      });

  Future<void> _save() async {
    setState(() => _submitted = true);
    if (_errors.isNotEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final result = await widget.api.updateAddress(UserAddress(
      postalCode: _postal.text,
      street: _street.text,
      number: _number.text,
      complement: _complement.text.trim().isEmpty ? null : _complement.text,
      neighborhood: _neighborhood.text,
      city: _city.text,
      state: _state,
    ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() {
      _address = result.value!.address;
      _editing = false;
      _info = 'Endereço atualizado.';
    });
    widget.onUpdated(result.value!);
  }

  Future<void> _findPostalCode() async {
    final digits = _postal.text.replaceAll(RegExp(r'\D'), '');
    if (!_editing || _saving || _finding || digits.length != 8) return;
    setState(() {
      _finding = true;
      _error = null;
      _info = null;
    });
    final result = await widget.api.findPostalCode(digits);
    if (!mounted) return;
    setState(() {
      _finding = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      final a = result.value!;
      _postal.text = formatPostalCode(a.postalCode);
      _street.text = a.street;
      _neighborhood.text = a.neighborhood;
      _city.text = a.city;
      // A UF do ViaCEP só entra se for uma das opções do select.
      _state = kStates.contains(a.state) ? a.state : '';
      _info = 'Endereço encontrado. Informe o número e confirme os dados.';
    });
  }

  Future<void> _remove() async {
    if (!await askConfirmation(context,
        title: 'Remover endereço', message: 'Confirma a remoção do endereço cadastrado?')) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final result = await widget.api.removeAddress();
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    setState(() {
      _address = null;
      _reset();
      _info = 'Endereço removido.';
    });
    widget.onUpdated(result.value!);
  }

  @override
  Widget build(BuildContext context) {
    final a = _address;
    final label = a == null ? 'Adicionar endereço' : 'Editar endereço';
    return SectionCard(children: [
      PageHead(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle('Endereço principal'),
          SizedBox(height: 4),
          MutedText('Privado. Outros usuários e o catálogo não recebem estes dados.', size: 14.4),
        ]),
        trailing: _editing ? null : EditIconButton(label: label, onPressed: _startEdit),
      ),
      const SizedBox(height: 12),
      ...statusBoxes(error: _error, info: _info),
      AnimatedSize(
        duration: AppMotion.of(context, AppMotion.base),
        curve: AppMotion.standard,
        alignment: Alignment.topCenter,
        child: _editing
            ? _form()
            : a == null
                ? const Align(alignment: Alignment.centerLeft, child: MutedText('Nenhum endereço cadastrado.', size: 16))
                : _facts(a),
      ),
    ]);
  }

  Widget _form() {
    final errors = _submitted ? _errors : const <String, String>{};
    final enabled = !_saving && !_finding;
    Widget field(String label, TextEditingController c, String key, {bool monoText = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppTextField(
              label: label,
              controller: c,
              enabled: enabled,
              monoText: monoText,
              error: errors[key],
              onChanged: _submitted ? (_) => setState(() {}) : null),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppTextField(
            label: 'CEP',
            controller: _postal,
            focusNode: _postalFocus,
            monoText: true,
            keyboardType: TextInputType.number,
            hint: '13010-111',
            enabled: enabled,
            error: errors['postalCode'],
            textInputAction: TextInputAction.next,
          ),
          if (_finding) ...[
            const SizedBox(height: 4),
            Semantics(liveRegion: true, child: const MutedText('Consultando CEP...')),
          ],
        ]),
      ),
      field('Logradouro', _street, 'street'),
      field('Número', _number, 'number', monoText: true),
      field('Complemento', _complement, 'complement'),
      field('Bairro', _neighborhood, 'neighborhood'),
      field('Cidade', _city, 'city'),
      AppSelect<String>(
        label: 'UF',
        value: _state,
        options: kStateOptions,
        error: errors['state'],
        onChanged: enabled ? (v) => setState(() => _state = v) : null,
      ),
      const SizedBox(height: 12),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
        AppButton(label: _saving ? 'Salvando...' : 'Salvar endereço', onPressed: enabled ? _save : null),
        ChipButton(onPressed: enabled ? _cancelEdit : null, child: const Text('Cancelar')),
      ]),
    ]);
  }

  Widget _facts(UserAddress a) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FactList([
          ('CEP', monoFact(context, formatPostalCode(a.postalCode))),
          (
            'Logradouro',
            Text.rich(TextSpan(children: [
              TextSpan(text: '${a.street}, '),
              TextSpan(text: a.number, style: mono(context, size: 16, color: context.colors.text)),
            ])),
          ),
          ('Complemento', Text(a.complement ?? '—')),
          ('Bairro', Text(a.neighborhood)),
          ('Cidade/UF', Text('${a.city}/${a.state}')),
        ]),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.danger(label: 'Remover endereço', onPressed: _saving ? null : _remove),
        ),
      ]);
}

/// `ProfessionalProfileEditor`: perfil público do personal/nutricionista no catálogo.
class ProfessionalProfileEditor extends StatefulWidget {
  const ProfessionalProfileEditor({super.key, required this.api, this.address});

  final UserApi api;
  final UserAddress? address;

  @override
  State<ProfessionalProfileEditor> createState() => _ProfessionalProfileEditorState();
}

class _ProfessionalProfileEditorState extends State<ProfessionalProfileEditor> {
  ProfessionalProfile? _profile;
  final _city = TextEditingController();
  String _state = '';
  final _description = TextEditingController();
  final _email = TextEditingController();
  final _whatsapp = TextEditingController();
  bool _published = false, _loading = true, _editing = false, _saving = false;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _description.addListener(() => setState(() {}));
    widget.api.getMyProfessionalProfile().then((result) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        result.isSuccess ? _apply(result.value!) : _error = result.error;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_city, _description, _email, _whatsapp]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(ProfessionalProfile p) {
    _profile = p;
    _city.text = p.city ?? '';
    _state = kStates.contains(p.state) ? p.state! : '';
    _description.text = p.description ?? '';
    _email.text = p.publicEmail ?? '';
    _whatsapp.text = p.publicWhatsapp ?? '';
    _published = p.published;
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final result = await widget.api.updateMyProfessionalProfile(ProfessionalProfile(
      city: _city.text,
      state: _state,
      description: _description.text,
      publicEmail: _email.text,
      publicWhatsapp: _whatsapp.text,
      published: _published,
    ));
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (result.isSuccess) {
        _apply(result.value!);
        _editing = false;
        _info = 'Perfil público atualizado.';
      } else {
        _error = result.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Skeleton(lines: 4);
    final p = _profile;
    // Sem perfil carregado, o APP não mostra o bloco (nem o erro).
    if (p == null) return const SizedBox.shrink();
    return SectionCard(children: [
      PageHead(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Perfil público profissional'),
          const SizedBox(height: 4),
          MutedText(p.published ? 'Publicado no catálogo' : 'Oculto no catálogo', size: 12.8),
        ]),
        trailing: _editing
            ? null
            : EditIconButton(
                label: 'Editar perfil público',
                onPressed: () => setState(() {
                      _error = null;
                      _info = null;
                      _editing = true;
                    })),
      ),
      const SizedBox(height: AppSpace.x2),
      ...statusBoxes(error: _error, info: _info),
      if (_editing) _form() else _facts(p),
    ]);
  }

  Widget _form() {
    final address = widget.address;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppTextField(label: 'Cidade', controller: _city, maxLength: 100, enabled: !_saving),
      const SizedBox(height: AppSpace.x2),
      AppSelect<String>(
        label: 'UF',
        value: _state,
        options: kStateOptions,
        onChanged: _saving ? null : (v) => setState(() => _state = v),
      ),
      if (address != null) ...[
        const SizedBox(height: AppSpace.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(
            onPressed: () => setState(() {
              _city.text = address.city;
              _state = kStates.contains(address.state) ? address.state : '';
            }),
            child: const Text('Usar cidade e UF do meu endereço'),
          ),
        ),
      ],
      const SizedBox(height: AppSpace.x2),
      AppTextField(
        label: 'Descrição profissional',
        controller: _description,
        maxLength: 500,
        maxLines: 6,
        minLines: 6,
        keyboardType: TextInputType.multiline,
        enabled: !_saving,
      ),
      const SizedBox(height: 4),
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Texto simples, sem links automáticos. '),
          TextSpan(text: '${_description.text.length} / 500', style: mono(context, size: 12.8)),
        ]),
        style: TextStyle(fontSize: 12.8, color: context.colors.textMuted),
      ),
      const SizedBox(height: AppSpace.x2),
      AppTextField(
        label: 'E-mail público',
        controller: _email,
        monoText: true,
        maxLength: 320,
        keyboardType: TextInputType.emailAddress,
        enabled: !_saving,
      ),
      const SizedBox(height: AppSpace.x2),
      AppTextField(
        label: 'WhatsApp público',
        controller: _whatsapp,
        monoText: true,
        maxLength: 20,
        keyboardType: TextInputType.phone,
        hint: '(11) 98888-7777',
        enabled: !_saving,
      ),
      const SizedBox(height: AppSpace.x2),
      CheckboxRow(
        label: 'Publicar meu perfil no catálogo',
        value: _published,
        onChanged: _saving ? null : (v) => setState(() => _published = v),
      ),
      const MutedText('Para publicar, preencha cidade, UF, descrição e os dois contatos públicos.', size: 12.8),
      const SizedBox(height: AppSpace.x2),
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
        AppButton(label: _saving ? 'Salvando...' : 'Salvar perfil público', onPressed: _saving ? null : _save),
        ChipButton(
          onPressed: _saving
              ? null
              : () => setState(() {
                    if (_profile != null) _apply(_profile!);
                    _editing = false;
                    _error = null;
                    _info = null;
                  }),
          child: const Text('Cancelar'),
        ),
      ]),
    ]);
  }

  Widget _facts(ProfessionalProfile p) => FactList([
        ('Localização pública', Text((p.city ?? '').trim().isEmpty ? 'Não informada' : '${p.city}/${p.state}')),
        ('Descrição', Text(p.description ?? 'Não informada')),
        ('E-mail público', monoFact(context, p.publicEmail ?? '—')),
        ('WhatsApp público', monoFact(context, formatWhatsapp(p.publicWhatsapp))),
      ]);
}
