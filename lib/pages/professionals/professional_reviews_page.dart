import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/professionals_api.dart';
import '../../app/format.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/pager.dart';
import '../../widgets/surfaces.dart';
import 'professional_widgets.dart';

/// Comentário de até 200 (a API recusa texto novo maior).
const kReviewCommentMax = 200;
const _concurrencyError = 'A avaliação foi alterada por outra pessoa.';

/// `ProfessionalReviews.razor`: a avaliação do cliente (criar, editar, excluir) e as
/// avaliações publicadas. Trocar de profissional recria a tela (chave pelo id).
class ProfessionalReviewsPage extends StatefulWidget {
  const ProfessionalReviewsPage({super.key, required this.professionalId});

  final String professionalId;

  @override
  State<ProfessionalReviewsPage> createState() => _ProfessionalReviewsPageState();
}

class _ProfessionalReviewsPageState extends State<ProfessionalReviewsPage> {
  late final _api = ProfessionalsApi(context.read<ApiClient>());
  final _comment = TextEditingController();

  ProfessionalReviewPage? _reviews;
  MyProfessionalReviewState? _mine;
  var _rating = 5;
  var _loading = true;
  var _saving = false;
  var _saveSucceeded = false;
  var _lastPage = 1;
  String? _error, _mineError, _saveMessage;

  String get _id => widget.professionalId;
  int get _totalPages => _reviews == null ? 1 : Pager.totalPages(_reviews!.total, _reviews!.pageSize);

  @override
  void initState() {
    super.initState();
    _comment.addListener(() => setState(() {})); // contador de caracteres
    _reload();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _reload() => Future.wait([_loadMine(), _loadReviews(1)]);

  Future<void> _loadMine() async {
    final result = await _api.getMyReview(_id);
    if (!mounted) return;
    setState(() {
      if (!result.isSuccess) {
        _mineError = result.error;
        return;
      }
      _mine = result.value;
      _rating = _mine!.review?.rating ?? 5;
      _comment.text = _mine!.review?.comment ?? '';
    });
  }

  Future<void> _loadReviews(int page) async {
    if (page < 1 || (_reviews != null && page > _totalPages)) return;
    setState(() {
      _lastPage = page;
      _loading = true;
      _error = null;
    });
    final result = await _api.listReviews(_id, page);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.isSuccess) {
        _reviews = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _save() async {
    final mine = _mine;
    if (mine == null) return;
    final current = mine.review;
    setState(() {
      _saving = true;
      _saveMessage = null;
    });
    final text = _comment.text.isEmpty ? null : _comment.text;
    final result = current == null
        ? await _api.createReview(_id, _rating, text)
        : await _api.updateReview(
            current.id, current.version, _rating, current.isCommentHidden ? current.comment : text);
    if (!mounted) return;

    if (!result.isSuccess && result.error == _concurrencyError) {
      await _reload();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveSucceeded = false;
        _saveMessage =
            'A avaliação mudou enquanto você editava. Recarregamos a versão mais recente; revise e tente novamente.';
      });
      return;
    }

    setState(() {
      _saveSucceeded = result.isSuccess;
      _saveMessage = result.isSuccess ? 'Avaliação salva.' : result.error;
      if (!result.isSuccess) _saving = false;
    });
    if (!result.isSuccess) return;
    await _reload();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _delete() async {
    final review = _mine?.review;
    if (review == null) return;
    if (!await askConfirmation(context,
        title: 'Excluir avaliação',
        message: 'Confirma a exclusão da sua avaliação? Esta ação não pode ser desfeita.')) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final result = await _api.deleteReview(review.id);
    if (!mounted) return;
    setState(() {
      _saveSucceeded = result.isSuccess;
      _saveMessage = result.isSuccess ? 'Avaliação excluída.' : result.error;
    });
    if (result.isSuccess) await _reload();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isStudent = context.read<AuthState>().currentUser?.role == Roles.student;
    final mine = _mine;
    final reviews = _reviews;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        // Voltar só com o ícone; o aluno vê o catálogo como Ranking.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBtn(
              icon: 'page-left',
              label: 'Voltar',
              onTap: () => context.go(isStudent ? '/profissionais/ranking' : '/profissionais'),
            ),
            const SizedBox(width: AppSpace.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text('Avaliações do profissional',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
                  ),
                  const SizedBox(height: AppSpace.x1),
                  Text('Opiniões de clientes com vínculo confirmado.',
                      style: TextStyle(color: c.textMuted, fontSize: 16)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        if (_mineError != null) ...[
          AlertBox(_mineError!),
          const SizedBox(height: AppSpace.x4),
        ] else if (mine != null && (mine.canCreate || mine.review != null)) ...[
          _editor(context, mine),
          const SizedBox(height: AppSpace.x4),
        ],
        Semantics(header: true, child: Text('Avaliações publicadas', style: h2Style(context))),
        const SizedBox(height: AppSpace.x2),
        if (_loading)
          const Skeleton.cards(count: 3)
        else if (_error != null)
          RetryError(message: _error!, onRetry: () => _loadReviews(_lastPage))
        else if (reviews == null || reviews.items.isEmpty)
          const AppCard(
            child: EmptyState(
                compact: true, iconName: 'star', description: 'Este profissional ainda não recebeu avaliações.'),
          )
        else ...[
          for (final r in reviews.items) ...[
            _PublicReviewCard(review: r),
            const SizedBox(height: AppSpace.x2),
          ],
          CatalogPager(
            page: reviews.page,
            totalPages: _totalPages,
            busy: _loading,
            label: 'Páginas de avaliações',
            nextLabel: 'Próximas',
            onPage: _loadReviews,
          ),
        ],
      ],
    );
  }

