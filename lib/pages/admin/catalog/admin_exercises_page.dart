import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/training_api.dart';
import '../../../app/file_save.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../training/training_models.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/training/exercise_instructions.dart';
import '../../../widgets/training/training_modal.dart';
import '../../home/home_widgets.dart' show unitSpan;
import '../../links/link_widgets.dart' show MutedText, SectionTitle;
import '../../plan_builder/builder_parts.dart' show ExerciseThumb;
import '../../system_pages.dart';
import 'catalog_picker.dart';
import '../../../training/text_key.dart';

/// `Exercises.razor` (`/admin/exercises`): catálogo de exercícios do admin. Filtro e paginação
/// sobre a lista já carregada (o catálogo cabe numa resposta), formulário com imagem e vídeo, e a
/// importação da base por arquivo (o servidor lê; a tela só confere formato e tamanho).
class AdminExercisesPage extends StatefulWidget {
  const AdminExercisesPage({super.key, this.pick = pickCatalogFile, this.save = saveBytes});

  final CatalogPicker pick;
  final Future<void> Function(Uint8List bytes, String name, String mime) save;

  @override
  State<AdminExercisesPage> createState() => _AdminExercisesPageState();
}

/// "Todos" é um tamanho de página como outro qualquer, só que enorme.
const _todos = 1 << 31;
const _tamanhos = [25, 50, 100, 200, _todos];

/// Teto do arquivo, igual ao `RequestSizeLimit` da API; recusar aqui evita subir 40 MB para ouvir "não".
const _maxImportBytes = 20 * 1024 * 1024;
const _limiteEmMb = _maxImportBytes ~/ 1024 ~/ 1024;

/// Espelha o `ExerciseService.ImportLimit` da API.
const _limiteDeExercicios = 2000;
const _maxImageBytes = 10 * 1024 * 1024;
const _maxVideoBytes = 100 * 1024 * 1024;
const _aceitos = ['.json', '.txt', '.csv', '.xlsx'];
const _formatos = [
  ('json', 'JSON (.json)'),
  ('txt', 'Texto com JSON (.txt)'),
  ('csv', 'CSV (.csv)'),
  ('xlsx', 'Excel (.xlsx)'),
];

const _exemploJson = '''[
  { "name": "Agachamento livre", "muscleGroup": "Pernas", "trackingType": "weightreps" },
  { "name": "Prancha", "muscleGroup": "Core", "trackingType": "duration" },
  { "name": "Barra fixa", "muscleGroup": "Costas", "trackingType": "repsonly",
    "videoUrl": "https://exemplo.com/barra", "description": "Pegada pronada." }
]''';

