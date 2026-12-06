import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_result.dart';
import '../../api/links_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../system_pages.dart';

/// Corpo das telas do shell: mesma margem da `PendingPage`.
class LinksPage extends StatelessWidget {
  const LinksPage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
        children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.x2), w],
        ],
      );
}

/// `_error` / `_info` no topo das telas.
List<Widget> feedbackBoxes(String? error, String? info) => [
      if (error != null) AlertBox(error),
      if (info != null) AlertBox(info, kind: AlertKind.info),
    ];

/// `h2` das seções.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.colors.text)),
      );
}

class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key, this.size = 14.4});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: context.colors.textMuted, fontSize: size));
}

/// `.admin-card.student-section` com `h2`.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SectionTitle(title), const SizedBox(height: AppSpace.x1), ...children],
        ),
      );
}

/// `.badge-status.pending`: selo em pílula.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
        decoration: BoxDecoration(
            color: context.colors.warningBg, borderRadius: BorderRadius.circular(AppRadius.pill)),
        child: Text(text, style: TextStyle(color: context.colors.warningText, fontSize: 14)),
      );
}

/// Uma linha de `.link-list`: nome à esquerda, `.row-actions` à direita (quebra no celular).
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.lead, required this.actions});
  final Widget lead;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.x2,
          runSpacing: 4,
          children: [
            lead,
            Wrap(spacing: AppSpace.x1, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
          ],
        ),
      );
}

/// Convite pendente com Aceitar/Recusar (recebido) ou "Aguardando resposta" + cancelar (enviado).
class PendingRow extends StatelessWidget {
  const PendingRow({
    super.key,
    required this.name,
    required this.received,
    required this.busy,
    required this.onRespond,
    required this.onCancel,
    this.receivedSuffix,
  });

  final String name;
  final bool received, busy;
  final void Function(bool accept) onRespond;
  final VoidCallback onCancel;

  /// " convidou você." no Meu personal.
  final String? receivedSuffix;

  @override
  Widget build(BuildContext context) {
    final strong = Text.rich(TextSpan(children: [
      TextSpan(text: name, style: const TextStyle(fontWeight: FontWeight.w700)),
      if (received && receivedSuffix != null) TextSpan(text: receivedSuffix),
    ]));
    return LinkRow(
      lead: strong,
      actions: received
          ? [
              ChipButton(onPressed: busy ? null : () => onRespond(true), child: const Text('Aceitar')),
              ChipButton(onPressed: busy ? null : () => onRespond(false), child: const Text('Recusar')),
            ]
          : [
              const StatusBadge('Aguardando resposta'),
              ChipButton(onPressed: busy ? null : onCancel, child: const Text('Cancelar convite')),
            ],
    );
  }
}

/// `.trainer-avatar`: quadrado de 64 (a foto redonda é só a do perfil). Falha de carga
/// (URL assinada expirada) cai no ícone.
class LinkAvatar extends StatelessWidget {
  const LinkAvatar({super.key, this.url, required this.name});
  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final empty = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      alignment: Alignment.center,
      child: AppIcon('user-circle', size: 28, color: c.textMuted),
    );
    if (url == null) return ExcludeSemantics(child: empty);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Image.network(url!,
          width: 64,
          height: 64,
          fit: BoxFit.cover,
          semanticLabel: 'Foto de $name',
          errorBuilder: (_, _, _) => empty),
    );
  }
}

/// `.trainer-head`: avatar + nome + linha de baixo.
class PersonHead extends StatelessWidget {
  const PersonHead({super.key, required this.name, this.avatarUrl, this.sub, this.big = true});
  final String name;
  final String? avatarUrl;
  final Widget? sub;
  final bool big;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          LinkAvatar(url: avatarUrl, name: name),
          const SizedBox(width: AppSpace.x2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(name,
                      style: TextStyle(fontSize: big ? 20 : 17.6, fontWeight: FontWeight.w800, color: context.colors.text)),
                ),
                ?sub,
              ],
            ),
          ),
        ],
      );
}

/// `.profile-facts`: rótulo em caixa-alta e valor em mono.
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: TextStyle(fontSize: 11.5, letterSpacing: 0.7, color: context.colors.textMuted)),
            const SizedBox(height: 2),
            SelectableText(value, style: mono(context, size: 16)),
          ],
        ),
      );
}

/// Cartão do profissional vinculado (`.trainer-card`) do Meu personal / Meu nutricionista.
class ContactCard extends StatelessWidget {
  const ContactCard({super.key, required this.pro, required this.activeLinkId, required this.busy, required this.onEnd});
  final MyProfessional pro;
  final String? activeLinkId;
  final bool busy;
  final void Function(String linkId) onEnd;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonHead(
              name: pro.name,
              avatarUrl: pro.avatarUrl,
              sub: Text.rich(TextSpan(children: [
                const TextSpan(text: 'Desde '),
                TextSpan(text: fmtDate(pro.linkedSince), style: mono(context)),
              ]), style: TextStyle(color: context.colors.textMuted)),
            ),
            Fact('E-mail', pro.email),
            Fact('WhatsApp', formatWhatsapp(pro.whatsapp)),
            const SizedBox(height: AppSpace.x2),
            Wrap(
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (pro.whatsappUrl != null)
                  AppButton(label: 'Falar no WhatsApp', onPressed: () => openExternal(pro.whatsappUrl)),
                AppButton(label: 'Avaliar', onPressed: () => context.go('/profissionais/${pro.id}/avaliacoes')),
                if (activeLinkId != null)
                  ChipButton(onPressed: busy ? null : () => onEnd(activeLinkId!), child: const Text('Encerrar vínculo')),
              ],
            ),
          ],
        ),
      );
}

