import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/coupon_api.dart';
import '../../app/format.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../../widgets/buttons.dart';
import 'home_widgets.dart';

/// `CouponCarousel`: um cupom por vez, setas, bolinhas e troca a cada 10 s. Pausa com o
/// dedo em cima (o "mouse em cima" do APP) e some para quem pediu menos movimento.
class CouponCarousel extends StatefulWidget {
  const CouponCarousel({super.key, required this.coupons, this.compact = false});

  final List<Coupon> coupons;

  /// Versão pequena, no fim do início do aluno: sem descrição, setas nem barra de tempo.
  final bool compact;

  static const interval = Duration(seconds: 10);

  @override
  State<CouponCarousel> createState() => _CouponCarouselState();
}

class _CouponCarouselState extends State<CouponCarousel> with SingleTickerProviderStateMixin {
  late final _timer = AnimationController(vsync: this, duration: CouponCarousel.interval)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(_index + 1);
    });
  int _index = 0;
  String? _copied;
  double _dragDx = 0;
  bool _reduced = false;

  int get _count => widget.coupons.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    if (_count > 1 && !_reduced && !_timer.isAnimating) _timer.forward(from: 0);
    if (_reduced) _timer.stop();
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  void _go(int index) {
    setState(() {
      _index = ((index % _count) + _count) % _count;
      _copied = null;
    });
    if (!_reduced) _timer.forward(from: 0);
  }

  void _pause(bool paused) {
    if (_reduced || _count < 2) return;
    // Conta só o tempo sem pausa: quem tirou o dedo não perde a vez.
    paused ? _timer.stop() : _timer.forward();
  }

  Future<void> _copy(Coupon coupon) async {
    try {
      await Clipboard.setData(ClipboardData(text: coupon.code!));
      if (mounted) setState(() => _copied = coupon.id);
    } on PlatformException {
      // Sem área de transferência o código continua à vista para copiar à mão.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_count == 0) return const SizedBox.shrink();
    final c = context.colors;
    final coupon = widget.coupons[_index];
    final compact = widget.compact;

    return Semantics(
      container: true,
      label: 'Cupons dos parceiros',
      child: Listener(
        onPointerDown: (_) => _pause(true),
        onPointerUp: (_) => _pause(false),
        onPointerCancel: (_) => _pause(false),
        child: GestureDetector(
          onHorizontalDragStart: (_) => _dragDx = 0,
          onHorizontalDragUpdate: (d) => _dragDx += d.delta.dx,
          onHorizontalDragEnd: (_) {
            if (_count > 1 && _dragDx.abs() > 40) _go(_index + (_dragDx < 0 ? 1 : -1));
          },
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: AppSpace.x2),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpace.x2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.x1),
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  compact ? 'CUPONS DOS PARCEIROS' : 'Cupons dos parceiros',
                                  style: compact
                                      ? mono(context, size: 11.2, weight: FontWeight.w700, color: c.textMuted)
                                          .copyWith(letterSpacing: 0.7)
                                      : TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
                                ),
                              ),
                            ),
                            if (_count > 1) ...[
                              Text('${_index + 1}/$_count', style: mono(context, size: 14, color: c.textMuted)),
                              if (!compact) ...[
                                const SizedBox(width: AppSpace.x1),
                                _Arrow('‹', 'Cupom anterior', () => _go(_index - 1)),
                                const SizedBox(width: AppSpace.x1),
                                _Arrow('›', 'Próximo cupom', () => _go(_index + 1)),
                              ],
                            ],
                          ],
                        ),
                      ),
                      Semantics(
                        liveRegion: true,
                        child: AnimatedSwitcher(
                          duration: AppMotion.of(context, const Duration(milliseconds: 350)),
                          switchInCurve: Curves.ease,
                          layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a),
                              child: child,
                            ),
                          ),
                          child: KeyedSubtree(key: ValueKey(coupon.id), child: _slide(context, coupon)),
                        ),
                      ),
                      if (_count > 1)
                        Padding(
                          padding: EdgeInsets.only(top: compact ? AppSpace.x1 : AppSpace.x2),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < _count; i++)
                                Semantics(
                                  button: true,
                                  selected: i == _index,
                                  label: 'Cupom ${i + 1}: ${widget.coupons[i].storeName}',
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _go(i),
                                    child: SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: Center(
                                        child: AnimatedContainer(
                                          duration: AppMotion.of(context, AppMotion.base),
                                          curve: AppMotion.standard,
                                          width: i == _index ? 24 : 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: i == _index ? c.accent : c.border,
                                            borderRadius: BorderRadius.circular(AppRadius.pill),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                // `.coupon-progress`: linha de 1 px que enche até a troca.
                if (_count > 1 && !compact && !_reduced)
                  Positioned(
                    left: AppSpace.x2,
                    right: AppSpace.x2,
                    bottom: 0,
                    child: ExcludeSemantics(
                      child: Container(
                        height: 1,
                        color: c.border,
                        alignment: Alignment.centerLeft,
                        child: AnimatedBuilder(
                          animation: _timer,
                          builder: (context, _) =>
                              FractionallySizedBox(widthFactor: _timer.value, child: Container(height: 1, color: c.accent)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _slide(BuildContext context, Coupon coupon) {
    final c = context.colors;
    final compact = widget.compact;
    final side = compact ? 48.0 : 72.0;
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: side,
        height: side,
        color: c.surface2,
        alignment: Alignment.center,
        child: coupon.imageUrl != null
            ? Image.network(coupon.imageUrl!,
                width: side,
                height: side,
                fit: BoxFit.cover,
                semanticLabel: coupon.storeName,
                errorBuilder: (_, _, _) => _initials(context, coupon))
            : _initials(context, coupon),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(coupon.storeName.toUpperCase(),
            style: mono(context, size: 11.2, weight: FontWeight.w600, color: c.textMuted).copyWith(letterSpacing: 0.7)),
        const SizedBox(height: 4),
        Text(coupon.title, style: TextStyle(fontSize: compact ? 15.2 : 20, fontWeight: FontWeight.w800, color: c.text)),
        if (!compact && (coupon.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(coupon.description!, style: muted(context)),
        ],
        if ((coupon.code ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          CustomPaint(
            painter: DashedBorderPainter(color: c.border, radius: AppRadius.md),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              // Wrap: no cupom compacto a coluna é estreita e o botão desce para baixo do código.
              child: Wrap(
                spacing: AppSpace.x1,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(coupon.code!, style: mono(context, weight: FontWeight.w700)),
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      onTap: () => _copy(coupon),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 32),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.md)),
                        child: Text(_copied == coupon.id ? 'Copiado' : 'Copiar',
                            style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w600, color: c.text)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );

    final url = safeHttpLink(coupon.destinationUrl);
    final action = url == null ? null : AppButton.primary(label: 'Ver oferta', onPressed: () => openExternal(url));

    if (compact) {
      return Row(
        children: [
          image,
          const SizedBox(width: AppSpace.x2),
          Expanded(child: body),
          if (action != null) ...[const SizedBox(width: AppSpace.x2), action],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [image, const SizedBox(width: AppSpace.x2), Expanded(child: body)]),
        if (action != null) ...[
          const SizedBox(height: AppSpace.x2),
          AppButton.primary(label: 'Ver oferta', onPressed: () => openExternal(url), expand: true),
        ],
      ],
    );
  }

  Widget _initials(BuildContext context, Coupon coupon) => ExcludeSemantics(
        child: Text(initials(coupon.storeName),
            style: TextStyle(color: context.colors.sand, fontSize: widget.compact ? 16 : 25.6, fontWeight: FontWeight.w800)),
      );
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.glyph, this.label, this.onTap);

  final String glyph, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(glyph, style: mono(context, size: 17.6, weight: FontWeight.w700)),
        ),
      ),
    );
  }
}
