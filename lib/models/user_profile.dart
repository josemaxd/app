// ─── Enum de roles ────────────────────────────────────────────────────────────
enum UserRole { user, admin, superadmin }

extension UserRoleX on UserRole {
  String get label {
    switch (this) {
      case UserRole.superadmin: return 'Super Admin';
      case UserRole.admin: return 'Administrador';
      case UserRole.user: return 'Usuario';
    }
  }
  bool get isAdmin => this == UserRole.admin || this == UserRole.superadmin;
  bool get isSuperAdmin => this == UserRole.superadmin;
}

// ─── Modelo de perfil de usuario ─────────────────────────────────────────────
class UserProfile {
  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final DateTime createdAt;
  final String? organizationId;

  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    required this.createdAt,
    this.organizationId,
  });

  bool get isAdmin => role == UserRole.admin || role == UserRole.superadmin;
  bool get isSuperAdmin => role == UserRole.superadmin;

  // Supabase usa snake_case en las columnas
  Map<String, dynamic> toMap() => {
    'id':           uid,
    'email':        email,
    'display_name': displayName,
    'role':         role.name,
    'organization_id': organizationId,
  };

  factory UserProfile.fromMap(Map<String, dynamic> map) => UserProfile(
    uid:         map['id']           as String? ?? '',
    email:       map['email']        as String? ?? '',
    displayName: map['display_name'] as String? ?? '',
    role: UserRole.values.firstWhere(
      (e) => e.name == (map['role'] as String? ?? 'user'),
      orElse: () => UserRole.user,
    ),
    organizationId: map['organization_id'] as String?,
    createdAt: map['created_at'] != null
        ? DateTime.parse(map['created_at'].toString())
        : DateTime.now(),
  );

  UserProfile copyWith({UserRole? role, String? displayName, String? organizationId}) => UserProfile(
    uid:         uid,
    email:       email,
    displayName: displayName ?? this.displayName,
    role:        role ?? this.role,
    organizationId: organizationId ?? this.organizationId,
    createdAt:   createdAt,
  );
}
