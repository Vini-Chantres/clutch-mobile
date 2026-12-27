import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../layout/main_shell.dart' show goBackTo;
import '../../layout/student_nav.dart';
import '../../api/api_client.dart';
import '../../api/assessment_api.dart';
import '../../api/links_api.dart';
import '../../api/user_api.dart';
import '../../app/file_save.dart';
import '../../app/format.dart';
import '../../assessment/assessment_models.dart';
import '../../assessment/self_assessment.dart' show PainEntry;
import '../../auth/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/assessment/assessment_comments.dart';
import '../../widgets/assessment/body_pain_map.dart';
import '../../widgets/assessment/assessment_comparison.dart';
import '../../widgets/assessment/photo_viewer.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart';
import '../../widgets/surfaces.dart';
import '../home/home_widgets.dart' show fmtNum;
import '../links/link_widgets.dart' show StatusBadge;
import '../profile/profile_widgets.dart' show CheckboxRow, MutedText, SectionCard, SectionTitle;
import '../system_pages.dart';
import 'avaliacao_fisica_logic.dart';

enum _Mode { landing, form, compare, view }

const _photoGroups = ['Composição Corporal', 'Cócoras', 'Flexibilidade', 'Outros'];
const _maxPhotos = 10;
const _maxPhotoBytes = 10 * 1024 * 1024;

/// Campo numérico do formulário: chave, rótulo e o valor da última avaliação (dica cinza).
typedef _Num = (String key, String label, double? Function(Avaliacao a) last);

final List<_Num> _circumferences = [
  ('neck', 'Pescoço', (a) => a.composition?.neck),
  ('shoulder', 'Ombro', (a) => a.composition?.shoulder),
  ('chest', 'Tórax', (a) => a.composition?.chest),
  ('waist', 'Cintura', (a) => a.composition?.waist),
  ('abdomen', 'Abdômen', (a) => a.composition?.abdomen),
  ('hip', 'Quadril', (a) => a.composition?.hip),
  ('armRight', 'Braço direito', (a) => a.composition?.armRight ?? a.composition?.arm),
  ('armLeft', 'Braço esquerdo', (a) => a.composition?.armLeft ?? a.composition?.arm),
  ('armContractedRight', 'Braço contraído direito', (a) => a.composition?.armContractedRight),
  ('armContractedLeft', 'Braço contraído esquerdo', (a) => a.composition?.armContractedLeft),
  ('thighRight', 'Coxa direita', (a) => a.composition?.thighRight ?? a.composition?.thigh),
  ('thighLeft', 'Coxa esquerda', (a) => a.composition?.thighLeft ?? a.composition?.thigh),
  ('calfRight', 'Panturrilha direita', (a) => a.composition?.calfRight ?? a.composition?.calf),
  ('calfLeft', 'Panturrilha esquerda', (a) => a.composition?.calfLeft ?? a.composition?.calf),
];

final List<_Num> _skinfolds = [
  ('skinfoldTriceps', 'Tricipital', (a) => a.composition?.skinfoldTriceps),
  ('skinfoldSubscapular', 'Subscapular', (a) => a.composition?.skinfoldSubscapular),
  ('skinfoldChest', 'Peitoral', (a) => a.composition?.skinfoldChest),
  ('skinfoldAxilla', 'Axilar média', (a) => a.composition?.skinfoldAxilla),
  ('skinfoldSuprailiac', 'Supra-ilíaca', (a) => a.composition?.skinfoldSuprailiac),
  ('skinfoldAbdominal', 'Abdominal', (a) => a.composition?.skinfoldAbdominal),
  ('skinfoldThigh', 'Coxa', (a) => a.composition?.skinfoldThigh),
];

/// Testes de força (direita/esquerda): rótulo e o prefixo das chaves.
const _strength = [
  ('Preensão manual', 'grip'),
  ('Cadeia posterior', 'posteriorChain'),
  ('Extensão de joelho', 'kneeExtension'),
  ('Flexão de joelho', 'kneeFlexion'),
  ('Terra isométrico', 'isoDeadlift'),
  ('Extensão de joelho isométrico', 'isoKneeExtension'),
  ('Flexão de joelho isométrico', 'isoKneeFlexion'),
];

class _MedRow {
  _MedRow([String? nome, String? dosagem, String? frequencia])
      : nome = TextEditingController(text: nome),
        dosagem = TextEditingController(text: dosagem),
        frequencia = TextEditingController(text: frequencia);
  final TextEditingController nome, dosagem, frequencia;
  void dispose() {
    nome.dispose();
    dosagem.dispose();
    frequencia.dispose();
  }
}

class _StageRow {
  _StageRow({double? speed, int? heartRate, int? borg})
      : speed = TextEditingController(text: speed == null ? '' : fmtNum(speed, decimals: 2)),
        heartRate = TextEditingController(text: heartRate?.toString()),
        borg = TextEditingController(text: borg?.toString());
  final TextEditingController speed, heartRate, borg;
  void dispose() {
    speed.dispose();
    heartRate.dispose();
    borg.dispose();
  }
}

/// Foto escolhida e ainda não enviada (sobe logo depois do Salvar).
class _PendingPhoto {
  _PendingPhoto(this.group, this.bytes, this.contentType, this.fileName);
  final String group, contentType, fileName;
  final Uint8List bytes;
  final caption = TextEditingController();
}

/// `AvaliacaoFisica.razor` (`/avaliacao`, `/alunos/{id}/avaliacao`, `/pacientes/{id}/avaliacao`).
/// Todo mundo chega numa tela de decisões: olhar a evolução ou registrar uma nova avaliação.
/// O aluno registra pela autoavaliação; os profissionais, pela presencial por seções.
/// [embedded]: dentro da ficha do aluno (Meus alunos), sem título e sem "Voltar".
/// [routePath]: o caminho da rota aberta (base dos links da presencial e da apresentação).
class AvaliacaoFisicaPage extends StatefulWidget {
  const AvaliacaoFisicaPage({super.key, this.studentId, this.embedded = false, this.routePath});

  final String? studentId;
  final bool embedded;
  final String? routePath;

  @override
  State<AvaliacaoFisicaPage> createState() => _AvaliacaoFisicaPageState();
}

class _AvaliacaoFisicaPageState extends State<AvaliacaoFisicaPage> {
  late final _client = context.read<ApiClient>();
  late final _api = AssessmentApi(_client);

  // --- formulário ---
  final _t = <String, TextEditingController>{};
  final _flags = <String, bool>{};
  int? _kneeScoreRight, _kneeScoreLeft;
  final _patologias = <String>{};
  final _meds = <_MedRow>[];
  final _stages = <_StageRow>[];
  final _dores = <PainEntry>[];
  final _photos = <_PendingPhoto>[];
  String _photoGroup = _photoGroups.first;

  Avaliacao? _last, _latest;
  String? _editingId;
  int _editingVersion = 0;
  List<AvaliacaoSummary>? _history;
  bool _presencialDraft = false;
  String? _openingId, _openingViewId, _deletingId, _downloadingId, _viewingAuthor;
  String? _openFotosId;
  List<AvaliacaoFoto>? _openFotos;
  bool _uploadingFoto = false;

  String _studentId = '';
  bool _isSelf = false;

  /// Papel aluno, não "está vendo a própria avaliação": personal que se avalia continua com a
  /// tela inteira — ele é o profissional, mesmo sendo o avaliado.
  bool _isStudent = false;
  _Mode _mode = _Mode.landing;
  String _studentName = 'aluno';
  String _backHref = '/alunos';
  bool _loading = true, _saving = false, _conflict = false;
  String? _error, _info;
  int _generation = 0;

  String? get _role => context.read<AuthState>().currentUser?.role;
  bool get _viewing => _mode == _Mode.view;

  /// Formulário inteiro: sempre ao visualizar, e ao preencher só fora do papel aluno.
  bool get _fullForm => !_isStudent || _viewing;

