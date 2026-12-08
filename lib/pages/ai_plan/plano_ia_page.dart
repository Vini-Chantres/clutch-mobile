import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../ai_plan/ai_plan_models.dart';
import '../../api/ai_plans_api.dart';
import '../../api/api_client.dart';
import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../assessment/self_assessment.dart' show PainEntry;
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show Exercise;
import '../../widgets/app_icon.dart';
import '../../widgets/assessment/body_pain_map.dart';
import '../../widgets/buttons.dart';
import '../../widgets/feedback.dart';
import '../../widgets/form.dart' show parseDecimal;
import '../../widgets/nutrition/food_search_sheet.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/training/exercise_picker.dart';
import '../assessment/self/self_widgets.dart';
import '../home/home_widgets.dart' show fmtInt, fmtNum;

const _stepNames = ['Objetivo', 'Rotina', 'Saúde', 'Alimentação', 'Preferências', 'Resumo'];
const _consentText =
    'Autorizo enviar minhas respostas de saúde e alimentação, sem meu nome ou contato, à Anthropic (processador nos EUA) para gerar uma sugestão de treino e dieta.';

/// O que falta em cada fase (rodapé do `PlanoIa.razor`). `null` = pode seguir. Fora da tela
/// para o teste poder conferir as regras.
String? aiPlanMissing(int step, AiPlanAnswers a, List<bool?> parq, {required bool needsSex, required int quotaLeft, required bool consent}) {
  final strengthDays = a.wantsStrength || !a.wantsEndurance;
  final blocked = parq.any((x) => x == true) || a.healthBlocked;
  switch (step) {
    case 1:
      if (a.scope == null) return 'Escolha o que gerar';
      if (a.wantsTraining && !((a.trainingTypes?.length ?? 0) > 0)) return 'Escolha musculação, endurance ou os dois';
      if (a.goal == null) return 'Escolha um objetivo';
      if (a.trainingHistory == null) return 'Diga há quanto tempo treina';
      if (a.level == null) return 'Escolha seu nível';
      if (a.weightKg == null || a.heightCm == null) return 'Informe peso e altura';
      if (needsSex) return 'Informe seu sexo no perfil';
    case 2:
      if (strengthDays && a.daysPerWeek == null) return 'Escolha os dias por semana';
      if (a.wantsTraining && a.sessionMinutes == null) return 'Escolha o tempo por treino';
      if (a.wantsStrength && a.location == null) return 'Diga onde treina';
      if (a.wantsStrength && a.location != 'full_gym' && !((a.equipment?.length ?? 0) > 0)) return 'Marque os equipamentos';
      if (a.wantsEndurance) {
        if (!((a.enduranceSports?.length ?? 0) > 0)) return 'Escolha a modalidade de endurance';
        if (a.enduranceGoal == null) return 'Escolha o objetivo no endurance';
        if (a.enduranceDaysPerWeek == null) return 'Escolha os dias de endurance';
        if (a.enduranceDaysPerWeek! < a.enduranceSports!.length) return 'Um dia ao menos por modalidade';
        if (a.enduranceWeeklyMinutes == null) return 'Diga quanto treina hoje';
        if (a.does('run') && a.runVariant == null) return 'Diga onde corre';
        if (a.does('ride') && a.rideVariant == null) return 'Diga onde pedala';
        if (a.does('swim') && a.swimVariant == null) return 'Diga onde nada';
        if (a.does('swim') && a.swimVariant == 'pool' && a.poolLengthMeters == null) return 'Escolha o tamanho da piscina';
      }
    case 3:
      if (parq.any((x) => x == null)) return 'Responda as 7 perguntas';
      if (blocked) return 'Não é possível gerar com essas respostas';
    case 4:
      if (a.mealsPerDay == null) return 'Escolha as refeições por dia';
      if (a.dietRestriction == null) return 'Informe a restrição alimentar';
      if (a.budget == null) return 'Escolha o orçamento';
    case 6:
      if (a.quotaUnits > quotaLeft) return 'Restam $quotaLeft itens no mês: peça menos';
      if (!consent) return 'Autorize o envio para gerar';
  }
  return null;
}

/// `SetMeals`: horários espaçados a partir das 7h (14 h divididas); o aluno ajusta.
List<String> aiPlanMealTimes(List<String>? current, int meals) {
  final times = [...?current];
  while (times.length < meals) {
    final minutes = 7 * 60 + (times.length * (14.0 / (meals - 1)) * 60).round();
    times.add('${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}');
  }
  if (times.length > meals) times.removeRange(meals, times.length);
  return times;
}

/// `PlanoIa.razor` (`/plano-ia`): plano de treino e dieta por IA. Uma fase por tela, rascunho
/// salvo a cada avanço, resumo + consentimento no fim. Quem decide as travas é a API; a tela só
/// avisa antes.
class PlanoIaPage extends StatefulWidget {
  const PlanoIaPage({super.key});

  @override
  State<PlanoIaPage> createState() => _PlanoIaPageState();
}

class _PlanoIaPageState extends State<PlanoIaPage> {
  late final _api = AiPlansApi(context.read<ApiClient>());
  final _scroll = ScrollController();

  bool _loading = true, _busy = false, _consent = false;
  String? _error;
  AiPlanDraft? _draft;
  AiPlanAnswers _a = AiPlanAnswers();
  int _step = 0;
  // As 7 do PAR-Q: nulo = ainda não respondida. Vai para a API só completo.
  final _parq = List<bool?>.filled(7, null);
  List<PainEntry> _pains = [];
  final _medication = TextEditingController();

  List<Exercise> _catalog = const [];
  final _foodNames = <String, String>{};

  // Pedido enviado (ou já em andamento): a tela de "gerando…" acompanha por ele.
  AiPlanRequestSummary? _status;
  Timer? _poll;

