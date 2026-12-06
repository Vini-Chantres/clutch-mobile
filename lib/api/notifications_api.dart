import 'package:material_ui/material_ui.dart';

import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

class UserNotification {
  const UserNotification(this.id, this.title, this.message, this.link, this.createdAt, this.readAt);

  factory UserNotification.fromJson(Map<String, dynamic> j) => UserNotification(
        j['id'] as String,
        j['title'] as String,
        j['message'] as String,
        j['link'] as String?,
        parseInstant(j['createdAt']),
        parseInstantOrNull(j['readAt']),
      );

  final String id, title, message;
  final String? link;
  final DateTime createdAt;
  final DateTime? readAt;
}

class NotificationSummary {
  const NotificationSummary(this.items, this.unreadCount);

  factory NotificationSummary.fromJson(Map<String, dynamic> j) => NotificationSummary(
        [for (final i in j['items'] as List) UserNotification.fromJson(i as Map<String, dynamic>)],
        j['unreadCount'] as int,
      );

  final List<UserNotification> items;
  final int unreadCount;
}

class NotificationsApi {
  const NotificationsApi(this._api);
  final ApiClient _api;

  Future<ApiResult<NotificationSummary>> list() =>
      _api.call('GET', 'api/notifications', parse: (d) => NotificationSummary.fromJson(d as Map<String, dynamic>));

  Future<ApiResult<bool>> markRead(String id) => _api.callNoContent('POST', 'api/notifications/$id/read');

  Future<ApiResult<bool>> markAllRead() => _api.callNoContent('POST', 'api/notifications/read-all');
}

/// `NotificationState`: o contador do sino, compartilhado entre o sino e a página.
class NotificationState extends ChangeNotifier {
  int _unread = 0;
  int get unreadCount => _unread;

  void set(int count) {
    _unread = count < 0 ? 0 : count;
    notifyListeners();
  }
}
