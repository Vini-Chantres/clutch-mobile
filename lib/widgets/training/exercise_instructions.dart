import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'exercise_video_player.dart';
import '../../api/api_client.dart';
import '../../api/api_result.dart';
import '../../api/training_api.dart';
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart';
import '../app_icon.dart';
import '../buttons.dart';
import '../confirmation.dart';
import '../form.dart';
import '../surfaces.dart';
import 'training_modal.dart';

/// Abre o `ExerciseInstructions.razor`: modal, e não tela, porque quem abre está no meio
/// de outra coisa (montando o treino ou executando a série) e volta para onde estava.
/// No Razor o modal fica aberto enquanto `Exercise` não é nulo; aqui a chamada espera fechar.
Future<void> showExerciseInstructions(BuildContext context, Exercise exercise) => showTrainingModal<void>(
      context,
      label: exercise.name,
      maxWidth: 640,
      padding: EdgeInsets.zero,
      builder: (_) => ExerciseInstructions(exercise: exercise, onClose: () => Navigator.of(context).pop()),
    );

/// Conteúdo do modal: cabeçalho fixo com o nome, etiquetas, a mídia (animação primeiro),
/// as ferramentas de vídeo do personal e o passo a passo numerado.
class ExerciseInstructions extends StatefulWidget {
  const ExerciseInstructions({super.key, required this.exercise, required this.onClose});

  final Exercise exercise;
  final VoidCallback onClose;

  @override
  State<ExerciseInstructions> createState() => _ExerciseInstructionsState();
}

class _ExerciseInstructionsState extends State<ExerciseInstructions> {
  static const _maxPersonalVideoBytes = 20 * 1024 * 1024;

  late Exercise _current = widget.exercise;
  bool _videoBusy = false, _mediaLoading = false;
  String? _videoError;
  final _youtube = TextEditingController();
  /// O player só nasce no toque: o WebView não pesa na abertura do modal.
  bool _playing = false;

  TrainingApi? _api;
  bool _isPersonal = false;

  bool get _hasResolvableMedia => _current.hasVideo || _current.hasOfficialVideo;

  @override
  void initState() {
    super.initState();
    // Como o `GetService` do APP: sem API ou sem sessão (testes, prévia) o modal só mostra.
    try {
      _api = TrainingApi(context.read<ApiClient>());
    } on ProviderNotFoundException {
      _api = null;
    }
    try {
      _isPersonal = context.read<AuthState>().currentUser?.role == Roles.personal;
    } on ProviderNotFoundException {
      _isPersonal = false;
    }
    _loadResolvedMedia();
  }

  @override
  void didUpdateWidget(ExerciseInstructions old) {
    super.didUpdateWidget(old);
    if (old.exercise.id != widget.exercise.id) {
      _current = widget.exercise;
      _videoError = null;
      _youtube.clear();
      _playing = false;
      _loadResolvedMedia();
    }
  }

  @override
  void dispose() {
    _youtube.dispose();
    super.dispose();
  }

  /// O catálogo chega sem a URL assinada do vídeo: busca a mídia resolvida ao abrir.
  Future<void> _loadResolvedMedia() async {
    final api = _api;
    if (api == null || !_hasResolvableMedia) return;
    setState(() => _mediaLoading = true);
    final result = await api.getExerciseMedia(_current.id);
    if (!mounted) return;
    setState(() {
      _mediaLoading = false;
      if (result.isSuccess) _current = result.value!;
    });
  }

  Future<void> _run(Future<ApiResult<Exercise>> Function() action) async {
    setState(() {
      _videoBusy = true;
      _videoError = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _videoBusy = false;
      if (result.isSuccess) {
        _current = result.value!;
      } else {
        _videoError = result.error;
      }
    });
  }

  Future<void> _uploadPersonalVideo() async {
    final api = _api;
    if (api == null) return;
    final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final size = await file.length();
    if (size <= 0 || size > _maxPersonalVideoBytes || !file.name.toLowerCase().endsWith('.mp4')) {
      setState(() => _videoError = 'Escolha um vídeo MP4 de até 20 MB e 10 segundos.');
      return;
    }
    final Uint8List bytes = await file.readAsBytes();
    await _run(() => api.uploadPersonalExerciseVideo(_current.id, MediaUpload(bytes, file.name, 'video/mp4')));
  }

  Future<void> _deletePersonalVideo() async {
    final api = _api;
    if (api == null) return;
    final ok = await askConfirmation(context,
        title: 'Remover vídeo personalizado', message: 'Confirma a remoção? O vídeo padrão voltará a ser exibido.');
    if (!ok) return;
    await _run(() => api.deletePersonalExerciseVideo(_current.id));
  }

  Future<void> _setYoutubeVideo() async {
    final api = _api;
    final url = _youtube.text.trim();
    if (api == null || url.isEmpty) return;
    await _run(() => api.setPersonalExerciseYoutubeVideo(_current.id, url));
    if (_videoError == null) _youtube.clear();
  }