  AiPlanAvailability get _av => _draft!.availability;
  int get _quotaLeft => math.max(0, _av.monthlyLimit - _av.usedThisMonth);
  bool get _needsSex => _a.wantsDiet && _draft!.prefill.sex == null;
  bool get _blocked => _parq.any((x) => x == true) || _a.healthBlocked;
  String? get _missing => aiPlanMissing(_step, _a, _parq, needsSex: _needsSex, quotaLeft: _quotaLeft, consent: _consent);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scroll.dispose();
    _medication.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final current = await _api.getCurrent();
    if (!mounted) return;
    if (!current.isSuccess) {
      setState(() {
        _error = current.error;
        _loading = false;
      });
      return;
    }
    _load(current.value!);
    if (_av.hasRequestInProgress) {
      final list = await _api.list();
      if (!mounted) return;
      final open = list.isSuccess
          ? list.value!.where((r) => r.status == 'pending' || r.status == 'processing').firstOrNull
          : null;
      if (open != null) _watch(open);
    }
    setState(() => _loading = false);
  }

  void _load(AiPlanDraft draft) {
    _draft = draft;
    _a = draft.answers;
    // Só uma parte no plano: o escopo é ela, sem perguntar.
    if (_av.trainingIncluded != _av.dietIncluded) _a.scope = _av.trainingIncluded ? 'training' : 'diet';
    // Rascunho de antes do endurance: era musculação, então começa marcada.
    if (_a.wantsTraining && _a.trainingTypes == null) _a.trainingTypes = ['strength'];
    for (var i = 0; i < 7; i++) {
      _parq[i] = _a.parq?.length == 7 ? _a.parq![i] : null;
    }
    _pains = [
      for (final p in _a.pains ?? const <AiPlanPain>[])
        PainEntry(region: p.region, label: p.label ?? p.region, intensity: p.intensity),
    ];
  }

  void _set(VoidCallback f) => setState(f);

  // ---------------- Navegação e rascunho ----------------

  // Preferências (fase 5) são de exercícios de musculação.
  bool _skips(int step) => (step == 4 && !_a.wantsDiet) || (step == 5 && !_a.wantsStrength);

  Future<void> _goTo(int step) async {
    if (step > _step) {
      while (step < 6 && _skips(step)) {
        step++;
      }
    } else {
      while (step > 1 && _skips(step)) {
        step--;
      }
    }
    if (_step > 0 && !await _save()) return;
    if (!mounted) return;
    setState(() => _step = step);
    final ids = (_a.likedExerciseIds?.length ?? 0) + (_a.avoidExerciseIds?.length ?? 0);
    if (step == 5 && _catalog.isEmpty && ids > 0) await _loadCatalog();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _back() => _goTo(_step - 1);

  /// Salva as respostas a cada avanço; a resposta traz as metas recalculadas.
  Future<bool> _save() async {
    _a.parq = _parq.every((x) => x != null) ? [for (final x in _parq) x!] : null;
    _a.pains = _pains.isEmpty
        ? null
        : [for (final p in _pains.take(10)) AiPlanPain(p.region, p.label, p.intensity)];
    setState(() {
      _busy = true;
      _error = null;
    });
    final saved = await _api.saveCurrent(_a);
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (saved.isSuccess) {
        _draft = saved.value!;
      } else {
        _error = saved.error;
      }
    });
    return saved.isSuccess;
  }

  Future<void> _submit() async {
    if (!await _save()) return;
    setState(() => _busy = true);
    final sent = await _api.submit(_av.consentVersion);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!sent.isSuccess) {
      setState(() => _error = sent.error);
      return;
    }
    _watch(sent.value!);
  }

  // ---------------- Depois do envio: "gerando…" ----------------

  void _watch(AiPlanRequestSummary request) {
    setState(() => _status = request);
    _poll?.cancel();
    if (request.isFinished) return;
    _poll = Timer.periodic(const Duration(seconds: 5), (_) async {
      final r = await _api.get(request.id);
      if (!mounted || !r.isSuccess) return;
      setState(() => _status = r.value!);
      if (r.value!.isFinished) _poll?.cancel();
    });
  }

  /// O pedido que falhou não é mais rascunho: salvar as respostas cria um rascunho novo igual,
  /// e o aluno só revisa e autoriza de novo.
  Future<void> _retry() async {
    if (!await _save()) return;
    setState(() {
      _status = null;
      _consent = false;
      _step = 6;
    });
  }

  // ---------------- Catálogos ----------------

  Future<bool> _loadCatalog() async {
    setState(() => _busy = true);
    final list = await TrainingApi(context.read<ApiClient>()).listExercises();
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (list.isSuccess) {
        _catalog = list.value!;
      } else {
        _error = list.error;
      }
    });
    return list.isSuccess;
  }

  Future<void> _openPicker(bool liked) async {
    if (_catalog.isEmpty && !await _loadCatalog()) return;
    if (!mounted) return;
    bool has(List<String>? ids, String id) => ids?.contains(id) ?? false;
    final picked = await showExercisePicker(
      context,
      catalog: _catalog.where((e) => !has(_a.likedExerciseIds, e.id) && !has(_a.avoidExerciseIds, e.id)).toList(),
      child: Text(liked ? 'Exercício que você gosta de fazer.' : 'Exercício que você quer evitar.', style: saSmall(context)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (liked) {
        (_a.likedExerciseIds ??= []).add(picked.id);
      } else {
        (_a.avoidExerciseIds ??= []).add(picked.id);
      }
    });
  }

  Future<void> _pickFood() async {
    final food = await showFoodSearchSheet(context, mealName: 'Alimentos que você não come');
    if (food == null || !mounted) return;
    setState(() {
      _a.avoidFoodIds ??= [];
      if (!_a.avoidFoodIds!.contains(food.id)) _a.avoidFoodIds!.add(food.id);
      _foodNames[food.id] = food.name;
    });
  }

  // ---------------- Tela ----------------

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final draft = _draft;
    final gate = draft == null || _status != null ? null : _gate(context);
    final backDisabled = _step == 0 || _status != null || _busy;
    final inSteps = _step > 0 && _status == null;
    return Column(
      children: [
        // `.sa-bar`
        Container(
          color: c.bg,
          padding: const EdgeInsets.all(AppSpace.x1),
          child: Row(spacing: AppSpace.x1, children: [
            IconButton(
              tooltip: 'Voltar',
              constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
              onPressed: backDisabled ? null : _back,
              icon: AppIcon('page-left', color: backDisabled ? c.textMuted : c.text),
            ),
            Expanded(
              child: Text(inSteps ? _stepNames[_step - 1] : 'Plano com IA',
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            IconButton(
              tooltip: 'Sair',
              constraints: const BoxConstraints(minWidth: kMinTouch, minHeight: kMinTouch),
              onPressed: () => context.go('/inicio'),
              icon: AppIcon('xmark', color: c.text),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(AppSpace.x2, 0, AppSpace.x2, AppSpace.x2),
            children: [
              if (inSteps && gate == null && draft != null) ..._progress(context),
              if (_error != null) ...[AlertBox(_error!), const SizedBox(height: AppSpace.x2)],
              if (_loading)
                const Skeleton(lines: 6)
              else if (draft != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpace.x2,
                  children: _status != null
                      ? _statusView(context)
                      : gate ??
                          switch (_step) {
                            0 => _intro(context),
                            1 => _goalStep(context),
                            2 => _routineStep(context),
                            3 => _healthStep(context),
                            4 => _foodStep(context),
                            5 => _preferencesStep(context),
                            _ => _summaryStep(context),
                          },
                ),
            ],
          ),
        ),
        if (!_loading && draft != null && _status == null && gate == null)
          // `.sa-foot`
          Container(
            decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.border))),
            padding: const EdgeInsets.all(AppSpace.x2),
            child: SizedBox(width: double.infinity, child: _foot()),
          ),
      ],
    );
  }

  List<Widget> _progress(BuildContext context) {
    final c = context.colors;
    return [
      ExcludeSemantics(
        child: Row(spacing: 4, children: [
          for (var i = 1; i <= 6; i++)
            Expanded(
              child: Opacity(
                opacity: i == _step ? 0.55 : 1,
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= _step ? c.accent : c.raise,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        saEyebrow(context, 'Fase $_step de 6'),
        saEyebrow(context, _stepNames[_step - 1]),
      ]),
      const SizedBox(height: AppSpace.x2),
    ];
  }

  Widget _foot() {
    final missing = _missing;
    if (_step == 0) {
      return AppButton.primary(
          label: _draft!.id == null ? 'Começar' : 'Continuar de onde parei', expand: true, onPressed: () => _goTo(1));
    }
    if (_step == 6) {
      return AppButton.primary(
          label: _busy ? 'Enviando…' : missing ?? 'Gerar meu plano',
          expand: true,
          onPressed: _busy || missing != null ? null : _submit);
    }
    return AppButton.primary(
        label: missing ?? 'Continuar', expand: true, onPressed: _busy || missing != null ? null : () => _goTo(_step + 1));
  }

  Widget _heading(BuildContext context, String title, String lead, {String? eyebrow}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (eyebrow != null) saEyebrow(context, eyebrow),
          Semantics(header: true, child: Text(title, style: saH1(context))),
          Text(lead, style: saLead(context)),
        ],
      );

  Widget _h2(String text, {String? optional}) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.x1),
        child: Text.rich(TextSpan(text: text, style: saH2(context), children: [
          if (optional != null) TextSpan(text: '  $optional', style: saSmall(context)),
        ])),
      );

  Widget _small(String text) => Text(text, style: saSmall(context));

  Widget _block(String label, VoidCallback onPressed) =>
      SizedBox(width: double.infinity, child: AppButton.primary(label: label, expand: true, onPressed: onPressed));

  // ---------------- Travas antes do questionário ----------------

  List<Widget>? _gate(BuildContext context) {
    List<Widget> view(String title, String text, String href, String action) => [
          _heading(context, title, text, eyebrow: 'Plano com IA'),
          _block(action, () => context.go(href)),
        ];
    final a = _av;
    if (!a.trainingIncluded && !a.dietIncluded) {
      return view('Faz parte dos planos com IA', 'Assine um plano de aluno com treino ou dieta por IA para montar o seu.',
          '/assinatura', 'Ver planos');
    }
    if (!a.hasBirthDate) {
      return view('Falta sua data de nascimento',
          'Precisamos da idade para calcular suas metas. Preencha no perfil e volte aqui.', '/perfil', 'Abrir perfil');
    }
    if (!a.isAdult) {
      return view('Só para maiores de 18 anos', 'Peça um treino ao seu personal pelas solicitações.', '/solicitacoes',
          'Ir para solicitações');
    }
    if (!a.enabled) {
      return view('Chegando em breve', 'A geração por IA ainda não está liberada. Avisaremos quando estiver.', '/inicio',
          'Voltar ao início');
    }
    if (a.usedThisMonth >= a.monthlyLimit) {
      return view(
          'Limite do mês atingido',
          'Você já usou ${a.usedThisMonth} de ${a.monthlyLimit} itens este mês (musculação, endurance e dieta contam 1 cada). O limite renova no dia 1.',
          '/treinos',
          'Ver meus treinos');
    }
    return null;
  }

  // ---------------- Fase 0: abertura ----------------

  String get _scopeName => !_av.dietIncluded ? 'treino' : !_av.trainingIncluded ? 'dieta' : 'treino e dieta';

  List<Widget> _intro(BuildContext context) {
    final c = context.colors;
    Widget tip(int n, InlineSpan text) => Row(spacing: AppSpace.x1, children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Text('$n', style: mono(context, size: 12, weight: FontWeight.w700, color: c.accentHover)),
          ),
          Expanded(child: Text.rich(text, style: TextStyle(color: c.text, fontSize: 13))),
        ]);
    return [
      _heading(context, 'Seu plano de $_scopeName, montado por IA',
          '6 fases, uns 5 minutos. A sugestão usa só exercícios e alimentos do nosso catálogo e chega como rascunho para você revisar.',
          eyebrow: '${_av.usedThisMonth} de ${_av.monthlyLimit} itens este mês'),
      // `.sa-timeline`
      ExcludeSemantics(
        child: Row(spacing: 4, children: [
          for (final n in _stepNames)
            Expanded(
              child: Column(children: [
                Container(
                    height: 4,
                    decoration: BoxDecoration(color: c.raise, borderRadius: BorderRadius.circular(AppRadius.pill))),
                const SizedBox(height: AppSpace.x1),
                Text(n, textAlign: TextAlign.center, style: TextStyle(color: c.textMuted, fontSize: 10)),
              ]),
            ),
        ]),
      ),
      SaCard(children: [
        Text('Antes de começar', style: saH2(context)),
        tip(1, const TextSpan(children: [
          TextSpan(text: 'Já preenchemos o que sabemos de você: '),
          TextSpan(text: 'confira e corrija', style: TextStyle(fontWeight: FontWeight.w700)),
        ])),
        tip(2, const TextSpan(text: 'Se o questionário de saúde indicar risco, a IA não gera e mostramos o que fazer')),
        tip(3, const TextSpan(text: 'Nada é ativado sozinho: você abre, ajusta e ativa')),
      ]),
    ];
  }

  // ---------------- Fase 1: objetivo ----------------

  String get _profileLine {
    final p = _draft!.prefill;
    final sex = switch (p.sex) { 'female' => 'Feminino', 'male' => 'Masculino', _ => null };
    return [?sex, if (p.age != null) '${p.age} anos'].join(' · ');
  }

  Widget _linkCallout(String before, String link, String href, {String after = ''}) => SaCallout(
        icon: 'i',
        sandIcon: true,
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('$before '),
          _TextLink(link, () => context.go(href)),
          if (after.isNotEmpty) Text(after),
        ]),
      );

  List<Widget> _goalStep(BuildContext context) {
    final measured = _draft!.prefill.measuredAt;
    return [
      _heading(context, 'Qual é o seu objetivo?', 'Define a divisão do treino e a meta de calorias.'),
      if (_av.trainingIncluded && _av.dietIncluded)
        SaCard(children: [
          _h2('O que você quer gerar'),
          _seg(AiPlanCatalog.scopes, _a.scope, (v) => _a.scope = v, 'O que gerar'),
        ]),
      if (_a.wantsTraining)
        SaCard(children: [
          _h2('O que você quer treinar?'),
          _many(AiPlanCatalog.trainingTypes, () => _a.trainingTypes, (v) => _a.trainingTypes = v),
          _small(
              'Endurance é corrida, bike ou natação: a IA agenda 4 semanas na sua agenda. Cada item (musculação, endurance, dieta) conta 1 no limite do mês.'),
        ]),
      SaCard(children: [
        _h2('Objetivo principal'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpace.x1,
          crossAxisSpacing: AppSpace.x1,
          childAspectRatio: 2.4,
          children: [
            for (final (code, label) in AiPlanCatalog.goals)
              _GoalBlock(
                label: label,
                selected: _a.goal == code,
                onTap: () => _set(() {
                  _a.goal = code;
                  if (_a.secondaryGoal == code) _a.secondaryGoal = null;
                }),
              ),
          ],
        ),
        _h2('Objetivo secundário', optional: 'opcional'),
        _chips([for (final g in AiPlanCatalog.goals) if (g.$1 != _a.goal) g], _a.secondaryGoal, (v) => _a.secondaryGoal = v),
      ]),
      SaCard(children: [
        _h2('Há quanto tempo treina sem parar?'),
        _chips(AiPlanCatalog.trainingHistories, _a.trainingHistory, (v) => _a.trainingHistory = v),
        _h2('Como você se considera'),
        _seg(AiPlanCatalog.levels, _a.level, (v) => _a.level = v, 'Nível'),
      ]),
      SaCard(children: [
        saCardHead(context, 'Suas medidas', Text(_profileLine, style: mono(context, size: 12, color: context.colors.textMuted))),
        _mini([
          _number('Peso', 'kg', _a.weightKg, (v) => _a.weightKg = v),
          _number('Altura', 'cm', _a.heightCm, (v) => _a.heightCm = v),
          _number('% gordura', '%', _a.bodyFatPercent, (v) => _a.bodyFatPercent = v),
        ]),
        _small('O % de gordura é opcional. Peso e altura vêm da sua última avaliação, quando há.'),
      ]),
      if (measured == null)
        _linkCallout('Você ainda não tem avaliação. Com uma, o plano usa suas medidas, dores e condições de saúde.',
            'Fazer autoavaliação', '/autoavaliacao')
      else if (DateTime.now().difference(measured) > const Duration(days: 30))
        SaCallout(
          icon: 'i',
          sandIcon: true,
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Sua última avaliação é de '),
            Text(fmtDate(measured), style: mono(context, size: 13)),
            const Text('. Uma nova deixa o plano mais preciso. '),
            _TextLink('Fazer autoavaliação', () => context.go('/autoavaliacao')),
          ]),
        ),
      if (_needsSex)
        _linkCallout('Para a dieta precisamos do seu sexo biológico, que entra na conta das calorias.', 'Preencha no perfil',
            '/perfil',
            after: ' e volte aqui.'),
    ];
  }

  // ---------------- Fase 2: rotina ----------------

  List<Widget> _routineStep(BuildContext context) {
    final strengthDays = _a.wantsStrength || !_a.wantsEndurance;
    return [
      _heading(
          context,
          'Como é a sua rotina?',
          _a.wantsTraining
              ? 'O treino precisa caber no seu tempo e no que você tem à mão.'
              : 'Os dias de treino entram na sua meta de calorias.'),
      SaCard(children: [
        if (strengthDays) ...[
          _h2(_a.wantsEndurance ? 'Dias de musculação por semana' : 'Dias de treino por semana'),
          _numSeg([for (var d = 2; d <= 6; d++) d], _a.daysPerWeek, (v) => _a.daysPerWeek = v, 'Dias por semana'),
        ],
        if (_a.wantsTraining) ...[
          _h2('Tempo por treino'),
          _numSeg(AiPlanCatalog.sessionMinutes, _a.sessionMinutes, (v) => _a.sessionMinutes = v, 'Minutos por treino',
              unit: 'min'),
        ],
        _h2('Horário em que treina'),
        _seg(AiPlanCatalog.trainingTimes, _a.trainingTime, (v) => _a.trainingTime = v, 'Horário'),
      ]),
      if (_a.wantsStrength)
        SaCard(children: [
          _h2(_a.wantsEndurance ? 'Onde você faz musculação' : 'Onde você treina'),
          _chips(AiPlanCatalog.locations, _a.location, (v) => _a.location = v),
          if (_a.location != null && _a.location != 'full_gym') ...[
            _h2('O que tem disponível'),
            _many(AiPlanCatalog.equipment, () => _a.equipment, (v) => _a.equipment = v),
          ],
        ]),
      if (_a.wantsEndurance) ..._enduranceCards(context),
    ];
  }

  static int? _whole(double? v) => v?.round();

  List<Widget> _enduranceCards(BuildContext context) {
    final c = context.colors;
    final race = _a.raceDate;
    return [
      SaCard(children: [
        _h2('Endurance: modalidades'),
        _many(AiPlanCatalog.enduranceSports, () => _a.enduranceSports, (v) => _a.enduranceSports = v),
        _h2('Objetivo no endurance'),
        _chips(AiPlanCatalog.enduranceGoals, _a.enduranceGoal, (v) => _a.enduranceGoal = v),
        _h2('Dias de endurance por semana'),
        _numSeg([for (var d = 1; d <= 7; d++) d], _a.enduranceDaysPerWeek, (v) => _a.enduranceDaysPerWeek = v,
            'Dias de endurance por semana'),
      ]),
      SaCard(children: [
        _h2('Como você treina hoje'),
        _mini([
          _number('Por semana', 'min', _a.enduranceWeeklyMinutes?.toDouble(), (v) => _a.enduranceWeeklyMinutes = _whole(v)),
          _number('Treino mais longo', 'min', _a.enduranceLongestMinutes?.toDouble(),
              (v) => _a.enduranceLongestMinutes = _whole(v)),
        ]),
        Text.rich(TextSpan(style: saSmall(context), children: [
          const TextSpan(text: 'Some o endurance das últimas semanas. Começando agora? Ponha '),
          TextSpan(text: '0', style: mono(context, size: 12)),
          const TextSpan(text: ': a IA parte de treinos curtos.'),
        ])),
        _h2('Um teste ou prova recente', optional: 'opcional'),
        _mini([
          _number('Distância', 'km', _a.recentTestDistanceKm, (v) => _a.recentTestDistanceKm = v),
          _number('Tempo', 'min', _a.recentTestMinutes?.toDouble(), (v) => _a.recentTestMinutes = _whole(v)),
        ]),
        _h2('Prova-alvo', optional: 'opcional'),
        _mini([
          _number('Distância', 'km', _a.raceDistanceKm, (v) => _a.raceDistanceKm = v),
          _MiniBox(
            label: 'Data',
            child: Semantics(
              button: true,
              label: 'Data da prova',
              child: InkWell(
                onTap: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: race ?? now,
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 5),
                  );
                  if (picked != null) _set(() => _a.raceDate = picked);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(race == null ? '—' : fmtDate(race),
                        style: mono(context, size: 16, weight: FontWeight.w700, color: race == null ? c.textMuted : c.text)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ]),
      if ((_a.enduranceSports?.length ?? 0) > 0)
        SaCard(children: [
          if (_a.does('run')) ...[
            _h2('Onde você corre'),
            _chips(AiPlanCatalog.runVariants, _a.runVariant, (v) => _a.runVariant = v),
          ],
          if (_a.does('ride')) ...[
            _h2('Onde você pedala'),
            _chips(AiPlanCatalog.rideVariants, _a.rideVariant, (v) => _a.rideVariant = v),
          ],
          if (_a.does('swim')) ...[
            _h2('Onde você nada'),
            _chips(AiPlanCatalog.swimVariants, _a.swimVariant, (v) => _a.swimVariant = v),
            if (_a.swimVariant == 'pool') ...[
              _h2('Tamanho da piscina'),
              _numSeg(const [25, 50], _a.poolLengthMeters, (v) => _a.poolLengthMeters = v, 'Tamanho da piscina', unit: 'm'),
            ],
          ],
        ]),
      SaCallout(
        icon: 'i',
        sandIcon: true,
        child: Text.rich(TextSpan(children: [
          const TextSpan(
              text:
                  'Tem limiar (FC, ritmo ou FTP) cadastrado no Endurance? A IA usa as suas zonas. Sem limiar, o treino vem por esforço percebido ('),
          TextSpan(text: '1–10', style: mono(context, size: 13)),
          const TextSpan(text: ').'),
        ])),
      ),
    ];
  }

  // ---------------- Fase 3: saúde ----------------

  void _addMedication() {
    final name = _medication.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _a.medications ??= [];
      if (!_a.medications!.contains(name)) _a.medications!.add(name);
      _medication.clear();
    });
  }

  List<Widget> _healthStep(BuildContext context) {
    final meds = _a.medications;
    return [
      _heading(context, 'Sua saúde', 'Responda com sinceridade: é o que garante que a sugestão é segura para você.'),
      SaCard(children: [
        _h2('Questionário de prontidão (PAR-Q)'),
        for (var i = 0; i < 7; i++)
          _YesNoRow(
            first: i == 0,
            label: AiPlanCatalog.parq[i],
            aria: 'Pergunta ${i + 1}',
            value: _parq[i],
            onChanged: (v) => _set(() => _parq[i] = v),
          ),
      ]),
      SaCard(children: [
        _h2('Tem alguma destas condições?'),
        _many(AiPlanCatalog.conditions, () => _a.conditions, (v) => _a.conditions = v),
      ]),
      if (_blocked) ...[
        Semantics(
          liveRegion: true,
          child: const SaCallout(
            icon: '!',
            kind: 'warn',
            child: Text.rich(TextSpan(children: [
              TextSpan(text: 'Pelas suas respostas, o certo é '),
              TextSpan(text: 'falar com um médico', style: TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(
                  text:
                      ' antes de começar um treino novo. A IA não gera o plano nesse caso. Seu personal pode montar um com acompanhamento.'),
            ])),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: AppButton(label: 'Pedir um treino ao personal', expand: true, onPressed: () => context.go('/solicitacoes')),
        ),
      ],
      SaCard(children: [
        _h2('Sente dor em algum lugar?'),
        _small('Toque no corpo onde dói e dê uma nota de 0 a 10. Os exercícios vão poupar essas regiões.'),
        BodyPainMap(pains: _pains, onChanged: () => setState(() {})),
      ]),
      SaCard(children: [
        _h2('Remédios de uso contínuo'),
        if (meds != null && meds.isNotEmpty)
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (final med in [...meds])
              Semantics(
                label: 'Remover $med',
                excludeSemantics: true,
                child: SaChip(label: '$med ×', selected: true, onTap: () => _set(() => meds.remove(med))),
              ),
          ]),
        Row(spacing: AppSpace.x1, children: [
          Expanded(
            child: Semantics(
              label: 'Nome do remédio',
              child: TextField(
                controller: _medication,
                maxLength: 80,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _addMedication(),
                decoration: const InputDecoration(hintText: 'Nome do remédio', counterText: ''),
              ),
            ),
          ),
          AppButton(
            label: 'Adicionar',
            onPressed: _medication.text.trim().isEmpty || (meds?.length ?? 0) >= 20 ? null : _addMedication,
          ),
        ]),
        _h2('Cirurgias'),
        _TextArea(
          label: 'Cirurgias',
          hint: 'O que e quando (opcional)',
          initial: _a.surgeries ?? '',
          onChanged: (v) => _set(() => _a.surgeries = v.isEmpty ? null : v),
        ),
      ]),
    ];
  }

  // ---------------- Fase 4: alimentação ----------------

  Future<void> _pickTime(List<String> times, int idx) async {
    final parts = times[idx].split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 7, minute: int.tryParse(parts.elementAtOrNull(1) ?? '') ?? 0),
    );
    if (picked == null) return;
    _set(() => times[idx] = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
  }

  List<Widget> _foodStep(BuildContext context) {
    final c = context.colors;
    final times = _a.mealTimes;
    final foods = _a.avoidFoodIds;
    return [
      _heading(context, 'Como você come?', 'A dieta segue seus horários, restrições e bolso.'),
      SaCard(children: [
        _h2('Refeições por dia'),
        _numSeg([for (var m = 3; m <= 6; m++) m], _a.mealsPerDay, (v) {
          _a.mealsPerDay = v;
          _a.mealTimes = aiPlanMealTimes(_a.mealTimes, v);
        }, 'Refeições por dia'),
        if (times != null && times.isNotEmpty) ...[
          _h2('Horários aproximados'),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (var i = 0; i < times.length; i++)
              SizedBox(
                width: 112,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  Text.rich(TextSpan(style: saSmall(context), children: [
                    const TextSpan(text: 'Refeição '),
                    TextSpan(text: '${i + 1}', style: mono(context, size: 12)),
                  ])),
                  Semantics(
                    button: true,
                    label: 'Horário da refeição ${i + 1}',
                    child: Material(
                      color: c.surface2,
                      shape: RoundedRectangleBorder(
                          side: BorderSide(color: c.border), borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        onTap: () => _pickTime(times, i),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: kMinTouch),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(times[i], style: mono(context, size: 15, color: c.text)),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
          ]),
        ],
      ]),
      SaCard(children: [
        _h2('Restrição alimentar'),
        _chips(AiPlanCatalog.dietRestrictions, _a.dietRestriction, (v) => _a.dietRestriction = v),
        _h2('Alergias'),
        _many(AiPlanCatalog.allergies, () => _a.allergies, (v) => _a.allergies = v),
        if ((_a.allergies?.length ?? 0) > 0)
          _TextArea(
            label: 'Detalhes da alergia',
            hint: 'Detalhes da alergia (opcional)',
            initial: _a.allergyNotes ?? '',
            onChanged: (v) => _a.allergyNotes = v.isEmpty ? null : v,
          ),
        _h2('Alimentos que você não come'),
        if (foods != null && foods.isNotEmpty)
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (final id in [...foods])
              SaChip(label: '${_foodNames[id] ?? 'Alimento salvo'} ×', selected: true, onTap: () => _set(() => foods.remove(id))),
          ]),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(label: 'Buscar alimento', onPressed: (foods?.length ?? 0) >= 50 ? null : _pickFood),
        ),
      ]),
      SaCard(children: [
        _h2('Orçamento'),
        _seg(AiPlanCatalog.budgets, _a.budget, (v) => _a.budget = v, 'Orçamento'),
        _h2('Cozinha em casa?'),
        _seg(AiPlanCatalog.cooks, _a.cooks, (v) => _a.cooks = v, 'Cozinha em casa'),
        _mini([_number('Água por dia', 'L', _a.waterLiters, (v) => _a.waterLiters = v)]),
        _h2('Suplementos que já usa'),
        _many(AiPlanCatalog.supplements, () => _a.supplements, (v) => _a.supplements = v),
        _h2('Álcool'),
        _seg(AiPlanCatalog.alcohol, _a.alcohol, (v) => _a.alcohol = v, 'Álcool'),
      ]),
    ];
  }

  // ---------------- Fase 5: preferências ----------------

  Widget _exerciseList(String title, bool liked, List<String>? ids) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.x1,
        children: [
          _h2(title),
          if (ids != null && ids.isNotEmpty)
            Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
              for (final id in [...ids])
                SaChip(
                  label: '${_catalog.where((e) => e.id == id).firstOrNull?.name ?? 'Exercício salvo'} ×',
                  selected: true,
                  onTap: () => _set(() => ids.remove(id)),
                ),
            ]),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
                label: 'Adicionar exercício',
                onPressed: _busy || (ids?.length ?? 0) >= 50 ? null : () => _openPicker(liked)),
          ),
        ],
      );

  List<Widget> _preferencesStep(BuildContext context) => [
        _heading(context, 'Do que você gosta?',
            'Tudo opcional. A IA tenta encaixar o que você gosta e deixa de fora o que você evita.'),
        SaCard(children: [
          _exerciseList('Exercícios que você gosta', true, _a.likedExerciseIds),
          Divider(height: AppSpace.x2, color: context.colors.border),
          _exerciseList('Exercícios a evitar', false, _a.avoidExerciseIds),
        ]),
        SaCard(children: [
          _h2('Grupos com prioridade'),
          _many(AiPlanCatalog.muscleGroups, () => _a.priorityGroups, (v) => _a.priorityGroups = v),
          _YesNoRow(
            first: true,
            label: 'Aceita cardio no fim do treino?',
            aria: 'Cardio no fim',
            value: _a.acceptsCardio,
            onChanged: (v) => _set(() => _a.acceptsCardio = v),
          ),
        ]),
      ];

  // ---------------- Fase 6: resumo e consentimento ----------------

  InlineSpan _count(int n, String one, String many) => TextSpan(children: [
        TextSpan(text: '$n', style: mono(context, size: 14)),
        TextSpan(text: ' ${n == 1 ? one : many}'),
      ]);

  InlineSpan _monoMin(int? v) => TextSpan(children: [
        TextSpan(text: '${v ?? ''}', style: mono(context, size: 14)),
        _unit('min'),
      ]);

  TextSpan _unit(String unit) => TextSpan(text: unit, style: mono(context, size: 14 * 0.4, color: context.colors.textMuted));

  InlineSpan _summaryText(int step) {
    String l(List<AiOption> o, String? code) => AiPlanCatalog.label(o, code);
    TextSpan m(String t) => TextSpan(text: t, style: mono(context, size: 14));
    switch (step) {
      case 1:
        return TextSpan(
            text: '${l(AiPlanCatalog.scopes, _a.scope)} · ${l(AiPlanCatalog.goals, _a.goal)} · ${l(AiPlanCatalog.levels, _a.level)}');
      case 2 when _a.wantsEndurance:
        final sports = [for (final s in _a.enduranceSports ?? const <String>[]) l(AiPlanCatalog.enduranceSports, s).toLowerCase()];
        return TextSpan(children: [
          if (_a.wantsStrength) ...[const TextSpan(text: 'Musculação '), m('${_a.daysPerWeek}x'), const TextSpan(text: ' · ')],
          const TextSpan(text: 'Endurance '),
          m('${_a.enduranceDaysPerWeek}x'),
          TextSpan(text: ' (${sports.join(', ')}) · '),
          _monoMin(_a.sessionMinutes),
        ]);
      case 2 when _a.wantsTraining:
        return TextSpan(children: [
          m('${_a.daysPerWeek}x'),
          const TextSpan(text: ' por semana · '),
          _monoMin(_a.sessionMinutes),
          TextSpan(text: ' · ${l(AiPlanCatalog.locations, _a.location)}'),
        ]);
      case 2:
        return TextSpan(children: [m('${_a.daysPerWeek}x'), const TextSpan(text: ' por semana')]);
      case 3:
        return TextSpan(children: [
          const TextSpan(text: 'PAR-Q sem riscos · '),
          _count(_pains.length, 'dor', 'dores'),
          const TextSpan(text: ' · '),
          _count(_a.medications?.length ?? 0, 'remédio', 'remédios'),
        ]);
      case 4:
        return TextSpan(children: [
          _count(_a.mealsPerDay ?? 0, 'refeição', 'refeições'),
          TextSpan(
              text:
                  ' · ${l(AiPlanCatalog.dietRestrictions, _a.dietRestriction)} · orçamento ${l(AiPlanCatalog.budgets, _a.budget).toLowerCase()}'),
        ]);
      default:
        return TextSpan(children: [
          _count(_a.likedExerciseIds?.length ?? 0, 'que gosta', 'que gosta'),
          const TextSpan(text: ' · '),
          _count(_a.avoidExerciseIds?.length ?? 0, 'a evitar', 'a evitar'),
        ]);
    }
  }

  Widget _summaryRow(int step, {bool first = false}) {
    final c = context.colors;
    return InkWell(
      onTap: () => _goTo(step),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
        child: Row(spacing: AppSpace.x1, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              saEyebrow(context, _stepNames[step - 1]),
              Text.rich(_summaryText(step), style: TextStyle(color: c.text, fontSize: 14)),
            ]),
          ),
          AppIcon('page-right', size: 20, color: c.textMuted),
        ]),
      ),
    );
  }

  List<Widget> _summaryStep(BuildContext context) {
    final c = context.colors;
    final t = _draft!.targets;
    Widget target(String label, String value, String unit) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
              _small(label),
              Text.rich(TextSpan(children: [
                TextSpan(text: value, style: mono(context, size: 26, weight: FontWeight.w700, color: c.accentHover)),
                TextSpan(text: unit, style: mono(context, size: 26 * 0.4, color: c.textMuted)),
              ])),
            ]),
          ),
        );
    final left = _quotaLeft;
    return [
      _heading(context, 'Confira e gere', 'Toque em uma fase para corrigir.'),
      if (t != null && _a.wantsDiet)
        SaCard(children: [
          _h2('Suas metas calculadas'),
          Row(spacing: AppSpace.x1, children: [
            target('Calorias por dia', fmtInt(t.targetKcal), 'kcal'),
            target('Proteína', '${t.proteinGrams}', 'g'),
          ]),
          Text.rich(TextSpan(style: saSmall(context), children: [
            const TextSpan(text: 'Gasto em repouso '),
            TextSpan(text: '${fmtInt(t.basalKcal)} kcal', style: mono(context, size: 12)),
            const TextSpan(text: ' · manutenção '),
            TextSpan(text: '${fmtInt(t.maintenanceKcal)} kcal', style: mono(context, size: 12)),
            const TextSpan(text: '. A conta é nossa; a IA só distribui nas refeições.'),
          ])),
        ]),
      // `.ai-summary`
      Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2),
        decoration: BoxDecoration(
            color: c.surface, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(children: [
          _summaryRow(1, first: true),
          _summaryRow(2),
          _summaryRow(3),
          if (_a.wantsDiet) _summaryRow(4),
          if (_a.wantsStrength) _summaryRow(5),
        ]),
      ),
      Text.rich(TextSpan(style: saSmall(context), children: [
        const TextSpan(text: 'Este pedido usa '),
        TextSpan(text: '${_a.quotaUnits}', style: mono(context, size: 12)),
        const TextSpan(text: ' de '),
        TextSpan(text: '$left', style: mono(context, size: 12)),
        TextSpan(text: left == 1 ? ' item que resta no mês.' : ' itens que restam no mês.'),
      ])),
      SaCard(children: [
        Semantics(
          checked: _consent,
          child: InkWell(
            onTap: () => _set(() => _consent = !_consent),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(value: _consent, onChanged: (v) => _set(() => _consent = v ?? false)),
              ),
              Expanded(
                child: Text.rich(TextSpan(style: TextStyle(color: c.text, fontSize: 13), children: [
                  const TextSpan(text: '$_consentText '),
                  TextSpan(text: 'v${_av.consentVersion}', style: mono(context, size: 12, color: c.textMuted)),
                ])),
              ),
            ]),
          ),
        ),
      ]),
      const SaCallout(
        icon: 'i',
        sandIcon: true,
        child: Text('É uma sugestão automática e não substitui a avaliação de um profissional. Revise antes de usar.'),
      ),
    ];
  }

  // ---------------- Status do pedido ----------------

  List<Widget> _statusView(BuildContext context) {
    final c = context.colors;
    final s = _status!;
    switch (s.status) {
      case 'completed':
        Widget done(String icon, String label, String href, [Widget? extra]) => Expanded(
              child: Semantics(
                link: true,
                child: Material(
                  color: c.surface,
                  shape: RoundedRectangleBorder(
                      side: BorderSide(color: c.border), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    onTap: () => context.go(href),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 96),
                      padding: const EdgeInsets.all(AppSpace.x1),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 4, children: [
                        AppIcon(icon, size: 24, color: c.text),
                        Text(label, textAlign: TextAlign.center, style: TextStyle(color: c.text, fontWeight: FontWeight.w700)),
                        ?extra,
                      ]),
                    ),
                  ),
                ),
              ),
            );
        final notes = s.notes;
        return [
          _heading(context, 'Seu plano está pronto', 'Sugestão gerada por IA: revise e ajuste no editor antes de usar.',
              eyebrow: 'Pronto'),
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: AppSpace.x1, children: [
            if (s.workoutPlanId case final planId?) done('activity', 'Ver treino', '/treinos/$planId'),
            if (s.enduranceWorkoutCount > 0)
              done(
                'calendar',
                'Ver agenda',
                '/endurance',
                Text.rich(
                  textAlign: TextAlign.center,
                  TextSpan(style: saSmall(context), children: [
                    TextSpan(text: '${s.enduranceWorkoutCount}', style: mono(context, size: 12)),
                    const TextSpan(text: ' treinos'),
                    if (s.enduranceStartDate case final start?) ...[
                      const TextSpan(text: ' a partir de '),
                      TextSpan(text: fmtDayMonth(start), style: mono(context, size: 12)),
                    ],
                  ]),
                ),
              ),
            if (s.dietId != null) done('clipboard-check', 'Ver dieta', '/dieta'),
          ]),
          if (notes != null) ...[
            for (final alert in notes.alertas) SaCallout(icon: '!', sandIcon: true, child: Text(alert)),
            if (notes.justificativa.trim().isNotEmpty)
              SaCard(children: [
                _h2('Por que este plano'),
                Text(notes.justificativa, style: TextStyle(color: c.textMuted, fontSize: 14, height: 1.5)),
              ]),
          ],
          const SaCallout(
            icon: 'i',
            sandIcon: true,
            child: Text('É uma sugestão automática e não substitui a avaliação de um profissional.'),
          ),
        ];
      case 'failed':
        return [
          _heading(context, 'Não conseguimos gerar desta vez',
              s.error ?? 'Esse pedido não conta no seu limite do mês. Tente de novo em alguns minutos.',
              eyebrow: 'Não deu certo'),
          SizedBox(
            width: double.infinity,
            child: AppButton.primary(label: 'Tentar de novo', expand: true, onPressed: _busy ? null : _retry),
          ),
        ];
      default:
        return [
          _heading(context, 'Montando seu plano…',
              'Leva alguns minutos. Pode sair desta tela: avisamos no sino quando ficar pronto.',
              eyebrow: 'Pedido de ${fmtDayMonthTime(s.submittedAt ?? s.createdAt)}'),
          const _WaitDots(),
        ];
    }
  }

  // ---------------- Peças ----------------

  /// Escolha única em pílulas (lista longa) — tocar de novo desmarca.
  Widget _chips(List<AiOption> options, String? value, ValueChanged<String?> set) =>
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        for (final (code, label) in options)
          SaChip(label: label, selected: value == code, onTap: () => _set(() => set(value == code ? null : code))),
      ]);

  /// Escolha única curta, em segmento.
  Widget _seg(List<AiOption> options, String? value, ValueChanged<String> set, String aria) => SaSeg<String?>(
        label: aria,
        full: true,
        options: [for (final o in options) (o.$1, o.$2)],
        value: value,
        onChanged: (v) => _set(() => set(v!)),
      );

  /// Segmento de números (dias, minutos, metros), em mono.
  Widget _numSeg(List<int> values, int? value, ValueChanged<int> set, String aria, {String? unit}) =>
      _NumSeg(values: values, value: value, unit: unit, label: aria, onChanged: (v) => _set(() => set(v)));

  /// Múltipla escolha em pílulas; lista vazia volta a nulo.
  Widget _many(List<AiOption> options, List<String>? Function() get, ValueChanged<List<String>?> set) =>
      Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
        for (final (code, label) in options)
          SaChip(
            label: label,
            selected: get()?.contains(code) ?? false,
            onTap: () => _set(() {
              final list = [...?get()];
              if (!list.remove(code)) list.add(code);
              set(list.isEmpty ? null : list);
            }),
          ),
      ]);

  /// `.sa-mini`: duas colunas de caixas.
  Widget _mini(List<Widget> boxes) => LayoutBuilder(
        builder: (_, box) {
          final w = (box.maxWidth - AppSpace.x1) / 2;
          return Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, children: [
            for (final b in boxes) SizedBox(width: w, child: b),
          ]);
        },
      );

  Widget _number(String label, String unit, double? value, ValueChanged<double?> set) => _MiniBox(
        label: label,
        child: _NumberInput(
          label: label,
          unit: unit,
          initial: value == null ? '' : fmtNum(value),
          onChanged: (v) => _set(() => set(parseDecimal(v))),
        ),
      );
}

