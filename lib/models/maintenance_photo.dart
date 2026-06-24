class MaintenancePhoto {
  final String id;
  final String maintenanceId;
  final String? photoUrl;
  final String? note;
  final String addedBy;
  final DateTime createdAt;

  const MaintenancePhoto({
    required this.id,
    required this.maintenanceId,
    this.photoUrl,
    this.note,
    required this.addedBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'maintenance_id': maintenanceId,
        'photo_url': photoUrl,
        'note': note,
        'added_by': addedBy,
      };

  factory MaintenancePhoto.fromMap(Map<String, dynamic> map, String docId) =>
      MaintenancePhoto(
        id: docId,
        maintenanceId: map['maintenance_id'] as String? ?? '',
        photoUrl: map['photo_url'] as String?,
        note: map['note'] as String?,
        addedBy: map['added_by'] as String? ?? '',
        createdAt: map['created_at'] != null
            ? DateTime.parse(map['created_at'].toString())
            : DateTime.now(),
      );
}