  List<String> get _tags {
    final seen = <String>{};
    return [
      for (final t in [
        _current.bodyPart,
        _current.equipment,
        _current.apparatus,
        _current.target,
        ...?_current.secondaryMuscles,
      ])
        if (t != null && t.trim().isNotEmpty && seen.add(t)) t,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = _current;
    final steps = e.instructionSteps ?? const <String>[];
    return ConstrainedBox(
      // `.modal-wide`: no máximo 85% da altura; o conteúdo rola e o cabeçalho fica preso.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: c.surface,
            padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x1, AppSpace.x1, AppSpace.x1),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(e.name, style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800)),
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar',
                  onPressed: widget.onClose,
                  icon: AppIcon('xmark', size: 24, color: c.text),
                  constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in _tags)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
                          decoration: BoxDecoration(color: c.surface2, border: Border.all(color: c.border)),
                          child: Text(tag, style: TextStyle(color: c.textMuted, fontSize: 11.5)),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.x2),
                  _media(context),
                  if (_isPersonal) ...[_personalTools(context), const SizedBox(height: AppSpace.x2)],
                  if (steps.isNotEmpty)
                    // Lista numerada: a ordem é a instrução.
                    for (var i = 0; i < steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.x1),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 24, child: Text('${i + 1}.', style: mono(context, color: c.text))),
                            Expanded(child: Text(steps[i], style: TextStyle(color: c.text, height: 1.5))),
                          ],
                        ),
                      )
                  else if ((e.description ?? '').trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.x2),
                      child: Text(e.description!, style: TextStyle(color: c.text, height: 1.5)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A animação é o que ensina o movimento: vem antes do texto. Vídeo (YouTube ou MP4)
  /// toca dentro do app: a capa com o play vira o player ao tocar (18/12/2026 — antes
  /// abria fora, no youtube.com, o que não pode acontecer).
  Widget _media(BuildContext context) {
    final c = context.colors;
    final e = _current;
    Widget frame(Widget child, {double? aspect}) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Container(
              margin: const EdgeInsets.only(bottom: AppSpace.x2),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: aspect == null ? child : AspectRatio(aspectRatio: aspect, child: child),
            ),
          ),
        );
    Widget empty(String label) => Semantics(
          label: label,
          image: true,
          child: SizedBox(height: 192, child: Center(child: AppIcon('activity', size: 32, color: c.textMuted))),
        );
    Widget image(String url, String label) => Semantics(
          image: true,
          label: label,
          child: Image.network(url, fit: BoxFit.contain, width: double.infinity, errorBuilder: (_, _, _) => empty(label)),
        );
    Widget video({String? youtubeId, String? mp4Url}) => _playing
        ? ExerciseVideoPlayer(key: ValueKey(youtubeId ?? mp4Url), youtubeId: youtubeId, mp4Url: mp4Url)
        : Semantics(
          button: true,
          label: 'Vídeo de ${e.name}',
          child: GestureDetector(
            onTap: () => setState(() => _playing = true),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: e.capa == null ? const SizedBox() : image(e.capa!, e.name)),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, border: Border.all(color: c.border)),
                  child: Center(child: AssetIcon('play', size: 24, color: c.text)),
                ),
              ],
            ),
          ),
        );

    final youtubeId = e.youtubeEmbedUrl == null ? null : e.youtubeVideoId;
    if (youtubeId != null) return frame(video(youtubeId: youtubeId), aspect: 16 / 9);
    if (e.safeVideoUrl != null) return frame(video(mp4Url: e.safeVideoUrl), aspect: 16 / 9);
    if (_mediaLoading && _hasResolvableMedia) return frame(empty('Carregando vídeo de ${e.name}'));
    if (e.animacao != null) return frame(image(e.animacao!, 'Animação de ${e.name}'));
    if (e.capa != null) return frame(image(e.capa!, e.name));
    return frame(empty('Imagem padrão de ${e.name}'));
  }

  Widget _personalTools(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x1,
      children: [
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            ChipButton(
              onPressed: _videoBusy ? null : _uploadPersonalVideo,
              child: Text(_videoBusy
                  ? 'Enviando...'
                  : _current.usesPersonalVideo
                      ? 'Substituir meu vídeo'
                      : 'Enviar meu vídeo'),
            ),
            if (_current.usesPersonalVideo)
              ChipButton(onPressed: _videoBusy ? null : _deletePersonalVideo, child: const Text('Remover meu vídeo')),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                controller: _youtube,
                hint: 'Link do YouTube',
                keyboardType: TextInputType.url,
                enabled: !_videoBusy,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: AppSpace.x1),
            ChipButton(
              onPressed: _videoBusy || _youtube.text.trim().isEmpty ? null : _setYoutubeVideo,
              child: const Text('Usar link'),
            ),
          ],
        ),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'MP4 de até '),
            TextSpan(text: '10', style: mono(context, color: c.textMuted)),
            TextSpan(text: 's', style: mono(context, size: 5.6, color: c.textMuted)),
            const TextSpan(text: ' e '),
            TextSpan(text: '20', style: mono(context, color: c.textMuted)),
            TextSpan(text: 'MB', style: mono(context, size: 5.6, color: c.textMuted)),
            const TextSpan(text: ', ou link do YouTube.'),
          ]),
          style: TextStyle(color: c.textMuted, fontSize: 14),
        ),
        if (_videoError != null) AlertBox(_videoError!),
      ],
    );
  }
}
