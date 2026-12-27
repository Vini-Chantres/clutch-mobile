import 'dart:async';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../layout/main_shell.dart' show goBackTo;
import '../../../api/api_client.dart';
import '../../../api/assessment_api.dart';
import '../../../api/training_api.dart';
import '../../../app/file_save.dart';
import '../../../app/format.dart';
import '../../../assessment/assessment_models.dart';
import '../../../assessment/presencial_catalog.dart';
import '../../../assessment/presencial_session.dart';
import '../../../auth/auth_state.dart';
import '../../../theme/motion.dart';
import '../../../theme/tokens.dart';
import '../../../training/plan_editing.dart' show ProfessionalPreferences;
import '../../../widgets/app_icon.dart';
import '../../../widgets/assessment/assessment_comments.dart';
import '../../../widgets/assessment/photo_cropper.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/surfaces.dart';
import 'presencial_parts.dart';
import 'sec_cardio.dart';
import 'sec_comp.dart';
import 'sec_forca.dart';
import 'sec_fotos.dart';
import 'sec_hoje.dart';
import 'sec_medidas.dart';
import 'sec_montar.dart';
import 'sec_postura.dart';
import 'sec_resultado.dart';
import 'sec_saude.dart';

/// `PresencialFlow.razor` (`/avaliacao/presencial` e as variantes de aluno e paciente).
/// Query: `retroativa` (admin), `ver` e `editar` (id de uma presencial já salva).
///
/// O rascunho vive na API e é salvo a cada campo (600 ms depois da última mudança); o ✕
/// sai e a ficha mostra "Continuar avaliação". Os números ao vivo vêm do cálculo da API, o
/// mesmo que a finalização grava. Celular: barra de progresso, "Ir para" e teclado próprio.
class PresencialFlowPage extends StatefulWidget {
  const PresencialFlowPage({super.key, this.studentId, this.retroativa, this.ver, this.editar});

  final String? studentId, retroativa, ver, editar;

  @override
  State<PresencialFlowPage> createState() => _PresencialFlowPageState();
}

class _PresencialFlowPageState extends State<PresencialFlowPage> {
  static const _maxPhotoBytes = 10 * 1024 * 1024;

  late final ApiClient _client = context.read<ApiClient>();
  late final AssessmentApi _api = AssessmentApi(_client);
  late final TrainingApi _training = TrainingApi(_client);
  final _session = PresencialSession();
  final _scroll = ScrollController();

  late String _studentId;
  String _routePath = '';
  Avaliacao? _avaliacao;
  Avaliacao? _finalized;
  List<AvaliacaoFoto> _fotos = const [];
  List<String>? _myDefault;
  ProfessionalPreferences? _prefs;
  AppHistoryInfo? _appHistory;
  bool _loading = true;
  bool _busy = false;
  bool _jumpOpen = false;
  bool _defaultSaved = false;
  bool _editInPlace = false;
  String? _error;
  String? _uploading;
  String _saveState = 'salvo';
  Timer? _debounce;
  Future<void> _saving = Future.value();

  String? get _existingId => widget.editar ?? widget.ver;
  bool get _editing => widget.editar != null || _editInPlace;
  bool get _readOnly => !_editing && widget.ver != null;

  /// Rota /avaliacao/presencial: o avaliado é quem está logado.
  bool get _isSelf => _studentId == context.read<AuthState>().currentUser?.id;

  String get _backHref => _isSelf && widget.retroativa == null
      ? '/avaliacao'
      : widget.retroativa != null
          ? '/admin/users/$_studentId'
          : '/${_routePath.toLowerCase().startsWith('/pacientes/') ? 'pacientes' : 'alunos'}/$_studentId/avaliacao';

  // Só leitura não monta nada: abre direto nas seções feitas.
  List<String> get _steps =>
      _readOnly ? [..._session.selected, 'resultado'] : ['montar', ..._session.selected, 'resultado'];
  String get _current => _steps.contains(_session.draft.step) ? _session.draft.step! : _steps.first;
  int get _index => _steps.indexOf(_current);
  int get _poseCount => _fotos.where((f) => f.grupo == SecFotos.poseGroup).length;
  bool get _askSaveDefault => _existingId == null && _session.draft.preset == 'personalizado' && !_defaultSaved;

  static String _stepName(String step) => switch (step) {
        'montar' => 'Montar avaliação',
        'resultado' => 'Resultado',
        _ => PresencialCatalog.sectionName(step),
      };