  /// Quem avalia pela presencial: profissional no aluno e o próprio profissional (o aluno usa a
  /// autoavaliação; o admin não se avalia).
  bool get _usesPresencial => !_isStudent && !(_isSelf && _role == Roles.admin);

  /// Base dos links da presencial e da apresentação. Embutida, a rota atual não é a da ficha.
  String get _assessmentPath {
    if (widget.embedded) return '/alunos/${widget.studentId}/avaliacao';
    final path = widget.routePath;
    if (path != null && path.isNotEmpty) return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    return widget.studentId == null ? '/avaliacao' : '/alunos/${widget.studentId}/avaliacao';
  }

  TextEditingController _c(String key) => _t.putIfAbsent(key, TextEditingController.new);
  double? _d(String key) => parseDecimal(_c(key).text);
  int? _i(String key) => int.tryParse(_c(key).text.trim());
  String? _s(String key) {
    final v = _c(key).text.trim();
    return v.isEmpty ? null : v;
  }

  bool _flag(String key) => _flags[key] ?? false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AvaliacaoFisicaPage old) {
    super.didUpdateWidget(old);
    if (old.studentId != widget.studentId) _load();
  }

  @override
  void dispose() {
    for (final c in _t.values) {
      c.dispose();
    }
    for (final m in _meds) {
      m.dispose();
    }
    for (final s in _stages) {
      s.dispose();
    }
    for (final p in _photos) {
      p.caption.dispose();
    }
    super.dispose();
  }

  void _go(String path) {
    final router = GoRouter.of(context);
    // Embutida na ficha do aluno (painel lateral): fecha o painel antes de trocar de tela.
    if (widget.embedded) Navigator.of(context).maybePop();
    router.go(path);
  }

  Future<void> _load([String? completionMessage]) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _saving = _conflict = _uploadingFoto = false;
      _error = _info = null;
      _last = _latest = null;
      _history = null;
      _openingId = _openingViewId = _downloadingId = _openFotosId = null;
      _openFotos = null;
      _clearPhotos();
      _studentName = 'aluno';
      _backHref = (widget.studentId ?? '').isEmpty ? '/alunos' : studentSheet(widget.studentId!, 'avaliacao');
      _resetEditor();
      // Rota sem aluno = a própria avaliação; com aluno = personal, nutricionista, gestor.
      _isSelf = (widget.studentId ?? '').isEmpty;
      // Só a própria avaliação de quem é aluno vira o formulário reduzido.
      _isStudent = _isSelf && _role == Roles.student;
      _mode = _Mode.landing;
    });

    if (_isSelf) {
      final me = await UserApi(_client).getMe();
      if (!mounted || generation != _generation) return;
      if (!me.isSuccess) {
        setState(() {
          _error = me.error;
          _loading = false;
        });
        return;
      }
      _studentId = me.value!.id;
      _studentName = me.value!.username;
      // Gestor não tem a tela de evolução: volta para o início.
      _backHref = _role == Roles.manager ? '/inicio' : '/evolucao';
    } else {
      _studentId = widget.studentId!;
      final links = LinksApi(_client);
      if (_role == Roles.nutritionist) {
        _backHref = '/pacientes';
        final patients = await links.listPatients();
        if (!mounted || generation != _generation) return;
        if (patients.isSuccess) {
          for (final p in patients.value!) {
            if (p.patientId == _studentId) _studentName = p.name;
          }
        }
      } else {
        final result = await links.listTrainerStudent();
        if (!mounted || generation != _generation) return;
        if (result.isSuccess) {
          final link = result.value!.where((l) => l.studentId == _studentId && l.status == 'accepted').firstOrNull;
          if (link != null) {
            _studentName = link.studentName;
          } else {
            _backHref = '/gestao';
          }
        }
      }
    }

    final latest = await _api.getLatest(_studentId);
    if (!mounted || generation != _generation) return;
    if (latest.isSuccess) {
      _last = _latest = latest.value;
      if (_last != null) _prepareNewFromLatest();
    } else {
      _error = latest.error;
    }
    if (_meds.isEmpty) _meds.add(_MedRow());

    final history = await _api.list(_studentId);
    if (!mounted || generation != _generation) return;
    if (history.isSuccess) _history = history.value;

    _presencialDraft = false;
    if (_usesPresencial) {
      final draft = await _api.getPresencialDraft(_studentId);
      if (!mounted || generation != _generation) return;
      _presencialDraft = draft.isSuccess && draft.value != null;
    }

    setState(() {
      _info = completionMessage;
      _loading = false;
    });
  }

  void _clearPhotos() {
    for (final p in _photos) {
      p.caption.dispose();
    }
    _photos.clear();
  }

  void _resetEditor() {
    for (final c in _t.values) {
      c.clear();
    }
    _flags.clear();
    _kneeScoreRight = _kneeScoreLeft = null;
    _patologias.clear();
    for (final m in _meds) {
      m.dispose();
    }
    _meds.clear();
    for (final s in _stages) {
      s.dispose();
    }
    _stages.clear();
    _dores.clear();
    _editingId = null;
    _editingVersion = 0;
  }

  void _cancelEdit() => setState(() {
        _resetEditor();
        // Editar e Ver trocam o _last pela avaliação aberta; volta a mostrar a mais recente.
        _last = _latest;
        _clearPhotos();
        _error = null;
        _conflict = false;
        _mode = _Mode.landing;
      });

  void _prepareNewFromLatest() {
    final last = _last!;
    _flags['contraindicacao'] = last.contraindicacaoMedica;
    _flags['tratamento'] = last.tratamentoMedicoRecente;
    _patologias.addAll(last.patologias);
    _meds.addAll(last.medicamentos.map((m) => _MedRow(m.nome, m.dosagem, m.frequencia)));
    _dores.addAll(last.dores.map((d) => PainEntry(region: d.region, label: d.label, intensity: d.intensity, note: d.note)));
    _stages.addAll((last.vo2Stages.toList()..sort((a, b) => a.stageNumber.compareTo(b.stageNumber)))
        .map((s) => _StageRow(speed: s.speed, heartRate: s.heartRate, borg: s.borg)));
  }

  void _setNum(String key, num? v) => _c(key).text = v == null ? '' : fmtNum(v, decimals: 2);
  void _setText(String key, String? v) => _c(key).text = v ?? '';

  void _applyAssessment(Avaliacao a) {
    _setText('objetivo', a.objetivo);
    _flags['contraindicacao'] = a.contraindicacaoMedica;
    _flags['tratamento'] = a.tratamentoMedicoRecente;
    _setText('cirurgias', a.cirurgias);
    _setText('obsSaude', a.observacoesGeraisSaude);
    _patologias.addAll(a.patologias);
    _meds.addAll(a.medicamentos.map((m) => _MedRow(m.nome, m.dosagem, m.frequencia)));
    _dores.addAll(a.dores.map((d) => PainEntry(region: d.region, label: d.label, intensity: d.intensity, note: d.note)));
    _stages.addAll((a.vo2Stages.toList()..sort((x, y) => x.stageNumber.compareTo(y.stageNumber)))
        .map((s) => _StageRow(speed: s.speed, heartRate: s.heartRate, borg: s.borg)));

    if (a.composition case final c?) {
      final values = <String, double?>{
        'weight': c.weight, 'height': c.height, 'neck': c.neck, 'shoulder': c.shoulder, 'chest': c.chest,
        'waist': c.waist, 'abdomen': c.abdomen, 'hip': c.hip, 'arm': c.arm, 'thigh': c.thigh, 'calf': c.calf,
        'armRight': c.armRight, 'armLeft': c.armLeft, 'armContractedRight': c.armContractedRight,
        'armContractedLeft': c.armContractedLeft, 'thighRight': c.thighRight, 'thighLeft': c.thighLeft,
        'calfRight': c.calfRight, 'calfLeft': c.calfLeft,
        'skinfoldTriceps': c.skinfoldTriceps, 'skinfoldSubscapular': c.skinfoldSubscapular,
        'skinfoldChest': c.skinfoldChest, 'skinfoldAxilla': c.skinfoldAxilla,
        'skinfoldSuprailiac': c.skinfoldSuprailiac, 'skinfoldAbdominal': c.skinfoldAbdominal,
        'skinfoldThigh': c.skinfoldThigh,
      };
      values.forEach(_setNum);
    }
    if (a.readiness case final r?) {
      _setNum('energy', r.energyLevel);
      _setNum('fatigue', r.fatigueLevel);
      _setNum('soreness', r.sorenessLevel);
      _setNum('sleep', r.sleepHours);
      _setText('readinessNotes', r.notes);
    }
    if (a.physical case final p?) {
      _setText('bloodPressure', p.bloodPressure);
      _setNum('restingHeartRate', p.restingHeartRate);
      _setNum('oxygenSaturation', p.oxygenSaturation);
      final sides = <String, (double?, double?)>{
        'grip': (p.gripRight, p.gripLeft),
        'posteriorChain': (p.posteriorChainRight, p.posteriorChainLeft),
        'kneeExtension': (p.kneeExtensionRight, p.kneeExtensionLeft),
        'kneeFlexion': (p.kneeFlexionRight, p.kneeFlexionLeft),
        'isoDeadlift': (p.isoDeadliftRight, p.isoDeadliftLeft),
        'isoKneeExtension': (p.isoKneeExtensionRight, p.isoKneeExtensionLeft),
        'isoKneeFlexion': (p.isoKneeFlexionRight, p.isoKneeFlexionLeft),
        'sitReach': (p.sitReachRight, p.sitReachLeft),
        'shoulderFlex': (p.shoulderFlexRight, p.shoulderFlexLeft),
      };
      sides.forEach((k, v) {
        _setNum('${k}Right', v.$1);
        _setNum('${k}Left', v.$2);
      });
      _kneeScoreRight = p.kneeFlexionScoreRight;
      _kneeScoreLeft = p.kneeFlexionScoreLeft;
      _flags['squatPlantar'] = p.squatPlantar;
      _flags['squatKnee'] = p.squatKnee;
      _flags['squatLumbar'] = p.squatLumbar;
      _flags['squatScapular'] = p.squatScapular;
      _setNum('vo2Max', p.vo2Max);
      _setNum('maxHeartRate', p.maxHeartRate);
      _setNum('maxSpeed', p.maxSpeed);
      _setNum('recoveryHeartRate', p.recoveryHeartRate);
      _setText('vo2Notes', p.vo2Notes);
      _setText('parecer', p.parecerGeral);
      _setText('direcionamento', p.direcionamento);
    }
    if (_meds.isEmpty) _meds.add(_MedRow());
  }

  /// Feita no fluxo presencial: ver e editar abrem nele. As do formulário antigo e as da própria
  /// pessoa seguem aqui — o fluxo novo não tem campos delas e salvar por ele os apagaria.
  bool _opensInPresencialFlow(Avaliacao a) => _usesPresencial && !a.isSelfAssessment && a.presencial != null;

  Future<void> _startView(AvaliacaoSummary item) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _openingViewId = item.id;
    });
    final result = await _api.get(item.id);
    if (!mounted || generation != _generation) return;
    setState(() => _openingViewId = null);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    if (_opensInPresencialFlow(result.value!)) {
      _go('$_assessmentPath/presencial?ver=${item.id}');
      return;
    }
    setState(() {
      _resetEditor();
      _clearPhotos();
      _applyAssessment(result.value!);
      // _last = a própria avaliação: as dicas e prévias não misturam valores de outra data.
      _last = result.value;
      _viewingAuthor = item.createdByLabel;
      _mode = _Mode.view;
    });
  }

  Future<void> _startEdit(String id) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _openingId = id;
    });
    final result = await _api.get(id);
    if (!mounted || generation != _generation) return;
    setState(() => _openingId = null);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    final assessment = result.value!;
    if (!assessment.canEdit) {
      setState(() => _error = 'Esta avaliação não está mais disponível para edição.');
      return;
    }
    if (_opensInPresencialFlow(assessment)) {
      _go('$_assessmentPath/presencial?editar=$id');
      return;
    }
    setState(() {
      _resetEditor();
      _applyAssessment(assessment);
      _last = assessment;
      _editingId = assessment.id;
      _editingVersion = assessment.version;
      _mode = _Mode.form;
    });
  }

  // --- linhas e fotos ---

  Future<void> _removeMedication(_MedRow row) async {
    if (!await askConfirmation(context,
        title: 'Remover medicamento', message: 'Confirma a remoção deste medicamento da avaliação?')) {
      return;
    }
    setState(() => _meds.remove(row));
    row.dispose();
  }

  Future<void> _removeStage(_StageRow row) async {
    if (!await askConfirmation(context,
        title: 'Remover estágio', message: 'Confirma a remoção deste estágio do teste?')) {
      return;
    }
    setState(() => _stages.remove(row));
    row.dispose();
  }

  void _addStage() => setState(() => _stages.add(_StageRow(
      speed: nextStageSpeed(_stages.isEmpty ? null : parseDecimal(_stages.last.speed.text), first: _stages.isEmpty))));

  Future<void> _removePendingPhoto(_PendingPhoto photo) async {
    if (!await askConfirmation(context,
        title: 'Remover foto', message: 'Confirma a remoção desta foto antes de salvar a avaliação?')) {
      return;
    }
    setState(() => _photos.remove(photo));
    photo.caption.dispose();
  }

  /// Escolhe fotos já reduzidas no aparelho (lado maior 1280): foto de celular chega com 4–8 MB.
  Future<List<(XFile, Uint8List)>?> _pick() async {
    List<XFile> files;
    try {
      files = await ImagePicker().pickMultiImage(maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
    } catch (_) {
      return null;
    }
    final out = <(XFile, Uint8List)>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty || bytes.length > _maxPhotoBytes) {
        _error = "Não foi possível ler '${f.name}'.";
        continue;
      }
      out.add((f, bytes));
    }
    return out;
  }

  static String _contentType(XFile f) {
    if (f.mimeType case final m? when m.startsWith('image/')) return m;
    final name = f.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.heic')) return 'image/heic';
    return 'image/jpeg';
  }

  Future<void> _onPhotosSelected() async {
    final generation = _generation;
    setState(() => _error = null);
    final files = await _pick();
    if (!mounted || generation != _generation || files == null) return;
    setState(() {
      final remaining = _maxPhotos - _photos.length;
      if (files.length > remaining) _error = 'Você pode adicionar no máximo $_maxPhotos fotos por avaliação.';
      for (final (file, bytes) in files.take(remaining)) {
        _photos.add(_PendingPhoto(_photoGroup, bytes, _contentType(file), file.name));
      }
    });
  }

  /// Sobe as fotos acumuladas. Cada uma é independente: uma que falhe não leva as outras junto
  /// nem desfaz a avaliação salva.
  Future<int> _uploadPhotos(String avaliacaoId) async {
    var falhas = 0;
    for (final photo in _photos) {
      final caption = photo.caption.text.trim();
      final result = await _api.addFoto(avaliacaoId, photo.bytes, photo.contentType, photo.fileName, photo.group,
          caption.isEmpty ? null : caption);
      if (!result.isSuccess) falhas++;
    }
    return falhas;
  }

  void _openPendingPhoto(int index) => showPhotoViewer(
      context,
      [
        for (final p in _photos)
          ViewerPhoto(MemoryImage(p.bytes), p.caption.text.trim().isEmpty ? p.group : p.caption.text.trim()),
      ],
      startIndex: index);

  // Só as fotos com URL entram: a que não carregou não tem o que ampliar.
  void _openSavedPhoto(AvaliacaoFoto foto) {
    final viewable = _openFotos!.where((f) => f.url != null).toList();
    showPhotoViewer(context, [for (final f in viewable) ViewerPhoto(NetworkImage(f.url!), f.legenda ?? f.grupo)],
        startIndex: viewable.indexOf(foto));
  }

  /// Anexa fotos a uma avaliação que já existe, pelo painel do histórico.
  Future<void> _onExistingPhotosSelected(String avaliacaoId) async {
    final generation = _generation;
    final remaining = _maxPhotos - (_openFotos?.length ?? 0);
    if (remaining <= 0) {
      setState(() => _error = 'Esta avaliação já atingiu o limite de $_maxPhotos fotos.');
      return;
    }
    setState(() {
      _error = null;
      _uploadingFoto = true;
    });
    final files = await _pick();
    if (!mounted || generation != _generation) return;
    if (files != null) {
      if (files.length > remaining) _error = 'Apenas $remaining foto(s) cabem nesta avaliação.';
      for (final (file, bytes) in files.take(remaining)) {
        final result = await _api.addFoto(avaliacaoId, bytes, _contentType(file), file.name, _photoGroup, null);
        if (!mounted || generation != _generation) return;
        if (!result.isSuccess) _error = result.error;
      }
    }
    setState(() => _uploadingFoto = false);
    await _refreshFotos(avaliacaoId);
  }

  /// Recarrega o painel aberto e o contador do histórico (sempre com o id do aluno: a API só
  /// resolve o "sem id" para quem é aluno).
  Future<void> _refreshFotos(String avaliacaoId) async {
    final generation = _generation;
    final refreshed = await _api.get(avaliacaoId);
    if (!mounted || generation != _generation) return;
    if (refreshed.isSuccess) setState(() => _openFotos = refreshed.value!.fotos);
    final history = await _api.list(_studentId);
    if (!mounted || generation != _generation) return;
    if (history.isSuccess) setState(() => _history = history.value);
  }

  Future<void> _toggleFotos(String avaliacaoId) async {
    if (_openFotosId == avaliacaoId) {
      setState(() {
        _openFotosId = null;
        _openFotos = null;
      });
      return;
    }
    setState(() {
      _openFotosId = avaliacaoId;
      _openFotos = null;
    });
    final generation = _generation;
    final result = await _api.get(avaliacaoId);
    if (!mounted || generation != _generation || _openFotosId != avaliacaoId) return;
    setState(() {
      if (result.isSuccess) {
        _openFotos = result.value!.fotos;
      } else {
        _error = result.error;
      }
    });
  }

  Future<void> _removeFoto(String avaliacaoId, String fotoId) async {
    if (!await askConfirmation(context,
        title: 'Remover foto da avaliação',
        message: 'Confirma a remoção desta foto? Esta ação não pode ser desfeita.')) {
      return;
    }
    final generation = _generation;
    setState(() => _error = null);
    final result = await _api.removeFoto(avaliacaoId, fotoId);
    if (!mounted || generation != _generation) return;
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    await _refreshFotos(avaliacaoId);
  }

  Future<void> _deleteAssessment(String id) async {
    if (!await askConfirmation(context,
        title: 'Apagar avaliação',
        message: 'A avaliação, as medidas e as fotos dela serão apagadas. Esta ação não pode ser desfeita.',
        confirmLabel: 'Apagar')) {
      return;
    }
    final generation = _generation;
    setState(() {
      _error = null;
      _deletingId = id;
    });
    final result = await _api.delete(id);
    if (!mounted || generation != _generation) return;
    setState(() => _deletingId = null);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    if (_openFotosId == id) {
      _openFotosId = null;
      _openFotos = null;
    }
    final history = await _api.list(_studentId);
    if (!mounted || generation != _generation) return;
    if (history.isSuccess) setState(() => _history = history.value);
  }

  Future<void> _downloadPdf(String id) async {
    final generation = _generation;
    setState(() {
      _error = null;
      _downloadingId = id;
    });
    final result = await _api.downloadPdf(id);
    if (!mounted || generation != _generation) return;
    setState(() => _downloadingId = null);
    if (!result.isSuccess) {
      setState(() => _error = result.error);
      return;
    }
    try {
      await saveBytes(result.value!, 'avaliacao-$id.pdf', 'application/pdf');
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível salvar o PDF.');
    }
  }

  // --- salvar ---

  Future<void> _save() async {
    final generation = _generation;
    setState(() {
      _error = _info = null;
      _conflict = false;
      _saving = true;
    });

    // Nada herda da avaliação anterior (decisão de 25/10/2026): o que não foi medido vai vazio.
    const compositionKeys = [
      'weight', 'height', 'neck', 'shoulder', 'chest', 'waist', 'abdomen', 'hip', 'arm', 'thigh', 'calf',
      'skinfoldTriceps', 'skinfoldSubscapular', 'skinfoldChest', 'skinfoldAxilla', 'skinfoldSuprailiac',
      'skinfoldAbdominal', 'skinfoldThigh', 'armRight', 'armLeft', 'armContractedRight', 'armContractedLeft',
      'thighRight', 'thighLeft', 'calfRight', 'calfLeft',
    ];
    final composition = CompositionInput(
      weight: _d('weight'), height: _d('height'), neck: _d('neck'), shoulder: _d('shoulder'), chest: _d('chest'),
      waist: _d('waist'), abdomen: _d('abdomen'), hip: _d('hip'), arm: _d('arm'), thigh: _d('thigh'),
      calf: _d('calf'),
      skinfoldTriceps: _d('skinfoldTriceps'), skinfoldSubscapular: _d('skinfoldSubscapular'),
      skinfoldChest: _d('skinfoldChest'), skinfoldAxilla: _d('skinfoldAxilla'),
      skinfoldSuprailiac: _d('skinfoldSuprailiac'), skinfoldAbdominal: _d('skinfoldAbdominal'),
      skinfoldThigh: _d('skinfoldThigh'),
      armRight: _d('armRight'), armLeft: _d('armLeft'),
      armContractedRight: _d('armContractedRight'), armContractedLeft: _d('armContractedLeft'),
      thighRight: _d('thighRight'), thighLeft: _d('thighLeft'), calfRight: _d('calfRight'), calfLeft: _d('calfLeft'),
    );
    final hasComposition = compositionKeys.any((k) => _d(k) != null);

    // Prontidão é um estado do dia: não herda a última.
    final readiness = ReadinessInput(
        energyLevel: _i('energy'), fatigueLevel: _i('fatigue'), sorenessLevel: _i('soreness'),
        sleepHours: _d('sleep'), notes: _s('readinessNotes'));
    final hasReadiness = readiness.energyLevel != null || readiness.fatigueLevel != null ||
        readiness.sorenessLevel != null || readiness.sleepHours != null || readiness.notes != null;

    final physical = PhysicalInput(
      bloodPressure: _s('bloodPressure'), restingHeartRate: _i('restingHeartRate'),
      oxygenSaturation: _i('oxygenSaturation'),
      gripRight: _d('gripRight'), gripLeft: _d('gripLeft'),
      posteriorChainRight: _d('posteriorChainRight'), posteriorChainLeft: _d('posteriorChainLeft'),
      kneeExtensionRight: _d('kneeExtensionRight'), kneeExtensionLeft: _d('kneeExtensionLeft'),
      kneeFlexionRight: _d('kneeFlexionRight'), kneeFlexionLeft: _d('kneeFlexionLeft'),
      sitReachRight: _d('sitReachRight'), sitReachLeft: _d('sitReachLeft'),
      shoulderFlexRight: _d('shoulderFlexRight'), shoulderFlexLeft: _d('shoulderFlexLeft'),
      kneeFlexionScoreRight: _kneeScoreRight, kneeFlexionScoreLeft: _kneeScoreLeft,
      squatPlantar: _flag('squatPlantar'), squatKnee: _flag('squatKnee'),
      squatLumbar: _flag('squatLumbar'), squatScapular: _flag('squatScapular'),
      vo2Max: _d('vo2Max'), maxHeartRate: _i('maxHeartRate'), maxSpeed: _d('maxSpeed'),
      recoveryHeartRate: _i('recoveryHeartRate'), vo2Notes: _s('vo2Notes'),
      parecerGeral: _s('parecer'), direcionamento: _s('direcionamento'),
      isoDeadliftRight: _d('isoDeadliftRight'), isoDeadliftLeft: _d('isoDeadliftLeft'),
      isoKneeExtensionRight: _d('isoKneeExtensionRight'), isoKneeExtensionLeft: _d('isoKneeExtensionLeft'),
      isoKneeFlexionRight: _d('isoKneeFlexionRight'), isoKneeFlexionLeft: _d('isoKneeFlexionLeft'),
    );

    final medicamentos = [
      for (final m in _meds)
        if (m.nome.text.trim().isNotEmpty)
          MedicamentoInput(m.nome.text, m.dosagem.text.isEmpty ? null : m.dosagem.text,
              m.frequencia.text.isEmpty ? null : m.frequencia.text),
    ];
    final dores = [for (final d in _dores) DorInput(d.region, d.label, d.intensity, d.note)];
    final stages = <Vo2StageInput>[];
    for (final s in _stages) {
      final speed = parseDecimal(s.speed.text);
      if (speed == null || speed <= 0) continue;
      stages.add(Vo2StageInput(stages.length + 1, speed, int.tryParse(s.heartRate.text.trim()),
          int.tryParse(s.borg.text.trim())));
    }

    final editingId = _editingId;
    final result = editingId != null
        ? await _api.update(
            editingId,
            UpdateAvaliacaoRequest(
              expectedVersion: _editingVersion,
              objetivo: _s('objetivo'),
              contraindicacaoMedica: _flag('contraindicacao'),
              tratamentoMedicoRecente: _flag('tratamento'),
              cirurgias: _s('cirurgias'),
              observacoesGeraisSaude: _s('obsSaude'),
              patologias: _patologias.toList(),
              medicamentos: medicamentos,
              dores: dores,
              vo2Stages: stages,
              composition: hasComposition ? composition : null,
              readiness: hasReadiness ? readiness : null,
              physical: physical,
            ))
        : await _api.create(CreateAvaliacaoRequest(
            ownerId: _studentId,
            objetivo: _s('objetivo'),
            contraindicacaoMedica: _flag('contraindicacao'),
            tratamentoMedicoRecente: _flag('tratamento'),
            cirurgias: _s('cirurgias'),
            observacoesGeraisSaude: _s('obsSaude'),
            patologias: _patologias.toList(),
            medicamentos: medicamentos,
            dores: dores,
            vo2Stages: stages,
            composition: hasComposition ? composition : null,
            readiness: hasReadiness ? readiness : null,
            physical: physical,
          ));
    if (!mounted || generation != _generation) return;

    if (!result.isSuccess) {
      setState(() {
        _saving = false;
        _conflict = (result.error ?? '').toLowerCase().contains('alterada por outra');
        _error = _conflict
            ? 'Esta avaliação foi alterada em outra sessão. Recarregue antes de tentar novamente.'
            : result.error;
      });
      return;
    }

    // As fotos só podem ser gravadas agora, com a avaliação criada. Falha aqui não desfaz o salvo.
    final falhas = _photos.isEmpty ? 0 : await _uploadPhotos(result.value!.id);
    if (!mounted || generation != _generation) return;
    final action = editingId != null ? 'atualizada' : 'registrada';
    await _load(falhas == 0
        ? 'Avaliação $action.'
        : 'Avaliação $action, mas $falhas foto(s) não subiram. Anexe de novo pelo histórico.');
  }

  // --- tela ---

  static String _pct(double? v) => v == null ? '—' : '${fmtNum(v)}%';
  static String _fmt(double? v) => v == null ? '—' : fmtNum(v, decimals: 2);
  String _ph(String? last, String fallback) => (last ?? '').trim().isEmpty ? fallback : 'Última: $last';
  String _phN(double? last) => last == null ? '—' : 'Última: ${fmtNum(last)}';
  String _phNi(int? last) => last == null ? '—' : 'Última: $last';

  Widget _label(String text, [String? unit]) => Text.rich(
        TextSpan(children: [
          TextSpan(text: text),
          if (unit != null && unit.isNotEmpty)
            TextSpan(text: ' $unit', style: mono(context, size: 11.5, color: context.colors.textMuted)),
        ]),
        style: TextStyle(color: context.colors.textMuted, fontWeight: FontWeight.w600, fontSize: 14.4),
      );

  Widget _field(String key, {String? label, String? unit, String? hint, bool decimal = true, bool integer = false,
      int maxLines = 1}) {
    final field = AppTextField(
      controller: _c(key),
      hint: hint,
      decimal: decimal && !integer && maxLines == 1 && unit != null,
      numeric: integer,
      maxLines: maxLines,
      minLines: maxLines > 1 ? maxLines : null,
      enabled: !_viewing,
      onChanged: (_) => setState(() {}),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_label(label, unit), const SizedBox(height: 6), field],
    );
  }

  Widget _numField(String key, String label, {String? unit, String? hint, bool integer = false}) => _field(key,
      label: label, unit: unit ?? '', hint: hint, integer: integer);

  /// `.comp-grid` no celular: dois por linha.
  Widget _grid(List<Widget> children) => LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - AppSpace.x2) / 2;
          return Wrap(
            spacing: AppSpace.x2,
            runSpacing: AppSpace.x2,
            children: [for (final c in children) SizedBox(width: w, child: c)],
          );
        },
      );

  Widget _subTitle(String text, [String? unit]) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.x2, bottom: AppSpace.x1),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: text),
            if (unit != null)
              TextSpan(text: ' $unit', style: mono(context, size: 11.5, color: context.colors.textMuted)),
          ]),
          style: TextStyle(color: context.colors.text, fontWeight: FontWeight.w700),
        ),
      );

  Widget _check(String key, String label) => CheckboxRow(
        label: label,
        value: _flag(key),
        onChanged: _viewing ? null : (v) => setState(() => _flags[key] = v),
      );

  Widget _xButton(VoidCallback? onPressed, String label) => SizedBox(
        width: kMinTouch,
        height: kMinTouch,
        child: IconButton(
          tooltip: label,
          onPressed: onPressed,
          icon: AppIcon('xmark', size: 20, color: context.colors.text),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final children = <Widget>[
      if (_mode == _Mode.landing && !widget.embedded)
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: () => goBackTo(context, _backHref), child: const Text('← Voltar')),
        ),
      if (!widget.embedded) PageTitle('Avaliação Física — $_studentName'),
      if (_error != null)
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
          AlertBox(_error!),
          if (_conflict) ChipButton(onPressed: _load, child: const Text('Recarregar avaliação')),
        ]),
      if (_info != null) AlertBox(_info!, kind: AlertKind.info),
      if (_loading)
        const Skeleton(lines: 6)
      else
        ...switch (_mode) {
          _Mode.landing => _landing(context),
          _Mode.compare => [
              Align(
                alignment: Alignment.centerLeft,
                child: ChipButton(
                    onPressed: () => setState(() => _mode = _Mode.landing), child: const Text('← Voltar')),
              ),
              AssessmentComparison(history: _history ?? const []),
            ],
          _ => _form(context),
        },
    ];
    final content = [
      for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: AppSpace.x2), w],
    ];
    if (widget.embedded) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content);
    return ColoredBox(
      color: c.bg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.x3, AppSpace.x2, AppSpace.x3, AppSpace.x4),
        children: content,
      ),
    );
  }

  List<Widget> _landing(BuildContext context) {
    final history = _history;
    return [
      Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          // Quem se avalia em casa (balança e fita): a autoavaliação passo a passo.
          if (_isSelf && (_role == Roles.student || _role == Roles.personal))
            AppButton.primary(label: 'Fazer autoavaliação', onPressed: () => _go('/autoavaliacao')),
          // Profissional avaliando o aluno ou a si mesmo: o fluxo por seções, que retoma a em andamento.
          if (_usesPresencial)
            AppButton(
              kind: _isSelf && _role == Roles.personal ? AppButtonKind.secondary : AppButtonKind.primary,
              label: _presencialDraft ? 'Continuar avaliação' : 'Nova avaliação presencial',
              onPressed: () => _go('$_assessmentPath/presencial'),
            ),
          AppButton(
            label: 'Comparar',
            onPressed: history == null || history.length < 2 ? null : () => setState(() => _mode = _Mode.compare),
          ),
        ],
      ),
      if (history != null && history.length < 2)
        Text('A comparação libera a partir de duas avaliações registradas.',
            style: TextStyle(color: context.colors.textMuted)),
      _historyCard(context),
    ];
  }

  Widget _historyCard(BuildContext context) {
    final c = context.colors;
    final history = _history;
    return SectionCard(children: [
      const SectionTitle('Histórico de avaliações'),
      const SizedBox(height: AppSpace.x1),
      if (history == null || history.isEmpty)
        const EmptyState(compact: true, iconName: 'clipboard-check', description: 'Nenhuma avaliação registrada ainda.')
      else
        for (final (i, item) in history.indexed) ...[
          if (i > 0) Divider(height: 1, color: c.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.x1,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.x1,
                  runSpacing: 4,
                  children: [
                    Text.rich(TextSpan(children: [
                      TextSpan(text: fmtShortDate(item.assessedAt), style: mono(context, size: 16, color: c.text)),
                      TextSpan(
                          text: ' — ${(item.objetivo ?? '').trim().isEmpty ? 'sem objetivo' : item.objetivo}',
                          style: TextStyle(color: c.text)),
                      TextSpan(text: ' · ${item.createdByLabel}', style: TextStyle(color: c.textMuted)),
                    ])),
                    if (item.isSelfAssessment) const StatusBadge('Autoavaliação'),
                  ],
                ),
                Wrap(
                  spacing: AppSpace.x1,
                  runSpacing: AppSpace.x1,
                  children: [
                    // Ver vale para qualquer avaliação do histórico, seja quem for o autor.
                    ChipButton(
                      onPressed: _openingViewId != null ? null : () => _startView(item),
                      child: Text(_openingViewId == item.id ? 'Carregando...' : 'Ver'),
                    ),
                    if (!item.isSelfAssessment)
                      ChipButton(
                        onPressed: () => _go('$_assessmentPath/${item.id}/apresentacao'),
                        child: const Text('Apresentação'),
                      ),
                    if (item.canEdit)
                      ChipButton(
                        onPressed: _openingId != null ? null : () => _startEdit(item.id),
                        child: Text(_openingId == item.id ? 'Carregando...' : 'Editar'),
                      ),
                    // Sempre visível, mesmo com zero: sem isto, uma avaliação cujo envio de
                    // fotos falhou ficaria sem porta para anexar de novo.
                    ChipButton(
                      onPressed: () => _toggleFotos(item.id),
                      child: Text.rich(TextSpan(children: [
                        const TextSpan(text: 'Fotos ('),
                        TextSpan(text: '${item.fotoCount}', style: mono(context, size: 14, color: c.text)),
                        const TextSpan(text: ')'),
                      ])),
                    ),
                    ChipButton(
                      onPressed: _downloadingId == item.id ? null : () => _downloadPdf(item.id),
                      child: Text(_downloadingId == item.id ? 'Gerando...' : 'PDF'),
                    ),
                    // Só quem criou: a API aplica a mesma regra da edição.
                    if (item.canEdit)
                      ChipButton(
                        onPressed: _deletingId != null ? null : () => _deleteAssessment(item.id),
                        child: Text(_deletingId == item.id ? 'Apagando...' : 'Apagar'),
                      ),
                  ],
                ),
                if (_openFotosId == item.id) _savedPhotos(context, item),
              ],
            ),
          ),
        ],
    ]);
  }

  Widget _groupSelect() => AppSelect<String>(
        key: ValueKey('group$_photoGroup'),
        value: _photoGroup,
        options: [for (final g in _photoGroups) (g, g)],
        onChanged: (v) => setState(() => _photoGroup = v),
      );

  Widget _savedPhotos(BuildContext context, AvaliacaoSummary item) {
    final c = context.colors;
    final fotos = _openFotos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x1,
      children: [
        // Anexar depois: corrigir uma foto errada ou repor a que falhou no envio.
        if (item.canEdit) ...[
          _groupSelect(),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: 'Escolher fotos',
                onPressed: _uploadingFoto || (fotos?.length ?? 0) >= _maxPhotos
                    ? null
                    : () => _onExistingPhotosSelected(item.id),
              ),
              Text('${fotos?.length ?? 0} / $_maxPhotos', style: mono(context, color: c.textMuted)),
              if (_uploadingFoto) Text('Enviando...', style: TextStyle(color: c.textMuted)),
            ],
          ),
        ],
        if (fotos == null)
          const Skeleton(lines: 2)
        else if (fotos.isEmpty)
          Text('Nenhuma foto anexada.', style: TextStyle(color: c.textMuted))
        else
          _photoGrid([
            for (final foto in fotos)
              _photoTile(
                image: foto.url == null
                    ? Center(child: Text('Imagem indisponível.', style: TextStyle(color: c.textMuted)))
                    : _openable(Image.network(foto.url!, fit: BoxFit.cover, semanticLabel: foto.legenda ?? foto.grupo,
                        errorBuilder: (_, _, _) => const SizedBox.shrink()), () => _openSavedPhoto(foto)),
                group: foto.grupo,
                extra: [
                  if ((foto.legenda ?? '').trim().isNotEmpty)
                    Text(foto.legenda!, style: TextStyle(color: c.text, fontSize: 12.8)),
                  if (item.canEdit)
                    ChipButton(onPressed: () => _removeFoto(item.id, foto.id), child: const Text('Remover')),
                ],
              ),
          ]),
      ],
    );
  }

  Widget _openable(Widget image, VoidCallback onTap) => Semantics(
        button: true,
        label: 'Ampliar foto',
        child: GestureDetector(onTap: onTap, child: image),
      );

  /// `.photo-grid`: dois por linha no celular.
  Widget _photoGrid(List<Widget> tiles) => _grid(tiles);

  /// `.photo-item`: imagem de 112, grupo e o resto embaixo, com linha de 1 px.
  Widget _photoTile({required Widget image, required String group, List<Widget> extra = const []}) => Container(
        padding: const EdgeInsets.all(AppSpace.x1),
        decoration: BoxDecoration(
          border: Border.all(color: context.colors.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            SizedBox(height: 112, child: ClipRect(child: image)),
            Text(group, style: TextStyle(color: context.colors.textMuted, fontSize: 11.5)),
            ...extra,
          ],
        ),
      );

  List<Widget> _form(BuildContext context) {
    final c = context.colors;
    final last = _last;
    final lastComp = last?.composition;
    final lastPhys = last?.physical;
    return [
      if (_viewing) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: _cancelEdit, child: const Text('← Voltar')),
        ),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Visualizando a avaliação de '),
            if (last != null) TextSpan(text: fmtShortDate(last.assessedAt), style: mono(context, color: c.textMuted)),
            TextSpan(text: ' · ${_viewingAuthor ?? ''}'),
          ]),
          style: TextStyle(color: c.textMuted),
        ),
        if (last != null) AssessmentComments(assessment: last),
      ] else if (_editingId != null)
        MutedText('Editando a avaliação selecionada. Campos apagados serão salvos em branco.', size: 16)
      else if (last != null)
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Em cinza, o valor da última avaliação ('),
            TextSpan(text: fmtShortDate(last.assessedAt), style: mono(context, color: c.textMuted)),
            const TextSpan(
                text: '), só como referência: o que ficar em branco é salvo em branco. Os dados pessoais '
                    '(sexo, nascimento) ficam no perfil do aluno.'),
          ]),
          style: TextStyle(color: c.textMuted),
        ),

      SectionCard(children: [
        _field('objetivo', label: 'Objetivo', hint: _ph(last?.objetivo, 'Ex.: hipertrofia, emagrecimento...')),
      ]),

      SectionCard(children: [
        const SectionTitle('Questionário de Saúde'),
        const SizedBox(height: AppSpace.x1),
        _check('contraindicacao', 'Possui contraindicação médica para atividade física'),
        _check('tratamento', 'Tratamento médico/fisioterápico recente'),
        const SizedBox(height: AppSpace.x1),
        _field('cirurgias', label: 'Cirurgias anteriores', hint: _ph(last?.cirurgias, "Descreva ou 'Nenhuma'")),
        const SizedBox(height: AppSpace.x2),
        _field('obsSaude',
            label: 'Observações gerais de saúde',
            hint: _ph(last?.observacoesGeraisSaude, 'Informações relevantes...'),
            maxLines: 2),
        _subTitle('Patologias e condições'),
        for (final p in kPatologias)
          CheckboxRow(
            label: p.label,
            value: _patologias.contains(p.value),
            onChanged: _viewing
                ? null
                : (v) => setState(() => v ? _patologias.add(p.value) : _patologias.remove(p.value)),
          ),
        _subTitle('Medicamentos de uso contínuo'),
        for (final med in _meds)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.x1,
              children: [
                Row(children: [
                  Expanded(child: AppTextField(controller: med.nome, hint: 'Nome', enabled: !_viewing)),
                  _xButton(_viewing ? null : () => _removeMedication(med), 'Remover medicamento'),
                ]),
                Row(spacing: AppSpace.x1, children: [
                  Expanded(child: AppTextField(controller: med.dosagem, hint: 'Ex.: 50mg', enabled: !_viewing)),
                  Expanded(
                      child: AppTextField(controller: med.frequencia, hint: 'Ex.: 1× ao dia', enabled: !_viewing)),
                ]),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(
            onPressed: _viewing ? null : () => setState(() => _meds.add(_MedRow())),
            child: const Text('+ Adicionar medicamento'),
          ),
        ),
      ]),

      if (_fullForm)
        SectionCard(children: [
          const SectionTitle('Medidas em Repouso'),
          const SizedBox(height: AppSpace.x2),
          _grid([
            _field('bloodPressure',
                label: 'Pressão arterial', unit: 'mmHg', decimal: false, hint: _ph(lastPhys?.bloodPressure, 'Ex.: 120/80')),
            _numField('restingHeartRate', 'FC repouso',
                unit: 'bpm', integer: true, hint: _phNi(lastPhys?.restingHeartRate)),
            _numField('oxygenSaturation', 'Saturação O₂',
                unit: '%', integer: true, hint: _phNi(lastPhys?.oxygenSaturation)),
          ]),
        ]),

      SectionCard(children: [
        const SectionTitle('Composição Corporal'),
        _subTitle('Dados gerais'),
        _grid([
          _numField('weight', 'Peso', unit: 'kg', hint: _phN(lastComp?.weight)),
          _numField('height', 'Altura', unit: 'cm', hint: _phN(lastComp?.height)),
        ]),
        _subTitle('Circunferências', 'cm'),
        _grid([for (final (k, l, g) in _circumferences) _numField(k, l, hint: _phN(last == null ? null : g(last)))]),
        _subTitle('Dobras cutâneas — Pollock 7', 'mm'),
        _grid([for (final (k, l, g) in _skinfolds) _numField(k, l, hint: _phN(last == null ? null : g(last)))]),
        const SizedBox(height: AppSpace.x2),
        _results([
          (_fmt(previewImc(_d('weight'), _d('height'))), 'IMC (prévia)'),
          (_fmt(previewRcq(_d('waist'), _d('hip'))), 'RCQ (prévia)'),
          (_fmt(previewSkinfoldSum([for (final (k, _, _) in _skinfolds) _d(k)])), 'Soma 7 dobras (mm)'),
          (_pct(lastComp?.bodyFatPercent), '% Gordura (última)'),
        ]),
        const SizedBox(height: AppSpace.x1),
        const MutedText(
            '% de gordura, massa magra e massa gorda são calculadas ao salvar (Pollock 7 dobras · Siri), usando '
            'sexo e nascimento do perfil.',
            size: 11.5),
      ]),

      SectionCard(children: [
        const SectionTitle('Prontidão (check-in)'),
        const SizedBox(height: AppSpace.x2),
        _grid([
          _numField('energy', 'Energia', unit: '1–10', integer: true),
          _numField('fatigue', 'Fadiga', unit: '1–10', integer: true),
          _numField('soreness', 'Dor muscular', unit: '1–10', integer: true),
          _numField('sleep', 'Sono', unit: 'horas'),
        ]),
        const SizedBox(height: AppSpace.x2),
        _field('readinessNotes', label: 'Observações', hint: 'Como o aluno chegou...'),
      ]),

      if (_fullForm) ..._fullSections(context),

      // O mapa exige julgamento clínico: só no formulário completo.
      if (_fullForm)
        SectionCard(children: [
          const SectionTitle('Mapa de Dores'),
          const SizedBox(height: AppSpace.x2),
          IgnorePointer(
            ignoring: _viewing,
            child: BodyPainMap(pains: _dores, onChanged: () => setState(() {})),
          ),
        ]),

      if (_viewing)
        Align(alignment: Alignment.centerLeft, child: AppButton(label: 'Voltar', onPressed: _cancelEdit))
      else ...[
        _pendingPhotosCard(context),
        // Regra 2: o item do menu já fica em ferrugem nesta rota — o salvar não compete com ele.
        Wrap(
          spacing: AppSpace.x1,
          runSpacing: AppSpace.x1,
          children: [
            AppButton(
              label: _saving
                  ? 'Salvando...'
                  : _editingId == null
                      ? 'Salvar avaliação'
                      : 'Salvar alterações',
              onPressed: _saving ? null : _save,
            ),
            AppButton(label: 'Cancelar', onPressed: _saving ? null : _cancelEdit),
          ],
        ),
      ],
    ];
  }

  /// `.pollock-result`: números de prévia em mono, dois por linha.
  Widget _results(List<(String, String)> items) {
    final c = context.colors;
    return _grid([
      for (final (value, label) in items)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: mono(context, size: 20, color: c.text, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
            ],
          ),
        ),
    ]);
  }

  List<Widget> _fullSections(BuildContext context) {
    final c = context.colors;
    final lastPhys = _last?.physical;
    final head = TextStyle(color: c.textMuted, fontWeight: FontWeight.w600, fontSize: 13);
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2), child: w);
    return [
      SectionCard(children: [
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Força e Assimetria'),
            TextSpan(text: ' kg', style: mono(context, size: 11.5, color: c.textMuted)),
          ]),
          style: TextStyle(fontSize: 18.4, fontWeight: FontWeight.w800, color: c.text),
        ),
        const SizedBox(height: AppSpace.x1),
        Table(
          columnWidths: const {0: FlexColumnWidth(1.3), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth(0.8)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(horizontalInside: BorderSide(color: c.border)),
          children: [
            TableRow(children: [
              pad(Text('Teste', style: head)),
              pad(Text('Direita', style: head)),
              pad(Text('Esquerda', style: head)),
              pad(Text('Assimetria', style: head)),
            ]),
            for (final (label, key) in _strength)
              TableRow(children: [
                pad(Text(label, style: TextStyle(color: c.text, fontSize: 13.6))),
                pad(_field('${key}Right', unit: '')),
                pad(_field('${key}Left', unit: '')),
                pad(Text(_pct(asymmetry(_d('${key}Right'), _d('${key}Left'))),
                    style: mono(context, size: 13.6, color: c.text))),
              ]),
          ],
        ),
      ]),

      SectionCard(children: [
        const SectionTitle('Mobilidade e Flexibilidade'),
        _subTitle('Sentar e alcançar', 'cm'),
        _grid([
          _numField('sitReachRight', 'Direita', hint: _phN(lastPhys?.sitReachRight)),
          _numField('sitReachLeft', 'Esquerda', hint: _phN(lastPhys?.sitReachLeft)),
        ]),
        _subTitle('Flexibilidade de ombros', 'cm (negativo = faltou)'),
        _grid([
          _numField('shoulderFlexRight', 'Direita', hint: _phN(lastPhys?.shoulderFlexRight)),
          _numField('shoulderFlexLeft', 'Esquerda', hint: _phN(lastPhys?.shoulderFlexLeft)),
        ]),
        _subTitle('Flexão de joelho', 'score 0–4'),
        _grid([
          _scoreSelect('Direita', _kneeScoreRight, (v) => _kneeScoreRight = v),
          _scoreSelect('Esquerda', _kneeScoreLeft, (v) => _kneeScoreLeft = v),
        ]),
        _subTitle('Mobilidade em cócoras', 'marque o que foi mantido'),
        _check('squatPlantar', 'Apoio plantar preservado'),
        _check('squatKnee', 'Flexão de joelho > 90°'),
        _check('squatLumbar', 'Manteve a curvatura lombar'),
        _check('squatScapular', 'Manteve a retração escapular'),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Pontuação cócoras: '),
            TextSpan(
              text: '${['squatPlantar', 'squatKnee', 'squatLumbar', 'squatScapular'].where(_flag).length}/4',
              style: mono(context, size: 12.5, color: c.text, weight: FontWeight.w700),
            ),
          ]),
          style: TextStyle(color: c.textMuted, fontSize: 12.5),
        ),
      ]),

      SectionCard(children: [
        const SectionTitle('Cardiorrespiratório — VO₂'),
        const SizedBox(height: AppSpace.x2),
        _grid([
          _numField('vo2Max', 'VO₂ máx', unit: 'ml/kg/min', hint: _phN(lastPhys?.vo2Max)),
          _numField('maxHeartRate', 'FC máxima', unit: 'bpm', integer: true, hint: _phNi(lastPhys?.maxHeartRate)),
          _numField('maxSpeed', 'Velocidade máx', unit: 'km/h', hint: _phN(lastPhys?.maxSpeed)),
          _numField('recoveryHeartRate', 'FC recuperação 1min',
              unit: 'bpm', integer: true, hint: _phNi(lastPhys?.recoveryHeartRate)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _label('Delta FC', 'bpm'),
              const SizedBox(height: 6),
              // Calculado (máxima − recuperação): campo desabilitado, como no APP.
              Container(
                constraints: const BoxConstraints(minHeight: kMinTouch),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(_fmt(_deltaFc()), style: mono(context, size: 16, color: c.textMuted)),
              ),
            ],
          ),
        ]),
        _subTitle('Estágios do teste', 'rampa · 1% inclinação'),
        Row(children: [
          SizedBox(width: 24, child: Text('#', style: head)),
          Expanded(child: Text('Vel. (km/h)', style: head)),
          const SizedBox(width: 4),
          Expanded(child: Text('FC (bpm)', style: head)),
          const SizedBox(width: 4),
          Expanded(child: Text('BORG', style: head)),
          SizedBox(width: 48, child: Text('VO₂ est.', style: head)),
          const SizedBox(width: kMinTouch),
        ]),
        const SizedBox(height: 4),
        for (final (i, stage) in _stages.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.x1),
            child: Row(children: [
              SizedBox(width: 24, child: Text('${i + 1}', style: mono(context, color: c.text))),
              Expanded(
                  child: AppTextField(
                      controller: stage.speed,
                      decimal: true,
                      enabled: !_viewing,
                      onChanged: (_) => setState(() {}))),
              const SizedBox(width: 4),
              Expanded(child: AppTextField(controller: stage.heartRate, numeric: true, enabled: !_viewing)),
              const SizedBox(width: 4),
              Expanded(child: AppTextField(controller: stage.borg, numeric: true, enabled: !_viewing)),
              SizedBox(
                width: 48,
                child: Text(_fmt(vo2Estimate(parseDecimal(stage.speed.text))),
                    textAlign: TextAlign.center, style: mono(context, size: 13.6, color: c.text)),
              ),
              _xButton(_viewing ? null : () => _removeStage(stage), 'Remover estágio'),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: ChipButton(onPressed: _viewing ? null : _addStage, child: const Text('+ Adicionar estágio')),
        ),
        const SizedBox(height: AppSpace.x1),
        _field('vo2Notes', label: 'Observações do teste', hint: 'Motivo de interrupção, RPE geral...'),
      ]),

      SectionCard(children: [
        const SectionTitle('Parecer Final e Direcionamento'),
        const SizedBox(height: AppSpace.x2),
        _field('parecer', label: 'Parecer geral', hint: 'Parecer da avaliação...', maxLines: 4),
        const SizedBox(height: AppSpace.x2),
        _field('direcionamento',
            label: 'Direcionamento técnico', hint: 'Encaminhamentos, prioridades de treino...', maxLines: 3),
      ]),
    ];
  }

  double? _deltaFc() {
    final max = _i('maxHeartRate') ?? _last?.physical?.maxHeartRate;
    final rec = _i('recoveryHeartRate') ?? _last?.physical?.recoveryHeartRate;
    return max == null || rec == null ? null : (max - rec).toDouble();
  }

  Widget _scoreSelect(String label, int? value, ValueChanged<int?> set) => AppSelect<int?>(
        key: ValueKey('$label$value'),
        label: label,
        value: value,
        options: [(null, '—'), for (var i = 0; i <= 4; i++) (i, '$i')],
        onChanged: _viewing ? null : (v) => setState(() => set(v)),
      );

  Widget _pendingPhotosCard(BuildContext context) {
    final c = context.colors;
    return SectionCard(children: [
      const SectionTitle('Fotos'),
      const SizedBox(height: AppSpace.x1),
      // As fotos só podem ser gravadas depois que a avaliação existe: a tela acumula aqui e
      // sobe tudo logo após o Salvar.
      Text.rich(
        TextSpan(children: [
          const TextSpan(
              text: 'Entram no laudo em PDF e ficam guardadas na avaliação. São enviadas ao salvar. Limite: '),
          TextSpan(text: '$_maxPhotos', style: mono(context, size: 12.5, color: c.textMuted)),
          const TextSpan(text: ' fotos.'),
        ]),
        style: TextStyle(color: c.textMuted, fontSize: 12.5),
      ),
      const SizedBox(height: AppSpace.x1),
      _groupSelect(),
      const SizedBox(height: AppSpace.x1),
      Wrap(
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppButton(label: 'Escolher fotos', onPressed: _photos.length >= _maxPhotos ? null : _onPhotosSelected),
          Text('${_photos.length} / $_maxPhotos', style: mono(context, color: c.textMuted)),
        ],
      ),
      if (_photos.isNotEmpty) ...[
        const SizedBox(height: AppSpace.x2),
        _photoGrid([
          for (final (i, p) in _photos.indexed)
            _photoTile(
              image: _openable(Image.memory(p.bytes, fit: BoxFit.cover, semanticLabel: 'foto'), () => _openPendingPhoto(i)),
              group: p.group,
              extra: [
                AppTextField(controller: p.caption, hint: 'Legenda'),
                ChipButton(onPressed: () => _removePendingPhoto(p), child: const Text('Remover')),
              ],
            ),
        ]),
      ],
    ]);
  }
}
