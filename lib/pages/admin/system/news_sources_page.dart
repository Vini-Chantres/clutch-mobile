import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/news_api.dart';
import '../../../app/format.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/finance/finance_ui.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../system_pages.dart';

/// `NewsSources.razor` (`/admin/noticias`). A tabela vira um cartão por fonte no celular.
class NewsSourcesPage extends StatefulWidget {
  const NewsSourcesPage({super.key});

  @override
  State<NewsSourcesPage> createState() => _NewsSourcesPageState();
}

/// Valida como o `SourceForm` do APP (`[Required]`, `[MaxLength]`, `[Url]`). Nulo = válido.
({String? name, String? feedUrl}) validateNewsSource(String name, String feedUrl) {
  String? nameError, urlError;
  if (name.trim().isEmpty) {
    nameError = 'Informe o nome da fonte.';
  } else if (name.length > 120) {
    nameError = 'Máximo de 120 caracteres.';
  }
  if (feedUrl.trim().isEmpty) {
    urlError = 'Informe o endereço do feed.';
  } else if (!RegExp(r'^(https?|ftp)://', caseSensitive: false).hasMatch(feedUrl)) {
    // O `[Url]` do .NET só confere o prefixo http://, https:// ou ftp://.
    urlError = 'Endereço inválido.';
  } else if (feedUrl.length > 800) {
    urlError = 'Máximo de 800 caracteres.';
  }
  return (name: nameError, feedUrl: urlError);
}

/// Mensagem da leitura na hora, igual à do APP.
String ingestionMessage(IngestionResult s) {
  var info = s.failed > 0
      ? '${s.imported} nova(s) de ${s.sourcesRead} fonte(s). ${s.failed} com falha — veja a última leitura de cada fonte.'
      : '${s.imported} notícia(s) nova(s) de ${s.sourcesRead} fonte(s).';
  // Sem dizer, a contagem cair sozinha pareceria perda de dado.
  if (s.removed > 0) info += ' ${s.removed} antiga(s) removida(s) por tempo.';
  return info;
}

class _Form {
  _Form({this.id, String name = '', String feedUrl = '', this.active = true})
      : name = TextEditingController(text: name),
        feedUrl = TextEditingController(text: feedUrl);
  final String? id;
  final TextEditingController name, feedUrl;
  bool active;
  String? nameError, urlError;

  void dispose() {
    name.dispose();
    feedUrl.dispose();
  }
}

class _NewsSourcesPageState extends State<NewsSourcesPage> {
  late final _api = NewsApi(context.read<ApiClient>());
  List<NewsSource>? _sources;
  _Form? _form;
  bool _saving = false, _ingesting = false;
  String? _error, _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _form?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.listSources();
    if (!mounted) return;
    setState(() {
      if (result.isSuccess) {
        _sources = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  void _openForm(_Form form) => setState(() {
        _info = null;
        _form?.dispose();
        _form = form;
      });

  void _closeForm() => setState(() {
        _form?.dispose();
        _form = null;
      });

  Future<void> _save() async {
    final f = _form!;
    final v = validateNewsSource(f.name.text, f.feedUrl.text);
    setState(() {
      f.nameError = v.name;
      f.urlError = v.feedUrl;
    });
    if (v.name != null || v.feedUrl != null) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    final result = f.id == null
        ? await _api.createSource(f.name.text, f.feedUrl.text, f.active)
        : await _api.updateSource(f.id!, f.name.text, f.feedUrl.text, f.active);
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isSuccess) {
      _closeForm();
      await _load();
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _delete(NewsSource source) async {
    if (!await askConfirmation(context,
        title: 'Excluir fonte', message: 'Confirma a exclusão da fonte ${source.name}?')) {
      return;
    }
    setState(() => _error = null);
    final result = await _api.deleteSource(source.id);
    if (!mounted) return;
    if (result.isSuccess) {
      await _load();
    } else {
      setState(() => _error = result.error);
    }
  }

  /// Lê os feeds na hora. Sem isto, quem cadastra uma fonte só descobre se o endereço
  /// presta no dia seguinte, quando o job roda.
  Future<void> _ingest() async {
    setState(() {
      _ingesting = true;
      _error = null;
      _info = null;
    });
    final result = await _api.ingest();
    if (!mounted) return;
    setState(() {
      _ingesting = false;
      if (result.isSuccess) {
        _info = ingestionMessage(result.value!);
      } else {
        _error = result.error;
      }
    });
    if (result.isSuccess) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final sources = _sources;
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
      children: [
        const PageTitle('Fontes de notícias'),
        const SizedBox(height: AppSpace.x2),
        Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
          AppButton(label: 'Nova fonte', onPressed: () => _openForm(_Form())),
          AppButton(label: _ingesting ? 'Lendo...' : 'Atualizar agora', onPressed: _ingesting ? null : _ingest),
        ]),
        if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
        if (_info != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_info!, kind: AlertKind.info)],
        if (_form != null) ...[const SizedBox(height: AppSpace.x2), _formCard(_form!)],
        const SizedBox(height: AppSpace.x2),
        if (sources == null)
          const Skeleton.cards(count: 3)
        else if (sources.isEmpty)
          const AppCard(
            outlined: true,
            child: EmptyState(title: 'Nenhuma fonte', description: 'Cadastre o primeiro feed acima.'),
          )
        else
          finColumn([
            for (final s in sources)
              _SourceCard(
                source: s,
                onEdit: () => _openForm(_Form(id: s.id, name: s.name, feedUrl: s.feedUrl, active: s.active)),
                onDelete: () => _delete(s),
              ),
          ], gap: AppSpace.x1),
      ],
    );
  }