const kStates = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG',
  'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO',
];

/// `.professional-catalog` das telas de vínculo: filtros nome/cidade/UF, cartões e páginas.
/// Os textos mudam entre "Encontrar personal" e "Encontrar nutricionista".
class CatalogSection extends StatefulWidget {
  const CatalogSection({
    super.key,
    required this.title,
    required this.subtitle,
    required this.search,
    required this.empty,
    this.retryCurrentPage = false,
  });

  final String title, subtitle;
  final Future<ApiResult<CatalogPage<CatalogProfessional>>> Function(String name, String city, String state, int page)
      search;
  final Widget empty;

  /// Meu nutricionista tenta de novo a última página pedida; Meu personal volta à 1.
  final bool retryCurrentPage;

  @override
  State<CatalogSection> createState() => _CatalogSectionState();
}

class _CatalogSectionState extends State<CatalogSection> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  String _state = '';
  CatalogPage<CatalogProfessional>? _catalog;
  bool _loading = true;
  String? _error;
  int _lastPage = 1;

  bool get _hasFilters => _name.text.trim().isNotEmpty || _city.text.trim().isNotEmpty || _state.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _load(int page) async {
    if (page < 1 || (_catalog != null && page > _catalog!.totalPages)) return;
    setState(() {
      _lastPage = page;
      _loading = true;
      _error = null;
    });
    final r = await widget.search(_name.text, _city.text, _state, page);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        _catalog = r.value;
      } else {
        _error = r.error;
      }
    });
  }

  void _clear() {
    _name.clear();
    _city.clear();
    setState(() => _state = '');
    _load(1);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(widget.title),
        const SizedBox(height: 4),
        MutedText(widget.subtitle),
        const SizedBox(height: AppSpace.x2),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(label: 'Nome', controller: _name, maxLength: 100, textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}), onSubmitted: (_) => _load(1)),
              const SizedBox(height: AppSpace.x2),
              AppTextField(label: 'Cidade', controller: _city, maxLength: 100, textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}), onSubmitted: (_) => _load(1)),
              const SizedBox(height: AppSpace.x2),
              AppSelect<String>(
                key: ValueKey('uf-$_state'),
                label: 'UF',
                value: _state,
                options: [('', 'Todas'), for (final s in kStates) (s, s)],
                onChanged: (v) => setState(() => _state = v),
              ),
              const SizedBox(height: AppSpace.x2),
              Wrap(spacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
                AppButton(label: _loading ? 'Buscando...' : 'Buscar', onPressed: _loading ? null : () => _load(1)),
                if (_hasFilters) ChipButton(onPressed: _loading ? null : _clear, child: const Text('Limpar')),
              ]),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.x2),
        if (_error != null)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AlertBox(_error!),
            ChipButton(
                onPressed: () => _load(widget.retryCurrentPage ? _lastPage : 1), child: const Text('Tentar novamente')),
          ])
        else if (_loading)
          const Skeleton.cards()
        else if (catalog == null || catalog.items.isEmpty)
          AppCard(child: widget.empty)
        else ...[
          for (final p in catalog.items) ...[_CatalogCard(p), const SizedBox(height: AppSpace.x2)],
          if (catalog.totalPages > 1)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ChipButton(
                  onPressed: _loading || catalog.page <= 1 ? null : () => _load(catalog.page - 1),
                  child: const Text('← Anteriores')),
              const SizedBox(width: AppSpace.x2),
              Text('${catalog.page} / ${catalog.totalPages}', style: mono(context, color: context.colors.textMuted)),
              const SizedBox(width: AppSpace.x2),
              ChipButton(
                  onPressed: _loading || catalog.page >= catalog.totalPages ? null : () => _load(catalog.page + 1),
                  child: const Text('Próximos →')),
            ]),
        ],
      ],
    );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard(this.p);
  final CatalogProfessional p;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonHead(
                name: p.name, avatarUrl: p.avatarUrl, big: false, sub: MutedText(p.location ?? 'Sem perfil público')),
            if (p.description.isNotEmpty) ...[
              const SizedBox(height: AppSpace.x2),
              Text(p.description, style: TextStyle(height: 1.5, color: context.colors.text)),
            ],
            if (p.emailUrl != null || p.whatsappUrl != null) ...[
              const SizedBox(height: AppSpace.x2),
              Wrap(spacing: AppSpace.x1, children: [
                // mailto não passa no filtro http(s): vai direto, como o `href` do APP.
                if (p.emailUrl != null) AppButton(label: 'E-mail', onPressed: () => openMailto(p.publicEmail)),
                if (p.whatsappUrl != null) AppButton(label: 'WhatsApp', onPressed: () => openExternal(p.whatsappUrl)),
              ]),
            ],
          ],
        ),
      );
}

Future<void> openMailto(String email) => launchUrl(Uri(scheme: 'mailto', path: email));

/// Título da tela + feedback; usado no topo das quatro telas.
List<Widget> pageHeader(String title, String? error, String? info) =>
    [PageTitle(title), ...feedbackBoxes(error, info)];

/// "Nenhum convite pendente." e afins.
Widget emptyLine(String text) => Padding(padding: const EdgeInsets.only(top: 4), child: MutedText(text));

