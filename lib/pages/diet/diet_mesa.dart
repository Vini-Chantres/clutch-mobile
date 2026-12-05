import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../nutrition/household_measure.dart';
import '../../nutrition/nutrition_models.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../training/active_workout_state.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/nutrition/nutrition_values.dart';
import '../home/home_widgets.dart' show unitSpan;
import 'diet_logic.dart';

/// Desenho da mesa: [kind] "fab" (miniatura) ou "sheet" (folha), [state] o JSON do
/// `clutchMesa.update`, [onPick] o toque numa refeição. Os testes trocam por um vazio
/// (sem plataforma, o WebView não existe).
typedef MesaViewBuilder = Widget Function(String kind, String state, ValueChanged<String> onPick);

MesaViewBuilder mesaViewBuilder =
    (kind, state, onPick) => MesaWebView(key: ValueKey(kind), kind: kind, state: state, onPick: onPick);

/// JSON da mesa (`DietMesa.OnAfterRenderAsync`): refeições, alimentos com os dados de
/// desenho, refeição ativa, visão e câmera.
String mesaState({
  required List<MesaMeal> meals,
  required Map<String, Food> foods,
  required String? active,
  required bool day,
  required bool top,
  MesaGhost? ghost,
  String? justAdded,
}) =>
    jsonEncode({
      'meals': [
        for (final m in meals)
          {
            'id': m.id,
            'name': m.name,
            'time': timeMinutes(m.time) == null ? '' : timeText(m.time),
            'items': [
              for (final i in m.items) {'key': i.key, 'fid': i.foodId, 'g': i.grams, 'kcal': i.macros.calories},
            ],
          },
      ],
      'active': active,
      'view': day ? 'day' : 'meal',
      'cam': top ? 'top' : '3d',
      'ghost': ghost == null ? null : {'fid': ghost.foodId, 'g': ghost.grams},
      'justAdded': justAdded,
      'foods': [
        for (final f in foods.values)
          {
            'id': f.id,
            'name': f.name,
            'isLiquid': f.isLiquid,
            'category': f.category,
            'tableModel': f.tableModel,
            'servings': [
              for (final s in f.servings) {'name': s.name, 'plural': s.plural, 'grams': s.grams, 'source': s.source},
            ],
          },
      ],
    });

/// `DietMesa.razor` no celular: miniatura flutuante (prato, kcal e refeição) que abre a
/// mesa numa folha. O desenho é o `mesa3d.js` do APP num WebView com os arquivos do app.
class DietMesa extends StatefulWidget {
  const DietMesa({
    super.key,
    required this.meals,
    required this.foods,
    this.activeId,
    this.onPickMeal,
    this.ghost,
    this.justAdded,
    this.raised = false,
  });

  final List<MesaMeal> meals;
  final Map<String, Food> foods;
  final String? activeId;
  final ValueChanged<String>? onPickMeal;
  final MesaGhost? ghost;
  final String? justAdded;

  /// Durante a busca a miniatura sobe para o topo e não cobre os resultados.
  final bool raised;

  @override
  State<DietMesa> createState() => _DietMesaState();
}

class _DietMesaState extends State<DietMesa> {
  static const _plateRoles = [('veg', 'Verduras e legumes'), ('prot', 'Proteína'), ('carb', 'Carboidrato')];

  final _portal = OverlayPortalController();
  bool _sheetOpen = false, _top = false, _day = false;

  MesaMeal? get _active => widget.meals.where((m) => m.id == widget.activeId).firstOrNull ?? widget.meals.firstOrNull;

  String? _model(String foodId, String key) {
    final model = widget.foods[foodId]?.tableModel;
    final value = model is Map ? model[key] : null;
    return value is String ? value : null;
  }

  @override
  void initState() {
    super.initState();
    _portal.show();
  }

  void _open() => setState(() {
        _sheetOpen = true;
        _day = false;
      });

  void _close() => setState(() => _sheetOpen = false);

  String _state() => mesaState(
        meals: widget.meals,
        foods: widget.foods,
        active: _active?.id,
        day: _day,
        top: _top,
        ghost: widget.ghost,
        justAdded: widget.justAdded,
      );

