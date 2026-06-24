import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/organization.dart';

class SuperAdminService {
  static final _supabase = Supabase.instance.client;

  // ── Listar todas las empresas ─────────────────────────────────────────────
  static Future<List<Organization>> getAllOrganizations() async {
    final data = await _supabase
        .from('organizations')
        .select()
        .order('created_at', ascending: false);
    
    return (data as List).map((map) => Organization.fromMap(map)).toList();
  }

  // ── Crear Nueva Empresa con límites comerciales y Administrador ──────────────────
  static Future<void> createOrganization(
    String name, {
    required String contactEmail,
    required String adminName,
    required String password,
    int maxEmployees = 10,
  }) async {
    // 1. Insertar y obtener los datos de la empresa recién creada para conocer su ID
    final response = await _supabase.from('organizations').insert({
      'name': name,
      'status': 'active',
      'contact_email': contactEmail.trim(),
      'max_employees': maxEmployees,
    }).select().single();
    
    final String orgId = response['id'].toString();

    final tempClient = SupabaseClient(
      'https://ftwafxciqxqiekfafalv.supabase.co',
      'sb_publishable_UgtKJv4GtVZjjD7SpKW22w_SW6-fpF7',
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );
    
    final authRes = await tempClient.auth.signUp(
      email: contactEmail.trim(),
      password: password,
    );

    if (authRes.user == null) {
      throw Exception('No se pudo registrar la cuenta del administrador.');
    }

    // 3. Crear o actualizar su perfil en 'user_profiles' como administrador de la organización
    await _supabase.from('user_profiles').upsert({
      'id':              authRes.user!.id,
      'email':           contactEmail.trim(),
      'display_name':    adminName.trim().isEmpty ? contactEmail.split('@').first : adminName.trim(),
      'role':            'admin',
      'organization_id': orgId,
    }, onConflict: 'id');
  }

  // ── Cambiar estatus (Activar/Suspender) ───────────────────────────────────
  static Future<void> updateOrganizationStatus(String id, String status) async {
    await _supabase
        .from('organizations')
        .update({'status': status})
        .eq('id', id);
  }

  // ── Eliminar Empresa ──────────────────────────────────────────────────────
  static Future<void> deleteOrganization(String id) async {
    await _supabase
        .from('organizations')
        .delete()
        .eq('id', id);
  }

  // ── Obtener Estadísticas Globales ─────────────────────────────────────────
  static Future<Map<String, int>> getGlobalStats() async {
    final orgsData = await _supabase.from('organizations').select('status');
    
    // Usamos un bloque try-catch interno para obtener el total de tickets
    int totalRequests = 0;
    try {
      final res = await _supabase.from('maintenance_requests').select('id');
      final list = res as List;
      totalRequests = list.length;
    } catch (e) {
      print('Error al obtener conteo de requests: $e');
    }
    
    final orgs = orgsData as List;
    int active = orgs.where((o) => o['status'] == 'active' || o['status'] == 'trial').length;
    int suspended = orgs.where((o) => o['status'] == 'suspended').length;

    return {
      'total_orgs': orgs.length,
      'active_orgs': active,
      'suspended_orgs': suspended,
      'total_requests': totalRequests,
    };
  }
}
