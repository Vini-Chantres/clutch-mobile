import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/tokens.dart';

/// Vídeo do exercício tocando dentro do app (YouTube ou MP4), nunca fora dele.
/// Antes o toque abria o player do sistema / youtube.com. O YouTube só toca o vídeo
/// incorporado quando recebe a origem da página (erro 153 sem ela), por isso o HTML é
/// carregado com a origem do site; e a navegação fica presa ao player: o logo e os
/// links do YouTube não levam para fora.
class ExerciseVideoPlayer extends StatefulWidget {
  const ExerciseVideoPlayer({super.key, this.youtubeId, this.mp4Url}) : assert(youtubeId != null || mp4Url != null);

  final String? youtubeId;
  final String? mp4Url;

  static const _origin = 'https://clutch.app.br/';

  /// Documento do player: ocupa o quadro todo, fundo da cor do app.
  static String html({String? youtubeId, String? mp4Url, required String background}) {
    final media = youtubeId != null
        ? '<iframe src="https://www.youtube-nocookie.com/embed/$youtubeId?playsinline=1&autoplay=1&mute=1&loop=1&playlist=$youtubeId&rel=0" '
            'allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen '
            'referrerpolicy="strict-origin-when-cross-origin"></iframe>'
        : '<video src="${const HtmlEscape(HtmlEscapeMode.attribute).convert(mp4Url!)}" autoplay loop muted playsinline controls></video>';
    return '<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<style>html,body{margin:0;height:100%;background:$background}iframe,video{border:0;width:100%;height:100%;display:block;object-fit:contain}</style>'
        '</head><body>$media</body></html>';
  }

  /// Só o próprio documento, o player do YouTube e o arquivo do vídeo carregam.
  static bool allowed(String url, String? mp4Url) =>
      url == 'about:blank' ||
      url == _origin ||
      url.startsWith('https://www.youtube-nocookie.com/embed/') ||
      (mp4Url != null && url == mp4Url);

  @override
  State<ExerciseVideoPlayer> createState() => _ExerciseVideoPlayerState();
}

class _ExerciseVideoPlayerState extends State<ExerciseVideoPlayer> {
  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (r) =>
          ExerciseVideoPlayer.allowed(r.url, widget.mp4Url) ? NavigationDecision.navigate : NavigationDecision.prevent,
    ));
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final bg = context.colors.surface2;
    _web.setBackgroundColor(bg);
    final hex = '#${(bg.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    _web.loadHtmlString(
      ExerciseVideoPlayer.html(youtubeId: widget.youtubeId, mp4Url: widget.mp4Url, background: hex),
      baseUrl: ExerciseVideoPlayer._origin,
    );
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _web);
}
