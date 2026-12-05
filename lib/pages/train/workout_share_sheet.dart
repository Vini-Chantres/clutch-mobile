import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/format.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/buttons.dart';
import '../../widgets/training/training_modal.dart';

/// O que vai no cartão. Os textos já chegam formatados (pt-BR).
class ShareData {
  const ShareData({
    required this.date,
    required this.routine,
    required this.student,
    required this.duration,
    required this.volume,
    required this.sets,
    this.equivalence,
    this.groups = const [],
    this.records = const [],
  });

  final String date, routine, student, duration, volume, sets;
  final String? equivalence;
  final List<(String, String)> groups, records;
}

/// `WorkoutShareSheet.razor`: imagem gerada no aparelho, Story 1080×1920 ou Post 1080×1350,
/// com foto opcional e chaves para equivalência, grupos e recordes. Nada sobe ao servidor.
Future<void> showWorkoutShareSheet(BuildContext context, ShareData data) => showTrainingModal<void>(
  context,
  label: 'Compartilhar treino',
  maxWidth: 480,
  builder: (dialog) => WorkoutShareSheet(data: data, onClose: () => Navigator.of(dialog).pop()),
);

class WorkoutShareSheet extends StatefulWidget {
  const WorkoutShareSheet({super.key, required this.data, required this.onClose});
  final ShareData data;
  final VoidCallback onClose;

  @override
  State<WorkoutShareSheet> createState() => _WorkoutShareSheetState();
}

class _WorkoutShareSheetState extends State<WorkoutShareSheet> {
  String _format = 'story';
  ui.Image? _photo;
  String? _photoError, _status;
  bool _busy = false;
  bool _showEquivalence = true, _showGroups = true, _showRecords = true, _lightText = true;

  static const _maxPhotoBytes = 20 * 1024 * 1024;