  void _pick(String id) => widget.onPickMeal?.call(id);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_sheetOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _sheetOpen) _close();
        },
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (context) => Positioned.fill(
            child: Material(type: MaterialType.transparency, child: _sheetOpen ? _sheet(context) : _fabLayer(context)),
          ),
          child: const SizedBox.shrink(),
        ),
      );

  Widget _fabLayer(BuildContext context) {
    final c = context.colors;
    final pad = MediaQuery.paddingOf(context);
    var workoutBar = false;
    try {
      workoutBar = context.select<ActiveWorkoutState, bool>((s) => s.hasActiveWorkout);
    } on ProviderNotFoundException {
      // Fora do app (testes de tela): sem barra de treino.
    }
    final active = _active;
    final kcal = active?.totals.calories ?? 0;
    final fab = Semantics(
      button: true,
      label: 'Ver a mesa de ${active?.name ?? 'refeição'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _open,
        child: Container(
          width: 136,
          padding: const EdgeInsets.all(AppSpace.x1),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 2, children: [
            IgnorePointer(child: _host(context, 'fab', 88)),
            Text.rich(TextSpan(children: [
              TextSpan(text: round0(kcal), style: mono(context, size: 13, weight: FontWeight.w700, color: c.text)),
              unitSpan(context, 'kcal', 13),
            ])),
            Text(active?.name ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.textMuted)),
          ]),
        ),
      ),
    );
    return Stack(children: [
      AnimatedPositioned(
        duration: AppMotion.of(context, const Duration(milliseconds: 200)),
        right: AppSpace.x2,
        top: widget.raised ? pad.top + AppSpace.x2 : null,
        bottom: widget.raised ? null : pad.bottom + (workoutBar ? 88 : AppSpace.x2),
        child: fab,
      ),
    ]);
  }

  Widget _sheet(BuildContext context) {
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    return Stack(children: [
      Positioned.fill(
        child: GestureDetector(onTap: _close, child: ColoredBox(color: c.bg.withValues(alpha: 0.72))),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.of(context, const Duration(milliseconds: 220)),
          curve: Curves.easeOut,
          builder: (_, t, child) =>
              Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child)),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: 'Mesa',
            child: Container(
              constraints: BoxConstraints(maxHeight: size.height * 0.88),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.border)),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    AppSpace.x2, AppSpace.x2, AppSpace.x2, AppSpace.x2 + MediaQuery.paddingOf(context).bottom),
                child: _panel(context),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _host(BuildContext context, String kind, double height) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          height: height,
          color: context.colors.bg,
          child: mesaViewBuilder(kind, _state(), _pick),
        ),
      );

  Widget _seg(BuildContext context, String label, List<(String, bool, VoidCallback)> options) {
    final c = context.colors;
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (text, pressed, onTap) in options)
            Semantics(
              button: true,
              toggled: pressed,
              child: GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: AppMotion.of(context, AppMotion.base),
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: pressed ? c.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(text,
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: pressed ? c.onAccent : c.textMuted)),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final c = context.colors;
    final active = _active;
    final totals = active?.totals ?? FoodMacros.zero;
    final plate = active?.items.where((i) => _model(i.foodId, 'recipiente') == 'prato').toList() ?? const <MesaItem>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpace.x2, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.start,
        spacing: AppSpace.x1,
        runSpacing: AppSpace.x1,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('MESA',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.accent, letterSpacing: 1.1)),
            Semantics(
              header: true,
              child: Text(_day ? 'Dia inteiro' : active?.name ?? 'Refeição',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.text)),
            ),
            Text.rich(
              TextSpan(
                children: _day
                    ? [
                        TextSpan(text: '${widget.meals.length}', style: mono(context, size: 13)),
                        const TextSpan(text: ' refeições · toque numa para abrir'),
                      ]
                    : [
                        if (timeMinutes(active?.time) != null) ...[
                          TextSpan(text: timeText(active?.time), style: mono(context, size: 13)),
                          const TextSpan(text: ' · '),
                        ],
                        TextSpan(text: round0(totals.calories), style: mono(context, size: 13)),
                        unitSpan(context, 'kcal', 13),
                      ],
              ),
              style: TextStyle(fontSize: 13, color: c.textMuted),
            ),
          ]),
          Wrap(spacing: AppSpace.x1, runSpacing: AppSpace.x1, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _seg(context, 'Ângulo', [
              ('3D', !_top, () => setState(() => _top = false)),
              ('De cima', _top, () => setState(() => _top = true)),
            ]),
            _seg(context, 'Visão', [
              ('Refeição', !_day, () => setState(() => _day = false)),
              ('Dia', _day, () => setState(() => _day = true)),
            ]),
            Semantics(
              button: true,
              label: 'Fechar mesa',
              excludeSemantics: true,
              child: InkWell(
                onTap: _close,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(
                  width: kMinTouch,
                  height: kMinTouch,
                  child: Center(child: AppIcon('xmark', size: 20, color: c.text)),
                ),
              ),
            ),
          ]),
        ],
      ),
      _host(context, 'sheet', 340),
      if (!_day && active != null) ...[
        MacroBar(protein: totals.protein, carbohydrates: totals.carbohydrates, fat: totals.fat),
        if (plate.isNotEmpty)
          Wrap(spacing: AppSpace.x2, runSpacing: AppSpace.x1, children: [
            for (final (role, label) in _plateRoles)
              _plateCheck(context, label, plate.any((i) => _model(i.foodId, 'papelNoPrato') == role)),
          ]),
        if (active.items.isEmpty)
          Text('Nenhum alimento ainda.', style: TextStyle(color: c.textMuted))
        else
          Column(spacing: AppSpace.x1, children: [
            for (final item in active.items)
              Row(spacing: AppSpace.x1, children: [
                FoodSwatch(food: widget.foods[item.foodId]),
                Expanded(
                  child: Text('${item.measure} · ${widget.foods[item.foodId]?.label ?? 'Alimento'}',
                      style: TextStyle(fontSize: 13, color: c.text)),
                ),
                Text.rich(TextSpan(children: [
                  TextSpan(text: round0(item.grams), style: mono(context, size: 13)),
                  unitSpan(context, widget.foods[item.foodId]?.unit ?? 'g', 13),
                ])),
              ]),
          ]),
      ],
    ]);
  }

  Widget _plateCheck(BuildContext context, String label, bool ok) {
    final c = context.colors;
    return Semantics(
      label: '$label${ok ? ' (tem)' : ' (falta)'}',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
        if (ok)
          AppIcon('check', size: 16, color: c.good)
        else
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.textFaint)),
          ),
        Text(label, style: TextStyle(fontSize: 13, color: ok ? c.good : c.textMuted)),
      ]),
    );
  }
}