/// `.sa-goal`: bloco elevado; o marcado ganha contorno terracota e fundo suave.
class _GoalBlock extends StatelessWidget {
  const _GoalBlock({required this.label, required this.selected, required this.onTap});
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
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(label, style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.sa-seg.full` com números em mono e a unidade a 40%.
class _NumSeg extends StatelessWidget {
  const _NumSeg({required this.values, required this.value, required this.onChanged, required this.label, this.unit});
  final List<int> values;
  final int? value;
  final ValueChanged<int> onChanged;
  final String label;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
        child: Row(spacing: 2, children: [
          for (final v in values)
            Expanded(
              child: Semantics(
                button: true,
                selected: v == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: AppMotion.of(context, AppMotion.quick),
                    constraints: const BoxConstraints(minHeight: 40),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v == value ? c.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                          text: '$v',
                          style: mono(context, size: 13, weight: FontWeight.w600, color: v == value ? c.onAccent : c.textMuted)),
                      if (unit != null)
                        TextSpan(text: unit, style: mono(context, size: 13 * 0.4 + 2, color: v == value ? c.onAccent : c.textMuted)),
                    ])),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// `.sa-yn`: pergunta à esquerda, Não/Sim à direita; linha de 1 px entre as perguntas.
class _YesNoRow extends StatelessWidget {
  const _YesNoRow({required this.label, required this.aria, required this.value, required this.onChanged, this.first = false});
  final String label, aria;
  final bool? value;
  final ValueChanged<bool> onChanged;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 12),
      decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: c.border))),
      child: Row(spacing: AppSpace.x1, children: [
        Expanded(child: Text(label, style: TextStyle(color: c.text, fontSize: 14))),
        SaSeg<bool?>(label: aria, options: const [(false, 'Não'), (true, 'Sim')], value: value, onChanged: (v) => onChanged(v!)),
      ]),
    );
  }
}

/// `.sa-mini label`: caixa elevada com rótulo pequeno em cima.
class _MiniBox extends StatelessWidget {
  const _MiniBox({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.x1),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
        Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
        child,
      ]),
    );
  }
}

/// Número decimal com o próprio controlador (o valor inicial vem do rascunho).
class _NumberInput extends StatefulWidget {
  const _NumberInput({required this.label, required this.unit, required this.initial, required this.onChanged});
  final String label, unit, initial;
  final ValueChanged<String> onChanged;

  @override
  State<_NumberInput> createState() => _NumberInputState();
}

class _NumberInputState extends State<_NumberInput> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, spacing: 4, children: [
      Expanded(
        child: Semantics(
          label: widget.label,
          child: TextField(
            controller: _controller,
            onChanged: widget.onChanged,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: mono(context, size: 20, weight: FontWeight.w700, color: c.text),
            decoration: InputDecoration.collapsed(
                hintText: '—', hintStyle: mono(context, size: 20, weight: FontWeight.w700, color: c.textMuted)),
          ),
        ),
      ),
      Text(widget.unit, style: mono(context, size: 20 * 0.4, color: c.textMuted)),
    ]);
  }
}

/// Texto livre de várias linhas com o próprio controlador.
class _TextArea extends StatefulWidget {
  const _TextArea({required this.label, required this.hint, required this.initial, required this.onChanged});
  final String label, hint, initial;
  final ValueChanged<String> onChanged;

  @override
  State<_TextArea> createState() => _TextAreaState();
}

class _TextAreaState extends State<_TextArea> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.label,
        child: TextField(
          controller: _controller,
          onChanged: (v) => widget.onChanged(v.trim()),
          maxLength: 300,
          minLines: 2,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(hintText: widget.hint, counterText: ''),
        ),
      );
}

/// Link em texto dentro do aviso.
class _TextLink extends StatelessWidget {
  const _TextLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        link: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Align(
              widthFactor: 1,
              child: Text(label,
                  style: TextStyle(
                      color: context.colors.accentHover, decoration: TextDecoration.underline, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );
}

/// `.ai-wait`: três pontos pulsando; parados com movimento reduzido.
class _WaitDots extends StatefulWidget {
  const _WaitDots();

  @override
  State<_WaitDots> createState() => _WaitDotsState();
}

class _WaitDotsState extends State<_WaitDots> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _anim.stop();
    } else if (!_anim.isAnimating) {
      _anim.repeat();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduced = AppMotion.reduced(context);
    return Semantics(
      liveRegion: true,
      label: 'Montando seu plano',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: AnimatedBuilder(
          animation: _anim,
          builder: (_, _) => Row(mainAxisAlignment: MainAxisAlignment.center, spacing: AppSpace.x1, children: [
            for (var i = 0; i < 3; i++)
              Opacity(
                opacity: reduced ? 0.6 : 0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * math.pi * (_anim.value - i * 0.2 / 1.2))),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(AppRadius.pill)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
