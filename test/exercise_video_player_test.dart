import 'package:clutch/widgets/training/exercise_video_player.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vídeo do exercício: o player não navega para fora do app', () {
    expect(ExerciseVideoPlayer.allowed('https://www.youtube-nocookie.com/embed/abcdefghijk?x=1', null), isTrue);
    expect(ExerciseVideoPlayer.allowed('https://www.youtube.com/watch?v=abcdefghijk', null), isFalse);
    expect(ExerciseVideoPlayer.allowed('https://cdn/v.mp4', 'https://cdn/v.mp4'), isTrue);
    expect(ExerciseVideoPlayer.allowed('https://outro.site/', 'https://cdn/v.mp4'), isFalse);
  });

  test('o HTML embute o YouTube com a origem e o MP4 com o vídeo escapado', () {
    final yt = ExerciseVideoPlayer.html(youtubeId: 'abcdefghijk', background: '#000000');
    expect(yt, contains('youtube-nocookie.com/embed/abcdefghijk'));
    expect(yt, contains('strict-origin-when-cross-origin'));
    final mp4 = ExerciseVideoPlayer.html(mp4Url: 'https://cdn/v.mp4?a="b"', background: '#000000');
    expect(mp4, contains('<video src="https://cdn/v.mp4?a=&quot;b&quot;"'));
  });
}
