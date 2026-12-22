import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/endurance_api.dart';
import '../../api/season_api.dart';
import '../../auth/auth_state.dart';
import '../../layout/main_shell.dart' show goBackTo;
import '../../layout/student_nav.dart';
import '../../season/season_models.dart';
import '../../season/season_progress_models.dart';
import '../../season/season_training_models.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import '../../widgets/confirmation.dart';
import '../../widgets/feedback.dart';
import '../../widgets/training/perf_parts.dart';
import '../endurance/endurance_ui.dart' show endNote;
import '../endurance/free_session_form.dart';
import '../system_pages.dart';
import 'season_builder.dart';
import 'season_follow_up.dart';
import 'season_trainings.dart';
import 'season_ui.dart';
import 'season_views.dart';

/// `SeasonPage.razor`: `/temporada` (aluno), `/alunos/:id/temporada` e `/pacientes/:id/temporada`.
/// Só o personal monta; aluno, nutricionista e gestor só veem.
class SeasonPage extends StatefulWidget {
  const SeasonPage({super.key, this.studentId, this.view, this.week, this.api});

  final String? studentId;

  /// Visão (macro, treinos ou aluno) e semana abertas: ficam no endereço para o Voltar cair nelas.
  final String? view;
  final int? week;

  /// Injetável para teste; por padrão, o cliente do app.
  final SeasonApi? api;

  @override
  State<SeasonPage> createState() => _SeasonPageState();
}

class _SeasonPageState extends State<SeasonPage> {
  late final SeasonApi _api = widget.api ?? SeasonApi(context.read<ApiClient>());
  SeasonCatalog? _catalog;
  SeasonCurrent? _ctx;
  SeasonDraft? _draft;
  SeasonPlan? _preview;
  String? _loadError, _saveError, _previewError;
  bool _busy = false, _previewing = false, _editing = false, _conflict = false, _freeLogged = false;
  late String _view = const {'macro', 'treinos', 'aluno'}.contains(widget.view) ? widget.view! : 'macro';
  List<SeasonBaseOption> _bases = const [];
  SeasonBaseReview? _review;
  (String?,)? _reviewed;
  SeasonTrainingWeek? _thisWeek;
  SeasonProgress? _progress;
  Timer? _debounce;
  int _generation = 0;

