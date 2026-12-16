import 'package:clutch/api/news_api.dart';
import 'package:clutch/api/notifications_api.dart';
import 'package:clutch/app/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('safeHttpLink segue o SafeExternalLink', () {
    expect(safeHttpLink('https://ge.globo.com/a?b=1'), 'https://ge.globo.com/a?b=1');
    expect(safeHttpLink(' http://x.com '), 'http://x.com');
    for (final bad in [null, '', 'javascript:alert(1)', 'ftp://x.com', '/noticias', 'https://u:p@x.com', 'https://x.com/\n']) {
      expect(safeHttpLink(bad), isNull, reason: '$bad');
    }
  });

  test('datas no formato do APP', () {
    final d = DateTime(2026, 3, 7, 9, 5);
    expect(fmtDateTime(d), '07/03/2026 09:05');
    expect(fmtShortDate(d), '07/03/26');
    expect(weekdayPt(d), 'sábado');
  });

  test('notificação e notícia leem o JSON da API', () {
    final s = NotificationSummary.fromJson({
      'items': [
        {'id': 'a', 'title': 'T', 'message': 'M', 'link': null, 'createdAt': '2026-12-01T10:00:00+00:00', 'readAt': null},
      ],
      'unreadCount': 1,
    });
    expect(s.items.single.readAt, isNull);
    expect(s.unreadCount, 1);
    final n = NewsArticle.fromJson({
      'id': 'b', 'title': 'N', 'summary': null, 'imageUrl': null, 'link': 'https://x.com',
      'publishedAt': '2026-12-01T10:00:00Z', 'sourceName': 'Fonte',
    });
    expect(n.publishedAt.isUtc, isFalse);
  });

  test('NotificationState nunca fica negativo', () {
    final state = NotificationState()..set(-3);
    expect(state.unreadCount, 0);
  });
}
