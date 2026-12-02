import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/professionals_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/pager.dart';
import '../../widgets/surfaces.dart';
import 'professional_widgets.dart';

const _states = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG',
  'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO',
];

/// Filtros do catálogo (o que está aplicado e o rascunho do modal).
class CatalogFilters {
  const CatalogFilters({this.role = 'personal', this.name = '', this.city = '', this.state = '', this.minimumRating});

  final String role, name, city, state;
  final int? minimumRating;

  /// A posição no ranking só vale sem filtro além da profissão.
  bool get unfiltered => name.trim().isEmpty && city.trim().isEmpty && state.trim().isEmpty && minimumRating == null;

  /// "Limpar filtros" mantém a profissão escolhida no modal.
  CatalogFilters cleared() => CatalogFilters(role: role);
}

/// `ProfessionalCatalog.razor` (`/profissionais` e `/profissionais/ranking`). O ranking é
/// o mesmo catálogo: a API já devolve na ordem do ranking; a rota só mostra a posição.
class ProfessionalCatalogScreen extends StatefulWidget {
  const ProfessionalCatalogScreen({super.key, this.ranking = false});

  final bool ranking;

  @override
  State<ProfessionalCatalogScreen> createState() => _ProfessionalCatalogPageState();
}

class _ProfessionalCatalogPageState extends State<ProfessionalCatalogScreen> {
  late final _api = ProfessionalsApi(context.read<ApiClient>());

  var _filters = const CatalogFilters();
  var _unfiltered = true;
  var _loading = true;
  var _lastPage = 1;
  String? _error;
  ProfessionalCatalogPage? _catalog;

  int get _totalPages => _catalog == null ? 1 : Pager.totalPages(_catalog!.total, _catalog!.pageSize);
  bool get _showPosition => widget.ranking && _unfiltered;

  @override
  void initState() {
    super.initState();
    _search(1);
  }

  Future<void> _search(int page) async {
    if (page < 1 || (_catalog != null && page > _totalPages)) return;
    final f = _filters;
    setState(() {
      _lastPage = page;
      _loading = true;
      _error = null;
    });
    final result = await _api.search(
        name: f.name, city: f.city, state: f.state, page: page, role: f.role, minimumRating: f.minimumRating);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _unfiltered = f.unfiltered;
      if (result.isSuccess) {
        _catalog = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _openFilters() async {
    final picked = await _showFilters(context, _filters);
    if (picked == null) return; // Cancelar devolve o que estava aplicado.
    _filters = picked;
    await _search(1);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final catalog = _catalog;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(widget.ranking ? 'Ranking de profissionais' : 'Catálogo de profissionais',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
              ),
            ),
            const SizedBox(width: AppSpace.x2),
            IconBtn(icon: 'filter', label: 'Filtros', pressed: !_unfiltered, onTap: _openFilters),
          ],
        ),
        const SizedBox(height: AppSpace.x1),
        Text(
          widget.ranking
              ? 'Os mais bem avaliados por clientes com vínculo confirmado. Uma nota só não basta para subir: conta também quantas avaliações o profissional tem.'
              : 'Escolha a área e encontre profissionais.',
          style: TextStyle(color: c.textMuted, fontSize: 16),
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null)
          RetryError(message: _error!, onRetry: () => _search(_lastPage))
        else if (_loading)
          const Skeleton.cards(count: 3)
        else if (catalog == null || catalog.items.isEmpty)
          const AppCard(
            child: EmptyState(compact: true, iconName: 'search', description: 'Nenhum profissional corresponde aos filtros.'),
          )
        else ...[
          for (final (i, p) in catalog.items.indexed) ...[
            _ProfessionalCard(
              professional: p,
              position: _showPosition && p.reviewCount > 0 ? rankPosition(catalog.page, catalog.pageSize, i) : null,
            ),
            const SizedBox(height: AppSpace.x2),
          ],
          CatalogPager(
            page: catalog.page,
            totalPages: _totalPages,
            busy: _loading,
            label: 'Páginas do catálogo de profissionais',
            nextLabel: 'Próximos',
            onPage: _search,
          ),
        ],
      ],
    );
  }
}

class _ProfessionalCard extends StatelessWidget {
  const _ProfessionalCard({required this.professional, this.position});