  String? get _role => context.read<AuthState>().currentUser?.role;
  bool get _isStudent => _role == Roles.student;
  SeasonInfo? get _season => _ctx?.season;
  bool get _showBuilder => _ctx?.canManage == true && (_season == null || _editing);
  bool get _dirty => _season != null && _draft != null && _season!.draft != _draft;
  SeasonPlan? get _plan => _season != null && !_dirty ? _season!.plan : _preview;
  int get _studentWeek => _season != null && !_dirty ? _season!.currentWeek : 1;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _loadError = _saveError = _previewError = null;
      _conflict = _editing = false;
      _preview = null;
    });
    final catalog = _catalog == null ? await _api.catalog() : null;
    final current = await _api.current(widget.studentId);
    if (!mounted) return;
    setState(() {
      if (catalog != null && !catalog.isSuccess) {
        _loadError = catalog.error;
        return;
      }
      _catalog ??= catalog!.value;
      if (!current.isSuccess) {
        _loadError = current.error;
        return;
      }
      _ctx = current.value;
      _draft = _ctx!.season?.draft ?? (_ctx!.canManage ? _newDraft() : null);
    });
    await _loadBases();
    if (!mounted) return;
    await _loadThisWeek();
    await _loadProgress();
  }

  /// Planos que podem ser a base. Com plano ativo, ele já vem escolhido na temporada nova.
  Future<void> _loadBases() async {
    final ctx = _ctx;
    _bases = const [];
    _review = null;
    _reviewed = null;
    if (ctx == null || !ctx.canManage || (_season != null && _season!.rules < 2)) return;
    final bases = await _api.baseOptions(ctx.ownerId);
    if (!mounted) return;
    setState(() {
      _bases = bases.value ?? const [];
      final current = _bases.where((b) => b.kind == 'atual').firstOrNull;
      if (_season == null && current != null) _draft = _draft!.withBase('plano', current.planId);
    });
    await _loadReview();
  }

  /// Exercícios da base com aviso e cuidados da última avaliação, antes de gerar.
  Future<void> _loadReview() async {
    final ctx = _ctx, d = _draft;
    if (ctx == null || d == null || _reviewed == (d.basePlanId,)) return;
    _reviewed = (d.basePlanId,);
    final review = await _api.baseReview(ctx.ownerId, d.basePlanId);
    if (mounted && _reviewed == (d.basePlanId,)) setState(() => _review = review.value);
  }

  /// Visão e semana no endereço, sem virar um passo a mais do Voltar.
  void _setView(String view, [int? week]) {
    setState(() => _view = view);
    final address = currentAddress(context);
    if (address == null || !address.contains('/temporada')) return;
    goBackTo(context, '${Uri.parse(address).path}?visao=$view${week == null ? '' : '&semana=$week'}');
  }

  /// Feito × planejado, sinal de semana leve e proposta da próxima temporada (fase 3).
  Future<void> _loadProgress() async {
    final s = _season;
    _progress = null;
    if (s == null) return;
    final progress = await _api.progress(s.id);
    if (mounted && progress.isSuccess) setState(() => _progress = progress.value);
  }

  Future<void> _decideLightWeek(bool accept) async {
    final s = _season, signal = _progress?.signal;
    if (s == null || signal == null) return;
    setState(() {
      _busy = true;
      _saveError = null;
    });
    final result = await _api.decideLightWeek(s.id, signal.week, accept);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _saveError = result.error);
    // A semana leve muda o plano (carga e sessões): recarrega a temporada inteira.
    if (accept) return _reload();
    setState(() => _progress = result.value);
  }

  /// Encerra a atual (fica no histórico) e cria a próxima pela proposta, ainda sem gerar os treinos.
  Future<void> _startNext(SeasonNextProposal next) async {
    final s = _season, ctx = _ctx;
    if (s == null || ctx == null) return;
    final ok = await askConfirmation(
      context,
      title: 'Começar a próxima temporada',
      message: 'A temporada atual é encerrada e fica no histórico. A próxima entra com a proposta; você ajusta e gera os treinos.',
      confirmLabel: 'Começar',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final ended = await _api.end(s.id);
    final created = ended.isSuccess ? await _api.create(ctx.ownerId, next.draft) : null;
    if (!mounted) return;
    setState(() => _busy = false);
    await _reload();
    if (!mounted) return;
    setState(() => _saveError = !ended.isSuccess ? ended.error : created != null && !created.isSuccess ? created.error : null);
  }

  bool get _applied => _season?.appliedAt != null && !_dirty;

  /// "Esta semana" da visão do aluno: só o que o personal liberou tem conteúdo.
  Future<void> _loadThisWeek() async {
    final s = _season;
    _thisWeek = null;
    if (s == null || s.appliedAt == null || s.currentWeek < 1 || s.currentWeek > s.plan.weeks.length) return;
    final week = await _api.week(s.id, s.currentWeek);
    if (mounted && week.isSuccess) setState(() => _thisWeek = week.value);
  }

  Future<void> _applyTrainings() async {
    final s = _season, ctx = _ctx;
    if (s == null || ctx == null) return;
    setState(() {
      _busy = true;
      _saveError = null;
    });
    final result = await _api.apply(s.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _saveError = result.error);
    setState(() {
      _ctx = ctx.withSeason(s.withApplied(result.value!.appliedAt));
    });
    _setView('treinos');
    await _loadThisWeek();
  }

  /// Rascunho vazio: começa na próxima segunda, 12 semanas, semana leve pelo nível.
  static SeasonDraft _newDraft() {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = (DateTime.monday - today.weekday + 7) % 7;
    return SeasonDraft(
      objective: '',
      startDate: today.add(Duration(days: days == 0 ? 7 : days)),
      durationWeeks: 12,
      deloadMode: 'auto',
      distribution: 'pol',
      firstPhaseSource: 'clutch',
      modalities: const [],
      events: const [],
    );
  }

  void _onDraft(SeasonDraft d) {
    setState(() {
      _draft = d;
      _saveError = null;
      _previewError = null;
    });
    // Temporada das regras antigas não tem base.
    if (_season == null || _season!.rules >= 2) _loadReview();
    _debounce?.cancel();
    final gen = ++_generation;
    if (d.principal == null || (_season != null && !_dirty)) {
      setState(() => _preview = null);
      return;
    }
    setState(() => _previewing = true);
    // Simula na API a cada mudança (o motor é um só); a resposta velha é descartada.
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final result = await _api.preview(_ctx!.ownerId, d);
      if (!mounted || gen != _generation) return;
      setState(() {
        _previewing = false;
        _preview = result.isSuccess ? result.value : null;
        _previewError = result.isSuccess ? null : result.error;
      });
    });
  }

  Future<void> _save() async {
    final d = _draft, ctx = _ctx;
    if (d == null || ctx == null) return;
    setState(() {
      _busy = true;
      _saveError = null;
    });
    final s = _season;
    final result = s == null ? await _api.create(ctx.ownerId, d) : await _api.update(s.id, s.version, d);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.isSuccess) {
        // Versão velha: a API recusa em vez de sobrescrever o que outra pessoa salvou.
        _conflict = s != null && (result.error ?? '').toLowerCase().contains('mudou');
        _saveError = result.error;
        return;
      }
      _ctx = ctx.withSeason(result.value);
      _draft = result.value!.draft;
      _preview = null;
      _editing = false;
    });
  }

  Future<void> _end() async {
    final s = _season;
    if (s == null) return;
    final ok = await askConfirmation(
      context,
      title: 'Encerrar temporada',
      message: 'A temporada sai de ativa e fica no histórico do aluno. Dá para montar outra em seguida.',
      confirmLabel: 'Encerrar',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final result = await _api.end(s.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.isSuccess) return setState(() => _saveError = result.error);
    await _reload();
  }

  // Personal sem plano pago: lê a temporada que já existe, mas não monta nem ajusta.
  Widget _planNotice(BuildContext context) => SeasonWarn(
    'A temporada faz parte dos planos pagos. Assine um plano para montar e ajustar a periodização dos seus alunos.',
    action: AppButton.primary(label: 'Ver planos', onPressed: () => context.go('/planos')),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final cat = _catalog, ctx = _ctx, draft = _draft, plan = _plan;
    final children = <Widget>[
      // A própria temporada também volta: chega-se aqui pelo botão Temporada de Treinos.
      Align(
        alignment: Alignment.centerLeft,
        child: AppButton(
          label: '← Voltar',
          onPressed: () => goBackTo(
              context,
              widget.studentId == null
                  ? '/treinos'
                  : _role == Roles.nutritionist
                  ? '/pacientes'
                  : studentSheet(widget.studentId!)),
        ),
      ),
      if (_loadError != null)
        SeasonWarn(_loadError!)
      else if (cat == null || ctx == null)
        const Skeleton.cards(count: 2)
      else if (draft == null && ctx.needsPlan)
        _planNotice(context)
      else if (draft == null)
        EmptyState(
          iconName: 'calendar',
          title: 'Sem temporada',
          description: _isStudent
              ? 'Seu personal ainda não montou a sua temporada.'
              : 'Este aluno ainda não tem temporada. Só o personal monta.',
        )
      else ...[
        PageTitle(_isStudent ? 'Minha temporada' : 'Temporada · ${ctx.ownerName}'),
        if (ctx.needsPlan) _planNotice(context),
        if (!_isStudent && plan != null)
          Align(
            alignment: Alignment.centerLeft,
            child: PerfSegmented<String>(
              label: 'Visão',
              options: [('macro', 'Macro'), if (_applied) ('treinos', 'Treinos'), ('aluno', 'Como o aluno vê')],
              value: _view == 'treinos' && !_applied ? 'macro' : _view,
              onChanged: _setView,
            ),
          ),
        if (_season != null && ctx.canManage && !_editing)
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              if (_season!.appliedAt == null) ...[
                AppButton(label: 'Ajustar temporada', onPressed: () => setState(() => _editing = true)),
                AppButton.primary(label: 'Gerar os treinos', onPressed: _busy ? null : _applyTrainings),
              ] else
                AppButton.primary(label: 'Ajustar temporada', onPressed: () => setState(() => _editing = true)),
            ],
          ),
        if (!_showBuilder && _saveError != null) SeasonWarn(_saveError!),
        if (_showBuilder)
          SeasonBuilder(
            catalog: cat,
            context: ctx,
            draft: draft,
            onChanged: _onDraft,
            bases: _bases,
            review: _review,
            showBase: _season == null || _season!.rules >= 2,
            existing: _season != null,
            dirty: _dirty,
            busy: _busy,
            error: _saveError,
            onSave: _save,
            onEnd: _end,
          ),
        if (_conflict)
          SeasonWarn(
            'Outra pessoa salvou esta temporada antes de você.',
            action: AppButton(label: 'Recarregar', onPressed: _reload),
          ),
        if (plan == null)
          Text(
            _previewing ? 'Montando a temporada…' : _previewError ?? 'Escolha a modalidade principal e o objetivo para ver a temporada.',
            style: TextStyle(color: c.textMuted, fontSize: 13.5),
          )
        else if (_view == 'treinos' && _applied && !_isStudent)
          SeasonTrainings(
            api: _api,
            season: _season!,
            catalog: cat,
            week: widget.week,
            onWeek: (w) => _setView('treinos', w),
          )
        else if (_isStudent || _view == 'aluno')
          SeasonStudentView(
            plan: plan,
            draft: draft,
            catalog: cat,
            week: _studentWeek,
            applied: _applied,
            thisWeek: _thisWeek,
            freeSession: _isStudent
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x1, children: [
                    if (_freeLogged) endNote(context, 'Sessão registrada. Ela conta na carga da semana.'),
                    FreeSessionForm(
                      api: EnduranceApi(context.read<ApiClient>()),
                      onSaved: (_) => setState(() => _freeLogged = true),
                    ),
                  ])
                : null,
          )
        else ...[
          if (_progress != null && ctx.canManage && !_dirty)
            SeasonFollowUp(progress: _progress!, busy: _busy, newRules: (_season?.rules ?? 1) >= 2, onDecide: _decideLightWeek, onStartNext: _startNext),
          SeasonResult(
            progress: _dirty ? null : _progress,
            plan: plan,
            draft: draft,
            catalog: cat,
            studentWasNew: _season?.studentWasNew ?? ctx.isNewStudent,
            eyebrow: _season == null
                ? 'Prévia · ainda não salva'
                : _dirty
                ? 'Prévia das alterações'
                : 'Temporada ativa · semana ${_season!.currentWeek}',
          ),
        ],
      ],
    ];
    return KeepScroll(builder: (_, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x4),
      children: [
        for (final (i, w) in children.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpace.x2),
            child: w,
          ),
      ],
    ));
  }
}