  Widget _formCard(_Form f) => FinCard(
        title: f.id == null ? 'Nova fonte' : 'Editar: ${f.name.text}',
        children: [
          AppTextField(label: 'Nome', controller: f.name, enabled: !_saving, error: f.nameError),
          const SizedBox(height: AppSpace.x2),
          AppTextField(
            label: 'Endereço do feed (RSS ou Atom)',
            controller: f.feedUrl,
            hint: 'https://exemplo.com/feed',
            keyboardType: TextInputType.url,
            enabled: !_saving,
            error: f.urlError,
            monoText: true,
          ),
          const SizedBox(height: AppSpace.x1),
          FinSwitchRow(
            title: 'Ativa',
            value: f.active,
            onChanged: _saving ? null : (v) => setState(() => f.active = v),
          ),
          const SizedBox(height: AppSpace.x1),
          // Desativar não apaga: é o jeito de tirar do ar sem perder o acervo.
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 12.5, color: context.colors.textMuted, height: 1.4),
              children: [
                const TextSpan(
                    text: 'Fonte inativa para de ser lida e as notícias dela somem das telas, sem serem apagadas. '
                        'O endereço precisa ser o do '),
                const TextSpan(text: 'feed', style: TextStyle(fontWeight: FontWeight.w700)),
                const TextSpan(text: ', não o da página do site. Notícias com mais de '),
                TextSpan(text: '90', style: mono(context, size: 12.5)),
                const TextSpan(text: ' dias são removidas a cada leitura.'),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x2),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            AppButton(label: _saving ? 'Salvando...' : 'Salvar', onPressed: _saving ? null : _save),
            ChipButton(onPressed: _saving ? null : _closeForm, child: const Text('Cancelar')),
          ]),
        ],
      );
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.source, required this.onEdit, required this.onDelete});
  final NewsSource source;
  final VoidCallback onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final when = source.lastFetchedAt;
    return AppCard(
      outlined: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(source.name, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
            ),
            FinPill(source.active ? 'Ativa' : 'Inativa', outlined: !source.active),
          ]),
          const SizedBox(height: 4),
          Text(source.feedUrl,
              style: mono(context, size: 12, color: c.textMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: AppSpace.x1),
          Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: c.textMuted), children: [
            TextSpan(text: '${source.articleCount}', style: mono(context, size: 13, color: c.text)),
            TextSpan(text: source.articleCount == 1 ? ' notícia · última leitura ' : ' notícias · última leitura '),
            TextSpan(text: when == null ? '—' : '${fmtShortDate(when)} ${fmtTime(when)}', style: mono(context, size: 13)),
          ])),
          // Feed quebra em silêncio: sem mostrar o motivo aqui, a única pista seria
          // "parou de chegar notícia", e ninguém liga uma coisa à outra.
          if (source.lastError != null) ...[
            const SizedBox(height: 4),
            Text(source.lastError!, style: TextStyle(fontSize: 12.5, color: c.dangerText)),
          ],
          const SizedBox(height: AppSpace.x1),
          Wrap(spacing: AppSpace.x1, children: [
            ChipButton(onPressed: onEdit, child: const Text('Editar')),
            ChipButton(onPressed: onDelete, child: const Text('Excluir')),
          ]),
        ],
      ),
    );
  }
}
