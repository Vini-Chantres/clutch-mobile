import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/assessment_api.dart';
import '../../app/format.dart';
import '../../assessment/assessment_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../buttons.dart';
import '../form.dart';
import '../surfaces.dart';

/// `AssessmentComments.razor`: conversa curta numa avaliação (o personal comenta a
/// autoavaliação; o aluno pode responder). Quem recebe é avisado no sino pela API.
class AssessmentComments extends StatefulWidget {
  const AssessmentComments({super.key, required this.assessment});

  final Avaliacao assessment;

  @override
  State<AssessmentComments> createState() => _AssessmentCommentsState();
}

class _AssessmentCommentsState extends State<AssessmentComments> {
  late final _api = AssessmentApi(context.read<ApiClient>());
  final _text = TextEditingController();
  late List<AvaliacaoComentario> _comments = [...?widget.assessment.comentarios];
  bool _sending = false;
  String? _error;

  @override
  void didUpdateWidget(AssessmentComments old) {
    super.didUpdateWidget(old);
    if (old.assessment.id == widget.assessment.id) return;
    _comments = [...?widget.assessment.comentarios];
    _text.clear();
    _error = null;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await _api.addComentario(widget.assessment.id, _text.text.trim());
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _comments.add(result.value!);
      _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          Semantics(
            header: true,
            child: Text('Comentários', style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text)),
          ),
          if (_comments.isEmpty)
            Text('Nenhum comentário ainda.', style: TextStyle(color: c.textMuted))
          else
            for (final comment in _comments)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(comment.authorName,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.text)),
                        ),
                        Text(fmtDayMonthTime(comment.createdAt), style: mono(context, size: 13, color: c.textMuted)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(comment.text, style: TextStyle(color: c.text)),
                  ],
                ),
              ),
          if (_error != null) AlertBox(_error!),
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                Semantics(
                  label: 'Novo comentário',
                  child: AppTextField(
                    controller: _text,
                    hint: 'Escreva um comentário',
                    maxLength: 1000,
                    minLines: 2,
                    maxLines: 5,
                    enabled: !_sending,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    label: _sending ? 'Enviando…' : 'Comentar',
                    onPressed: _sending || _text.text.trim().isEmpty ? null : _send,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