  bool _sectionHasData(String step) => step == 'fotos' ? _poseCount > 0 : _session.hasData(step);

  String _stepState(String step) => step == _current
      ? 'cur'
      : step == 'montar' || step == 'resultado'
          ? ''
          : _sectionHasData(step)
              ? 'done'
              : _steps.indexOf(step) < _index
                  ? 'skip'
                  : '';

  @override
  void initState() {
    super.initState();
    _session.addListener(_rebuild);
    _session.onEdit = _onEdited;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routePath = GoRouterState.of(context).uri.path;
  }

  @override
  void dispose() {
    if (widget.retroativa != null) AssessmentActingContext.instance.retroactiveId = null;
    _debounce?.cancel();
    _session.onEdit = null;
    _session.removeListener(_rebuild);
    _session.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  // ───────────── Carregar ─────────────

  Future<void> _load() async {
    final user = context.read<AuthState>().currentUser;
    _studentId = widget.studentId ?? user?.id ?? '';
    _session.role = user?.role ?? 'personal';
    _session.professionalName = user?.username ?? '';

    final retro = widget.retroativa;
    if (retro != null) AssessmentActingContext.instance.retroactiveId = retro;
    final openId = retro ?? _existingId;
    final started = openId != null ? await _api.get(openId) : await _api.startPresencial(_studentId);
    if (!mounted) return;
    if (openId != null && started.isSuccess) {
      // Quem aparece e quais seções valem é o profissional autor, não o admin.
      final role = started.value!.createdByRole;
      _session.role = role.isNotEmpty ? role : 'personal';
      _session.professionalName = started.value!.createdByName;
    }
    if (!started.isSuccess) {
      setState(() {
        _error = started.error;
        _loading = false;
      });
      return;
    }
    var a = started.value!;
    _fotos = a.fotos;
    if (_existingId != null && (a.presencial == null || a.status != 'finalizada' || (_editing && !a.canEdit))) {
      setState(() {
        _error = _editing && !a.canEdit
            ? 'Esta avaliação não está mais disponível para edição.'
            : 'Esta avaliação não foi feita no fluxo presencial.';
        _loading = false;
      });
      return;
    }
    _avaliacao = a;
    if (_existingId != null) {
      _saveState = _readOnly ? 'só leitura' : 'editando';
      final d = a.assessedAt.toLocal();
      _session.date = DateTime(d.year, d.month, d.day);
    }

    final history = await _api.list(_studentId);
    final lastSummary = history.value
        ?.where((h) =>
            h.origem == 'presencial' && h.id != a.id && (_existingId == null || h.assessedAt.isBefore(a.assessedAt)))
        .firstOrNull;
    if (lastSummary != null) {
      final last = await _api.get(lastSummary.id);
      if (last.isSuccess) _session.last = last.value;
    }

    final prefs = await _training.getProfessionalPreferences();
    if (prefs.isSuccess && prefs.value != null) {
      _prefs = prefs.value;
      final sections = _prefs!.assessmentSections;
      _myDefault = sections == null || sections.trim().isEmpty ? null : sections.split(',').map((x) => x.trim()).toList();
    }
    if (!mounted) return;

    // Finalizada não tem mais rascunho na API: remonta a partir do que foi gravado.
    _session.draft = _existingId != null ? PresencialFields.fromAvaliacao(a) : PresencialDraft.tryParse(a.draftData) ?? _newDraft();
    // Ver começa pelo resumo (com os comentários); editar, pela primeira seção.
    if (_readOnly) _session.draft.step = 'resultado';
    _session.currentSection = _current;

    if (_session.re) _appHistory = await _loadAppHistory();
    await _recalculate();
    if (mounted) setState(() => _loading = false);
  }

  /// Rascunho novo: reavaliação abre igual à última; nutri no "Nutri"; o resto no Meu padrão.
  PresencialDraft _newDraft() {
    final last = _session.last;
    final nutri = _session.role == 'nutritionist';
    final draft = PresencialDraft()..alimOpen = nutri;
    final lp = last?.presencial;
    if (lp != null && lp.secoes.isNotEmpty) {
      draft
        ..preset = 'igual'
        ..sel = [...lp.secoes];
    } else if (nutri) {
      draft
        ..preset = 'nutri'
        ..sel = ['saude', 'hoje', 'comp', 'med', 'fotos'];
    } else {
      draft
        ..preset = 'padrao'
        ..sel = [...(_myDefault ?? const ['saude', 'hoje', 'comp', 'med', 'fotos', 'post', 'forca'])];
    }
    if (last != null) {
      draft
        ..method = PresencialCatalog.protocolByApi(last.composition?.bodyFatMethod)?.key
        ..cardio = PresencialCatalog.cardio.where((c) => last.presencial?.teste(c.api) != null).firstOrNull?.key
        // Postura e agachamento vêm marcados da última: só se desmarca o que melhorou.
        ..post = clinicalList(last.presencial?.dadosClinicos, 'postura')
        ..squat = clinicalList(last.presencial?.dadosClinicos, 'agachamento');
    }
    return draft;
  }

  /// Frequência e adesão do app nas semanas fechadas (a atual fica de fora), do roster.
  // ponytail: o roster é lido aqui porque `WeeklyAdherence` do DashboardApi não traz `current`.
  Future<AppHistoryInfo?> _loadAppHistory() async {
    final roster = await _client.call<List<Map<String, dynamic>>>('GET', 'api/trainer/students',
        parse: (d) => [for (final x in (d as List? ?? const [])) (x as Map).cast<String, dynamic>()]);
    final item = roster.value?.where((s) => s['studentId'] == _studentId).firstOrNull;
    if (item == null) return null;
    final weeks = [
      for (final w in (item['weeks'] as List? ?? const []))
        if (w is Map && w['current'] != true) (done: (w['done'] as num? ?? 0).toInt(), target: (w['target'] as num? ?? 0).toInt()),
    ];
    final targeted = weeks.where((w) => w.target > 0).toList();
    final lastAt = parseInstantOrNull(item['lastWorkoutAt']);
    return AppHistoryInfo(
      weeks.isEmpty ? null : weeks.map((w) => w.done).reduce((a, b) => a + b) / weeks.length,
      targeted.isEmpty
          ? null
          : (targeted.map((w) => (w.done / w.target).clamp(0.0, 1.0)).reduce((a, b) => a + b) / targeted.length * 100).round(),
      lastAt == null ? null : DateTime.now().difference(lastAt).inDays,
    );
  }

  // ───────────── Salvar e recalcular ─────────────

  void _onEdited() {
    if (_finalized != null || _readOnly || _loading) return;
    // Editando uma finalizada: nada vai para a API até o "Salvar alterações".
    if (_existingId == null) _saveState = 'salvando…';
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      if (_existingId != null) {
        _recalculate();
      } else {
        _saveAndRecalculate();
      }
    });
  }

  /// Uma gravação por vez: a próxima espera a anterior terminar.
  Future<void> _saveAndRecalculate() => _saving = _saving.then((_) async {
        final a = _avaliacao;
        if (a == null || !mounted) return;
        final saved = await _api.saveDraft(a.id, _session.draft.serialize());
        if (!mounted) return;
        if (saved.isSuccess) {
          _avaliacao = saved.value;
          _saveState = 'salvo';
        } else {
          _saveState = 'não salvou';
          _error = saved.error;
        }
        await _recalculate();
        _rebuild();
      });

  Future<void> _recalculate() async {
    final preview = await _api.previewPresencial(PresencialFields.toPreview(_session, _studentId));
    if (!preview.isSuccess || !mounted) return;
    _session.preview = preview.value;
    if (preview.value!.avaliado case final who?) _session.avaliado = who;
    // As seções só redesenham pela sessão: avisa que os números ao vivo mudaram.
    _session.refresh();
  }

  // ───────────── Navegar ─────────────

  void _go(String step) {
    _jumpOpen = false;
    _session.close();
    _session.draft.step = step;
    _session.currentSection = step;
    _session.edit();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _addSection(String key) {
    if (!_session.draft.sel.contains(key)) _session.draft.sel.add(key);
    _session.draft.preset = 'personalizado';
    _go(key);
  }

  /// "Editar" dentro do Ver: troca o modo aqui mesmo.
  void _startEditing() {
    _editInPlace = true;
    _saveState = 'editando';
    _go(_steps[1]);
  }

  void _closeKeypad() {
    if (_session.activeKey != null) _session.close();
    if (_jumpOpen) setState(() => _jumpOpen = false);
  }

  // ───────────── Fotos ─────────────

  Future<Uint8List?> _pick(ImageSource source) async {
    setState(() => _error = null);
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível ler a foto.');
      return null;
    }
    if (file == null || !mounted) return null;
    if (await file.length() > _maxPhotoBytes) {
      if (mounted) setState(() => _error = 'A foto passa de 10 MB.');
      return null;
    }
    return file.readAsBytes();
  }

  // Foto de pose passa pelo enquadramento (3:4) antes de subir; as extras sobem como vieram.
  Future<void> _uploadPose(String pose, ImageSource source) async {
    final bytes = await _pick(source);
    if (bytes == null || !mounted) return;
    final cropped = await showPhotoCropper(context, source: bytes, title: pose.toLowerCase());
    if (cropped == null || !mounted) return;
    await _upload(SecFotos.poseGroup, pose, cropped, kCropContentType, '${pose.toLowerCase()}.png', replace: true);
  }

  Future<void> _uploadExtra(String group) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível ler a foto.');
      return;
    }
    if (file == null || !mounted) return;
    if (await file.length() > _maxPhotoBytes) {
      if (mounted) setState(() => _error = 'A foto passa de 10 MB.');
      return;
    }
    final bytes = await file.readAsBytes();
    await _upload(group, null, bytes, file.mimeType ?? 'image/jpeg', file.name, replace: false);
  }

  Future<void> _upload(String group, String? caption, Uint8List bytes, String contentType, String fileName,
      {required bool replace}) async {
    final a = _avaliacao;
    if (a == null || !mounted) return;
    setState(() {
      _error = null;
      _uploading = caption ?? group;
    });
    try {
      // Uma foto por pose: a nova troca a anterior.
      final previous = replace ? _fotos.where((f) => f.grupo == group && f.legenda == caption).lastOrNull : null;
      if (previous != null) await _api.removeFoto(a.id, previous.id);
      final added = await _api.addFoto(a.id, bytes, contentType, fileName, group, caption);
      if (!added.isSuccess) _error = added.error;
      final fresh = await _api.get(a.id);
      if (fresh.isSuccess) {
        _fotos = fresh.value!.fotos;
        _avaliacao = fresh.value;
      }
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  // ───────────── Fechar ─────────────

  Future<void> _finalize({required bool present}) async {
    if (_avaliacao == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    _session.close();
    _debounce?.cancel();
    // Grava o último estado do rascunho antes: a versão esperada sai dele.
    if (_existingId == null) await _saveAndRecalculate();
    final a = _avaliacao;
    if (a == null || !mounted) return;
    final result = await _api.update(a.id, PresencialFields.toUpdate(_session, a.version));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _finalized = result.value;
      } else {
        _error = result.error;
      }
    });
    if (result.isSuccess && present) context.go('$_backHref/${result.value!.id}/apresentacao');
  }

  Future<void> _downloadPdf() async {
    final f = _finalized;
    if (f == null) return;
    setState(() => _busy = true);
    final pdf = await _api.downloadPdf(f.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!pdf.isSuccess) _error = pdf.error;
    });
    if (!pdf.isSuccess) return;
    final now = DateTime.now();
    final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await saveBytes(pdf.value!, 'avaliacao-${_session.firstName.toLowerCase()}-$day.pdf', 'application/pdf');
  }

  Future<void> _discard() async {
    final a = _avaliacao;
    if (a == null) return;
    final ok = await askConfirmation(context,
        title: 'Descartar avaliação', message: 'Apaga esta avaliação em andamento, com as fotos. Não dá para desfazer.');
    if (!ok || !mounted) return;
    _debounce?.cancel();
    final result = await _api.discardDraft(a.id);
    if (!mounted) return;
    if (result.isSuccess) {
      context.go(_backHref);
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _saveDefault() async {
    final prefs = _prefs;
    if (prefs == null) return;
    final sections = _session.selected.join(',');
    final saved = await _training
        .saveProfessionalPreferences(ProfessionalPreferences.fromJson(prefs.toJson()..['assessmentSections'] = sections));
    if (!mounted) return;
    setState(() {
      if (saved.isSuccess) {
        _prefs = saved.value;
        _myDefault = [..._session.selected];
        _defaultSaved = true;
      } else {
        _error = saved.error;
      }
    });
  }

  // ───────────── Tela ─────────────

  @override
  Widget build(BuildContext context) {
    const pad = EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x4);
    if (_loading) return const Padding(padding: pad, child: Skeleton(lines: 8));
    if (_avaliacao == null) {
      return ListView(padding: pad, children: [
        AlertBox(_error ?? 'Não foi possível abrir a avaliação.'),
        const SizedBox(height: AppSpace.x2),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: () => goBackTo(context, _backHref), child: const Text('← Voltar')),
        ),
      ]);
    }
    if (_finalized != null) return _done(pad);
    return PresencialScope(session: _session, child: _shell());
  }

  Widget _done(EdgeInsets pad) {
    final f = _finalized!;
    return ListView(padding: pad, children: [
      PaCallout(
        '✓',
        Text(_editing
            ? 'Alterações salvas.'
            : _isSelf
                ? 'Avaliação salva.'
                : 'Avaliação salva e enviada para ${_session.firstName}.'),
        tone: PaTone.ok,
      ),
      if (_error != null) ...[const SizedBox(height: AppSpace.x2), AlertBox(_error!)],
      const SizedBox(height: AppSpace.x2),
      Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          if (widget.retroativa == null)
            AppButton.primary(label: 'Apresentar agora', onPressed: () => context.go('$_backHref/${f.id}/apresentacao')),
          AppButton(label: _busy ? 'Gerando…' : 'Baixar PDF', onPressed: _busy ? null : _downloadPdf),
          AppButton(label: _isSelf ? 'Voltar' : 'Voltar à ficha', onPressed: () => goBackTo(context, _backHref)),
        ],
      ),
    ]);
  }

  Widget _shell() {
    final c = context.colors;
    final a = _avaliacao!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _closeKeypad,
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x3),
              children: [
                if (widget.retroativa != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
                    decoration: BoxDecoration(color: c.warningBg, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Text.rich(
                      TextSpan(style: TextStyle(color: c.warningText, fontSize: 14), children: [
                        const TextSpan(text: 'Avaliação retroativa de '),
                        monoSpan(fmtDate(a.assessedAt.toLocal())),
                        TextSpan(text: ' em nome de ${a.createdByName}.'),
                      ]),
                    ),
                  ),
                  const SizedBox(height: AppSpace.x2),
                ],
                _top(),
                const SizedBox(height: AppSpace.x1),
                _progress(),
                const SizedBox(height: AppSpace.x2),
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.base),
                  curve: AppMotion.standard,
                  alignment: Alignment.topCenter,
                  child: _jumpOpen
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.x2),
                          child: Container(
                            padding: const EdgeInsets.all(AppSpace.x1),
                            decoration: BoxDecoration(
                              color: c.surface,
                              border: Border.all(color: c.border),
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                            child: _stepList(),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
                // Resultado cuida do próprio só leitura: o "Abrir" do Revisar seções navega no Ver.
                IgnorePointer(ignoring: _readOnly && _current != 'resultado', child: _section()),
                // Ver: os comentários seguem abertos (fora do bloco só leitura).
                if (_readOnly && _current == 'resultado') ...[
                  const SizedBox(height: AppSpace.x2),
                  Text.rich(TextSpan(style: TextStyle(color: c.textMuted), children: [
                    const TextSpan(text: 'Avaliação de '),
                    monoSpan('${fmtDayMonth(_session.date)}/${(_session.date.year % 100).toString().padLeft(2, '0')}'),
                    TextSpan(text: ' · ${a.createdByLabel}'),
                  ])),
                  const SizedBox(height: AppSpace.x2),
                  AssessmentComments(assessment: a),
                ],
              ],
            ),
          ),
        ),
        _footer(),
      ],
    );
  }

  Widget _top() {
    final c = context.colors;
    return Row(
      spacing: AppSpace.x1,
      children: [
        Semantics(
          button: true,
          label: 'Sair (o progresso fica salvo)',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.go(_backHref),
            child: Container(
              width: kMinTouch,
              height: kMinTouch,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: AppIcon('xmark', size: 20, color: c.text),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_stepName(_current),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
              Text('${_session.firstName} · $_saveState', style: TextStyle(color: c.textMuted, fontSize: 12.8)),
            ],
          ),
        ),
        Semantics(
          expanded: _jumpOpen,
          child: ChipButton(
            selected: _jumpOpen,
            onPressed: () => setState(() => _jumpOpen = !_jumpOpen),
            child: const Text('Ir para ▾'),
          ),
        ),
      ],
    );
  }

  Widget _progress() {
    final c = context.colors;
    return ExcludeSemantics(
      child: Row(
        spacing: 4,
        children: [
          for (final step in _steps)
            Expanded(
              child: AnimatedContainer(
                duration: AppMotion.of(context, AppMotion.base),
                height: 4,
                decoration: BoxDecoration(
                  color: switch (_stepState(step)) {
                    'cur' => c.accent,
                    'done' => c.good,
                    'skip' => c.textFaint,
                    _ => c.surface2,
                  },
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepList() {
    final c = context.colors;
    return Column(
      spacing: 4,
      children: [
        for (final step in _steps)
          Builder(builder: (context) {
            final state = _stepState(step);
            final cur = step == _current;
            return Semantics(
              button: true,
              selected: cur,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _go(step),
                child: Container(
                  constraints: const BoxConstraints(minHeight: kMinTouch),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: AppSpace.x1),
                  decoration: BoxDecoration(
                    color: cur ? c.surface2 : Colors.transparent,
                    border: Border.all(color: cur ? c.border : Colors.transparent),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(_stepName(step), style: TextStyle(color: c.text))),
                      Text(
                        switch (state) { 'done' => '✓ feita', 'skip' => 'pulada', 'cur' => 'agora', _ => '' },
                        style: TextStyle(color: state == 'done' ? c.good : c.textMuted, fontSize: 12.8),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _section() => switch (_current) {
        'montar' => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SecMontar(myDefault: _myDefault),
              if (_existingId == null) ...[
                const SizedBox(height: AppSpace.x2),
                Center(child: PaLink('Descartar esta avaliação', onTap: _discard, muted: true)),
              ],
            ],
          ),
        'saude' => SecSaude(appHistory: _appHistory),
        'hoje' => const SecHoje(),
        'comp' => const SecComp(),
        'med' => const SecMedidas(),
        'fotos' => SecFotos(fotos: _fotos, uploading: _uploading, onPose: _uploadPose, onExtra: _uploadExtra),
        'post' => SecPostura(
            sidePhotoUrl: _fotos.where((f) => f.grupo == SecFotos.poseGroup && f.legenda == 'Lado').lastOrNull?.url),
        'forca' => const SecForca(),
        'cardio' => const SecCardio(),
        _ => SecResultado(
            photoCount: _poseCount,
            askSaveDefault: _askSaveDefault,
            onOpen: _go,
            onAdd: _addSection,
            onSaveDefault: _saveDefault,
            readOnly: _readOnly,
          ),
      };

  Widget _footer() {
    final c = context.colors;
    final a = _avaliacao!;
    final i = _index;
    final current = _current;
    final buttons = <Widget>[
      if (i > 0)
        Semantics(
          label: 'Seção anterior',
          button: true,
          excludeSemantics: true,
          child: SizedBox(width: kMinTouch, child: AppButton(label: '‹', onPressed: () => _go(_steps[i - 1]))),
        ),
      if (current == 'resultado' && _readOnly) ...[
        Expanded(child: AppButton(label: 'Apresentação', onPressed: () => context.go('$_backHref/${a.id}/apresentacao'))),
        if (a.canEdit) Expanded(child: AppButton.primary(label: 'Editar', onPressed: _startEditing)),
      ] else if (current == 'resultado' && _editing)
        Expanded(
          child: AppButton.primary(
            label: _busy ? 'Salvando…' : 'Salvar alterações',
            onPressed: _busy ? null : () => _finalize(present: false),
          ),
        )
      else if (current == 'resultado') ...[
        if (widget.retroativa == null)
          AppButton(label: 'Apresentar agora', onPressed: _busy ? null : () => _finalize(present: true)),
        Expanded(
          child: AppButton.primary(
            label: _busy
                ? 'Salvando…'
                : _isSelf
                    ? 'Salvar avaliação'
                    : 'Salvar e enviar para ${_session.firstName}',
            onPressed: _busy ? null : () => _finalize(present: false),
          ),
        ),
      ] else
        Expanded(child: _nextButton(i, current)),
    ];
    return Container(
      decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.border))),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NumPad(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: 12),
              child: Row(spacing: AppSpace.x1, children: buttons),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nextButton(int i, String current) {
    final next = _steps[i + 1];
    final skip = !_readOnly && current != 'montar' && !_sectionHasData(current);
    return AppButton.primary(
      label: skip ? 'Pular seção · ${_stepName(next)}' : 'Próxima: ${_stepName(next)}',
      onPressed: current == 'montar' && _session.draft.sel.isEmpty ? null : () => _go(next),
    );
  }
}