/// O `mesa3d.js` do APP num WebView: `assets/mesa3d/index.html` com o three.js r128 local.
/// Nada sai para a rede (só `file:`); o toque numa refeição volta pelo canal `MesaChannel`.
class MesaWebView extends StatefulWidget {
  const MesaWebView({super.key, required this.kind, required this.state, required this.onPick});

  final String kind, state;
  final ValueChanged<String> onPick;

  @override
  State<MesaWebView> createState() => _MesaWebViewState();
}

class _MesaWebViewState extends State<MesaWebView> {
  late final WebViewController _web;
  bool _ready = false;
  String? _sent, _theme;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('MesaChannel', onMessageReceived: (m) => _message(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) =>
            r.url.startsWith('file:') ? NavigationDecision.navigate : NavigationDecision.prevent,
        onPageFinished: (_) => _boot(),
      ))
      ..loadFlutterAsset('assets/mesa3d/index.html');
  }

  static String _hex(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  String _themeJson() {
    final c = context.colors;
    return jsonEncode({
      '--bg': _hex(c.bg),
      '--text-muted': _hex(c.textMuted),
      '--sand': _hex(c.sand),
      '--sidebar-text': _hex(c.sidebarText),
      '--topbar-bg': _hex(c.topbarBg),
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _web.setBackgroundColor(context.colors.bg);
    final theme = _themeJson();
    if (_ready && theme != _theme) {
      _theme = theme;
      _web.runJavaScript('mesaBridge.theme($theme)');
    }
  }

  @override
  void didUpdateWidget(MesaWebView old) {
    super.didUpdateWidget(old);
    _push();
  }

  void _boot() {
    if (!mounted) return;
    _theme = _themeJson();
    _sent = widget.state;
    _web.runJavaScript('mesaBridge.theme($_theme); mesaBridge.place(${jsonEncode(widget.kind)}, $_sent);');
  }

  void _message(String raw) {
    final msg = jsonDecode(raw);
    if (msg is! Map) return;
    switch (msg['type']) {
      case 'ready':
        _ready = true;
        _push();
      case 'pick':
        if (msg['id'] is String) widget.onPick(msg['id'] as String);
    }
  }

  void _push() {
    if (!_ready || widget.state == _sent) return;
    _sent = widget.state;
    _web.runJavaScript('mesaBridge.update(${widget.state})');
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
        controller: _web,
        gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
      );
}
