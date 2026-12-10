/// A persisted in-app notification (import results, duplicate alerts, etc).
///
/// Stays entirely on-device, like every other record in EdgeTal — this is an
/// activity feed, not a push notification.
class AppNotification {
  AppNotification({
    this.id = 0,
    required this.type,
    required this.title,
    required this.body,
    this.route,
    this.read = false,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  int id;
  final String type; // 'import' | 'duplicate'
  final String title;
  final String body;
  final String? route;
  bool read;
  final int createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'route': route,
        'read': read,
        'createdAt': createdAt,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as int? ?? 0,
        type: json['type'] as String? ?? 'import',
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        route: json['route'] as String?,
        read: json['read'] as bool? ?? false,
        createdAt: json['createdAt'] as int?,
      );
}