  Widget _editor(BuildContext context, MyProfessionalReviewState mine) {
    final c = context.colors;
    final hidden = mine.review?.isCommentHidden == true;
    final muted = TextStyle(color: c.textMuted, fontSize: 16);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('Sua avaliação', style: h2Style(context))),
          const SizedBox(height: AppSpace.x2),
          if (hidden) ...[
            Semantics(
              liveRegion: true,
              child: Text('Seu comentário foi ocultado pela moderação. A nota continua publicada.', style: muted),
            ),
            const SizedBox(height: AppSpace.x2),
          ],
          if (mine.canCreate || mine.canEdit) ...[
            AppSelect<int>(
              label: 'Nota',
              value: _rating,
              options: [for (var r = 1; r <= 5; r++) (r, '$r / 5')],
              onChanged: (v) => setState(() => _rating = v),
            ),
            const SizedBox(height: AppSpace.x2),
            AppTextField(
              label: 'Comentário opcional',
              controller: _comment,
              maxLength: kReviewCommentMax,
              maxLines: 4,
              minLines: 4,
              enabled: !hidden,
            ),
            if (hidden) ...[
              const SizedBox(height: AppSpace.x1),
              Text(
                'Após a moderação, o texto original fica preservado para auditoria e não pode ser alterado. Você ainda pode mudar a nota.',
                style: muted,
              ),
            ],
            const SizedBox(height: AppSpace.x1),
            Text('${_comment.text.length} / $kReviewCommentMax', style: mono(context, color: c.textMuted)),
            const SizedBox(height: AppSpace.x2),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton.primary(
                label: _saving ? 'Salvando...' : mine.review == null ? 'Publicar avaliação' : 'Salvar alteração',
                onPressed: _saving ? null : _save,
              ),
            ),
          ] else
            Text('O vínculo terminou; a avaliação permanece pública, mas não pode mais ser editada.', style: muted),
          if (mine.canDelete && mine.review != null) ...[
            const SizedBox(height: AppSpace.x1),
            Align(
              alignment: Alignment.centerLeft,
              child: ChipButton(onPressed: _saving ? null : _delete, child: const Text('Excluir minha avaliação')),
            ),
          ],
          if (_saveMessage != null) ...[
            const SizedBox(height: AppSpace.x2),
            AlertBox(_saveMessage!, kind: _saveSucceeded ? AlertKind.success : AlertKind.error),
          ],
        ],
      ),
    );
  }
}

class _PublicReviewCard extends StatelessWidget {
  const _PublicReviewCard({required this.review});

  final PublicProfessionalReview review;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(review.reviewerName, style: TextStyle(color: c.text, fontWeight: FontWeight.w700))),
              const SizedBox(width: AppSpace.x2),
              Semantics(
                label: 'Nota ${review.rating} de 5',
                excludeSemantics: true,
                child: Text('★ ${review.rating} / 5', style: mono(context)),
              ),
            ],
          ),
          if (review.comment != null) ...[
            const SizedBox(height: AppSpace.x1),
            Text(review.comment!, style: TextStyle(color: c.text, fontSize: 16)),
          ],
          const SizedBox(height: AppSpace.x1),
          Text(fmtDate(review.updatedAt), style: mono(context, color: c.textMuted)),
        ],
      ),
    );
  }
}
