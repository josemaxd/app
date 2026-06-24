import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_profile.dart';
import '../models/organization.dart';
import 'supabase_service.dart';

const _kUsersTable = 'user_profiles';

// ─────────────────────────────────────────────────────────────────────────────
// UserService — Gestiona perfiles de usuario en Supabase
// El rol se guarda en la tabla 'user_profiles' de Supabase
// ─────────────────────────────────────────────────────────────────────────────
class UserService {

  // ── Obtener datos de la empresa ───────────────────────────────────────────
  static Future<Organization?> getOrganization(String orgId) async {
    final data = await supabase
        .from('organizations')
        .select()
        .eq('id', orgId)
        .maybeSingle();
    if (data == null) return null;
    return Organization.fromMap(data);
  }

  // ── Crear perfil al registrar ─────────────────────────────────────────────
  static Future<void> createUserProfile({
    required String uid,
    required String email,
    String displayName = '',
    UserRole role = UserRole.user,
  }) async {
    final name = displayName.isEmpty ? email.split('@').first : displayName;
    
    String? matchedOrgId;
    UserRole finalRole = role;

    // Buscar si esta dirección de correo es el email de contacto de alguna empresa
    try {
      final orgResponse = await supabase
          .from('organizations')
          .select('id')
          .eq('contact_email', email.trim())
          .maybeSingle();
          
      if (orgResponse != null) {
        matchedOrgId = orgResponse['id']?.toString();
        finalRole = UserRole.admin; // Si coincide con el de contacto, es el Administrador de la organización
      }
    } catch (e) {
      print('DEBUG: Error buscando coincidencia de empresa por email de contacto: $e');
    }

    // ✅ FIX: upsert en vez de insert para evitar errores de duplicate key
    //    si el registro ya existe (race condition en registro).
    await supabase.from(_kUsersTable).upsert({
      'id':              uid,
      'email':           email.trim(),
      'display_name':    name,
      'role':            finalRole.name,
      'organization_id': matchedOrgId, // Enlazamos automáticamente
    }, onConflict: 'id');
  }

  // ── Obtener perfil (una sola vez) ─────────────────────────────────────────
  static Future<UserProfile?> getUserProfile(String uid) async {
    final data = await supabase
        .from(_kUsersTable)
        .select()
        .eq('id', uid)
        .maybeSingle();
    if (data == null) return null;
    return UserProfile.fromMap(data);
  }

  // ── Stream del perfil (tiempo real) ──────────────────────────────────────
  static Stream<UserProfile?> getUserProfileStream(String uid) {
    return supabase
        .from(_kUsersTable)
        .stream(primaryKey: ['id'])
        .eq('id', uid)
        .map((rows) {
          if (rows.isEmpty) return null;
          return UserProfile.fromMap(rows.first);
        });
  }

  // ── Asegurar que el perfil existe ─────────────────────────────────────────
  static Future<UserProfile> ensureUserProfile(User user) async {
    final existing = await getUserProfile(user.id);
    if (existing != null) return existing;

    await createUserProfile(
      uid:   user.id,
      email: user.email ?? '',
      role:  UserRole.user,
    );
    // ✅ FIX: Manejar null explícitamente en vez de force unwrap (!)
    final created = await getUserProfile(user.id);
    if (created == null) {
      throw Exception('No se pudo crear el perfil del usuario. Verifica las políticas RLS.');
    }
    return created;
  }

  // ── Actualizar rol ────────────────────────────────────────────────────────
  static Future<void> updateUserRole(String uid, UserRole role) async {
    await supabase
        .from(_kUsersTable)
        .update({'role': role.name})
        .eq('id', uid);
  }

  // ── Obtener todos los usuarios de una empresa ─────────────────────────────
  static Future<List<UserProfile>> getUsersByOrganization(String orgId) async {
    final data = await supabase
        .from(_kUsersTable)
        .select()
        .eq('organization_id', orgId)
        .order('display_name', ascending: true);
    return (data as List).map((row) => UserProfile.fromMap(row)).toList();
  }

  // ── Obtener todos los usuarios (para asignar mantenimientos) ──────────────
  static Future<List<UserProfile>> getAllUsers() async {
    final data = await supabase.from(_kUsersTable).select().order('display_name', ascending: true);
    return (data as List).map((row) => UserProfile.fromMap(row)).toList();
  }

  // ── Eliminar un usuario (mediante RPC) ─────────────────────────────────────
  static Future<void> deleteUser(String uid) async {
    await supabase.rpc('delete_user_by_admin', params: {'target_user_id': uid});
  }
}
