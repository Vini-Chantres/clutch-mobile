import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/api_client.dart';
import '../../../api/assessment_api.dart';
import '../../../api/links_api.dart';
import '../../../api/user_api.dart';
import '../../../app/format.dart';
import '../../../assessment/assessment_models.dart';
import '../../../assessment/self_assessment.dart';
import '../../../auth/models.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/assessment/body_pain_map.dart';
import '../../../widgets/assessment/photo_cropper.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/feedback.dart';
import '../../../widgets/form.dart' show parseDecimal;
import '../../../widgets/nutrition/measure_ruler.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/training/muscle_body_map.dart';
import '../../home/home_widgets.dart' show kWeekdayAbbrPt;
import 'self_widgets.dart';

/// `Autoavaliacao.razor` (`/autoavaliacao`): um assunto por tela, pensada para o celular.
/// Grava no mesmo histórico das avaliações, com a origem Autoavaliação. Enquanto não chega ao
/// resultado é uma avaliação NÃO FINALIZADA: o passo a passo vai como rascunho (JSON) e as fotos
/// já se prendem a ela; medidas e prontidão só viram registro ao finalizar.
/// Query: `retroativa` (admin, em nome do aluno) e `aluno`.
class AutoavaliacaoPage extends StatefulWidget {
  const AutoavaliacaoPage({super.key, this.retroativa, this.aluno});

  final String? retroativa, aluno;

  @override
  State<AutoavaliacaoPage> createState() => _AutoavaliacaoPageState();
}

/// Acende no boneco a região da medida, pelos mesmos nomes de máscara do mapa de dor
/// (frente/costas e lado da imagem espelhado na frente).
bool selfMeasureLights(String mask, SelfMeasure m) {
  final front = mask.startsWith('frente-');
  final imageLeft = mask.endsWith('esquerdo') || mask.endsWith('esquerda');
  final side = (front ? !imageLeft : imageLeft) ? 'esq' : 'dir';
  bool has(List<String> parts) => parts.any(mask.contains);
  switch (m.key) {
    case 'pescoco':
      return has(['pescoco']);
    case 'cintura':
      return has(['abdominal-superior', 'obliquo']);
    case 'abdomen':
      return has(['abdominal-medio', 'abdominal-inferior']);
    case 'quadril':
      return mask == 'frente-pelve' || has(['gluteo']);
    case 'peito':
      return has(['peitoral']);
  }
  if (m.side != side) return false;
  return switch (m.key) {
    'braco_d' || 'braco_e' => (has(['biceps']) && !has(['femoral'])) || has(['triceps']),
    'coxa_d' || 'coxa_e' => has(['vasto', 'reto-femoral', 'biceps-femoral', 'semitendinoso']),
    'pant_d' || 'pant_e' => has(['gastrocnemio', 'soleo']),
    _ => false,
  };
}

const _stepNames = ['Saúde', 'Peso', 'Medidas', 'Fotos', 'Como está', 'Resultado'];
const _poses = ['Frente', 'Lado', 'Costas'];
const _photoGroup = 'Composição Corporal';
const _maxPhotoBytes = 10 * 1024 * 1024;

class _AutoavaliacaoPageState extends State<AutoavaliacaoPage> {
  late final ApiClient _client = context.read<ApiClient>();
  late final _api = AssessmentApi(_client);
  final _scroll = ScrollController();

  bool _loading = true, _busy = false;
  String? _error;
  AuthUser? _me;
  String? _personal;
  Avaliacao? _last;
  String? _draftId;
  bool _finalized = false;
  Avaliacao? _result;
  List<AvaliacaoFoto> _fotos = const [];
  // Há fornecedor da estimativa pela foto? Sem ele a opção BETA nem aparece.
  bool _photoEstimateAvailable = false;
  SelfAssessmentDraft _d = SelfAssessmentDraft();
  String? _uploading;

  int get _step => _d.step;
  bool get _female => _d.sex == 'female';
  bool get _re => _last?.composition != null;
  String get _lastDate => _last == null ? '' : fmtDayMonth(_last!.assessedAt);
  List<SelfMeasure> get _order => SelfAssessmentCatalog.order(_female);
  SelfMeasure get _currentMeasure => _order.where((m) => m.key == _d.measureKey).firstOrNull ?? _order.first;
  int get _measurePosition => _order.indexWhere((m) => m.key == _currentMeasure.key);
  String get _firstName => _firstWord(_me?.username) ?? '';
  String get _doneHref => widget.retroativa != null ? '/admin/users/${widget.aluno}' : '/avaliacao';

  static String? _firstWord(String? s) => s?.split(' ').where((p) => p.isNotEmpty).firstOrNull;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    if (widget.retroativa != null) AssessmentActingContext.instance.retroactiveId = null;
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final retro = widget.retroativa;
    AuthUser me;
    // Retroativa do admin: o "eu" é o aluno, e o rascunho já existe (aberto em nome dele).
    if (retro != null) {
      AssessmentActingContext.instance.retroactiveId = retro;
      final aluno = widget.aluno;
      final context = aluno == null
          ? null
          : await _client.call('GET', 'api/admin/users/$aluno/avaliacao-retroativa',
              parse: (d) => AuthUser.fromJson((d as Map<String, dynamic>)['student'] as Map<String, dynamic>));
      if (!mounted) return;
      if (context == null || !context.isSuccess) {
        setState(() {
          _error = context?.error ?? 'Aluno não informado.';
          _loading = false;
        });
        return;
      }
      me = context.value!;
    } else {
      final result = await UserApi(_client).getMe();
      if (!mounted) return;
      if (!result.isSuccess) {
        setState(() {
          _error = result.error;
          _loading = false;
        });
        return;
      }
      me = result.value!;
    }
    _me = me;

    final latest = await _api.getLatest(me.id);
    _last = latest.isSuccess ? latest.value : null;

    if (me.role == 'student') {
      // Nome do personal nos textos: o primeiro vínculo aceito. Sem personal, os textos falam
      // do histórico do próprio aluno e nenhum nome aparece.
      final links = await LinksApi(_client).listTrainerStudent();
      final accepted = (links.value ?? const <CareLink>[])
          .where((l) => l.status == 'accepted' && l.studentId == me.id)
          .toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
      _personal = accepted.isEmpty ? null : _firstWord(accepted.first.trainerName);
    }

    var d = SelfAssessmentDraft()
      ..sex = me.biologicalSex
      ..height = me.height?.toDouble() ?? _last?.composition?.height ?? 170
      ..weight = _last?.composition?.weight ?? 70;

