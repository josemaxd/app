import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/maintenance_request.dart';
import '../models/user_profile.dart';
import '../models/organization.dart';
import '../services/supabase_service.dart';
import '../services/user_service.dart';
import '../services/notification_service.dart';
import '../models/maintenance_photo.dart';
import '../models/app_notification.dart';
import '../models/maintenance_report.dart';

// ── Auth — stream de sesión activa ────────────────────────────────────────────
final authStateProvider = StreamProvider<Session?>((ref) {
  return SupabaseService.authStateChanges.map((state) => state.session);
});

// ── Perfil de usuario en tiempo real ─────────────────────────────────────────
final userProfileProvider = StreamProvider.autoDispose<UserProfile?>((ref) {
  final session = ref.watch(authStateProvider).valueOrNull;
  if (session == null) return Stream.value(null);

  final uid = session.user.id;
  return UserService.getUserProfileStream(uid).asyncMap((profile) async {
    if (profile != null) return profile;
    try {
      return await UserService.ensureUserProfile(session.user);
    } catch (_) {
      return null;
    }
  });
});

final userRoleProvider = Provider.autoDispose<UserRole>((ref) {
  return ref.watch(userProfileProvider).valueOrNull?.role ?? UserRole.user;
});

final isAdminProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(userRoleProvider).isAdmin;
});

// ── Stream: todos los registros (admin) ───────────────────────────────────────
final allMaintenanceProvider =
    StreamProvider.autoDispose<List<MaintenanceRequest>>((ref) {
  return SupabaseService.getAllRequestsStream();
});

// ── Stream: solo registros del técnico actual (creados o asignados) ──────────
final myMaintenanceProvider = Provider.autoDispose<AsyncValue<List<MaintenanceRequest>>>((ref) {
  final uid = SupabaseService.currentUser?.id;
  final allAsync = ref.watch(allMaintenanceProvider);

  if (uid == null) return const AsyncData([]);

  return allAsync.whenData((all) => all.where((r) => r.userId == uid || r.assignedTo == uid).toList());
});

// ── Provider: Solicitudes visibles según rol (admin ve todo, técnico ve lo suyo) ──
final visibleMaintenanceProvider = Provider.autoDispose<AsyncValue<List<MaintenanceRequest>>>((ref) {
  final isAdmin = ref.watch(isAdminProvider);
  if (isAdmin) {
    return ref.watch(allMaintenanceProvider);
  } else {
    return ref.watch(myMaintenanceProvider);
  }
});

// ── Stream: Fotos adicionales de un mantenimiento ─────────────────────────────
final maintenancePhotosProvider =
    StreamProvider.autoDispose.family<List<MaintenancePhoto>, String>((ref, maintenanceId) {
  return SupabaseService.getPhotosForMaintenance(maintenanceId);
});

// ── Future: Todos los usuarios (para asignar) ───────────────────────────────
final allUsersProvider = FutureProvider.autoDispose<List<UserProfile>>((ref) {
  return UserService.getAllUsers();
});

// ── Future: Empresa de una organización (para AuthGate con caché integrada) ────
final organizationProvider = FutureProvider.autoDispose.family<Organization?, String>((ref, orgId) {
  return UserService.getOrganization(orgId);
});

// ── Stream: Notificaciones del usuario actual ────────────────────────────────
final notificationsProvider = StreamProvider.autoDispose<List<AppNotification>>((ref) {
  final uid = SupabaseService.currentUser?.id;
  if (uid == null) return Stream.value([]);
  return NotificationService.getNotificationsStream(uid);
});

final unreadNotificationsCountProvider = Provider.autoDispose<int>((ref) {
  final notifications = ref.watch(notificationsProvider).valueOrNull ?? [];
  return notifications.where((n) => !n.read).length;
});

// ── Notifier: Crear mantenimiento ─────────────────────────────────────────────
class CreateMaintenanceNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<String?> create({
    required String title,
    required String description,
    required MaintenanceType type,
    required MaintenanceStatus status,
    MaintenancePriority priority = MaintenancePriority.media,
    String? location,
    XFile? coverPhoto,
    List<XFile>? photos,
  }) async {
    state = const AsyncLoading();
    String? createdId;
    final result = await AsyncValue.guard(() async {
      createdId = await SupabaseService.createMaintenanceRequest(
        title:       title,
        description: description,
        type:        type,
        status:      status,
        priority:    priority,
        location:    location,
        coverPhoto:  coverPhoto,
        photos:      photos,
      );
    });
    state = result;
    return createdId;
  }
}

final createMaintenanceProvider =
    AsyncNotifierProvider<CreateMaintenanceNotifier, void>(
        CreateMaintenanceNotifier.new);

// ── Notifiers para ocultar / archivar mantenimientos en historial ──────────────

class HiddenRequestsNotifier extends StateNotifier<Set<String>> {
  HiddenRequestsNotifier() : super({}) {
    _loadFromPrefs();
  }

  static const _prefsKey = 'hidden_maintenance_requests';

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefsKey) ?? [];
      state = list.toSet();
    } catch (_) {
      // Manejo silencioso en caso de error en inicialización de prefs
    }
  }

  Future<void> hideRequest(String id) async {
    state = {...state, id};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, state.toList());
    } catch (_) {}
  }

  Future<void> showRequest(String id) async {
    state = state.where((item) => item != id).toSet();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, state.toList());
    } catch (_) {}
  }

  Future<void> clearAll() async {
    state = {};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
  }
}

final hiddenRequestsProvider =
    StateNotifierProvider<HiddenRequestsNotifier, Set<String>>((ref) {
  return HiddenRequestsNotifier();
});

class HideCompletedNotifier extends StateNotifier<bool> {
  HideCompletedNotifier() : super(false) {
    _loadFromPrefs();
  }

  static const _prefsKey = 'hide_completed_maintenances';

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_prefsKey) ?? false;
    } catch (_) {}
  }

  Future<void> toggle(bool val) async {
    state = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, val);
    } catch (_) {}
  }
}

final hideCompletedProvider =
    StateNotifierProvider<HideCompletedNotifier, bool>((ref) {
  return HideCompletedNotifier();
});

final viewHiddenOnlyProvider = StateProvider<bool>((ref) => false);

// ── Stream: Informe técnico de un mantenimiento ────────────────────────────────
final maintenanceReportProvider =
    StreamProvider.autoDispose.family<MaintenanceReport?, String>((ref, maintenanceId) {
  return supabase
      .from('maintenance_reports')
      .stream(primaryKey: ['maintenance_id'])
      .eq('maintenance_id', maintenanceId)
      .map((rows) {
        if (rows.isEmpty) return null;
        return MaintenanceReport.fromMap(rows.first);
      });
});

// ── Stream: Todos los informes técnicos (para filtrar por marca/empresa) ──────
final allReportsProvider = StreamProvider.autoDispose<Map<String, MaintenanceReport>>((ref) {
  return supabase
      .from('maintenance_reports')
      .stream(primaryKey: ['maintenance_id'])
      .map((rows) {
        return {
          for (var r in rows)
            r['maintenance_id'].toString(): MaintenanceReport.fromMap(r)
        };
      });
});

// ── Future: Mapeo de todas las organizaciones (ID -> Nombre) ──────────────────
final allOrganizationsProvider = FutureProvider.autoDispose<Map<String, String>>((ref) async {
  try {
    final orgs = await supabase.from('organizations').select();
    return {
      for (var o in orgs)
        o['id'].toString(): o['name'].toString().toLowerCase()
    };
  } catch (_) {
    return {};
  }
});


