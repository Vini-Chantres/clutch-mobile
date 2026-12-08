import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';
import '../app_icon.dart';

/// Uma foto do [PhotoViewer]: a imagem (da memória ou da URL assinada) e a legenda.
class ViewerPhoto {
  const ViewerPhoto(this.image, this.caption);
  final ImageProvider image;
  final String caption;
}

/// `PhotoViewer.razor`: foto ampliada por cima de tudo. As setas trocam para a foto daquele
/// lado (no celular também dá para arrastar); o X, o voltar ou um toque fora fecham.
Future<void> showPhotoViewer(BuildContext context, List<ViewerPhoto> photos, {int startIndex = 0}) {
  if (photos.isEmpty) return Future.value();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: context.colors.bg,
    transitionDuration: AppMotion.of(context, AppMotion.base),
    pageBuilder: (_, _, _) => PhotoViewer(photos: photos, startIndex: startIndex),
  );
}

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, this.startIndex = 0});

  final List<ViewerPhoto> photos;
  final int startIndex;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late int _index = widget.startIndex.clamp(0, widget.photos.length - 1);
  late final _pages = PageController(initialPage: _index);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) {
    final next = (_index + step).clamp(0, widget.photos.length - 1);
    _pages.animateToPage(next, duration: AppMotion.of(context, AppMotion.base), curve: AppMotion.standard);
  }

  Widget _nav(String icon, String label, bool enabled, int step) => Visibility(
        // Lado sem foto: o espaço da seta fica, para a foto não pular de lugar.
        visible: enabled,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: IconButton(
          tooltip: label,
          onPressed: () => _go(step),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: AppIcon(icon, size: 32, color: context.colors.text),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final photo = widget.photos[_index];
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: 'Foto ampliada',
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  const SizedBox(height: 64),
                  Expanded(
                    child: Row(
                      children: [
                        _nav('page-left', 'Foto anterior', _index > 0, -1),
                        Expanded(
                          child: PageView.builder(
                            controller: _pages,
                            itemCount: widget.photos.length,
                            onPageChanged: (i) => setState(() => _index = i),
                            itemBuilder: (_, i) => InteractiveViewer(
                              child: Image(
                                image: widget.photos[i].image,
                                fit: BoxFit.contain,
                                semanticLabel: widget.photos[i].caption,
                                errorBuilder: (_, _, _) => Center(
                                  child: Text('Imagem indisponível.', style: TextStyle(color: c.textMuted)),
                                ),
                              ),
                            ),
                          ),
                        ),
                        _nav('page-right', 'Próxima foto', _index < widget.photos.length - 1, 1),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpace.x2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: AppSpace.x2,
                      children: [
                        Flexible(child: Text(photo.caption, style: TextStyle(color: c.textMuted))),
                        Text('${_index + 1} / ${widget.photos.length}', style: mono(context, color: c.textMuted)),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned(
                top: AppSpace.x2,
                right: AppSpace.x2,
                child: IconButton(
                  tooltip: 'Fechar',
                  onPressed: () => Navigator.of(context).maybePop(),
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: AppIcon('xmark', size: 28, color: c.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