  final ProfessionalCatalogItem professional;
  final int? position;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = professional;
    final role = p.role == 'nutritionist' ? 'Nutricionista' : 'Personal';
    final email = p.emailUrl;
    final whatsapp = p.whatsappUrl;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (position != null) ...[
            // Posição no ranking: dado de destaque, por isso em terracota (regra 2).
            Semantics(
              label: 'Posição $position',
              excludeSemantics: true,
              child: Text('#$position', style: mono(context, size: 24, weight: FontWeight.w800, color: c.accent)),
            ),
            const SizedBox(height: AppSpace.x1),
          ],
          Row(
            children: [
              ProfessionalAvatar(url: p.avatarUrl, name: p.name),
              const SizedBox(width: AppSpace.x2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: h2Style(context)),
                    Text('$role${p.location != null ? ' · ${p.location}' : ''}',
                        style: TextStyle(color: c.textMuted, fontSize: 16)),
                    const SizedBox(height: AppSpace.x1),
                    if (p.averageRating case final avg?)
                      Semantics(
                        label: 'Avaliação média ${formatRating(avg)} de 5 em ${p.reviewCount} avaliações',
                        excludeSemantics: true,
                        child: Text.rich(TextSpan(children: [
                          TextSpan(text: '★ ', style: TextStyle(color: c.text)),
                          TextSpan(text: '${formatRating(avg)} / 5 · ${p.reviewCount}', style: mono(context)),
                        ])),
                      )
                    else
                      Text('Sem avaliações', style: TextStyle(color: c.textMuted, fontSize: 16)),
                  ],
                ),
              ),
            ],
          ),
          if (p.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.x2),
              child: Text(p.description, style: TextStyle(color: c.text, fontSize: 16, height: 1.5)),
            )
          else
            const SizedBox(height: AppSpace.x2),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (email != null)
                _ActionButton(label: 'E-mail', onPressed: () => launchUrl(Uri.parse(email))),
              if (whatsapp != null) _ActionButton(label: 'WhatsApp', onPressed: () => openExternal(whatsapp)),
              _ActionButton(
                label: 'Avaliações',
                onPressed: () => context.go('/profissionais/${p.userId}/avaliacoes'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `.professional-card-actions .btn`: largura mínima de 112.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 112),
        child: AppButton(label: label, onPressed: onPressed),
      );
}

/// Modal de filtros: Filtrar, Limpar filtros e Cancelar. Devolve os filtros a aplicar
/// ou `null` (cancelar, tocar fora, voltar), que mantém o que estava aplicado.
Future<CatalogFilters?> _showFilters(BuildContext context, CatalogFilters current) {
  final c = context.colors;
  return showGeneralDialog<CatalogFilters>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cancelar',
    barrierColor: c.bg,
    transitionDuration: AppMotion.of(context, AppMotion.base),
    pageBuilder: (context, _, _) => _FiltersDialog(current: current),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: AppMotion.standard),
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(CurvedAnimation(parent: animation, curve: AppMotion.standard)),
        child: child,
      ),
    ),
  );
}

class _FiltersDialog extends StatefulWidget {
  const _FiltersDialog({required this.current});

  final CatalogFilters current;

  @override
  State<_FiltersDialog> createState() => _FiltersDialogState();
}

class _FiltersDialogState extends State<_FiltersDialog> {
  late String _role = widget.current.role;
  late String _state = widget.current.state;
  late int? _rating = widget.current.minimumRating;
  late final _name = TextEditingController(text: widget.current.name);
  late final _city = TextEditingController(text: widget.current.city);

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    super.dispose();
  }

  CatalogFilters get _draft =>
      CatalogFilters(role: _role, name: _name.text, city: _city.text, state: _state, minimumRating: _rating);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const gap = SizedBox(height: AppSpace.x2);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.x2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 416),
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Filtros',
                child: Container(
                  padding: const EdgeInsets.all(AppSpace.x3),
                  decoration: BoxDecoration(
                    color: c.modalSurface,
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Filtros', style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800)),
                      gap,
                      AppSelect<String>(
                        label: 'Profissão',
                        value: _role,
                        options: const [('personal', 'Personal'), ('nutritionist', 'Nutricionista')],
                        onChanged: (v) => setState(() => _role = v),
                      ),
                      gap,
                      AppTextField(label: 'Nome', controller: _name, maxLength: 100),
                      gap,
                      AppTextField(label: 'Cidade', controller: _city, maxLength: 100),
                      gap,
                      AppSelect<String>(
                        label: 'UF',
                        value: _state,
                        options: [('', 'Todas'), for (final s in _states) (s, s)],
                        onChanged: (v) => setState(() => _state = v),
                      ),
                      gap,
                      AppSelect<int?>(
                        label: 'Avaliação mínima',
                        value: _rating,
                        options: const [(null, 'Todas'), (3, '3+'), (4, '4+'), (5, '5')],
                        onChanged: (v) => setState(() => _rating = v),
                      ),
                      const SizedBox(height: 20),
                      AppButton.primary(
                          label: 'Filtrar', expand: true, onPressed: () => Navigator.of(context).pop(_draft)),
                      const SizedBox(height: 10),
                      AppButton(
                          label: 'Limpar filtros',
                          expand: true,
                          onPressed: () => Navigator.of(context).pop(_draft.cleared())),
                      const SizedBox(height: 10),
                      AppButton(label: 'Cancelar', expand: true, onPressed: () => Navigator.of(context).pop()),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
