import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';
import '../buttons.dart';
import '../surfaces.dart';

// `PhotoCropper.razor` + `photo-crop.js` (APP 7f6d02e): enquadrar a foto da avaliação antes de
// enviar. Arrastar, pinça ou o controle para zoom e girar 90°. Quadro fixo 3:4 (retrato), para
// frente/lado/costas saírem do mesmo tamanho e a comparação lado a lado ficar alinhada.

/// Tamanho do corte (3:4).
const kCropOutWidth = 960, kCropOutHeight = 1280;

/// O formato do corte. O APP gera JPEG pelo canvas; o `dart:ui` só codifica PNG, e a API
/// aceita PNG e recodifica para WebP ao guardar, então o resultado final é o mesmo.
const kCropContentType = 'image/png';

/// Posição da foto no quadro: centrada nele, com `translate(tx,ty) rotate(rot) scale(s)` em
/// pixels da tela. As contas são as do `photo-crop.js`.
class CropTransform {
  CropTransform(this.imageWidth, this.imageHeight);

  final double imageWidth, imageHeight;
  Size frame = Size.zero;
  int rot = 0;
  double tx = 0, ty = 0, s = 1;

  Size get _dims => rot % 180 != 0 ? Size(imageHeight, imageWidth) : Size(imageWidth, imageHeight);

  /// Zoom vai de "foto inteira no quadro" (afastar) até 4x o "quadro cheio".
  ({double min, double cover, double max}) limits() {
    final d = _dims;
    final contain = math.min(frame.width / d.width, frame.height / d.height);
    final cover = math.max(frame.width / d.width, frame.height / d.height);
    return (min: contain, cover: cover, max: cover * 4);
  }

  /// A foto não sai do quadro: maior que ele, sempre o cobre; menor, fica dentro.
  void clamp() {
    final d = _dims, l = limits();
    s = s.clamp(l.min, l.max);
    final mx = (d.width * s - frame.width).abs() / 2;
    final my = (d.height * s - frame.height).abs() / 2;
    tx = tx.clamp(-mx, mx);
    ty = ty.clamp(-my, my);
  }

  /// Quadro cheio e centrado (ao abrir e ao girar).
  void fill() {
    tx = 0;
    ty = 0;
    s = limits().cover;
    clamp();
  }

  void rotate() {
    rot = (rot + 90) % 360;
    fill();
  }

  /// O controle de zoom, 0–100.
  double get zoom {
    final l = limits();
    return l.max == l.min ? 0 : (100 * (s - l.min) / (l.max - l.min)).roundToDouble();
  }

  set zoom(double v) {
    final l = limits();
    s = l.min + (l.max - l.min) * v / 100;
    clamp();
  }
}

/// O que está no quadro, redesenhado em [outW]×[outH] (mesma proporção), em PNG. O fundo
/// [fill] só aparece quando a foto é afastada além do quadro.
Future<Uint8List?> renderCrop(ui.Image image, CropTransform t, Color fill,
    {int outW = kCropOutWidth, int outH = kCropOutHeight}) async {
  if (t.frame.width <= 0) return null;
  final k = outW / t.frame.width;
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()), Paint()..color = fill)
    ..translate(outW / 2 + t.tx * k, outH / 2 + t.ty * k)
    ..rotate(t.rot * math.pi / 180)
    ..scale(t.s * k, t.s * k)
    ..drawImage(image, Offset(-image.width / 2, -image.height / 2), Paint()..filterQuality = FilterQuality.high);
  final out = await recorder.endRecording().toImage(outW, outH);
  try {
    return (await out.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
  } finally {
    out.dispose();
  }
}

/// Abre o enquadramento da foto [source] (bytes da galeria/câmera). Devolve o corte em
/// [kCropOutWidth]×[kCropOutHeight] ([kCropContentType]) ou `null` se cancelar.
Future<Uint8List?> showPhotoCropper(BuildContext context, {required Uint8List source, required String title}) {
  final c = context.colors;
  return showGeneralDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Enquadrar foto de $title',
    barrierColor: c.bg.withValues(alpha: 0.8),
    transitionDuration: AppMotion.of(context, AppMotion.base),
    transitionBuilder: (context, a, _, child) =>
        FadeTransition(opacity: CurvedAnimation(parent: a, curve: AppMotion.standard), child: child),
    pageBuilder: (context, _, _) => PhotoCropper(source: source, title: title),
  );
}

/// `.crop-sheet`: o quadro, girar + zoom e Cancelar / Usar foto. Fecha devolvendo os bytes.
class PhotoCropper extends StatefulWidget {
  const PhotoCropper({super.key, required this.source, required this.title});

  final Uint8List source;
  final String title;

  @override
  State<PhotoCropper> createState() => _PhotoCropperState();
}

class _PhotoCropperState extends State<PhotoCropper> {
  ui.Image? _image;
  CropTransform? _t;
  bool _failed = false, _busy = false, _sized = false;
  double _lastScale = 1;

