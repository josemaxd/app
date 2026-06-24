class AppNotification {
  final String id;
  final String userId;
  final String title;
  final String message;
  final String type;
  final String? maintenanceId;
  final bool read;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    this.maintenanceId,
    required this.read,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'user_id': userId,
    'title': title,
    'message': message,
    'type': type,
    'maintenance_id': maintenanceId,
    'read': read,
  };

  factory AppNotification.fromMap(Map<String, dynamic> map, String docId) =>
      AppNotification(
        id: docId,
        userId: map['user_id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        message: map['message'] as String? ?? '',
        type: map['type'] as String? ?? 'general',
        maintenanceId: map['maintenance_id'] as String?,
        read: map['read'] as bool? ?? false,
        createdAt: map['created_at'] != null
            ? DateTime.parse(map['created_at'].toString())
            : DateTime.now(),
      );

  AppNotification copyWith({bool? read}) => AppNotification(
        id: id,
        userId: userId,
        title: title,
        message: message,
        type: type,
        maintenanceId: maintenanceId,
        read: read ?? this.read,
        createdAt: createdAt,
      );
}