    final draft = retro != null ? await _api.get(retro) : await _api.getSelfDraft();
    if (draft.isSuccess && draft.value != null) {
      final open = draft.value!;
      _draftId = open.id;
      _fotos = open.fotos;
      _photoEstimateAvailable = open.photoEstimateAvailable;
      if ((open.draftData ?? '').trim().isNotEmpty) {
        // Rascunho de uma versão antiga do app: recomeça do passo 1, fotos ficam.
        d = SelfAssessmentDraft.tryParse(open.draftData) ?? (d..step = 1);
      }
    }
    if (!mounted) return;
    setState(() {
      _d = d;
      _loading = false;
    });
  }

  // ---------------- Navegação e rascunho ----------------

  Future<void> _begin() async {
    // Rascunho já aberto (a retroativa do admin): só começa os passos.
    if (_draftId != null) {
      await _goTo(1);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final started = await _api.startSelfAssessment();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!started.isSuccess) {
      setState(() => _error = started.error);
      return;
    }
    _draftId = started.value!.id;
    _fotos = started.value!.fotos;
    _photoEstimateAvailable = started.value!.photoEstimateAvailable;
    await _goTo(1);
  }

  Future<void> _goTo(int step) async {
    setState(() {
      _d.step = step;
      if (step == 3 && _d.measureKey == null) _d.measureKey = _order.first.key;
    });
    await _saveDraft();
    _toTop();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Salva o passo a passo a cada avanço. Depois de finalizada não há rascunho.
  Future<void> _saveDraft() async {
    final id = _draftId;
    if (id == null || _finalized) return;
    final saved = await _api.saveDraft(id, _d.serialize());
    if (!saved.isSuccess && mounted) setState(() => _error = saved.error);
  }

  Future<void> _back() async {
    if (_step == 3 && _measurePosition > 0) {
      setState(() => _d.measureKey = _order[_measurePosition - 1].key);
      return;
    }
    if (_step > 1) await _goTo(_step - 1);
    if (_step == 3) setState(() => _d.measureKey = _order.last.key);
  }

  // O progresso já está salvo: sair só volta para o início, onde aparece "Continuar".
  void _leave() => context.go(widget.retroativa != null ? _doneHref : _finalized ? '/avaliacao' : '/inicio');

  Future<void> _startOrResume() async {
    if (_draftId == null) {
      await _begin();
      return;
    }
    // Retomando: volta ao passo onde parou (no mínimo o 1).
    await _goTo(math.max(1, _d.step));
  }

  void _edit(VoidCallback f) => setState(f);

  // ---------------- Medidas ----------------

  double _measureValue(SelfMeasure m) => _d.measures[m.key] ?? _lastMeasure(m.key) ?? m.defaultValue;

  void _setMeasure(SelfMeasure m, double v) {
    _d.measures[m.key] = v;
    _d.done.add(m.key);
    _d.skipped.remove(m.key);
  }

  Future<void> _nextMeasure(bool skip) async {
    final m = _currentMeasure;
    setState(() {
      if (skip) {
        _d.skipped.add(m.key);
        _d.done.remove(m.key);
      } else {
        _setMeasure(m, _measureValue(m));
      }
    });
    if (_measurePosition < _order.length - 1) {
      setState(() => _d.measureKey = _order[_measurePosition + 1].key);
      await _saveDraft();
      _toTop();
    } else if (_finalized) {
      // Voltou do resultado para completar: salva de novo e mostra o resultado.
      await _finish();
    } else {
      await _goTo(4);
    }
  }

  Future<void> _skipExtras() async {
    setState(() {
      for (final x in _order.where((x) => !SelfAssessmentCatalog.isEssential(x, _female) && !_d.done.contains(x.key))) {
        _d.skipped.add(x.key);
      }
    });
    await _goTo(4);
  }

  double? _lastMeasure(String key) {
    final c = _last?.composition;
    return switch (key) {
      'pescoco' => c?.neck,
      'cintura' => c?.waist,
      'abdomen' => c?.abdomen,
      'quadril' => c?.hip,
      'peito' => c?.chest,
      'braco_d' => c?.armRight ?? c?.arm,
      'braco_e' => c?.armLeft ?? c?.arm,
      'coxa_d' => c?.thighRight ?? c?.thigh,
      'coxa_e' => c?.thighLeft ?? c?.thigh,
      'pant_d' => c?.calfRight ?? c?.calf,
      'pant_e' => c?.calfLeft ?? c?.calf,
      _ => null,
    };
  }

  // ---------------- Fotos ----------------

  AvaliacaoFoto? _photoOf(String pose) => _fotos
      .where((f) => f.grupo == _photoGroup && (f.legenda ?? '').toLowerCase() == pose.toLowerCase())
      .lastOrNull;

  bool get _hasEstimatePhotos => _photoOf('Frente') != null && _photoOf('Lado') != null;

  // A foto passa pelo enquadramento (3:4, zoom, girar) antes de subir.
  Future<void> _pickPhoto(String pose) async {
    setState(() => _error = null);
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, maxHeight: 1280);
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível ler a foto.');
      return;
    }
    if (file == null || !mounted) return;
    if (await file.length() > _maxPhotoBytes) {
      setState(() => _error = 'A foto passa de 10 MB.');
      return;
    }
    final source = await file.readAsBytes();
    if (!mounted) return;
    final cropped = await showPhotoCropper(context, source: source, title: pose.toLowerCase());
    if (cropped == null || !mounted) return;
    final id = _draftId;
    if (id == null) return;
    setState(() {
      _error = null;
      _uploading = pose;
    });
    try {
      // Uma foto por pose: a nova troca a anterior.
      final previous = _photoOf(pose);
      if (previous != null) await _api.removeFoto(id, previous.id);
      final added = await _api.addFoto(id, cropped, kCropContentType, '${pose.toLowerCase()}.png', _photoGroup, pose);
      if (!added.isSuccess && mounted) setState(() => _error = added.error);
      final fresh = await _api.get(id);
      if (fresh.isSuccess && mounted) setState(() => _fotos = fresh.value!.fotos);
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  // ---------------- Finalizar ----------------

  Future<void> _finish() async {
    final id = _draftId;
    final me = _me;
    if (id == null || me == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Sem sexo no perfil a fórmula não sai: grava o que o aluno escolheu.
      if (me.biologicalSex == null && _d.sex != null && widget.retroativa == null) {
        final profile = await UserApi(_client).updateProfile(
            biologicalSex: _d.sex, dateOfBirth: me.dateOfBirth, whatsapp: me.whatsapp, socialLinks: me.socialLinks);
        if (profile.isSuccess) _me = profile.value;
      }
      final current = await _api.get(id);
      if (!mounted) return;
      if (!current.isSuccess) {
        setState(() => _error = current.error);
        return;
      }
      final saved = await _api.update(id, _buildRequest(current.value!.version));
      if (!mounted) return;
      if (!saved.isSuccess) {
        setState(() => _error = saved.error);
        return;
      }
      setState(() {
        _finalized = true;
        _result = saved.value;
        _d.step = 6;
      });
      _toTop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  UpdateAvaliacaoRequest _buildRequest(int version) {
    String? cut(String? text, int max) {
      final t = text?.trim() ?? '';
      return t.isEmpty ? null : t.substring(0, math.min(t.length, max));
    }

    double? m(String key) => _d.measured(key);
    final re = _re;
    // Reavaliação não repergunta condições e remédios: eles seguem da última avaliação, e o que
    // mudou vai nas observações.
    final patologias = re ? [..._last!.patologias] : [..._d.conditions];
    final remedio = cut(_d.remedioText, 150);
    final medicamentos = re
        ? [for (final x in _last!.medicamentos) MedicamentoInput(x.nome, x.dosagem, x.frequencia)]
        : _d.remedio && remedio != null
            ? [MedicamentoInput(remedio, null, 'Todo dia')]
            : <MedicamentoInput>[];
    final composition = CompositionInput(
      weight: _d.weight, height: _d.height, neck: m('pescoco'), chest: m('peito'), waist: m('cintura'),
      abdomen: m('abdomen'), hip: m('quadril'),
      armRight: m('braco_d'), armLeft: m('braco_e'), thighRight: m('coxa_d'), thighLeft: m('coxa_e'),
      calfRight: m('pant_d'), calfLeft: m('pant_e'),
      scaleBodyFat: _d.scale ? _d.scaleFat : null, scaleMuscleMass: _d.scale ? _d.scaleMuscle : null,
      scaleWater: _d.scale ? _d.scaleWater : null, scaleVisceralFat: _d.scale ? _d.scaleVisceral : null,
    );
    return UpdateAvaliacaoRequest(
      expectedVersion: version,
      objetivo: SelfAssessmentCatalog.goals.where((g) => g.key == _d.goal).firstOrNull?.label,
      contraindicacaoMedica: _d.medico,
      tratamentoMedicoRecente: !re && _d.cirurgia,
      cirurgias: re ? null : (_d.cirurgia ? cut(_d.cirurgiaText, 200) : null),
      observacoesGeraisSaude: re && _d.mudou ? cut(_d.mudouText, 200) : null,
      patologias: patologias,
      medicamentos: medicamentos,
      dores: [for (final p in _d.pains.where((p) => p.intensity > 0)) DorInput(p.region, p.label, p.intensity, p.note)],
      composition: composition,
      readiness: ReadinessView(
          energyLevel: _d.energy, fatigueLevel: _d.fatigue, sorenessLevel: _d.soreness, sleepHours: _d.sleep,
          notes: cut(_d.note, 500)),
      finalize: true,
      photoEstimateConsent: _photoEstimateAvailable && _d.photoEstimate && _d.photoConsent && _hasEstimatePhotos
          ? SelfAssessmentCatalog.photoConsentVersion
          : null,
    );
  }

  Future<void> _completeMeasures() async {
    // Já finalizada: completar edita a mesma avaliação (sem rascunho).
    setState(() {
      _d.step = 3;
      _d.measureKey = _order
              .where((m) => SelfAssessmentCatalog.isEssential(m, _female) && !_d.done.contains(m.key))
              .firstOrNull
              ?.key ??
          _order.first.key;
    });
    _toTop();
  }

  // ---------------- Tela ----------------

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = _step;
    final backHidden = step == 0 || step == 6 || _busy;
    return Column(
      children: [
        // `.sa-bar`: fixa no topo.
        Container(
          color: c.bg,
          padding: const EdgeInsets.fromLTRB(AppSpace.x1, AppSpace.x1, AppSpace.x1, AppSpace.x1),
          child: Row(
            spacing: AppSpace.x1,
            children: [
              IgnorePointer(
                ignoring: backHidden,
                child: Opacity(
                  opacity: backHidden ? 0 : 1,
                  child: IconButton(
                    tooltip: 'Voltar',
                    constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
                    onPressed: backHidden ? null : _back,
                    icon: AppIcon('page-left', color: c.text),
                  ),
                ),
              ),
              Expanded(
                child: Text(step == 0 ? 'Autoavaliação' : _stepNames[step - 1],
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              IconButton(
                tooltip: 'Sair',
                constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
                onPressed: _leave,
                icon: AppIcon('xmark', color: c.text),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x2),
            children: [
              if (step > 0 && step < 6) ..._progress(context),
              if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
              if (_loading)
                const Skeleton(lines: 6)
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.x2,
                  children: switch (step) {
                    0 => _intro(context),
                    1 => _health(context),
                    2 => _weight(context),
                    3 => _measuresStep(context),
                    4 => _photosStep(context),
                    5 => _readiness(context),
                    _ => _resultStep(context),
                  },
                ),
            ],
          ),
        ),
        if (!_loading)
          // `.sa-foot`: fixo embaixo, linha de 1 px em cima.
          Container(
            decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.border))),
            padding: const EdgeInsets.all(AppSpace.x2),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: _foot(context)),
          ),
      ],
    );
  }

  List<Widget> _progress(BuildContext context) {
    final c = context.colors;
    final step = _step;
    return [
      ExcludeSemantics(
        child: Row(spacing: 4, children: [
          for (var i = 1; i <= 6; i++)
            Expanded(
              child: Opacity(
                opacity: i == step ? 0.55 : 1,
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? c.accent : c.raise,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          saEyebrow(context, 'Passo $step de 6'),
          saEyebrow(context, step == 3 ? 'medida ${_measurePosition + 1} de ${_order.length}' : _stepNames[step - 1]),
        ],
      ),
      const SizedBox(height: AppSpace.x2),
    ];
  }

  Widget _heading(BuildContext context, String title, String lead, {String? eyebrow}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) saEyebrow(context, eyebrow),
          const SizedBox(height: 4),
          Text(title, style: saH1(context)),
          const SizedBox(height: 4),
          Text(lead, style: saLead(context)),
        ],
      );

  // ---------------- Passo 0: abertura ----------------

  List<Widget> _intro(BuildContext context) {
    final c = context.colors;
    Widget need(String svg, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(AppSpace.x1, AppSpace.x2, AppSpace.x1, AppSpace.x1),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(children: [
              saStroke(svg, size: 32, color: c.accentHover, viewBox: '0 0 36 36'),
              const SizedBox(height: AppSpace.x1),
              Text(label, textAlign: TextAlign.center, style: TextStyle(color: c.sand, fontSize: 12)),
            ]),
          ),
        );
    Widget tip(int n, InlineSpan text) => Row(
          spacing: AppSpace.x1,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text('$n', style: mono(context, size: 12, weight: FontWeight.w700, color: c.accentHover)),
            ),
            Expanded(child: Text.rich(text, style: TextStyle(color: c.text, fontSize: 13))),
          ],
        );
    const b = TextStyle(fontWeight: FontWeight.w700);
    return [
      _heading(
        context,
        _re ? 'Hora de ver o que mudou, $_firstName' : 'Vamos medir seu ponto de partida, $_firstName',
        '6 passos, uns 7 minutos. ${_personal != null ? '$_personal recebe tudo e compara com as próximas.' : 'Fica no seu histórico para comparar com as próximas.'}',
        eyebrow: _re ? 'Última em $_lastDate' : 'Seu ponto de partida',
      ),
      Row(spacing: 4, children: [
        for (final n in _stepNames)
          Expanded(
            child: Column(children: [
              Container(
                height: 4,
                decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
              const SizedBox(height: AppSpace.x1),
              Text(n, textAlign: TextAlign.center, style: TextStyle(color: c.textMuted, fontSize: 10)),
            ]),
          ),
      ]),
      SaCard(children: [
        Text('Você vai precisar de', style: saH2(context)),
        const SizedBox(height: 4),
        Row(spacing: AppSpace.x1, crossAxisAlignment: CrossAxisAlignment.start, children: [
          need("<rect x='5' y='7' width='26' height='24' rx='5'/><path d='M12 15a6 6 0 0 1 12 0M18 15l3-3'/>", 'Balança'),
          need("<circle cx='15' cy='17' r='9'/><circle cx='15' cy='17' r='3'/><path d='M24 17h8v6H15M20 23v-3M25 23v-3M30 23v-3'/>",
              'Fita métrica'),
          need("<rect x='11' y='4' width='14' height='26' rx='3'/><path d='M16 26h4M8 32h20'/>", 'Celular apoiado'),
        ]),
      ]),
      SaCard(children: [
        Text('Para comparar certo', style: saH2(context)),
        const SizedBox(height: 4),
        tip(1, const TextSpan(children: [
          TextSpan(text: 'De manhã, '),
          TextSpan(text: 'antes de comer', style: b),
          TextSpan(text: ' e depois de ir ao banheiro'),
        ])),
        tip(2, const TextSpan(children: [
          TextSpan(text: 'Roupa justa ou íntima, '),
          TextSpan(text: 'sempre a mesma', style: b),
        ])),
        tip(3, const TextSpan(text: 'Sem treinar antes: o músculo incha e a medida engana')),
        if (_re) tip(4, const TextSpan(text: 'Mesma balança e mesma fita da última vez')),
      ]),
    ];
  }

  // ---------------- Passo 1: saúde ----------------

  List<Widget> _health(BuildContext context) {
    final c = context.colors;
    final p = _personal;
    return [
      _heading(context, _re ? 'Algo mudou na sua saúde?' : 'Conte um pouco sobre você',
          p != null ? 'Ajuda $p a ajustar seu treino com segurança.' : 'Ajuda a ajustar seu treino com segurança.'),
      SaCard(children: [
        Text('Seu objetivo ${_re ? 'agora' : 'principal'}', style: saH2(context)),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpace.x1,
          crossAxisSpacing: AppSpace.x1,
          childAspectRatio: 2.4,
          children: [
            for (final g in SelfAssessmentCatalog.goals)
              _SelectBlock(
                selected: _d.goal == g.key,
                onTap: () => _edit(() => _d.goal = g.key),
                child: Text(g.label, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ]),
      SaCard(children: [
        Text('Sente dor em algum lugar?', style: saH2(context)),
        Text('Toque no corpo onde dói ou incomoda e dê uma nota de 0 a 10.', style: saSmall(context)),
        BodyPainMap(pains: _d.pains, onChanged: () => setState(() {})),
        if (_d.pains.isNotEmpty)
          Text(p != null ? '$p vai adaptar os exercícios que forçam essas regiões.' : 'Os treinos vão evitar forçar essas regiões.',
              style: saSmall(context)),
      ]),
      SaCard(children: [
        if (_re)
          _YesNo(
            label: 'Algo mudou desde $_lastDate?',
            value: _d.mudou,
            onChanged: (v) => _edit(() => _d.mudou = v),
            placeholder: 'Remédio novo, cirurgia, diagnóstico, gravidez…',
            text: _d.mudouText,
            onText: (t) => _d.mudouText = t,
            first: true,
          )
        else ...[
          Text('Tem alguma destas condições?', style: saH2(context)),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (final x in kPatologias)
              _Chip(
                label: x.label,
                selected: _d.conditions.contains(x.value),
                onTap: () => _edit(() {
                  if (!_d.conditions.remove(x.value)) _d.conditions.add(x.value);
                }),
              ),
          ]),
          const SizedBox(height: AppSpace.x1),
          _YesNo(
            label: 'Usa remédio todo dia?',
            value: _d.remedio,
            onChanged: (v) => _edit(() => _d.remedio = v),
            placeholder: 'Qual e a dose',
            text: _d.remedioText,
            onText: (t) => _d.remedioText = t,
          ),
          _YesNo(
            label: 'Fez cirurgia ou tratamento recente?',
            value: _d.cirurgia,
            onChanged: (v) => _edit(() => _d.cirurgia = v),
            placeholder: 'O que e quando',
            text: _d.cirurgiaText,
            onText: (t) => _d.cirurgiaText = t,
          ),
        ],
        _YesNo(label: 'Algum médico disse para evitar exercício?', value: _d.medico, onChanged: (v) => _edit(() => _d.medico = v)),
        if (_d.medico)
          SaCallout(
            icon: '!',
            kind: 'warn',
            child: Text(p != null
                ? 'Tudo bem. $p vai falar com você antes do próximo treino.'
                : 'Converse com seu médico antes de seguir com os treinos.'),
          ),
      ]),
    ];
  }

  // ---------------- Passo 2: peso ----------------

  List<Widget> _weight(BuildContext context) {
    final c = context.colors;
    Widget mini(String label, String unit, String value, ValueChanged<String> onChanged, {bool integer = false}) =>
        Container(
          padding: const EdgeInsets.all(AppSpace.x1),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
            Text(label, style: saSmall(context)),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, spacing: 4, children: [
              Expanded(
                child: _SaTextField(
                  semanticsLabel: label,
                  initial: value,
                  hint: '—',
                  keyboardType: TextInputType.numberWithOptions(decimal: !integer),
                  style: mono(context, size: 20, weight: FontWeight.w700),
                  onChanged: onChanged,
                ),
              ),
              Text(unit, style: mono(context, size: 8, color: c.textMuted)),
            ]),
          ]),
        );
    return [
      _heading(context, 'Suba na balança', 'Descalço, sem celular no bolso. Arraste a régua ou toque no número.'),
      SaCard(children: [
        MeasureRuler(
          label: 'Peso', unit: 'kg', value: _d.weight, onChanged: (v) => _edit(() => _d.weight = v),
          min: 30, max: 250, step: 0.1, decimals: 1, pxPerUnit: 60, major: 1, mid: 0.5,
          last: _last?.composition?.weight, lastLabel: _lastDate, warn: 3, better: _d.goal == 'hiper' ? 0 : -1,
        ),
      ]),
      SaCard(children: [
        saCardHead(context, 'Altura', Text('fica no seu perfil', style: saSmall(context))),
        MeasureRuler(
          label: 'Altura', unit: 'cm', value: _d.height, onChanged: (v) => _edit(() => _d.height = v),
          min: 120, max: 220, step: 1, decimals: 0, pxPerUnit: 9, major: 10, mid: 5, medium: true,
        ),
      ]),
      if (_me?.biologicalSex == null)
        SaCard(children: [
          Text('Sexo biológico', style: saH2(context)),
          Text('A fórmula do % de gordura é diferente para homem e mulher. Vai para o seu perfil.', style: saSmall(context)),
          SaSeg<String?>(
            label: 'Sexo biológico',
            full: true,
            options: const [('female', 'Feminino'), ('male', 'Masculino')],
            value: _d.sex,
            onChanged: (v) => _edit(() => _d.sex = v),
          ),
        ]),
      SaCard(children: [
        SaToggle(
          title: 'Sua balança mostra % de gordura?',
          subtitle: 'Se sim, copie os números da tela ou do app dela.',
          value: _d.scale,
          onTap: () => _edit(() => _d.scale = !_d.scale),
        ),
        if (_d.scale) ...[
          Row(spacing: AppSpace.x1, children: [
            Expanded(child: mini('% gordura', '%', saFmt(_d.scaleFat, 1), (t) => _d.scaleFat = _parse(t))),
            Expanded(child: mini('Massa muscular', 'kg', saFmt(_d.scaleMuscle, 1), (t) => _d.scaleMuscle = _parse(t))),
          ]),
          Row(spacing: AppSpace.x1, children: [
            Expanded(child: mini('Água', '%', saFmt(_d.scaleWater, 1), (t) => _d.scaleWater = _parse(t))),
            Expanded(
              child: mini('Gordura visceral', 'nível', _d.scaleVisceral?.toString() ?? '',
                  (t) => _d.scaleVisceral = _parse(t)?.toInt(), integer: true),
            ),
          ]),
          Text('Pode deixar em branco o que a sua balança não mostra.', style: saSmall(context)),
        ],
      ]),
    ];
  }

  static double? _parse(String text) {
    final v = parseDecimal(text);
    return v != null && v >= 0 ? v : null;
  }

  // ---------------- Passo 3: medidas ----------------

  List<Widget> _measuresStep(BuildContext context) {
    final c = context.colors;
    final m = _currentMeasure;
    final essential = SelfAssessmentCatalog.isEssential(m, _female);
    final essentials = _order.where((x) => SelfAssessmentCatalog.isEssential(x, _female)).toList();
    final extras = _order.where((x) => !SelfAssessmentCatalog.isEssential(x, _female)).toList();
    final onde = m.key == 'cintura' && !_female
        ? 'Na parte mais fina da barriga, entre a última costela e o umbigo. Nos homens, às vezes fica bem perto do umbigo.'
        : m.where;

    Widget item(SelfMeasure x) {
      final cur = x.key == m.key;
      final done = _d.done.contains(x.key);
      final skip = _d.skipped.contains(x.key);
      final v = skip ? 'pulado' : done || cur ? saFmt(_measureValue(x), 1) : '—';
      return Semantics(
        button: true,
        selected: cur,
        child: InkWell(
          onTap: () => _edit(() => _d.measureKey = x.key),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            constraints: const BoxConstraints(minHeight: kMinTouch),
            padding: const EdgeInsets.all(AppSpace.x1),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: cur ? c.accent : Colors.transparent),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(children: [
              Expanded(child: Text(x.name, style: TextStyle(color: c.text, fontSize: 12, fontWeight: FontWeight.w600))),
              Text(v,
                  style: mono(context,
                      size: 12, weight: FontWeight.w700, color: done ? c.good : skip ? c.textFaint : c.textMuted)),
            ]),
          ),
        ),
      );
    }

    Widget grid(List<SelfMeasure> list) => GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpace.x1,
          crossAxisSpacing: AppSpace.x1,
          childAspectRatio: 3.2,
          children: [for (final x in list) item(x)],
        );

    return [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pegue a fita', style: saH1(context)),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '${essentials.length}', style: monoInherit),
            const TextSpan(text: ' medidas essenciais calculam seu % de gordura. As extras mostram onde você ganha ou perde.'),
          ]),
          style: saLead(context),
        ),
      ]),
      SaCard(children: [
        MuscleBodyMap(
          ariaLabel: 'Onde medir: ${m.name}',
          regionStyleSelector: (mask) => selfMeasureLights(mask, m) ? RegionStyle(fill: c.accent, fillOpacity: 0.85) : null,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1, vertical: 2),
            decoration: BoxDecoration(
              color: essential ? c.accentSoft : c.surface2,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text((essential ? 'Essencial · % gordura' : 'Extra').toUpperCase(),
                style: mono(context, size: 10, weight: FontWeight.w700, color: essential ? c.accentHover : c.textMuted)
                    .copyWith(letterSpacing: 0.6)),
          ),
        ),
        Text(m.name, style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800)),
        Text(onde, style: TextStyle(color: c.sand, fontSize: 13)),
        for (final how in m.how)
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '· ', style: TextStyle(color: c.accentHover, fontWeight: FontWeight.w700)),
              TextSpan(text: how),
            ]),
            style: saSmall(context),
          ),
        MeasureRuler(
          key: ValueKey(m.key),
          label: m.name, unit: 'cm', value: _measureValue(m), onChanged: (v) => _edit(() => _setMeasure(m, v)),
          min: 15, max: 180, step: 0.5, decimals: 1, pxPerUnit: 16, major: 5, mid: 1, medium: true,
          last: _lastMeasure(m.key), lastLabel: _lastDate, warn: m.trunk ? 4 : 3,
          better: m.key == 'cintura' || m.key == 'abdomen' ? -1 : 0,
        ),
      ]),
      SaCard(children: [
        SizedBox(
          height: 32,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            saEyebrow(context, 'Essenciais'),
            Text('${essentials.where((x) => _d.done.contains(x.key)).length}/${essentials.length}',
                style: mono(context, size: 12, color: c.textMuted)),
          ]),
        ),
        grid(essentials),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            saEyebrow(context, 'Extras'),
            if (!essential) _LinkButton(label: 'Pular extras', onTap: _skipExtras),
          ]),
        ),
        grid(extras),
      ]),
    ];
  }

  // ---------------- Passo 4: fotos ----------------

  static const _ghostFront =
      "<circle cx='60' cy='20' r='13'/><path d='M54 32 L54 42 L66 42 L66 32 Z'/>"
      "<path d='M41 42 C50 39 70 39 79 42 L86 49 L85 76 C81 90 77 98 79 110 C82 120 85 128 85 136 L35 136 C35 128 38 120 41 110 C43 98 39 90 35 76 L34 49 Z'/>"
      "<path d='M34 49 C27 53 25 68 23 88 C21 106 19 118 19 130 L25 131 C27 119 31 104 33 90 L36 76 Z'/>"
      "<path d='M86 49 C93 53 95 68 97 88 C99 106 101 118 101 130 L95 131 C93 119 89 104 87 90 L84 76 Z'/>"
      "<path d='M35 136 C35 162 38 190 42 220 L43 250 L55 250 L55 220 C56 190 58 160 59 140 Z'/>"
      "<path d='M85 136 C85 162 82 190 78 220 L77 250 L65 250 L65 220 C64 190 62 160 61 140 Z'/>";
  static const _ghostSide =
      "<circle cx='60' cy='20' r='12'/><path d='M55 32 C66 38 72 58 70 88 C68 110 74 124 72 140 C70 170 66 210 66 250 L54 250 C54 210 50 170 50 140 C48 120 45 100 47 80 C48 60 50 44 55 32 Z'/>";

  List<Widget> _photosStep(BuildContext context) {
    final c = context.colors;
    final p = _personal;
    Widget slot(String pose) {
      final foto = _photoOf(pose);
      final has = foto != null;
      final url = foto?.url;
      return Semantics(
        button: true,
        label: 'Foto de ${pose.toLowerCase()}',
        enabled: _uploading == null,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: _uploading != null ? null : () => _pickPhoto(pose),
          child: AspectRatio(
            aspectRatio: 3 / 4.6,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: c.surface2,
                border: Border.all(color: has ? c.good : c.border),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Stack(fit: StackFit.expand, children: [
                if (url != null) Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                FractionallySizedBox(
                  widthFactor: 0.72,
                  heightFactor: 0.78,
                  alignment: const Alignment(0, -0.3),
                  child: Opacity(
                    opacity: has ? 0.55 : 0.7,
                    child: saStroke(pose == 'Lado' ? _ghostSide : _ghostFront,
                        size: 256, color: has ? c.onAccent : c.sand, viewBox: '0 0 120 256', width: 1.4),
                  ),
                ),
                if (!has)
                  Align(
                    alignment: const Alignment(0, -0.24),
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
                      child: AppIcon('plus', size: 22, color: c.onAccent),
                    ),
                  ),
                Positioned(
                  left: AppSpace.x1,
                  right: AppSpace.x1,
                  bottom: AppSpace.x1,
                  child: Opacity(
                    opacity: 0.85,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: c.topbarBg, borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: Text((_uploading == pose ? 'enviando…' : pose.toLowerCase()).toUpperCase(),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(context, size: 11, weight: FontWeight.w700, color: c.sidebarText)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    Widget ptip(String svg, String text) => Row(spacing: AppSpace.x1, children: [
          saStroke(svg, size: 18, color: c.accentHover),
          Expanded(child: Text(text, style: TextStyle(color: c.sand, fontSize: 12))),
        ]);
    final canEstimate = _hasEstimatePhotos;
    return [
      _heading(context, '3 fotos de evolução',
          'É nelas que a mudança aparece primeiro. ${p != null ? 'Só você e $p veem.' : 'Só você vê.'}'),
      Row(spacing: AppSpace.x1, children: [for (final pose in _poses) Expanded(child: slot(pose))]),
      SaCard(children: [
        Text('Encaixe o corpo na moldura', style: saH2(context)),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpace.x1,
          crossAxisSpacing: 12,
          childAspectRatio: 3.6,
          children: [
            ptip("<rect x='8' y='3' width='8' height='15' rx='2'/><path d='M12 21v-3'/>", 'Celular na altura do umbigo'),
            ptip("<path d='M4 12h16M7 9l-3 3 3 3M17 9l3 3-3 3'/>", '2 a 3 passos de distância'),
            ptip("<circle cx='12' cy='12' r='4'/><path d='M12 3v2M12 19v2M3 12h2M19 12h2'/>", 'Luz de frente, fundo liso'),
            ptip("<circle cx='12' cy='13' r='7'/><path d='M12 13V9M10 3h4'/>", 'Timer de 10 s se estiver só'),
          ],
        ),
      ]),
      if (_photoEstimateAvailable)
        SaCard(children: [
          SaToggle(
            title: 'Estimar % de gordura pela foto',
            titleExtra: Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: c.above, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: Text('BETA', style: mono(context, size: 9, weight: FontWeight.w700, color: c.onAccent)),
            ),
            subtitle: canEstimate
                ? 'Usa as fotos de frente e de lado. Entra como uma leitura a mais, ao lado da fita.'
                : 'Precisa das fotos de frente e de lado.',
            value: _d.photoEstimate && canEstimate,
            onTap: canEstimate ? () => _edit(() => _d.photoEstimate = !_d.photoEstimate) : null,
          ),
          if (_d.photoEstimate && canEstimate)
            Material(
              color: c.surface2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
              child: CheckboxListTile(
                value: _d.photoConsent,
                onChanged: (v) => _edit(() => _d.photoConsent = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: c.accent,
                title: Text(SelfAssessmentCatalog.photoConsentText, style: TextStyle(color: c.text, fontSize: 13)),
              ),
            ),
        ]),
    ];
  }

  // ---------------- Passo 5: como está ----------------

  List<Widget> _readiness(BuildContext context) {
    final c = context.colors;
    final p = _personal;
    return [
      _heading(context, 'Como você está hoje?',
          'Um toque em cada. Ajuda a ler as medidas: inchaço, sono ruim e cansaço mudam os números.'),
      SaCard(children: [
        _Scale(name: 'Energia', low: 'sem energia', high: 'cheio de energia', value: _d.energy,
            onChanged: (v) => _edit(() => _d.energy = v), higherIsBetter: true, first: true),
        _Scale(name: 'Cansaço', low: 'descansado', high: 'exausto', value: _d.fatigue,
            onChanged: (v) => _edit(() => _d.fatigue = v), higherIsBetter: false),
        _Scale(name: 'Dor muscular', low: 'nenhuma', high: 'muita', value: _d.soreness,
            onChanged: (v) => _edit(() => _d.soreness = v), higherIsBetter: false),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
            Text('Sono na última noite', style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
            MeasureRuler(
              label: 'Sono', unit: 'h', value: _d.sleep, onChanged: (v) => _edit(() => _d.sleep = v),
              min: 0, max: 14, step: 0.5, decimals: 1, pxPerUnit: 22, major: 1, mid: 1, medium: true,
            ),
          ]),
        ),
      ]),
      SaCard(children: [
        Text(p != null ? 'Quer deixar um recado para $p?' : 'Quer anotar algo sobre hoje?', style: saH2(context)),
        _SaTextField(
          semanticsLabel: 'Recado',
          initial: _d.note ?? '',
          hint: 'Opcional. Ex.: semana de muito trabalho, retenção, fiquei doente…',
          maxLength: 500,
          minLines: 3,
          boxed: true,
          onChanged: (t) => _d.note = t,
        ),
      ]),
    ];
  }

  // ---------------- Passo 6: resultado ----------------

  List<Widget> _resultStep(BuildContext context) {
    final c = context.colors;
    final comp = _result?.composition;
    final lc = _last?.composition;
    final fat = comp?.bodyFatTapePercent;
    final lastFat = lc?.bodyFatTapePercent;
    final height = comp?.height ?? _d.height;
    final rfm = SelfAssessmentCatalog.relativeFatMass(_female, height, comp?.waist);
    final scaleFat = comp?.scaleBodyFat;
    final zones = SelfAssessmentCatalog.zones(_female);
    final lo = zones.first.from, hi = zones.last.to;
    double pos(double v) => ((v - lo) / (hi - lo)).clamp(0.0, 1.0);
    final zoneColors = [c.textFaint, c.good, c.good, c.above, c.accent];
    final rce = comp?.waistHeightRatio;
    final photo = _result?.photoEstimate;
    final p = _personal;

    Widget src(Widget key, String label, String value, {String? extra}) => Row(spacing: AppSpace.x1, children: [
          SizedBox(width: 22, child: key),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: label),
                if (extra != null) TextSpan(text: extra, style: TextStyle(color: c.textMuted, fontSize: 11)),
              ]),
              style: TextStyle(color: c.text, fontSize: 12),
            ),
          ),
          Text(value, style: mono(context, size: 12, weight: FontWeight.w700)),
        ]);
    Widget key(String t, {bool main = false}) => Container(
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: main ? c.text : c.raise, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Text(t, style: mono(context, size: 10, weight: FontWeight.w700, color: main ? c.bg : c.text)),
        );
    Widget kpi(String label, Widget value) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: saSmall(context)), value]);

    final out = <Widget>[
      Column(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
          child: Text('✓ ${p != null ? 'Enviada para $p' : 'Salva no seu histórico'} · Autoavaliação'.toUpperCase(),
              textAlign: TextAlign.center,
              style: mono(context, size: 11, weight: FontWeight.w700, color: c.accentHover).copyWith(letterSpacing: 0.66)),
        ),
        const SizedBox(height: AppSpace.x1),
        Text(
            _re
                ? (fat != null && lastFat != null && fat < lastFat ? 'Você está no caminho.' : 'Novo registro salvo.')
                : 'Seu ponto de partida está salvo.',
            textAlign: TextAlign.center,
            style: saH1(context)),
        const SizedBox(height: 4),
        Text(_re ? 'Comparando com $_lastDate.' : 'A partir daqui, cada reavaliação mostra o que mudou.',
            textAlign: TextAlign.center, style: saLead(context)),
      ]),
    ];

    if (fat != null) {
      out.add(SaCard(children: [
        saCardHead(context, 'Gordura corporal', saEyebrow(context, SelfAssessmentCatalog.zoneOf(fat, _female))),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: AppSpace.x1, runSpacing: 4, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: saFmt(fat, 1), style: mono(context, size: 46, weight: FontWeight.w700).copyWith(height: 1)),
            saUnit(context, '%', 46),
          ])),
          if (lastFat != null) ...[
            saDelta(context, fat - lastFat, 1, lowerIsBetter: true),
            Text('pontos', style: saSmall(context)),
          ],
        ]),
        SaZoneBar(
          segments: [
            for (var i = 0; i < zones.length; i++)
              (width: (zones[i].to - zones[i].from) / (hi - lo), color: zoneColors[i], opacity: i == 2 ? 0.6 : 1.0),
          ],
          labels: [for (final z in zones) z.label],
          main: pos(fat),
          mainLabel: '${saFmt(fat, 1)}%',
          prev: lastFat == null ? null : pos(lastFat),
          others: [
            if (rfm != null) (pos: pos(rfm), text: 'R', level: 1),
            if (scaleFat != null) (pos: pos(scaleFat), text: 'B', level: 2),
          ],
          range: photo == null ? null : (from: pos(photo.min), to: pos(photo.max)),
        ),
        src(key('F', main: true), 'Fita · Marinha dos EUA', '${saFmt(fat, 1)}%', extra: ' · principal'),
        if (rfm != null) src(key('R'), 'Cintura ÷ altura (RFM)', '${saFmt(rfm, 1)}%'),
        if (scaleFat != null) src(key('B'), 'Sua balança', '${saFmt(scaleFat, 1)}%'),
        if (photo != null) src(key('IA'), 'Foto (beta)', '${saFmt(photo.min, 0)}–${saFmt(photo.max, 0)}%'),
        if (lastFat != null)
          src(
            Container(
              height: 18,
              decoration: BoxDecoration(
                border: Border.all(color: c.textMuted, width: 2),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
            '$_lastDate (fita)',
            '${saFmt(lastFat, 1)}%',
          ),
        Text.rich(
          TextSpan(children: [
            const TextSpan(
                text: 'Sem dobras cutâneas, toda estimativa erra uns 3 pontos para cima ou para baixo. O que vale é a '),
            TextSpan(text: 'tendência', style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
            const TextSpan(text: ', sempre pela fita.'),
          ]),
          style: saSmall(context),
        ),
      ]));

      final lean = comp?.leanMassTape, fatKg = comp?.fatMassTape, w = comp?.weight;
      if (lean != null && fatKg != null && w != null && w > 0) {
        final ll = lc?.leanMassTape, lf = lc?.fatMassTape;
        out.add(SaCard(children: [
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Do que são seus '),
              TextSpan(text: saFmt(w, 1), style: monoInherit),
              saUnit(context, 'kg', 16),
            ]),
            style: saH2(context),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              height: 36,
              child: Row(children: [
                Expanded(
                  flex: (lean / w * 1000).round().clamp(1, 1000),
                  child: Container(
                    color: c.good,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                    child: Text('${saFmt(lean, 1)} kg magra',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: mono(context, size: 12, weight: FontWeight.w700, color: c.topbarBg)),
                  ),
                ),
                Expanded(
                  flex: (fatKg / w * 1000).round().clamp(1, 1000),
                  child: Container(
                    color: c.above,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.x1),
                    child: Text(saFmt(fatKg, 1),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: mono(context, size: 12, weight: FontWeight.w700, color: c.topbarBg)),
                  ),
                ),
              ]),
            ),
          ),
          Row(spacing: 12, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: kpi(
                'Massa magra',
                Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: saFmt(lean, 1), style: mono(context, size: 26, weight: FontWeight.w700)),
                    saUnit(context, 'kg', 26),
                  ])),
                  if (ll != null) saDelta(context, lean - ll, 1, lowerIsBetter: false),
                ]),
              ),
            ),
            Expanded(
              child: kpi(
                'Massa gorda',
                Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: saFmt(fatKg, 1), style: mono(context, size: 26, weight: FontWeight.w700)),
                    saUnit(context, 'kg', 26),
                  ])),
                  if (lf != null) saDelta(context, fatKg - lf, 1, lowerIsBetter: true),
                ]),
              ),
            ),
          ]),
          if (ll != null && lf != null)
            Builder(builder: (context) {
              final won = lean >= ll && fatKg < lf;
              final lw = lc?.weight ?? w;
              return SaCallout(
                icon: won ? '✓' : 'i',
                kind: won ? 'ok' : null,
                child: Text(won
                    ? 'Perdeu ${saFmt(lf - fatKg, 1)} kg de gordura e manteve a massa magra. É exatamente o que a balança sozinha não mostra.'
                    : 'Peso ${w < lw ? 'caiu' : 'subiu'} ${saFmt((w - lw).abs(), 1)} kg desde $_lastDate.'),
              );
            }),
        ]));
      }
    } else {
      out.add(SaCallout(
        icon: '!',
        kind: 'warn',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Faltam medidas essenciais para calcular o % de gordura.'),
          _LinkButton(label: 'Completar medidas', onTap: _completeMeasures),
        ]),
      ));
    }

    if (rce != null) {
      final label = rce < .5 ? 'Saudável' : rce < .6 ? 'Atenção' : 'Alto';
      final color = rce < .5 ? c.good : rce < .6 ? c.above : c.accent;
      double rcePos(double r) => ((r - .35) / .4).clamp(0.0, 1.0);
      final imc = comp?.imc, rcq = comp?.waistHipRatio;
      out.add(SaCard(children: [
        saCardHead(context, 'Cintura ÷ altura', saEyebrow(context, label, color: color)),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: AppSpace.x1, children: [
          Text(saFmt(rce, 2), style: mono(context, size: 32, weight: FontWeight.w700).copyWith(height: 1)),
          Text.rich(TextSpan(children: [
            const TextSpan(text: 'a meta é ficar abaixo de '),
            TextSpan(text: '0,50', style: monoInherit),
          ]), style: saSmall(context)),
        ]),
        SaZoneBar(
          short: true,
          segments: [
            (width: .375, color: c.good, opacity: 1.0),
            (width: .25, color: c.above, opacity: 1.0),
            (width: .375, color: c.accent, opacity: 1.0),
          ],
          main: rcePos(rce),
          prev: lc?.waistHeightRatio == null ? null : rcePos(lc!.waistHeightRatio!),
        ),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Sua cintura deve medir menos que metade da sua altura ('),
            TextSpan(text: '${saFmt(height / 2, 0)} cm', style: monoInherit),
            const TextSpan(text: '). É o melhor sinal simples de risco para o coração.'),
          ]),
          style: saSmall(context),
        ),
        Row(spacing: 12, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (imc != null)
            Expanded(
              child: kpi(
                'IMC',
                Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(saFmt(imc, 1), style: mono(context, size: 20, weight: FontWeight.w700)),
                  if (lc?.imc != null) saDelta(context, imc - lc!.imc!, 1, lowerIsBetter: _d.goal != 'hiper'),
                ]),
              ),
            ),
          if (rcq != null)
            Expanded(child: kpi('Cintura ÷ quadril', Text(saFmt(rcq, 2), style: mono(context, size: 20, weight: FontWeight.w700)))),
        ]),
      ]));
    }

    final measures = _measuresCard(context);
    if (measures != null) out.add(measures);

    final nowUrl = _photoOf('Frente')?.url;
    if (nowUrl != null) {
      final before = _last?.fotos.where((x) => (x.legenda ?? '').toLowerCase() == 'frente').lastOrNull;
      Widget shot(String url, String caption, String alt) => Expanded(
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Stack(fit: StackFit.expand, children: [
                  Semantics(image: true, label: alt, child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
                  Positioned(
                    left: AppSpace.x1,
                    bottom: AppSpace.x1,
                    child: Text(caption, style: mono(context, size: 11, weight: FontWeight.w700, color: c.text)),
                  ),
                ]),
              ),
            ),
          );
      out.add(SaCard(children: [
        Text(before != null ? 'Frente: antes e agora' : 'Fotos salvas', style: saH2(context)),
        Row(spacing: AppSpace.x1, children: [
          if (before?.url != null) shot(before!.url!, _lastDate, 'Frente em $_lastDate'),
          shot(nowUrl, 'hoje', 'Frente hoje'),
          if (before?.url == null) const Expanded(child: SizedBox()),
        ]),
      ]));
    }

    if (p != null) {
      out.add(SaCard(children: [
        Text('$p vai ver', style: saH2(context)),
        for (final s in _personalSees())
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
            SizedBox(
                width: 18,
                child: Text('→', style: TextStyle(color: c.accentHover, fontWeight: FontWeight.w700, fontSize: 13))),
            Expanded(child: Text(s, style: TextStyle(color: c.text, fontSize: 13))),
          ]),
      ]));
    }

    final next = DateTime.now().add(const Duration(days: 28));
    out.add(SaCard(children: [
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Próxima autoavaliação: '),
          TextSpan(text: '${kWeekdayAbbrPt[next.weekday - 1]} ${fmtDayMonth(next)}', style: monoInherit),
        ]),
        style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
      ),
      Text('Daqui a 4 semanas. Lembrete no sino na véspera, de manhã.', style: saSmall(context)),
    ]));
    return out;
  }

  Widget? _measuresCard(BuildContext context) {
    final c = context.colors;
    final measured = _order.where((m) => _d.measured(m.key) != null).toList();
    if (measured.isEmpty) return null;
    final deltas = [for (final m in measured) _d.measured(m.key)! - (_lastMeasure(m.key) ?? _d.measured(m.key)!)];
    final maxD = math.max(1.0, deltas.isEmpty ? 1.0 : deltas.map((d) => d.abs()).reduce(math.max));
    final asym = _asymmetries();
    return SaCard(children: [
      saCardHead(context, _re ? 'Medidas' : 'Suas medidas de hoje',
          _re ? Text('$_lastDate → hoje', style: mono(context, size: 12, color: c.textMuted)) : const SizedBox()),
      for (var i = 0; i < measured.length; i++)
        Builder(builder: (context) {
          final m = measured[i];
          final v = _d.measured(m.key)!;
          final last = _lastMeasure(m.key);
          final d = last == null ? 0.0 : v - last;
          final trunk = m.key == 'cintura' || m.key == 'abdomen' || m.key == 'quadril';
          final color = !trunk ? c.sand : d < 0 ? c.good : c.accent;
          final showDelta = _re && last != null;
          return Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.x1),
            decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.border))),
            child: Row(spacing: AppSpace.x1, children: [
              SizedBox(width: 84, child: Text(m.name, style: TextStyle(color: c.text, fontSize: 13))),
              Expanded(
                child: showDelta
                    ? SizedBox(
                        height: 16,
                        child: LayoutBuilder(builder: (context, box) {
                          final half = box.maxWidth / 2;
                          final width = d.abs() / maxD * half;
                          return Stack(children: [
                            Positioned(left: half, top: 0, bottom: 0, child: Container(width: 1, color: c.border)),
                            Positioned(
                              left: d < 0 ? half - width : half,
                              top: 3,
                              width: width,
                              height: 10,
                              child: Container(
                                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                              ),
                            ),
                          ]);
                        }),
                      )
                    : const SizedBox(),
              ),
              SizedBox(
                width: 88,
                child: Text.rich(
                  TextSpan(children: [
                    if (showDelta) TextSpan(text: '${d > 0 ? '+' : d < 0 ? '−' : '±'}${saFmt(d.abs(), 1)} · '),
                    TextSpan(text: saFmt(v, 1), style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                  ]),
                  textAlign: TextAlign.right,
                  style: mono(context, size: 12, color: c.textMuted),
                ),
              ),
            ]),
          );
        }),
      if (asym.isNotEmpty)
        SaCallout(
          icon: '↔',
          sandIcon: true,
          child: Text(
              'Lados diferentes: ${asym.map((a) => '${a.name} ${a.side} ${saFmt(a.diff, 1)} cm maior').join(' · ')}. Até 1 cm é normal.'),
        ),
      if (_re)
        Text('Verde = cintura, abdômen e quadril diminuindo. Areia = membros (depende do objetivo).', style: saSmall(context)),
    ]);
  }

  /// Direito × esquerdo com 1,5 cm ou mais de diferença.
  List<({String name, String side, double diff})> _asymmetries() => [
        for (final m in SelfAssessmentCatalog.measures.where((m) => m.side == 'dir'))
          if ((_d.measured(m.key), _d.measured(SelfAssessmentCatalog.pairOf(m.key)!)) case (final r?, final l?)
              when (r - l).abs() >= 1.5)
            (name: m.name.replaceAll(' D', '').toLowerCase(), side: r > l ? 'direito' : 'esquerdo', diff: (r - l).abs()),
      ];

  List<String> _personalSees() {
    final out = <String>['Esta avaliação, com o selo Autoavaliação'];
    final pains = _d.pains.where((p) => p.intensity > 0).toList();
    if (pains.isNotEmpty) out.add('Dor em: ${pains.map((p) => p.label.toLowerCase()).join(', ')}');
    if (_d.medico) out.add('Que um médico pediu para evitar exercício');
    if (_re) {
      final big = _order
          .where((m) {
            final v = _d.measured(m.key), l = _lastMeasure(m.key);
            return v != null && l != null && (v - l).abs() > (m.trunk ? 4 : 3);
          })
          .map((m) => m.name.toLowerCase())
          .toList();
      if (big.isNotEmpty) out.add('Diferença grande em ${big.join(', ')}, para conferir com você');
    }
    if (SelfAssessmentCatalog.badDay(_d.energy, _d.soreness, _d.sleep)) out.add('Que hoje você não estava num bom dia');
    final asym = _asymmetries();
    if (asym.isNotEmpty) {
      out.add('Diferença entre os lados: ${asym.map((a) => '${a.name} ${a.side} +${saFmt(a.diff, 1)} cm').join(', ')}');
    }
    if ((_d.note ?? '').trim().isNotEmpty) out.add('Seu recado: “${_d.note!.trim()}”');
    return out;
  }

  // ---------------- Rodapé ----------------

  List<Widget> _foot(BuildContext context) {
    Widget primary(String label, VoidCallback? onPressed) =>
        SizedBox(width: double.infinity, child: AppButton.primary(label: label, onPressed: onPressed, expand: true));
    Widget ghost(String label, VoidCallback onPressed) => SizedBox(
          width: double.infinity,
          height: kMinTouch,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(foregroundColor: context.colors.textMuted),
            child: Text(label),
          ),
        );
    switch (_step) {
      case 0:
        return [
          primary(_draftId == null ? 'Começar' : 'Continuar de onde parei', _busy ? null : _startOrResume),
          ghost('Agora não', _leave),
        ];
      case 1:
        return [primary(_d.goal == null ? 'Escolha um objetivo' : 'Continuar', _d.goal == null ? null : () => _goTo(2))];
      case 2:
        return [primary(_d.sex == null ? 'Escolha o sexo biológico' : 'Continuar', _d.sex == null ? null : () => _goTo(3))];
      case 3:
        final next = _measurePosition < _order.length - 1 ? _order[_measurePosition + 1] : null;
        return [
          primary(next != null ? 'Próxima: ${next.name}' : _finalized ? 'Salvar medidas' : 'Continuar para as fotos',
              () => _nextMeasure(false)),
          if (!SelfAssessmentCatalog.isEssential(_currentMeasure, _female)) ghost('Pular esta medida', () => _nextMeasure(true)),
        ];
      case 4:
        final n = _poses.where((p) => _photoOf(p) != null).length;
        return [
          primary(n > 0 ? 'Continuar com $n foto${n > 1 ? 's' : ''}' : 'Continuar sem fotos',
              _uploading != null ? null : () => _goTo(5)),
        ];
      case 5:
        return [primary(_busy ? 'Calculando…' : 'Ver meu resultado', _busy ? null : _finish)];
      default:
        return [primary('Concluir', () => context.go(_doneHref))];
    }
  }
}

