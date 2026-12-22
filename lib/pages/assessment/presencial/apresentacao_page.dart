import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../layout/main_shell.dart' show goBackTo;
import '../../../api/api_client.dart';
import '../../../api/assessment_api.dart';
import '../../../api/dashboard_api.dart';
import '../../../app/file_save.dart';
import '../../../assessment/assessment_models.dart';
import '../../../auth/auth_state.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/surfaces.dart';
import 'assessment_slides.dart';

/// `Apresentacao.razor` (`/avaliacao/{id}/apresentacao` e as variantes de aluno e paciente).
/// Antes × Depois: a anterior é a presencial mais recente antes desta; até 5 anteriores
/// entram na linha de evolução do % de gordura.
class ApresentacaoPage extends StatefulWidget {
  const ApresentacaoPage({super.key, required this.id, this.studentId});

  final String id;
  final String? studentId;

  @override
  State<ApresentacaoPage> createState() => _ApresentacaoPageState();
}

class _ApresentacaoPageState extends State<ApresentacaoPage> {
  late final ApiClient _client = context.read<ApiClient>();
  late final AssessmentApi _api = AssessmentApi(_client);

  Avaliacao? _current;
  Avaliacao? _previous;
  List<(DateTime, double)> _fatHistory = const [];
  String? _studentName;
  String? _error;
  bool _busy = false;

  String get _backHref => widget.studentId == null
      ? '/avaliacao'
      : '/${context.read<AuthState>().currentUser?.role == 'nutritionist' ? 'pacientes' : 'alunos'}/${widget.studentId}/avaliacao';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final current = await _api.get(widget.id);
    if (!mounted) return;
    if (!current.isSuccess) {
      setState(() => _error = current.error);
      return;
    }
    final cur = current.value!;

    String? name;
    if (widget.studentId == null) {
      name = context.read<AuthState>().currentUser?.username;
    } else {
      final roster = await DashboardApi(_client).studentRoster();
      name = roster.value?.where((r) => r.studentId == widget.studentId).firstOrNull?.name;
    }

    // Presenciais anteriores a esta, da mais recente para a mais antiga: a primeira é o "antes".
    Avaliacao? previous;
    final points = <(DateTime, double)>[];
    final history = await _api.list(widget.studentId);
    if (history.isSuccess) {
      final older = history.value!
          .where((h) => h.origem == 'presencial' && h.id != widget.id && h.assessedAt.isBefore(cur.assessedAt))
          .toList()
        ..sort((a, b) => b.assessedAt.compareTo(a.assessedAt));
      for (final summary in older.take(5)) {
        final full = await _api.get(summary.id);
        if (!full.isSuccess) continue;
        previous ??= full.value;
        if (full.value!.composition?.bodyFatPercent case final fat?) points.add((full.value!.assessedAt, fat));
      }
      points.sort((a, b) => a.$1.compareTo(b.$1));
    }
    if (!mounted) return;
    setState(() {
      _current = cur;
      _previous = previous;
      _fatHistory = points;
      _studentName = name;
    });
  }

  Future<void> _downloadPdf() async {
    final cur = _current;
    if (cur == null) return;
    setState(() => _busy = true);
    final pdf = await _api.downloadPdf(cur.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!pdf.isSuccess) _error = pdf.error;
    });
    if (!pdf.isSuccess) return;
    final d = cur.assessedAt.toLocal();
    final day = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await saveBytes(pdf.value!, 'avaliacao-$day.pdf', 'application/pdf');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x4),
      children: [
        Row(
          spacing: AppSpace.x1,
          children: [
            ChipButton(onPressed: () => goBackTo(context, _backHref), child: const Text('← Voltar')),
            ChipButton(
              onPressed: _current == null || _busy ? null : _downloadPdf,
              child: Text(_busy ? 'Gerando…' : 'Baixar PDF'),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_current case final cur?)
          AssessmentSlides(current: cur, previous: _previous, fatHistory: _fatHistory, studentName: _studentName)
        else if (_error == null)
          const Skeleton(lines: 8),
      ],
    );
  }
}
