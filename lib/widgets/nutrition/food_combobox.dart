import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/api_client.dart';
import '../../api/foods_api.dart';
import '../../nutrition/nutrition_models.dart';
import '../../pages/home/home_widgets.dart' show unitSpan;
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../training/training_models.dart' show formatDecimalPt;

/// `FoodCombobox.razor`: campo de busca e lista na mesma caixa. Digitar filtra no catálogo
/// inteiro (no servidor), e a lista abre logo abaixo, separada do texto por 1 px.
class FoodCombobox extends StatefulWidget {
  const FoodCombobox({super.key, required this.id, this.value, this.selectedName, required this.onPick});

  final String id;

  /// Id do alimento escolhido.
  final String? value;
  final String? selectedName;
  final ValueChanged<Food> onPick;

  @override
  State<FoodCombobox> createState() => _FoodComboboxState();
}

class _FoodComboboxState extends State<FoodCombobox> {
  static const _pageSize = 50;
  late final _api = FoodsApi(context.read<ApiClient>());
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _results = <Food>[];
  String _query = '';
  int _page = 0, _total = 0;
  bool _open = false, _loading = false;
  String? _error;
  Timer? _debounce, _closing;

  @override
  void initState() {
    super.initState();
    _text.text = widget.selectedName ?? '';
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _closing?.cancel();
        _openList();
      } else {
        // O foco sai antes do toque chegar na opção: espera um instante.
        _closing?.cancel();
        _closing = Timer(const Duration(milliseconds: 150), _close);
      }
    });
  }

  @override
  void didUpdateWidget(FoodCombobox old) {
    super.didUpdateWidget(old);
    if (!_open) _text.text = widget.selectedName ?? '';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _closing?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _openList() {
    if (_open) return;
    setState(() => _open = true);
    if (_results.isEmpty) _search('');
  }

  void _onInput(String text) {
    if (!_open) setState(() => _open = true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String query) {
    _query = query.trim();
    _page = 0;
    _results.clear();
    return _loadMore();
  }

  Future<void> _loadMore() async {
    final query = _query;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _api.search(query, _page + 1, _pageSize);
    // Resposta de uma busca já substituída por outra digitação: descarta.
    if (!mounted || query != _query) return;
    setState(() {
      _loading = false;
      if (!result.isSuccess) {
        _error = result.error;
        return;
      }
      _page++;
      _total = result.value!.total;
      _results.addAll(result.value!.items);
    });
  }

  void _pick(Food food) {
    _closing?.cancel();
    setState(() => _open = false);
    _text.text = food.name;
    _focus.unfocus();
    widget.onPick(food);
  }

  void _close() {
    // Já fechou pela escolha: não volta o texto para o nome antigo.
    if (!mounted || !_open) return;
    setState(() => _open = false);
    _text.text = widget.selectedName ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.vertical(
      top: const Radius.circular(AppRadius.md),
      bottom: Radius.circular(_open ? 0 : AppRadius.md),
    );
    Widget status(String text, {bool alert = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
          child: Semantics(
            liveRegion: true,
            child: Text(text, style: TextStyle(color: alert ? c.dangerText : c.textMuted)),
          ),
        );
    Widget option({required VoidCallback onTap, required Widget child, bool selected = false}) => Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            onTap: onTap,
            hoverColor: c.surface2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: kMinTouch),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.x2, vertical: AppSpace.x1),
                child: child,
              ),
            ),
          ),
        );

    // A lista é parte da mesma região de toque do campo: tocar nela não fecha.
    return TextFieldTapRegion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
            child: TextField(
              key: ValueKey(widget.id),
              controller: _text,
              focusNode: _focus,
              maxLength: 120,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: _onInput,
              style: TextStyle(color: c.text),
              decoration: InputDecoration(
                hintText: 'Digite para buscar',
                counterText: '',
                filled: true,
                fillColor: c.fieldBg,
                enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.border)),
                focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.sand)),
              ),
            ),
          ),
          if (_open)
            Container(
              constraints: const BoxConstraints(maxHeight: 288),
              decoration: BoxDecoration(
                color: c.fieldBg,
                border: Border(top: BorderSide(color: c.border)),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.md)),
              ),
              child: Semantics(
                label: 'Alimentos',
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final food in _results)
                      option(
                        selected: food.id == widget.value,
                        onTap: () => _pick(food),
                        child: Row(
                          spacing: AppSpace.x2,
                          children: [
                            Expanded(child: Text(food.name, style: TextStyle(color: c.text))),
                            Text.rich(TextSpan(children: [
                              TextSpan(text: formatDecimalPt(food.calories, 1)),
                              unitSpan(context, 'kcal', 14),
                            ]), style: mono(context, size: 14, color: c.textMuted)),
                          ],
                        ),
                      ),
                    if (_loading)
                      status('Buscando...')
                    else if (_error != null)
                      status(_error!, alert: true)
                    else if (_results.isEmpty)
                      status('Nenhum alimento encontrado.')
                    else if (_results.length < _total)
                      option(
                        onTap: _loadMore,
                        child: Center(child: Text('Mostrar mais', style: TextStyle(color: c.textMuted))),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