/// `.sa-goal`: bloco elevado; o marcado ganha contorno terracota e fundo suave.
class _SelectBlock extends StatelessWidget {
  const _SelectBlock({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accentSoft : c.surface2,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? c.accent : c.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ),
      ),
    );
  }
}

/// `.sa-chip`: pílula com contorno; a marcada é terracota.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accent : c.surface2,
        shape: StadiumBorder(side: BorderSide(color: selected ? c.accent : c.border)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: TextStyle(color: selected ? c.onAccent : c.text, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.sa-link`: ação em texto, terracota claro, 44 de altura.
class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: context.colors.accentHover,
          minimumSize: const Size(0, kMinTouch),
          padding: EdgeInsets.zero,
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      );
}

/// `YesNo`: pergunta, Não/Sim e, no Sim, o campo de detalhe.
class _YesNo extends StatelessWidget {
  const _YesNo({
    required this.label,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.text,
    this.onText,
    this.first = false,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? placeholder;
  final String? text;
  final ValueChanged<String?>? onText;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 12),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Row(spacing: AppSpace.x1, children: [
          Expanded(child: Text(label, style: TextStyle(color: c.text, fontSize: 14))),
          SaSeg<bool>(label: label, options: const [(false, 'Não'), (true, 'Sim')], value: value, onChanged: onChanged),
        ]),
        if (value && placeholder != null && onText != null)
          _SaTextField(
            semanticsLabel: label,
            initial: text ?? '',
            hint: placeholder!,
            maxLength: 150,
            minLines: 2,
            boxed: true,
            onChanged: onText!,
          ),
      ]),
    );
  }
}

/// Campo de texto com o próprio controlador (o valor inicial vem do rascunho).
class _SaTextField extends StatefulWidget {
  const _SaTextField({
    required this.semanticsLabel,
    required this.initial,
    required this.hint,
    required this.onChanged,
    this.keyboardType,
    this.style,
    this.maxLength,
    this.minLines,
    this.boxed = false,
  });
  final String semanticsLabel, initial, hint;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final int? maxLength, minLines;
  final bool boxed;

  @override
  State<_SaTextField> createState() => _SaTextFieldState();
}

class _SaTextFieldState extends State<_SaTextField> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.semanticsLabel,
        child: TextField(
          controller: _controller,
          onChanged: widget.onChanged,
          keyboardType: widget.minLines != null ? TextInputType.multiline : widget.keyboardType,
          maxLength: widget.maxLength,
          minLines: widget.minLines,
          maxLines: widget.minLines == null ? 1 : null,
          style: widget.style,
          decoration: widget.boxed
              ? InputDecoration(hintText: widget.hint, counterText: '')
              : InputDecoration.collapsed(hintText: widget.hint),
        ),
      );
}

/// `Scale`: 1 a 10 em quadradinhos; a cor segue o quanto é bom (verde, âmbar, terracota).
class _Scale extends StatelessWidget {
  const _Scale({
    required this.name,
    required this.low,
    required this.high,
    required this.value,
    required this.onChanged,
    required this.higherIsBetter,
    this.first = false,
  });
  final String name, low, high;
  final int value;
  final ValueChanged<int> onChanged;
  final bool higherIsBetter, first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final good = higherIsBetter ? value : 11 - value;
    final color = good >= 7 ? c.good : good >= 4 ? c.above : c.accent;
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 12),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(name, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
          Text('$value', style: mono(context, size: 22, weight: FontWeight.w700, color: color)),
        ]),
        Semantics(
          label: name,
          container: true,
          child: Row(spacing: 4, children: [
            for (var v = 1; v <= 10; v++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: v == value,
                  label: '$name $v',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(v),
                    child: Container(
                      height: kMinTouch,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: v <= value ? color : c.surface2,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text('$v',
                          style: mono(context, size: 12, weight: FontWeight.w700, color: v <= value ? c.onAccent : c.textFaint)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(low, style: TextStyle(color: c.textFaint, fontSize: 11)),
          Text(high, style: TextStyle(color: c.textFaint, fontSize: 11)),
        ]),
      ]),
    );
  }
}
