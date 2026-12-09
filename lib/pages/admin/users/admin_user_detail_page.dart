import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/admin_users_api.dart';
import '../../../api/api_client.dart';
import '../../../api/assessment_api.dart';
import '../../../app/format.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/finance/finance_ui.dart' show FinEyebrow;
import '../../links/link_widgets.dart' show MutedText, SectionCard;
import '../../system_pages.dart';
import 'admin_users_page.dart' show adminRoleLabel;

/// Data da retroativa ao meio-dia de Brasília: o dia não muda por causa do fuso.
String retroactiveAssessedAt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}'
    'T12:00:00-03:00';

/// Para onde o admin vai depois de abrir o rascunho retroativo.
String retroactiveRoute(String studentId, RetroactiveDraft d) => d.origem == 'autoavaliacao'
    ? '/autoavaliacao?retroativa=${d.id}&aluno=$studentId'
    : '/${d.authorRole == 'nutritionist' ? 'pacientes' : 'alunos'}/$studentId/avaliacao/presencial?retroativa=${d.id}';

/// `UserDetail.razor` (`/admin/users/:id`): dados da conta e a avaliação física retroativa.
/// Só o admin insere; o autor gravado é o aluno (autoavaliação) ou o profissional escolhido.
class AdminUserDetailPage extends StatefulWidget {
  const AdminUserDetailPage({super.key, required this.id});
  final String id;

  @override
  State<AdminUserDetailPage> createState() => _AdminUserDetailPageState();
}

class _AdminUserDetailPageState extends State<AdminUserDetailPage> {
  late final _api = AdminUsersApi(context.read<ApiClient>());

  AdminUser? _user;
  RetroactiveContext? _context;
  bool _open = false, _byProfessional = true, _busy = false;
  String? _professionalId;
  late DateTime _date = _today;
  late final _dateText = TextEditingController(text: fmtDate(_date));
  String? _error;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isStudent => _user?.role == 'student' || _user?.role == 'personal';

  @override
  void dispose() {
    _dateText.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Uma retroativa largada no meio não pode continuar mandando o cabeçalho.
    AssessmentActingContext.instance.retroactiveId = null;
    _load();
  }

  Future<void> _load() async {
    final user = await _api.get(widget.id);
    if (!mounted) return;
    setState(() {
      _user = user.value;
      _error = user.isSuccess ? null : user.error ?? 'Usuário não encontrado.';
    });
  }

  Future<void> _openRetro() async {
    setState(() => _busy = true);
    final ctx = await _api.retroactiveContext(widget.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!ctx.isSuccess) {
        _error = ctx.error;
        return;
      }
      _context = ctx.value;
      _byProfessional = _context!.professionals.isNotEmpty;
      _professionalId = _context!.professionals.firstOrNull?.id;
      _open = true;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: _today,
      initialDate: _date,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (picked != null) setState(() => _dateText.text = fmtDate(_date = picked));
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final started = await _api.startRetroactive(
        widget.id, _byProfessional ? _professionalId : null, retroactiveAssessedAt(_date));
    if (!mounted) return;
    if (!started.isSuccess) {
      setState(() {
        _busy = false;
        _error = started.error;
      });
      return;
    }
    final draft = started.value!;
    AssessmentActingContext.instance.retroactiveId = draft.id;
    context.go(retroactiveRoute(widget.id, draft));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final user = _user;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: () => context.go('/admin/users'), child: const Text('← Usuários')),
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (user == null)
          if (_error == null) const Skeleton(lines: 4) else const SizedBox.shrink()
        else ...[
          FinEyebrow(adminRoleLabel(user.role)),
          const SizedBox(height: 4),
          PageTitle(user.username),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${user.email} · desde '),
              TextSpan(text: fmtDate(user.createdAt), style: mono(context, color: c.textMuted)),
              if (!user.isActive) const TextSpan(text: ' · inativa'),
            ]),
            style: TextStyle(color: c.textMuted, fontSize: 14.4),
          ),
          if (_isStudent) ...[
            const SizedBox(height: AppSpace.x2),
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(onPressed: () => context.go('/admin/users/${widget.id}/dieta'), child: const Text('Dieta')),
            ),
            const SizedBox(height: AppSpace.x2),
            SectionCard(title: 'Avaliação física', children: _retroBody(user)),
          ],
        ],
      ],
    );
  }

  List<Widget> _retroBody(AdminUser user) {
    final ctx = _context;
    if (!_open || ctx == null) {
      return [
        const MutedText('Para registrar uma avaliação que aconteceu antes de o aluno usar o Clutch. Ela entra no '
            'histórico com a data informada e o autor escolhido.'),
        const SizedBox(height: AppSpace.x2),
        AppButton.primary(label: 'Inserir avaliação física retroativa', onPressed: _busy ? null : _openRetro),
      ];
    }
    final noProfessional = ctx.professionals.isEmpty;
    return [
      const FieldLabel('Quem fez a avaliação'),
      Wrap(
        spacing: AppSpace.x1,
        children: [
          ChipButton(
              selected: !_byProfessional,
              onPressed: () => setState(() => _byProfessional = false),
              child: const Text('Autoavaliação')),
          ChipButton(
              selected: _byProfessional,
              onPressed: () => setState(() => _byProfessional = true),
              child: const Text('Avaliação por um profissional')),
        ],
      ),
      const SizedBox(height: AppSpace.x1),
      if (!_byProfessional)
        MutedText('O autor será ${user.username}, como se ele mesmo tivesse respondido.')
      else if (noProfessional)
        const MutedText('Este aluno não tem personal nem nutricionista com vínculo ativo. A avaliação por profissional '
            'sai em nome de quem está vinculado a ele.')
      else
        AppSelect<String>(
          label: 'Profissional',
          value: _professionalId ?? ctx.professionals.first.id,
          options: [
            for (final p in ctx.professionals) (p.id, '${p.name} · ${p.role == 'nutritionist' ? 'Nutricionista' : 'Personal'}')
          ],
          onChanged: (v) => setState(() => _professionalId = v),
        ),
      const SizedBox(height: AppSpace.x2),
      AppTextField(
        key: const Key('retro-date'),
        label: 'Data da avaliação',
        controller: _dateText,
        readOnly: true,
        monoText: true,
        onTap: _pickDate,
      ),
      const SizedBox(height: AppSpace.x2),
      Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          AppButton.primary(
              label: 'Começar', onPressed: _busy || (_byProfessional && noProfessional) ? null : _start),
          AppButton(label: 'Cancelar', onPressed: _busy ? null : () => setState(() => _open = false)),
        ],
      ),
    ];
  }
}
