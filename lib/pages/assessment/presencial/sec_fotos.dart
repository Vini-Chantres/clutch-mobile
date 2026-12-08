import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../assessment/assessment_models.dart';
import '../../../assessment/presencial_session.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/buttons.dart';
import 'presencial_parts.dart';

/// `SecFotos.razor`: "Abrir câmera" em sequência (frente → lado → costas) e, em cada foto,
/// Câmera ou Galeria. A moldura da pose e a grade ficam por cima do quadro. As extras
/// (cócoras, flexibilidade, outra) são só do profissional e não entram na apresentação.
class SecFotos extends StatelessWidget {
  const SecFotos({super.key, required this.fotos, this.uploading, required this.onPose, required this.onExtra});

  final List<AvaliacaoFoto> fotos;

  /// Pose ou grupo subindo agora.
  final String? uploading;
  final void Function(String pose, ImageSource source) onPose;
  final void Function(String group) onExtra;

  static const poseGroup = 'Composição Corporal';
  static const poses = ['Frente', 'Lado', 'Costas'];
  static const extras = ['Cócoras', 'Flexibilidade', 'Outros'];

  static AvaliacaoFoto? photoOf(List<AvaliacaoFoto> fotos, String pose) => fotos
      .where((f) => f.grupo == poseGroup && f.legenda?.toLowerCase() == pose.toLowerCase())
      .lastOrNull;

  @override
  Widget build(BuildContext context) {
    final s = PresencialScope.of(context);
    final next = poses.where((p) => photoOf(fotos, p) == null).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.x2,
      children: [
        const PaHead('Fotos', 'Mesmo lugar, luz e distância da última. A grade ajuda a alinhar e serve para a postura.'),
        if (next != null)
          AppButton.primary(
            label: uploading != null ? 'Enviando…' : 'Abrir câmera · ${next.toLowerCase()}',
            expand: true,
            onPressed: uploading != null ? null : () => onPose(next, ImageSource.camera),
          )
        else
          const PaCallout('✓', Text('3 fotos tiradas. Toque numa foto para refazer.'), tone: PaTone.ok),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpace.x1,
          children: [
            for (final pose in poses)
              Expanded(
                child: Column(
                  spacing: 4,
                  children: [
                    _slot(context, s, pose),
                    Row(
                      spacing: 4,
                      children: [
                        Expanded(child: _mini(context, 'Câmera', 'Câmera: ${pose.toLowerCase()}', () => onPose(pose, ImageSource.camera))),
                        Expanded(child: _mini(context, 'Galeria', 'Galeria: ${pose.toLowerCase()}', () => onPose(pose, ImageSource.gallery))),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        PaCard(children: [
          PaToggle(
            title: 'Grade e fio de prumo',
            detail: 'Aparece no quadro e na análise de postura',
            trailing: PaSwitch(value: s.draft.grade, onChanged: (v) => s.draft.grade = v, label: 'Grade e fio de prumo'),
          ),
        ]),
        PaCard(children: [
          const PaH2('Fotos extras'),
          Wrap(
            spacing: AppSpace.x1,
            children: [
              for (final group in extras)
                Semantics(
                  label: 'Foto extra: $group',
                  excludeSemantics: true,
                  button: true,
                  child: ChipButton(
                    onPressed: uploading != null ? null : () => onExtra(group),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '+ $group'),
                      if (fotos.where((f) => f.grupo == group).length case final n when n > 0) ...[
                        const TextSpan(text: ' ('),
                        monoSpan('$n'),
                        const TextSpan(text: ')'),
                      ],
                    ])),
                  ),
                ),
            ],
          ),
          const PaNote('Ficam só para o profissional; não entram na apresentação.'),
        ]),
      ],
    );
  }

  Widget _slot(BuildContext context, PresencialSession s, String pose) {
    final c = context.colors;
    final photo = photoOf(fotos, pose);
    return Semantics(
      button: true,
      label: 'Foto de ${pose.toLowerCase()}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: uploading != null ? null : () => onPose(pose, ImageSource.camera),
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
                color: c.surface2, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photo?.url case final url?)
                  Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                if (s.draft.grade) CustomPaint(painter: PhotoGridPainter(c.grid)),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: PoseGhost(side: pose == 'Lado', faded: photo != null),
                ),
                if (uploading == pose || photo == null)
                  Center(
                    child: Text(uploading == pose ? '…' : '+', style: TextStyle(color: c.textMuted, fontSize: 25.6)),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 4,
                  child: Text(pose, textAlign: TextAlign.center, style: TextStyle(color: c.text, fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mini(BuildContext context, String text, String label, VoidCallback onTap) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: uploading != null ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: kMinTouch),
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: c.surface2, border: Border.all(color: c.border), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Text(text, style: TextStyle(color: c.text, fontSize: 12)),
        ),
      ),
    );
  }
}

/// `.pa-grid-ov`: grade em quartos (linha de 1 px) por cima da foto; com [plumb], o fio de
/// prumo terracota no meio (`.pa-plumb`).
class PhotoGridPainter extends CustomPainter {
  PhotoGridPainter(this.color, {this.plumb});
  final Color color;
  final Color? plumb;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      canvas.drawLine(Offset(0, size.height * i / 4), Offset(size.width, size.height * i / 4), p);
      canvas.drawLine(Offset(size.width * i / 4, 0), Offset(size.width * i / 4, size.height), p);
    }
    if (plumb != null) {
      canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), Paint()..color = plumb!..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(PhotoGridPainter old) => old.color != color || old.plumb != plumb;
}
