import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/professionals_api.dart';
import '../../../app/format.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/pager.dart';
import '../../../widgets/surfaces.dart';
import '../../links/link_widgets.dart' show MutedText;
import '../../system_pages.dart';

/// `ProfessionalReviewModeration.razor` (`/admin/avaliacoes-profissionais`): oculta comentários
/// impróprios sem apagar a nota nem a auditoria. Conflito de versão recarrega a página.
class ReviewModerationPage extends StatefulWidget {
  const ReviewModerationPage({super.key});

  @override
  State<ReviewModerationPage> createState() => _ReviewModerationPageState();
}

class _ReviewModerationPageState extends State<ReviewModerationPage> {
  static const _concurrencyError = 'A avaliação foi alterada por outra pessoa.';

  late final _api = ProfessionalsApi(context.read<ApiClient>());
  ProfessionalReviewModerationPage? _data;
  bool _loading = true, _saving = false, _succeeded = false;
  int _page = 1;
  String? _error, _message;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  Future<void> _load(int page) async {
    setState(() {
      _page = page < 1 ? 1 : page;
      _loading = true;
      _error = null;
    });
    final result = await _api.listForModeration(_page);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _loading = false;
        _error = result.error;
      });
      return;
    }
    final data = result.value!;
    final last = Pager.totalPages(data.total, data.pageSize);
    setState(() {
      _loading = false;
      _data = data;
    });
    if (_page > last) await _load(last);
  }

  Future<void> _hide(ProfessionalReviewModerationItem review) async {
    setState(() {
      _saving = true;
      _message = null;
    });
    final result = await _api.hideComment(review.id, review.version);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!result.isSuccess && result.error == _concurrencyError) {
      await _load(_page);
      if (!mounted) return;
      setState(() {
        _succeeded = false;
        _message = 'A avaliação mudou durante a moderação. Recarregamos a versão mais recente; revise e tente novamente.';
      });
      return;
    }
    setState(() {
      _succeeded = result.isSuccess;
      _message = result.isSuccess ? 'Comentário ocultado; a nota e a auditoria foram preservadas.' : result.error;
    });
    if (result.isSuccess) await _load(_page);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Moderação de avaliações'),
        const SizedBox(height: 4),
        const MutedText('Oculte comentários impróprios sem apagar a nota nem o registro de auditoria.'),
        const SizedBox(height: AppSpace.x2),
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (_error != null) ...[
          AlertBox(_error!),
          const SizedBox(height: AppSpace.x1),
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(onPressed: () => _load(_page), child: const Text('Tentar novamente')),
          ),
        ] else if (data == null || data.items.isEmpty)
          const AppCard(
              child: EmptyState(compact: true, iconName: 'star', description: 'Não há comentários aguardando moderação.'))
        else
          for (final r in data.items) ...[_card(r), const SizedBox(height: AppSpace.x2)],
        if (data != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Pager(
              page: _page,
              pageSize: data.pageSize,
              total: data.total,
              label: 'Páginas da fila de moderação',
              onPage: (p) => _loading ? null : _load(p),
            ),
          ),
        if (_message != null) ...[
          const SizedBox(height: AppSpace.x2),
          AlertBox(_message!, kind: _succeeded ? AlertKind.success : AlertKind.error),
        ],
      ],
    );
  }

  Widget _card(ProfessionalReviewModerationItem r) {
    final c = context.colors;
    return AppCard(
      key: ValueKey('review-${r.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${r.reviewerName} → ${r.professionalName}',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: c.text)),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${r.rating}', style: mono(context, color: c.text)),
            TextSpan(text: ' / 5', style: mono(context, size: 12, color: c.textMuted)),
          ])),
          const SizedBox(height: AppSpace.x1),
          Text(r.comment, style: TextStyle(color: c.text, fontSize: 16)),
          const SizedBox(height: AppSpace.x1),
          Text(fmtDate(r.createdAt), style: mono(context, color: c.textMuted)),
          const SizedBox(height: AppSpace.x1),
          AppButton(label: 'Ocultar comentário', onPressed: _saving ? null : () => _hide(r), expand: true),
        ],
      ),
    );
  }
}