(String, String) _modeloDoFormato(String formato) => switch (formato) {
  'csv' => ('modelo-exercicios.csv', 'text/csv'),
  'xlsx' => ('modelo-exercicios.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  'txt' => ('modelo-exercicios.txt', 'application/json'),
  _ => ('modelo-exercicios.json', 'application/json'),
};

String _fileSize(int bytes) =>
    bytes >= 1024 * 1024 ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB' : '${(bytes / 1024).toStringAsFixed(1)} KB';

String _mimeOf(String name) => switch (fileExtension(name)) {
  '.png' => 'image/png',
  '.webp' => 'image/webp',
  '.mp4' => 'video/mp4',
  _ => 'image/jpeg',
};

class _ExerciseForm {
  _ExerciseForm({
    this.id,
    String name = '',
    String? muscleGroup,
    String? bodyPart,
    String? equipment,
    String? description,
    this.existingVideoUrl,
    this.hasImage = false,
    String? trackingType,
  }) : name = TextEditingController(text: name),
       muscleGroup = TextEditingController(text: muscleGroup ?? ''),
       bodyPart = TextEditingController(text: bodyPart ?? ''),
       equipment = TextEditingController(text: equipment ?? ''),
       description = TextEditingController(text: description ?? ''),
       trackingType = trackingType ?? ExerciseTracking.weightReps;

  String? id;
  final TextEditingController name, muscleGroup, bodyPart, equipment, description;
  final bodyPartFocus = FocusNode(), equipmentFocus = FocusNode();
  String? existingVideoUrl;
  bool hasImage;
  PickedFile? imageFile, videoFile;
  String trackingType;

  /// Erros só aparecem depois da primeira tentativa de salvar.
  bool submitted = false;

  String? get nameError => name.text.trim().isEmpty ? 'Informe o nome.' : null;
  String? get bodyPartError => bodyPart.text.trim().isEmpty ? 'Informe a parte do corpo.' : null;
  String? get equipmentError => equipment.text.trim().isEmpty ? 'Informe o equipamento.' : null;
  bool get valid => nameError == null && bodyPartError == null && equipmentError == null;

  void dispose() {
    name.dispose();
    muscleGroup.dispose();
    bodyPart.dispose();
    equipment.dispose();
    bodyPartFocus.dispose();
    equipmentFocus.dispose();
    description.dispose();
  }
}

String? _blankToNull(String v) => v.trim().isEmpty ? null : v.trim();

class _AdminExercisesPageState extends State<AdminExercisesPage> {
  late final _api = TrainingApi(context.read<ApiClient>());
  final _busca = TextEditingController();

  List<Exercise>? _exercises;
  _ExerciseForm? _form;
  bool _saving = false;
  String? _error;
  ExerciseImportResult? _import;

  String _filtroRegiao = '', _filtroEquipamento = '', _filtroAparelho = '', _filtroVideo = '';
  int _tamanhoPagina = 50;
  int _pagina = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _busca.dispose();
    _form?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.listExercises();
    if (!mounted) return;
    setState(() {
      _error = null;
      if (result.isSuccess) {
        _exercises = result.value;
      } else {
        _error = result.error;
      }
    });
  }

  // As opções saem do que EXISTE no catálogo: base importada traz o vocabulário dela.
  List<String> _distinct(String? Function(Exercise) pick) =>
      ({for (final e in _exercises ?? const <Exercise>[]) ?pick(e)}..removeWhere((x) => x.trim().isEmpty)).toList()
        ..sort();

  List<Exercise> get _filtrados {
    final all = _exercises;
    if (all == null) return const [];
    final termos = Exercise.normalizarBusca(_busca.text.trim()).split(' ').where((t) => t.isNotEmpty).toList();
    return all
        .where(
          (e) =>
              (_filtroRegiao.isEmpty || e.bodyPart == _filtroRegiao) &&
              (_filtroEquipamento.isEmpty || e.equipment == _filtroEquipamento) &&
              (_filtroAparelho.isEmpty || e.apparatus == _filtroAparelho) &&
              (_filtroVideo.isEmpty || e.hasOfficialVideo) &&
              // Todos os termos, em qualquer ordem: "halter peito" acha o mesmo que "peito halter".
              // E perdoa erro de digitação ("agachamnto"), como no seletor do treino.
              (termos.isEmpty || TextKey.fuzzyRank(e.textoDeBusca, _busca.text) != null),
        )
        .toList();
  }

  int _totalDePaginas(int count) => count == 0 ? 1 : (count / _tamanhoPagina).ceil();

  /// Todo filtro volta para a primeira página: filtrar na página 7 mostraria o fim de uma lista que encolheu.
  void _filtrar(VoidCallback change) => setState(() {
    change();
    _pagina = 1;
  });

  void _startCreate() => setState(() {
    _form?.dispose();
    _form = _ExerciseForm();
  });

  void _startEdit(Exercise e) => setState(() {
    _form?.dispose();
    _form = _ExerciseForm(
      id: e.id,
      name: e.name,
      muscleGroup: e.muscleGroup,
      bodyPart: e.bodyPart,
      equipment: e.equipment,
      description: e.description,
      existingVideoUrl: e.defaultVideoUrl ?? e.videoUrl,
      hasImage: e.capa != null,
      trackingType: e.trackingType,
    );
  });

  void _closeForm() => setState(() {
    _form?.dispose();
    _form = null;
  });

  Future<void> _save() async {
    final form = _form!;
    if (!form.valid) {
      setState(() => form.submitted = true);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final input = ExerciseInput(
      form.name.text.trim(),
      _blankToNull(form.muscleGroup.text),
      _blankToNull(form.description.text),
      form.existingVideoUrl,
      form.trackingType,
      bodyPart: form.bodyPart.text.trim(),
      equipment: form.equipment.text.trim(),
    );
    final result = form.id == null ? await _api.createExercise(input) : await _api.updateExercise(form.id!, input);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _saving = false;
        _error = result.error;
      });
      return;
    }

    final saved = result.value!;
    form
      ..id = saved.id
      ..existingVideoUrl = saved.videoUrl
      ..hasImage = saved.capa != null;
    if (form.imageFile != null || form.videoFile != null) {
      final image = form.imageFile, video = form.videoFile;
      final media = await _api.uploadExerciseMedia(
        saved.id,
        image: image == null ? null : MediaUpload(await image.read(), image.name, _mimeOf(image.name)),
        video: video == null ? null : MediaUpload(await video.read(), video.name, 'video/mp4'),
      );
      if (!mounted) return;
      if (!media.isSuccess) {
        setState(() {
          _saving = false;
          _error = 'O exercício foi salvo, mas os arquivos não: ${media.error}';
        });
        return;
      }
    }

    setState(() => _saving = false);
    _closeForm();
    await _load();
  }

  Future<void> _pickImage() async {
    final file = await widget.pick(FileType.image);
    if (file == null || !mounted) return;
    if (file.size <= 0 || file.size > _maxImageBytes) {
      setState(() => _error = 'A imagem deve ter até 10 MB.');
      return;
    }
    setState(() {
      _form!.imageFile = file;
      _error = null;
    });
  }

  Future<void> _pickVideo() async {
    final file = await widget.pick(FileType.video);
    if (file == null || !mounted) return;
    setState(() {
      if (file.size <= 0 || file.size > _maxVideoBytes) {
        _error = 'O vídeo deve ter até 100 MB.';
      } else if (fileExtension(file.name) != '.mp4') {
        _error = 'Escolha um arquivo MP4.';
      } else {
        _form!.videoFile = file;
        _error = null;
      }
    });
  }

  Future<void> _delete(Exercise e) async {
    if (!await askConfirmation(
      context,
      title: 'Excluir exercício',
      message: 'Confirma a exclusão de ${e.name}? Esta ação não pode ser desfeita.',
    )) {
      return;
    }
    setState(() => _error = null);
    final result = await _api.deleteExercise(e.id);
    if (!mounted) return;
    if (result.isSuccess) {
      await _load();
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _openImport() async {
    setState(() {
      _error = null;
      _import = null;
    });
    final result = await showTrainingModal<ExerciseImportResult>(
      context,
      label: 'Importar base',
      maxWidth: 640,
      builder: (_) => _ImportDialog(api: _api, pick: widget.pick, save: widget.save),
    );
    if (result == null || !mounted) return;
    setState(() => _import = result);
    // Recarrega para a lista mostrar o que entrou.
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _exercises;
    final filtrados = _filtrados;
    final total = _totalDePaginas(filtrados.length);
    // A página sempre dentro do fim da lista: filtrar ou excluir o último item não deixa a lista vazia.
    final pagina = _pagina.clamp(1, total);
    final primeiro = (pagina - 1) * _tamanhoPagina;
    final daPagina = filtrados.skip(primeiro).take(_tamanhoPagina).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x4),
      children: [
        const PageTitle('Catálogo de exercícios'),
        const SizedBox(height: AppSpace.x2),
        // Regra 2: nenhum botão aqui compete com o item ativo do menu, nem o de salvar.
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            AppButton(label: 'Novo exercício', onPressed: _startCreate),
            AppButton(label: 'Importar base', onPressed: _openImport),
          ],
        ),
        const SizedBox(height: AppSpace.x2),
        _filters(),
        const SizedBox(height: AppSpace.x2),
        if (_import != null) ...[_importSummary(_import!), const SizedBox(height: AppSpace.x2)],
        if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
        if (_form != null) ...[_formCard(_form!), const SizedBox(height: AppSpace.x2)],
        if (all == null)
          const Skeleton.cards(count: 4)
        else if (all.isEmpty)
          const EmptyState(
            iconName: 'activity',
            title: 'Nenhum exercício',
            description: 'Nenhum exercício cadastrado ainda.',
          )
        else if (filtrados.isEmpty)
          // Filtro que não acha nada não é catálogo vazio: não mandar o admin importar de novo.
          const EmptyState(
            iconName: 'search',
            title: 'Nada encontrado',
            description: 'Nenhum exercício casa com esse filtro.',
          )
        else ...[
          // A faixa E o total: "50 de 408" sozinho não diz ONDE no catálogo a pessoa está.
          Text.rich(
            key: const ValueKey('roster-count'),
            TextSpan(
              style: mono(context, size: 14, color: context.colors.textMuted),
              children: [
                TextSpan(text: '${primeiro + 1}–${primeiro + daPagina.length}'),
                unitSpan(context, ' de ${filtrados.length}', 14),
                if (filtrados.length != all.length) unitSpan(context, ' (${all.length} no total)', 14),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.x1),
          for (final e in daPagina) ...[_row(e), const SizedBox(height: AppSpace.x1)],
          const SizedBox(height: AppSpace.x1),
          _pager(pagina, total),
        ],
      ],
    );
  }

  Widget _filters() {
    Widget select(String label, String value, List<(String, String)> options, ValueChanged<String> onChanged) =>
        AppSelect<String>(label: label, value: value, options: options, onChanged: (v) => _filtrar(() => onChanged(v)));
    final half = (MediaQuery.sizeOf(context).width - AppSpace.x2 * 2 - AppSpace.x1) / 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          key: const ValueKey('busca'),
          label: 'Buscar',
          hint: 'Nome, grupo, equipamento...',
          controller: _busca,
          onChanged: (_) => _filtrar(() {}),
        ),
        const SizedBox(height: AppSpace.x1),
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            for (final w in [
              select('Região', _filtroRegiao, [
                ('', 'Todas'),
                for (final r in _distinct((e) => e.bodyPart)) (r, r),
              ], (v) => _filtroRegiao = v),
              select('Aparelho', _filtroAparelho, [
                ('', 'Todos'),
                for (final a in _distinct((e) => e.apparatus)) (a, a),
              ], (v) => _filtroAparelho = v),
              select('Vídeo', _filtroVideo, const [
                ('', 'Todos'),
                ('oficial', 'Somente oficial'),
              ], (v) => _filtroVideo = v),
              select('Equipamento', _filtroEquipamento, [
                ('', 'Todos'),
                for (final q in _distinct((e) => e.equipment)) (q, q),
              ], (v) => _filtroEquipamento = v),
            ])
              SizedBox(width: half, child: w),
          ],
        ),
      ],
    );
  }

  Widget _importSummary(ExerciseImportResult r) {
    final c = context.colors;
    TextSpan n(int v) => TextSpan(text: '$v', style: monoInherit);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Importação'),
          const SizedBox(height: AppSpace.x1),
          Text.rich(
            TextSpan(
              style: TextStyle(color: c.text),
              children: [
                n(r.created),
                const TextSpan(text: ' criado(s), '),
                n(r.updated),
                const TextSpan(text: ' atualizado(s), '),
                n(r.skipped),
                const TextSpan(text: ' fora.'),
              ],
            ),
          ),
          // Cada linha que ficou de fora, com o índice do arquivo: sem ele, "já existe" não diz onde olhar.
          for (final issue in r.issues) ...[
            const SizedBox(height: AppSpace.x1),
            Container(
              key: ValueKey('issue-${issue.index}'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: c.border),
              ),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(color: c.text),
                  children: [
                    TextSpan(
                      text: 'Linha ${issue.index}',
                      style: mono(context, size: 14, color: c.textMuted),
                    ),
                    if (issue.name != null)
                      TextSpan(
                        text: ' · ${issue.name}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    TextSpan(text: '\n${issue.reason}'),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpace.x1),
          Align(
            alignment: Alignment.centerLeft,
            child: ChipButton(onPressed: () => setState(() => _import = null), child: const Text('Fechar')),
          ),
        ],
      ),
    );
  }

  /// Texto livre com sugestão do que o catálogo já usa: repetir a grafia existente é o que faz o
  /// exercício cair no filtro certo.
  Widget _suggestField(
    String label,
    TextEditingController controller,
    FocusNode focus,
    List<String> options,
    String? error,
  ) => LayoutBuilder(
    builder: (context, box) => RawAutocomplete<String>(
      key: ObjectKey(controller),
      textEditingController: controller,
      focusNode: focus,
      optionsBuilder: (value) {
        final typed = TextKey.fold(value.text.trim());
        return options.where((o) => TextKey.fold(o).contains(typed) && o != value.text);
      },
      fieldViewBuilder: (_, controller, focus, _) => AppTextField(
        label: label,
        controller: controller,
        focusNode: focus,
        enabled: !_saving,
        maxLength: 60,
        error: error,
      ),
      optionsViewBuilder: (context, onSelected, found) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          color: context.colors.surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: context.colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth, maxHeight: 240),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in found)
                  ListTile(
                    title: Text(o, style: TextStyle(color: context.colors.text)),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _formCard(_ExerciseForm form) {
    final hint = ExerciseTracking.all.where((t) => t.value == form.trackingType).firstOrNull?.hint ?? '';
    Widget fileHint(PickedFile? file, bool has, String hasText, String limit) => file != null
        ? Text.rich(
            TextSpan(
              style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              children: [
                TextSpan(text: '${file.name} · '),
                TextSpan(text: _fileSize(file.size), style: monoInherit),
              ],
            ),
          )
        : Text(has ? hasText : limit, style: TextStyle(color: context.colors.textMuted, fontSize: 13));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(form.id == null ? 'Novo exercício' : 'Editar exercício'),
          const SizedBox(height: AppSpace.x2),
          AppTextField(
            label: 'Nome',
            controller: form.name,
            enabled: !_saving,
            error: form.submitted ? form.nameError : null,
          ),
          const SizedBox(height: AppSpace.x2),
          AppTextField(label: 'Grupo muscular', controller: form.muscleGroup, enabled: !_saving),
          const SizedBox(height: AppSpace.x2),
          _suggestField(
            'Parte do corpo',
            form.bodyPart,
            form.bodyPartFocus,
            _distinct((e) => e.bodyPart),
            form.submitted ? form.bodyPartError : null,
          ),
          const SizedBox(height: AppSpace.x2),
          _suggestField(
            'Equipamento',
            form.equipment,
            form.equipmentFocus,
            _distinct((e) => e.equipment),
            form.submitted ? form.equipmentError : null,
          ),
          const SizedBox(height: AppSpace.x2),
          AppSelect<String>(
            label: 'O que mede',
            value: form.trackingType,
            options: [for (final t in ExerciseTracking.all) (t.value, t.label)],
            onChanged: _saving ? null : (v) => setState(() => form.trackingType = v),
          ),
          const SizedBox(height: 4),
          MutedText(hint, size: 13),
          const SizedBox(height: AppSpace.x2),
          const FieldLabel('Imagem'),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Escolher imagem', onPressed: _saving ? null : _pickImage),
          ),
          const SizedBox(height: 4),
          fileHint(
            form.imageFile,
            form.hasImage,
            'Imagem cadastrada. Escolha outra para substituir.',
            'JPEG, PNG ou WebP · até 10 MB',
          ),
          const SizedBox(height: AppSpace.x2),
          const FieldLabel('Vídeo'),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Escolher vídeo', onPressed: _saving ? null : _pickVideo),
          ),
          const SizedBox(height: 4),
          fileHint(
            form.videoFile,
            (form.existingVideoUrl ?? '').trim().isNotEmpty,
            'Vídeo cadastrado. Escolha outro para substituir.',
            'MP4 · até 100 MB',
          ),
          const SizedBox(height: AppSpace.x2),
          AppTextField(label: 'Descrição', controller: form.description, enabled: !_saving, maxLines: 5, minLines: 3),
          const SizedBox(height: AppSpace.x2),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              AppButton(label: 'Salvar', onPressed: _saving ? null : _save),
              AppButton(label: 'Cancelar', onPressed: _saving ? null : _closeForm),
            ],
          ),
        ],
      ),
    );
  }

  /// A linha da tabela vira cartão no celular: capa, nome, grupo · equipamento · o que mede, ações.
  Widget _row(Exercise e) {
    final c = context.colors;
    final meta = [
      e.muscleGroup,
      e.equipment,
      ExerciseTracking.label(e.trackingType),
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
    return AppCard(
      key: ValueKey('exercise-${e.id}'),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExerciseThumb(exercise: e, name: e.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                ),
                if (meta.isNotEmpty) Text(meta, style: TextStyle(fontSize: 13, color: c.textMuted)),
                Wrap(
                  spacing: AppSpace.x1,
                  children: [
                    if (e.temInstrucoes)
                      ChipButton(
                        onPressed: () => showExerciseInstructions(context, e),
                        child: const Text('Instruções'),
                      ),
                    ChipButton(onPressed: () => _startEdit(e), child: const Text('Editar')),
                    ChipButton(onPressed: () => _delete(e), child: const Text('Excluir')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pager(int pagina, int total) => Wrap(
    spacing: AppSpace.x2,
    runSpacing: AppSpace.x1,
    crossAxisAlignment: WrapCrossAlignment.end,
    children: [
      SizedBox(
        width: 160,
        child: AppSelect<int>(
          key: const ValueKey('page-size'),
          label: 'Por página',
          value: _tamanhoPagina,
          options: [for (final t in _tamanhos) (t, t == _todos ? 'Todos' : '$t')],
          // Trocar o tamanho muda o que é "página 3": voltar ao começo é a única posição que continua igual.
          onChanged: (v) => setState(() {
            _tamanhoPagina = v;
            _pagina = 1;
          }),
        ),
      ),
      // Some com uma página só: paginador que nunca sai do lugar é ruído.
      if (total > 1)
        Row(
          key: const ValueKey('paginacao-navegacao'),
          mainAxisSize: MainAxisSize.min,
          children: [
            ChipButton(
              onPressed: pagina == 1 ? null : () => setState(() => _pagina = pagina - 1),
              child: const Text('Anterior'),
            ),
            const SizedBox(width: AppSpace.x1),
            Text.rich(
              key: const ValueKey('paginacao-posicao'),
              TextSpan(
                style: mono(context, size: 14),
                children: [
                  TextSpan(text: '$pagina'),
                  unitSpan(context, ' de $total', 14),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.x1),
            ChipButton(
              onPressed: pagina == total ? null : () => setState(() => _pagina = pagina + 1),
              child: const Text('Próxima'),
            ),
          ],
        ),
    ],
  );
}

/// O modal "Importar base": escolher formato, baixar o modelo e enviar o arquivo são um gesto só.
/// Fecha devolvendo o resultado quando a importação dá certo; o erro fica DENTRO do modal.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog({required this.api, required this.pick, required this.save});

  final TrainingApi api;
  final CatalogPicker pick;
  final Future<void> Function(Uint8List bytes, String name, String mime) save;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  String _formato = 'json';
  bool _replace = false, _importing = false, _baixando = false, _help = false;
  String? _error;

  Future<void> _choose() async {
    setState(() => _error = null);
    final file = await widget.pick(FileType.any);
    if (file == null || !mounted) return;
    if (file.size > _maxImportBytes) {
      // O teto E o tamanho do arquivo: "muito grande" sozinho não permite decidir o que cortar.
      setState(() => _error = 'O arquivo tem ${file.size ~/ 1024 ~/ 1024} MB; o limite é $_limiteEmMb MB.');
      return;
    }
    final ext = fileExtension(file.name);
    if (!_aceitos.contains(ext)) {
      setState(() => _error = 'Formato não aceito ($ext). Use ${_aceitos.join(', ')}.');
      return;
    }
    setState(() => _importing = true);
    // O arquivo sobe INTEIRO: quem lê é o servidor, inclusive a planilha.
    final result = await widget.api.importExerciseFile(
      MediaUpload(await file.read(), file.name, 'application/octet-stream'),
      substituir: _replace,
    );
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _importing = false;
        _error = result.error;
      });
      return;
    }
    Navigator.of(context).pop(result.value);
  }

  Future<void> _baixarModelo() async {
    setState(() {
      _error = null;
      _baixando = true;
    });
    final result = await widget.api.downloadImportTemplate(_formato);
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _baixando = false;
        _error = result.error;
      });
      return;
    }
    final (nome, tipo) = _modeloDoFormato(_formato);
    try {
      await widget.save(result.value!, nome, tipo);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível salvar o arquivo neste aparelho.');
    }
    if (mounted) setState(() => _baixando = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, fontSize: 14);
    return PopScope(
      canPop: !_importing,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionTitle('Importar base'),
            const SizedBox(height: AppSpace.x1),
            Text.rich(
              TextSpan(
                style: muted,
                children: [
                  const TextSpan(text: 'O arquivo pode ser JSON (ou TXT com JSON dentro), CSV ou Excel. Importe '),
                  const TextSpan(text: 'exercises.json', style: monoInherit),
                  const TextSpan(text: ' antes de '),
                  const TextSpan(text: 'exercises.pt-BR.json', style: monoInherit),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.x1),
            // Os dois limites ANTES do envio: descobrir o teto depois de escolher o arquivo é descobrir tarde.
            Text.rich(
              TextSpan(
                style: muted,
                children: [
                  const TextSpan(text: 'Até '),
                  const TextSpan(text: '$_limiteDeExercicios', style: monoInherit),
                  const TextSpan(text: ' exercícios por arquivo e '),
                  const TextSpan(text: '$_limiteEmMb', style: monoInherit),
                  unitSpan(context, 'MB', 14),
                  const TextSpan(text: ' de tamanho.'),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.x2),
            AppSelect<String>(
              key: const ValueKey('formato'),
              label: 'Formato',
              value: _formato,
              options: _formatos,
              onChanged: _importing ? null : (v) => setState(() => _formato = v),
            ),
            const SizedBox(height: AppSpace.x1),
            Semantics(
              checked: _replace,
              enabled: !_importing,
              label: 'Substituir todo o catálogo atual',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _importing ? null : () => setState(() => _replace = !_replace),
                child: Row(
                  children: [
                    SizedBox(
                      width: kMinTouch,
                      height: kMinTouch,
                      child: Checkbox(
                        value: _replace,
                        onChanged: _importing ? null : (v) => setState(() => _replace = v ?? false),
                        activeColor: c.accent,
                      ),
                    ),
                    Expanded(
                      child: Text('Substituir todo o catálogo atual', style: TextStyle(color: c.text, fontSize: 14)),
                    ),
                  ],
                ),
              ),
            ),
            if (_replace)
              Text.rich(
                TextSpan(
                  style: muted,
                  children: const [
                    TextSpan(text: 'Use somente com '),
                    TextSpan(text: 'exercises.json', style: monoInherit),
                    TextSpan(text: '. A operação é cancelada se algum exercício atual estiver ligado a um treino.'),
                  ],
                ),
              ),
            const SizedBox(height: AppSpace.x2),
            // Todas as ações no mesmo tamanho: o modal decide uma coisa só.
            Wrap(
              key: const ValueKey('modal-acoes'),
              spacing: AppSpace.x1,
              runSpacing: AppSpace.x1,
              children: [
                AppButton(
                  label: _importing ? 'Importando...' : 'Escolher arquivo',
                  onPressed: _importing ? null : _choose,
                ),
                AppButton(
                  label: _baixando ? 'Baixando...' : 'Baixar modelo',
                  onPressed: _importing || _baixando ? null : _baixarModelo,
                ),
                AppButton(label: 'Fechar', onPressed: _importing ? null : () => Navigator.of(context).pop()),
              ],
            ),
            if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
            const SizedBox(height: AppSpace.x2),
            Semantics(
              button: true,
              expanded: _help,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _help = !_help),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  child: Row(
                    children: [
                      Icon(_help ? Icons.expand_less : Icons.expand_more, color: c.textMuted, size: 20),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'O que vai em cada coluna',
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_help) ...[
              Text.rich(
                TextSpan(
                  style: muted,
                  children: const [
                    TextSpan(text: 'Só '),
                    TextSpan(
                      text: 'name',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: ' é obrigatório. '),
                    TextSpan(
                      text: 'secondary_muscles',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: ' e '),
                    TextSpan(
                      text: 'instruction_steps',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: ' aceitam vários valores separados por '),
                    TextSpan(text: '|', style: monoInherit),
                    TextSpan(text: '. '),
                    TextSpan(
                      text: 'tracking_type',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: ' aceita '),
                    TextSpan(text: 'weightreps', style: monoInherit),
                    TextSpan(text: ', '),
                    TextSpan(text: 'repsonly', style: monoInherit),
                    TextSpan(text: ', '),
                    TextSpan(text: 'duration', style: monoInherit),
                    TextSpan(text: ', '),
                    TextSpan(text: 'durationweight', style: monoInherit),
                    TextSpan(text: ', '),
                    TextSpan(text: 'durationweightdistance', style: monoInherit),
                    TextSpan(text: ' ou '),
                    TextSpan(text: 'durationspeed', style: monoInherit),
                    TextSpan(
                      text: ' — sem ele, cardio vira tempo, peso do corpo vira repetições e o resto vira carga.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.x1),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.border),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(_exemploJson, style: mono(context, size: 12, color: c.textMuted)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