  ShareCardPainter get _painter => ShareCardPainter(
    data: widget.data,
    format: _format,
    photo: _photo,
    lightText: _lightText,
    showEquivalence: _showEquivalence,
    showGroups: _showGroups,
    showRecords: _showRecords,
  );

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _photoError = null);
    try {
      // A foto é reduzida no aparelho (1920 px no maior lado) antes de virar fundo.
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1920, maxHeight: 1920);
      if (file == null) return;
      if (await file.length() > _maxPhotoBytes) {
        setState(() => _photoError = 'A foto passa de 20 MB.');
        return;
      }
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _photo = frame.image);
    } catch (_) {
      if (mounted) setState(() => _photoError = 'Não deu para abrir essa imagem. Tente outra.');
    }
  }

  String get _fileName {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'clutch-treino-${n.year}${two(n.month)}${two(n.day)}-${two(n.hour)}${two(n.minute)}.png';
  }

  Future<Uint8List?> _png() async {
    try {
      return await _painter.toPng();
    } catch (_) {
      return null;
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final bytes = await _png();
    var ok = false;
    if (bytes != null) {
      try {
        await Gal.putImageBytes(bytes, name: _fileName.replaceAll('.png', ''));
        ok = true;
      } catch (_) {
        ok = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = ok ? 'Imagem salva.' : 'Não foi possível salvar a imagem.';
    });
  }

  Future<void> _share() async {
    setState(() => _busy = true);
    final bytes = await _png();
    String? status;
    if (bytes == null) {
      status = 'Não foi possível compartilhar.';
    } else {
      try {
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: 'image/png', name: _fileName)],
            fileNameOverrides: [_fileName],
            title: widget.data.routine,
          ),
        );
        status = switch (result.status) {
          ShareResultStatus.success => 'Compartilhado.',
          ShareResultStatus.dismissed => null,
          ShareResultStatus.unavailable => null,
        };
      } catch (_) {
        status = 'Não foi possível compartilhar.';
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = widget.data;
    final (w, h) = ShareCardPainter.sizes[_format]!;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Compartilhar treino',
                    style: TextStyle(fontSize: 17.6, fontWeight: FontWeight.w800, color: c.text),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Fechar',
                onPressed: widget.onClose,
                icon: AppIcon('xmark', size: 20, color: c.text),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.x2),
          _Segmented(
            label: 'Formato',
            options: const [('story', 'Story'), ('post', 'Post')],
            value: _format,
            onChanged: (v) => setState(() => _format = v),
          ),
          const SizedBox(height: AppSpace.x2),
          Center(
            child: Semantics(
              image: true,
              label: 'Prévia da imagem do treino',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(
                  width: _format == 'post' ? 320 : 280,
                  child: AspectRatio(
                    aspectRatio: w / h,
                    child: FittedBox(
                      child: SizedBox(
                        width: w.toDouble(),
                        height: h.toDouble(),
                        child: CustomPaint(painter: _painter),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.x2),
          Text('Foto', style: TextStyle(color: c.textMuted)),
          const SizedBox(height: AppSpace.x1),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              ChipButton(onPressed: () => _pickPhoto(ImageSource.camera), child: const Text('Tirar foto agora')),
              ChipButton(onPressed: () => _pickPhoto(ImageSource.gallery), child: const Text('Galeria')),
              if (_photo != null)
                ChipButton(onPressed: () => setState(() => _photo = null), child: const Text('Sem foto')),
            ],
          ),
          if (_photoError != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.x1),
              child: Semantics(
                liveRegion: true,
                child: Text(_photoError!, style: TextStyle(color: c.dangerText)),
              ),
            ),
          const SizedBox(height: AppSpace.x2),
          Text('Letra', style: TextStyle(color: c.textMuted)),
          const SizedBox(height: AppSpace.x1),
          _Segmented(
            label: 'Cor da letra',
            options: const [(true, 'Clara'), (false, 'Escura')],
            value: _lightText,
            onChanged: (v) => setState(() => _lightText = v),
          ),
          const SizedBox(height: AppSpace.x2),
          Wrap(
            spacing: AppSpace.x1,
            runSpacing: AppSpace.x1,
            children: [
              if (d.equivalence != null)
                ChipButton(
                  selected: _showEquivalence,
                  onPressed: () => setState(() => _showEquivalence = !_showEquivalence),
                  child: const Text('Equivalência'),
                ),
              if (d.groups.isNotEmpty)
                ChipButton(
                  selected: _showGroups,
                  onPressed: () => setState(() => _showGroups = !_showGroups),
                  child: const Text('Grupos'),
                ),
              if (d.records.isNotEmpty)
                ChipButton(
                  selected: _showRecords,
                  onPressed: () => setState(() => _showRecords = !_showRecords),
                  child: const Text('Recordes'),
                ),
            ],
          ),
          if (_status != null) ...[
            const SizedBox(height: AppSpace.x2),
            Semantics(
              liveRegion: true,
              child: Text(_status!, style: TextStyle(color: c.textMuted)),
            ),
          ],
          const SizedBox(height: AppSpace.x2),
          AppButton.primary(label: 'Compartilhar', expand: true, onPressed: _busy ? null : _share),
          const SizedBox(height: AppSpace.x1),
          AppButton(label: 'Salvar na galeria', expand: true, onPressed: _busy ? null : _save),
        ],
      ),
    );
  }
}