  bool get _ready => _image != null;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.source);
      final frame = await codec.getNextFrame();
      if (!mounted) return frame.image.dispose();
      setState(() {
        _image = frame.image;
        _t = CropTransform(frame.image.width.toDouble(), frame.image.height.toDouble());
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _cancel() => Navigator.of(context).pop();

  Future<void> _done() async {
    final image = _image, t = _t;
    if (image == null || t == null || _busy) return;
    setState(() => _busy = true);
    Uint8List? bytes;
    try {
      bytes = await renderCrop(image, t, context.colors.bg);
    } catch (_) {}
    if (!mounted) return;
    if (bytes == null) {
      setState(() {
        _failed = true;
        _busy = false;
      });
      return;
    }
    Navigator.of(context).pop(bytes);
  }

  Widget _frame(BuildContext context, double width) {
    final c = context.colors;
    final size = Size(width, width * 4 / 3);
    final t = _t;
    if (t != null) {
      t.frame = size;
      if (!_sized) {
        t.fill();
        _sized = true;
      } else {
        t.clamp();
      }
    }
    final image = _image;
    return GestureDetector(
      onScaleStart: (_) => _lastScale = 1,
      onScaleUpdate: t == null
          ? null
          : (d) => setState(() {
                t.tx += d.focalPointDelta.dx;
                t.ty += d.focalPointDelta.dy;
                if (d.pointerCount > 1) {
                  t.s *= d.scale / _lastScale;
                  _lastScale = d.scale;
                }
                t.clamp();
              }),
      child: Container(
        width: size.width,
        height: size.height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.bg,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null && t != null)
              Center(
                child: OverflowBox(
                  maxWidth: double.infinity,
                  maxHeight: double.infinity,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..translateByDouble(t.tx, t.ty, 0, 1)
                      ..rotateZ(t.rot * math.pi / 180)
                      ..scaleByDouble(t.s, t.s, 1, 1),
                    child: RawImage(image: image, width: t.imageWidth, height: t.imageHeight, fit: BoxFit.fill),
                  ),
                ),
              ),
            // Terços: a mesma ajuda da grade das fotos para centralizar o corpo.
            IgnorePointer(child: CustomPaint(painter: _ThirdsPainter(c.sand.withValues(alpha: 0.35)))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final screen = MediaQuery.sizeOf(context);
    final t = _t;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: Focus(
        autofocus: true,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.x2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: Material(
                  color: c.modalSurface,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: c.border),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Semantics(
                    scopesRoute: true,
                    namesRoute: true,
                    explicitChildNodes: true,
                    label: 'Enquadrar foto de ${widget.title}',
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpace.x2),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: AppSpace.x2,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Semantics(
                                header: true,
                                child: Text('Enquadrar · ${widget.title}',
                                    style: TextStyle(color: c.text, fontSize: 17.6, fontWeight: FontWeight.w800)),
                              ),
                              Text('Arraste para posicionar. Pinça ou o controle para aproximar e afastar.',
                                  style: TextStyle(color: c.textMuted, fontSize: 13.6)),
                            ],
                          ),
                          LayoutBuilder(
                            builder: (context, box) {
                              // `width: min(100%, (100dvh - 296px) * .75)`.
                              final width = math.max(0.0, math.min(box.maxWidth, (screen.height - 296) * 0.75));
                              return Center(child: _frame(context, width));
                            },
                          ),
                          if (_failed) const AlertBox('Não foi possível ler a foto.'),
                          Row(
                            spacing: AppSpace.x2,
                            children: [
                              _RotateButton(
                                onPressed: _ready ? () => setState(() => t!.rotate()) : null,
                              ),
                              Expanded(
                                child: Semantics(
                                  label: 'Zoom',
                                  child: SizedBox(
                                    height: 48,
                                    child: Slider(
                                      value: t == null || !_sized ? 0 : t.zoom.clamp(0, 100),
                                      max: 100,
                                      divisions: 100,
                                      activeColor: c.accent,
                                      inactiveColor: c.border,
                                      onChanged: _ready ? (v) => setState(() => t!.zoom = v) : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            spacing: AppSpace.x1,
                            children: [
                              Expanded(child: AppButton(label: 'Cancelar', expand: true, onPressed: _cancel)),
                              Expanded(
                                child: AppButton.primary(
                                  label: 'Usar foto',
                                  expand: true,
                                  onPressed: _ready && !_busy ? _done : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RotateButton extends StatelessWidget {
  const _RotateButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: 'Girar 90 graus',
      excludeSemantics: true,
      child: Material(
        color: c.surface2,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: c.border),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: AppIcon('rotate-right', size: 20, color: onPressed == null ? c.textFaint : c.text),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThirdsPainter extends CustomPainter {
  const _ThirdsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (final f in const [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), p);
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), p);
    }
  }

  @override
  bool shouldRepaint(_ThirdsPainter old) => old.color != color;
}
