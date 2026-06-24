// ─── Enums ────────────────────────────────────────────────────────────────────
enum MaintenanceType { correctivo, preventivo }

enum MaintenanceStatus { pendiente, enProceso, finalizado }

extension MaintenanceStatusX on MaintenanceStatus {
  String get label {
    switch (this) {
      case MaintenanceStatus.pendiente:  return 'Pendiente';
      case MaintenanceStatus.enProceso:  return 'En Proceso';
      case MaintenanceStatus.finalizado: return 'Finalizado';
    }
  }

  MaintenanceStatus? get next {
    switch (this) {
      case MaintenanceStatus.pendiente:  return MaintenanceStatus.enProceso;
      case MaintenanceStatus.enProceso:  return MaintenanceStatus.finalizado;
      case MaintenanceStatus.finalizado: return null;
    }
  }
}

extension MaintenanceTypeX on MaintenanceType {
  String get label =>
      this == MaintenanceType.correctivo ? 'Correctivo' : 'Preventivo';
}

// ─── Prioridad ────────────────────────────────────────────────────────────────
enum MaintenancePriority { urgente, alta, media, baja }

extension MaintenancePriorityX on MaintenancePriority {
  String get label {
    switch (this) {
      case MaintenancePriority.urgente: return 'Urgente';
      case MaintenancePriority.alta:    return 'Alta';
      case MaintenancePriority.media:   return 'Media';
      case MaintenancePriority.baja:    return 'Baja';
    }
  }

  String get icon {
    switch (this) {
      case MaintenancePriority.urgente: return '🔴';
      case MaintenancePriority.alta:    return '🟠';
      case MaintenancePriority.media:   return '🟡';
      case MaintenancePriority.baja:    return '🟢';
    }
  }
}

// ─── Modelo ──────────────────────────────────────────────────────────────────
class MaintenanceRequest {
  final String id;
  final String title;
  final String description;
  final MaintenanceStatus status;
  final DateTime createdAt;
  final String createdBy;
  final String userId;
  final String techName;
  final String? photoUrl;
  final String location;
  final MaintenanceType type;
  final MaintenancePriority priority;
  final String? organizationId;
  final int? reportNumber;

  final String? assignedTo;
  final DateTime? scheduledDate;

  const MaintenanceRequest({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.createdBy,
    required this.userId,
    required this.techName,
    this.photoUrl,
    required this.location,
    required this.type,
    this.priority = MaintenancePriority.media,
    this.organizationId,
    this.reportNumber,
    this.assignedTo,
    this.scheduledDate,
  });

  // Supabase usa snake_case
  Map<String, dynamic> toMap() => {
    'title':          title,
    'description':    description,
    'status':         status.name,
    'created_by':     createdBy,
    'user_id':        userId,
    'tech_name':      techName,
    'photo_url':      photoUrl,
    'location':       location,
    'type':           type.name,
    'priority':       priority.name,
    'assigned_to':    assignedTo,
    'scheduled_date': scheduledDate?.toIso8601String(),
    'organization_id': organizationId,
    'report_number': reportNumber,
  };

  factory MaintenanceRequest.fromMap(Map<String, dynamic> map, String docId) =>
      MaintenanceRequest(
        id:          docId,
        title:       map['title']       as String? ?? 'Sin título',
        description: map['description'] as String? ?? '',
        status: MaintenanceStatus.values.firstWhere(
          (e) => e.name == map['status'],
          orElse: () => MaintenanceStatus.pendiente,
        ),
        createdAt: map['created_at'] != null
            ? DateTime.parse(map['created_at'].toString())
            : DateTime.now(),
        createdBy:  map['created_by'] as String? ?? '',
        userId:     map['user_id']    as String? ?? '',
        techName:   map['tech_name']  as String? ?? '',
        photoUrl:   map['photo_url']  as String?,
        location:   map['location']   as String? ?? '',
        type: MaintenanceType.values.firstWhere(
          (e) => e.name == map['type'],
          orElse: () => MaintenanceType.correctivo,
        ),
        priority: MaintenancePriority.values.firstWhere(
          (e) => e.name == map['priority'],
          orElse: () => MaintenancePriority.media,
        ),
        organizationId: map['organization_id'] as String?,
        reportNumber: map['report_number'] as int?,
        assignedTo: map['assigned_to'] as String?,
        scheduledDate: map['scheduled_date'] != null
            ? DateTime.parse(map['scheduled_date'].toString())
            : null,
      );

  MaintenanceRequest copyWith({MaintenanceStatus? status}) =>
      MaintenanceRequest(
        id: id, title: title, description: description,
        status: status ?? this.status,
        createdAt: createdAt, createdBy: createdBy,
        userId: userId, techName: techName,
        photoUrl: photoUrl, location: location, type: type,
        priority: priority,
        organizationId: organizationId,
        reportNumber: reportNumber,
        assignedTo: assignedTo, scheduledDate: scheduledDate,
      );
}