/// `.sh-seg`: alternador em pílula; o ativo é terracota.
class _Segmented<T> extends StatelessWidget {
  const _Segmented({required this.label, required this.options, required this.value, required this.onChanged});
  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(AppRadius.pill)),
        child: Row(
          children: [
            for (final (v, text) in options)
              Expanded(
                child: Semantics(
                  selected: v == value,
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(v),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: v == value ? c.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        text,
                        style: TextStyle(
                          fontSize: 12.8,
                          fontWeight: FontWeight.w600,
                          color: v == value ? c.onAccent : c.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `share-card.js`: o desenho do cartão. A paleta é escolhida no cartão (letra clara ou
/// escura), não pelo tema do app; os valores são os tokens do app nos dois temas.
class ShareCardPainter extends CustomPainter {
  ShareCardPainter({
    required this.data,
    required this.format,
    required this.photo,
    required this.lightText,
    required this.showEquivalence,
    required this.showGroups,
    required this.showRecords,
  });

  final ShareData data;
  final String format;
  final ui.Image? photo;
  final bool lightText, showEquivalence, showGroups, showRecords;

  static const sizes = {'story': (1080, 1920), 'post': (1080, 1350)};

  // Paletas do share-card.js: letra clara = tokens do tema escuro; letra escura = do
  // claro. Independe do tema do app. Véu e faixa sobre a foto são as transparências do JS.
  static ({
    Color bg,
    Color surface,
    Color text,
    Color muted,
    Color sand,
    Color accent,
    Color head,
    Color veil,
    Color strip,
  })
  _palette(bool lightText) {
    final t = lightText ? AppColors.dark : AppColors.light;
    return (
      bg: t.bg,
      surface: t.surface,
      text: t.text,
      muted: t.textMuted,
      sand: t.sand,
      accent: t.accent,
      head: lightText ? Colors.white : t.text,
      veil: lightText ? const Color(0x9E14100F) : t.surface.withValues(alpha: 0.68),
      strip: lightText ? Colors.black.withValues(alpha: 0.45) : t.surface.withValues(alpha: 0.72),
    );
  }

  /// Gera o PNG no tamanho cheio.
  Future<Uint8List?> toPng() async {
    final (w, h) = sizes[format]!;
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Size(w.toDouble(), h.toDouble()));
    final image = await recorder.endRecording().toImage(w, h);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes?.buffer.asUint8List();
  }

  static void _drawMark(Canvas canvas, double x, double y, double size, Color line, Color peak) {
    final s = size / 40;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Path p(List<(double, double)> pts) {
      final path = Path()..moveTo(x + pts.first.$1 * s, y + pts.first.$2 * s);
      for (final pt in pts.skip(1)) {
        path.lineTo(x + pt.$1 * s, y + pt.$2 * s);
      }
      return path;
    }

    canvas.drawPath(p([(0, 22), (12, 22), (16, 14)]), paint..color = line);
    canvas.drawPath(p([(16, 14), (21, 2), (26, 34)]), paint..color = peak);
    canvas.drawPath(p([(26, 34), (30, 22), (40, 22)]), paint..color = line);
  }

  /// Texto numa linha; passa da largura, corta com reticências (o `fit` do JS).
  static void _text(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    double? maxWidth,
    bool alignRight = false,
    bool middle = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    var dx = alignRight ? at.dx - tp.width : at.dx;
    // Baseline alfabética, como o canvas; "middle" centraliza na altura.
    final dy = middle ? at.dy - tp.height / 2 : at.dy - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    if (dx < 0) dx = 0;
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = _palette(lightText);
    const sans = AppFonts.sans, monoFont = AppFonts.mono;

    canvas.drawRect(Offset.zero & size, Paint()..color = p.bg);
    final img = photo;
    if (img != null) {
      final scale = [w / img.width, h / img.height].reduce((a, b) => a > b ? a : b);
      final dw = img.width * scale, dh = img.height * scale;
      paintImage(
        canvas: canvas,
        rect: Rect.fromLTWH((w - dw) / 2, (h - dh) / 2, dw, dh),
        image: img,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      );
    } else {
      // Sem foto: o símbolo grande ao fundo, apagado.
      canvas.saveLayer(Offset.zero & size, Paint()..color = const Color(0x1F000000));
      _drawMark(canvas, w * 0.12, h * 0.18, w * 0.76, p.sand, p.accent);
      canvas.restore();
    }

    const pad = 72.0;
    if (img != null) canvas.drawRect(Rect.fromLTWH(0, 0, w, 168), Paint()..color = p.strip);
    _drawMark(canvas, pad, 56, 64, p.sand, p.accent);
    final head = img != null ? p.head : p.text;
    _text(
      canvas,
      'CLUTCH',
      const Offset(pad + 84, 84),
      TextStyle(fontFamily: sans, fontWeight: FontWeight.w800, fontSize: 48, color: head),
      middle: true,
    );
    _text(
      canvas,
      data.date,
      Offset(w - pad, 84),
      TextStyle(fontFamily: monoFont, fontWeight: FontWeight.w700, fontSize: 32, color: head),
      alignRight: true,
      middle: true,
    );

    final equiv = showEquivalence && data.equivalence != null;
    final groups = showGroups ? data.groups.take(5).toList() : const <(String, String)>[];
    final records = showRecords ? data.records.take(3).toList() : const <(String, String)>[];
    final blockH =
        360 +
        (equiv ? 80 : 0) +
        (groups.isNotEmpty ? 72 + groups.length * 52 : 0) +
        (records.isNotEmpty ? 72 + records.length * 52 : 0);
    final top = h - pad - blockH;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad - 24, top, w - 2 * (pad - 24), blockH.toDouble()),
        const Radius.circular(32),
      ),
      Paint()..color = img != null ? p.veil : p.surface,
    );

    var y = top + 72;
    final inner = w - 2 * pad - 32;
    _text(
      canvas,
      data.student,
      Offset(pad + 16, y),
      TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 32, color: p.muted),
    );
    y += 72;
    _text(
      canvas,
      data.routine.isEmpty ? 'Treino' : data.routine,
      Offset(pad + 16, y),
      TextStyle(fontFamily: sans, fontWeight: FontWeight.w800, fontSize: 64, color: p.text),
      maxWidth: inner,
    );
    y += 96;

    final stats = [
      (data.duration, 'duração'),
      (data.volume, 'volume'),
      (data.sets, data.sets == '1' ? 'série' : 'séries'),
    ];
    final colW = inner / 3;
    for (var i = 0; i < stats.length; i++) {
      final x = pad + 16 + i * colW;
      _text(
        canvas,
        stats[i].$1,
        Offset(x, y),
        TextStyle(fontFamily: monoFont, fontWeight: FontWeight.w700, fontSize: 56, color: p.text),
        maxWidth: colW,
      );
      _text(
        canvas,
        stats[i].$2,
        Offset(x, y + 44),
        TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 28, color: p.muted),
      );
    }
    y += 112;

    if (equiv) {
      _text(
        canvas,
        'Equivale a ${data.equivalence}',
        Offset(pad + 16, y),
        TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 34, color: p.sand),
        maxWidth: inner,
      );
      y += 80;
    }
    void list(String title, List<(String, String)> items) {
      _text(
        canvas,
        title.toUpperCase(),
        Offset(pad + 16, y),
        TextStyle(fontFamily: monoFont, fontWeight: FontWeight.w700, fontSize: 28, color: p.muted),
      );
      y += 56;
      for (final (name, value) in items) {
        _text(
          canvas,
          name,
          Offset(pad + 16, y),
          TextStyle(fontFamily: sans, fontWeight: FontWeight.w600, fontSize: 34, color: p.text),
          maxWidth: w * 0.55,
        );
        _text(
          canvas,
          value,
          Offset(w - pad - 16, y),
          TextStyle(fontFamily: monoFont, fontWeight: FontWeight.w700, fontSize: 34, color: p.accent),
          alignRight: true,
        );
        y += 52;
      }
      y += 16;
    }

    if (groups.isNotEmpty) list('Séries por grupo', groups);
    if (records.isNotEmpty) list('Recordes', records);
  }

  @override
  bool shouldRepaint(ShareCardPainter old) =>
      old.format != format ||
      old.photo != photo ||
      old.lightText != lightText ||
      old.showEquivalence != showEquivalence ||
      old.showGroups != showGroups ||
      old.showRecords != showRecords ||
      old.data != data;
}

/// Data do cartão (`dd/MM/yyyy`).
String shareDate(DateTime d) => fmtDate(d);
