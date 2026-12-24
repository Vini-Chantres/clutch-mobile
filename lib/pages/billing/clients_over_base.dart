import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/links_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/surfaces.dart';
import '../profile/profile_widgets.dart' show SectionTitle;

/// `ClientsOverBase.razor`: profissional sem assinatura e com mais alunos do que o Base atende.
/// A única saída além de assinar é encerrar acompanhamentos, e a API libera só isso.
class ClientsOverBase extends StatefulWidget {
  const ClientsOverBase({super.key, required this.onChanged});

  /// Um vínculo terminou: a página recarrega o plano em vigor.
  final Future<void> Function() onChanged;

  @override
  State<ClientsOverBase> createState() => _ClientsOverBaseState();
}

class _ClientsOverBaseState extends State<ClientsOverBase> {
  late final _api = LinksApi(context.read<ApiClient>());
  late final _user = context.read<AuthState>().currentUser;
  bool get _nutritionist => _user?.role == Roles.nutritionist;

  List<CareLink>? _clients;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _nameOf(CareLink link) => _nutritionist ? link.patientName : link.studentName;

  Future<void> _load() async {
    final result = _nutritionist ? await _api.listNutritionistPatient() : await _api.listTrainerStudent();
    if (!mounted) return;
    setState(() {
      _error = result.error;
      // Só vínculos em que ele é o profissional: o personal também pode ser paciente.
      _clients = result.value
          ?.where((x) => x.status == 'accepted' && (_nutritionist ? x.nutritionistId : x.trainerId) == _user?.id)
          .toList();
    });
  }

  Future<void> _end(CareLink link) async {
    final confirmed = await askConfirmation(context,
        title: 'Encerrar acompanhamento',
        message: '${_nameOf(link)} deixa de ser atendido por você. O histórico fica guardado.',
        confirmLabel: 'Encerrar',
        cancelLabel: 'Manter');
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    final result = _nutritionist ? await _api.nutritionistPatient(link.id, 'end') : await _api.trainerStudent(link.id, 'end');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.error;
    });
    if (!result.isSuccess) return;
    await _load();
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        const SectionTitle('Voltar ao plano gratuito'),
        Text(
          'Para usar sem assinar, encerre acompanhamentos até caber no limite do plano gratuito. '
          'O histórico fica guardado e você pode retomar depois.',
          style: muted,
        ),
        if (_error != null) AlertBox(_error!),
        if (_clients == null && _error == null) Text('Carregando seus alunos...', style: muted),
        for (final link in _clients ?? const <CareLink>[])
          Row(children: [
            Expanded(child: Text(_nameOf(link), style: TextStyle(color: c.text))),
            const SizedBox(width: AppSpace.x1),
            Semantics(
              label: 'Encerrar acompanhamento de ${_nameOf(link)}',
              child: ChipButton(onPressed: _busy ? null : () => _end(link), child: const Text('Encerrar')),
            ),
          ]),
      ]),
    );
  }
}
