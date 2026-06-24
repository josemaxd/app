import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'dart:typed_data';
import '../models/maintenance_request.dart';
import '../models/maintenance_photo.dart';
import '../models/maintenance_report.dart';
import 'user_service.dart';
import 'notification_service.dart';
import 'push_notification_service.dart';

// ── Acceso global al cliente Supabase ─────────────────────────────────────────
final supabase = Supabase.instance.client;

const _kTable   = 'maintenance_requests';
const _kBucket  = 'maintenance-photos';

// ── Excepciones tipadas ──────────────────────────────────────────────────────
// ✅ FIX: Renombrada de AuthException → AppAuthException para evitar colisión
//    con AuthException de supabase_flutter. Antes, el catch nunca capturaba
//    errores reales de autenticación porque Dart resolvía al tipo local.
class AppAuthException implements Exception {
  final String message;
  const AppAuthException(this.message);
  @override String toString() => message;
}

class ValidationException implements Exception {
  final String message;
  const ValidationException(this.message);
  @override String toString() => message;
}

class ServiceException implements Exception {
  final String message;
  final Object? cause;
  const ServiceException(this.message, [this.cause]);
  @override String toString() => cause != null ? '$message: $cause' : message;
}

// ─────────────────────────────────────────────────────────────────────────────
// SupabaseService — reemplaza a FirebaseService
// ─────────────────────────────────────────────────────────────────────────────
class SupabaseService {

  // ── Usuario actual ────────────────────────────────────────────────────────
  static User? get currentUser => supabase.auth.currentUser;

  // ── Stream de sesión (equivalente a authStateChanges de Firebase) ─────────
  static Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  // ── Login ─────────────────────────────────────────────────────────────────
  static Future<AuthResponse> login(String email, String password) async {
    _validateEmail(email);
    _validatePassword(password);
    try {
      final response = await supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      // ✅ Vincular con OneSignal al iniciar sesión
      if (response.user != null) {
        await PushNotificationService.login(response.user!.id);
      }
      return response;
    } on AuthApiException catch (e) {
      throw AppAuthException(_authMessage(e.message));
    } catch (e) {
      throw ServiceException('Error al iniciar sesión', e);
    }
  }

  // ── Logout ────────────────────────────────────────────────────────────────
  static Future<void> logout() async {
    try {
      await supabase.auth.signOut();
      // ✅ Desvincular de OneSignal al cerrar sesión
      await PushNotificationService.logout();
    } catch (e) {
      throw ServiceException('Error al cerrar sesión', e);
    }
  }

  // ── Subir foto a Supabase Storage ─────────────────────────────────────────
  static Future<String> uploadPhoto(XFile imageFile) async {
    try {
      final id    = const Uuid().v4();
      final path  = 'fotos/$id.jpg';
      final bytes = await imageFile.readAsBytes();

      await supabase.storage.from(_kBucket).uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
      );

      return supabase.storage.from(_kBucket).getPublicUrl(path);
    } catch (e) {
      throw ServiceException('Error al subir la foto. Intenta de nuevo.', e);
    }
  }

  // ── Subir bytes (como firmas) a Supabase Storage ──────────────────────────
  static Future<String> uploadBytes(Uint8List bytes, String path, String contentType) async {
    try {
      await supabase.storage.from(_kBucket).uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: true),
      );
      return supabase.storage.from(_kBucket).getPublicUrl(path);
    } catch (e) {
      throw ServiceException('Error al subir archivo de bytes.', e);
    }
  }

  // ── Guardar o Actualizar Informe de Mantenimiento ─────────────────────────
  static Future<int> saveMaintenanceReport(MaintenanceReport report) async {
    try {
      final isTitanLift =
          report.codigoAscensor != null && report.codigoAscensor!.trim().isNotEmpty;

      // 1. Obtener el informe actual de la BD (si existe) para ver si cambió de marca
      final existingResponse = await supabase
          .from('maintenance_reports')
          .select('report_number, codigo_ascensor')
          .eq('maintenance_id', report.maintenanceId)
          .maybeSingle();

      int? reportNumber = report.reportNumber;
      bool brandChanged = false;

      if (existingResponse != null) {
        final existingCodigo = existingResponse['codigo_ascensor'] as String?;
        final existingIsTitanLift = existingCodigo != null && existingCodigo.trim().isNotEmpty;
        if (existingIsTitanLift != isTitanLift) {
          brandChanged = true;
        }
      }

      if (reportNumber == null || brandChanged) {
        try {
          // Obtener el último número de la misma marca
          // TitanLift: tiene codigo_ascensor con valor
          // Electromec: codigo_ascensor es null o vacío
          final allReports = await supabase
              .from('maintenance_reports')
              .select('report_number, codigo_ascensor');

          int maxNumber = 0;
          for (final row in allReports) {
            final num = row['report_number'] as int?;
            if (num == null) continue;
            final codigo = row['codigo_ascensor'] as String?;
            final rowIsTitanLift = codigo != null && codigo.trim().isNotEmpty;
            if (rowIsTitanLift == isTitanLift && num > maxNumber) {
              maxNumber = num;
            }
          }
          reportNumber = maxNumber + 1;
        } catch (e) {
          debugPrint('Error calculando report_number por marca: $e');
          reportNumber = 1;
        }
      }

      final dataWithNumber = report.toMap()..['report_number'] = reportNumber;
      await supabase.from('maintenance_reports').upsert(dataWithNumber);

      // Actualizar el report_number en la solicitud de mantenimiento también
      await supabase
          .from('maintenance_requests')
          .update({'report_number': reportNumber})
          .eq('id', report.maintenanceId);

      return reportNumber;
    } on PostgrestException catch (e) {
      throw ServiceException('Error al guardar el informe técnico: ${e.message}', e);
    } catch (e) {
      throw ServiceException('Error inesperado al guardar el informe técnico', e);
    }
  }

  // ── Obtener Informe de Mantenimiento por ID ───────────────────────────────
  static Future<MaintenanceReport?> getReportByMaintenanceId(String maintenanceId) async {
    try {
      final response = await supabase
          .from('maintenance_reports')
          .select()
          .eq('maintenance_id', maintenanceId)
          .maybeSingle();
      if (response == null) return null;
      return MaintenanceReport.fromMap(response);
    } catch (e) {
      debugPrint('Error al obtener informe de mantenimiento: $e');
      return null;
    }
  }

  // ── Crear registro de mantenimiento ───────────────────────────────────────
  static Future<String> createMaintenanceRequest({
    required String title,
    required String description,
    required MaintenanceType type,
    required MaintenanceStatus status,
    MaintenancePriority priority = MaintenancePriority.media,
    String? location,
    XFile? coverPhoto,
    List<XFile>? photos,
  }) async {
    _validateNotEmpty(title,       'El título es obligatorio');
    if (title.trim().length < 3) {
      throw const ValidationException('El título debe tener al menos 3 caracteres');
    }

    final user = currentUser;
    if (user == null) throw const AppAuthException('Debes iniciar sesión primero');

    try {
      String? photoUrl;
      if (coverPhoto != null) {
        try {
          photoUrl = await uploadPhoto(coverPhoto);
        } catch (e) {
          // Log the error and continue without photo
          debugPrint('Error uploading cover photo: $e');
          photoUrl = null;
        }
      }

      final loc = (location?.trim().isEmpty ?? true)
          ? 'Sin especificar'
          : location!.trim();

      final userProfile = await UserService.getUserProfile(user.id);
      final orgId = userProfile?.organizationId;

      final data = {
        'title':       title.trim(),
        'description': description.trim(),
        'status':      status.name,
        'priority':    priority.name,
        'created_by':  user.id,
        'user_id':     user.id,
        'tech_name':   user.email ?? 'Técnico',
        'photo_url':   photoUrl,
        'location':    loc,
        'type':        type.name,
        'organization_id': orgId,
      };

      final response = await supabase
          .from(_kTable)
          .insert(data)
          .select('id')
          .single();

      final maintenanceId = response['id'].toString();

      // Si hay fotos de evidencia, subirlas e insertarlas todas como actualizaciones/evidencias
      if (photos != null && photos.isNotEmpty) {
        for (var i = 0; i < photos.length; i++) {
          try {
            final pUrl = await uploadPhoto(photos[i]);
            await supabase.from('maintenance_photos').insert({
              'maintenance_id': maintenanceId,
              'photo_url': pUrl,
              'note': 'Foto de evidencia del registro inicial',
              'added_by': user.id,
            });
          } catch (e) {
            debugPrint('Error uploading additional photo $i: $e');
          }
        }
      }

      return maintenanceId;
    } on ValidationException { rethrow; }
    on AppAuthException { rethrow; }
    on PostgrestException catch (e) {
      // Capturar errores específicos de Supabase Postgrest (RLS, constraints, 500s)
      throw ServiceException('Error BD: ${e.message}', e);
    } catch (e) {
      throw ServiceException('Error al guardar el mantenimiento', e);
    }
  }

  // ── Agendar Mantenimiento (Admin) ─────────────────────────────────────────
  static Future<String> scheduleMaintenanceRequest({
    required String title,
    required String description,
    required MaintenanceType type,
    required String location,
    required DateTime scheduledDate,
    required String assignedTo,
    MaintenancePriority priority = MaintenancePriority.media,
  }) async {
    final user = currentUser;
    if (user == null) throw const AppAuthException('Debes iniciar sesión primero');

    if (title.isEmpty) throw const ValidationException('El título no puede estar vacío');
    if (description.isEmpty) throw const ValidationException('La descripción no puede estar vacía');
    if (assignedTo.isEmpty) throw const ValidationException('Debes asignar un técnico');

    try {
      final userProfile = await UserService.getUserProfile(user.id);
      final techName = userProfile?.displayName ?? user.email?.split('@').first ?? 'Admin';
      final orgId = userProfile?.organizationId;

      final data = {
        'title':          title,
        'description':    description,
        'status':         MaintenanceStatus.pendiente.name,
        'priority':       priority.name,
        'created_by':     user.id,
        'user_id':        user.id,
        'tech_name':      techName,
        'location':       location,
        'type':           type.name,
        'scheduled_date': scheduledDate.toIso8601String(),
        'assigned_to':    assignedTo,
        'organization_id': orgId,
      };

      final response = await supabase
          .from(_kTable)
          .insert(data)
          .select('id')
          .single();

      final maintenanceId = response['id'].toString();

      // Enviar notificación al técnico asignado
      try {
        await NotificationService.createNotification(
          userId: assignedTo,
          title: 'Nuevo Mantenimiento Asignado',
          message: 'Se te ha asignado el mantenimiento: $title',
          type: 'assignment',
          maintenanceId: maintenanceId,
        );

        // ✅ Enviar notificación push real inmediata (OneSignal)
        await PushNotificationService.sendPushNotification(
          targetUserId: assignedTo,
          title: 'Nuevo Mantenimiento Asignado ⚡',
          message: 'Se te ha asignado el mantenimiento: $title',
          maintenanceId: maintenanceId,
        );

        // ✅ Programar Recordatorio Push 2 horas antes (si falta suficiente tiempo)
        final twoHoursBefore = scheduledDate.subtract(const Duration(hours: 2));
        if (twoHoursBefore.isAfter(DateTime.now())) {
          await PushNotificationService.sendPushNotification(
            targetUserId: assignedTo,
            title: 'Recordatorio de Mantenimiento ⏰',
            message: 'Recuerda que tienes un mantenimiento asignado en 2 horas: $title',
            maintenanceId: maintenanceId,
            sendAfter: twoHoursBefore,
          );
        }

        // ✅ Programar Recordatorio Push al momento exacto de inicio
        if (scheduledDate.isAfter(DateTime.now())) {
          await PushNotificationService.sendPushNotification(
            targetUserId: assignedTo,
            title: '¡Es Hora de Iniciar! 🛠️',
            message: 'Es momento de comenzar con el mantenimiento: $title',
            maintenanceId: maintenanceId,
            sendAfter: scheduledDate,
          );
        }
      } catch (e) {
        debugPrint('Error enviando notificaciones: $e');
      }

      return maintenanceId;
    } on ValidationException { rethrow; }
    on AppAuthException { rethrow; }
    on PostgrestException catch (e) {
      throw ServiceException('Error BD: ${e.message}', e);
    } catch (e) {
      throw ServiceException('Error al agendar el mantenimiento', e);
    }
  }

  // ── Stream en tiempo real de todos los registros (admin) ──────────────────
  static Stream<List<MaintenanceRequest>> getAllRequestsStream() {
    return supabase
        .from(_kTable)
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((row) => MaintenanceRequest.fromMap(row, row['id'].toString()))
            .toList());
  }

  // ── Stream en tiempo real de registros del usuario actual (técnico) ───────
  static Stream<List<MaintenanceRequest>> getMyRequestsStream(String userId) {
    return supabase
        .from(_kTable)
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((row) => MaintenanceRequest.fromMap(row, row['id'].toString()))
            .toList());
  }

  // ── Stream de fotos de un mantenimiento ───────────────────────────────────
  static Stream<List<MaintenancePhoto>> getPhotosForMaintenance(String maintenanceId) {
    return supabase
        .from('maintenance_photos')
        .stream(primaryKey: ['id'])
        .eq('maintenance_id', maintenanceId)
        .order('created_at', ascending: true)
        .map((rows) => rows
            .map((row) => MaintenancePhoto.fromMap(row, row['id'].toString()))
            .toList());
  }

  // ── Future de fotos de un mantenimiento ───────────────────────────────────
  static Future<List<MaintenancePhoto>> getPhotosForMaintenanceFuture(String maintenanceId) async {
    try {
      final response = await supabase
          .from('maintenance_photos')
          .select()
          .eq('maintenance_id', maintenanceId)
          .order('created_at', ascending: true);
      return (response as List)
          .map((row) => MaintenancePhoto.fromMap(row, row['id'].toString()))
          .toList();
    } catch (e) {
      debugPrint('Error getting photos for maintenance: $e');
      return [];
    }
  }

  // ── Añadir actualización (foto y/o nota) a un mantenimiento ────────────────
  static Future<void> addUpdateToMaintenance(String maintenanceId, {List<XFile>? photos, String? note}) async {
    final user = currentUser;
    if (user == null) throw const AppAuthException('Debes iniciar sesión primero');

    if ((photos == null || photos.isEmpty) && (note == null || note.trim().isEmpty)) {
      throw const ValidationException('Debes agregar una foto o una descripción');
    }

    try {
      if (photos != null && photos.isNotEmpty) {
        for (var i = 0; i < photos.length; i++) {
          final photoUrl = await uploadPhoto(photos[i]);
          final data = {
            'maintenance_id': maintenanceId,
            'photo_url': photoUrl,
            'note': i == 0 ? note?.trim() : null, // Asignar la nota a la primera foto
            'added_by': user.id,
          };
          await supabase.from('maintenance_photos').insert(data);
        }
      } else if (note != null && note.trim().isNotEmpty) {
        final data = {
          'maintenance_id': maintenanceId,
          'photo_url': null,
          'note': note.trim(),
          'added_by': user.id,
        };
        await supabase.from('maintenance_photos').insert(data);
      }
    } catch (e) {
      throw ServiceException('Error al agregar la actualización', e);
    }
  }

  // ── Obtener un registro de mantenimiento por ID ────────────────────────────
  static Future<MaintenanceRequest?> getRequestById(String id) async {
    try {
      final response = await supabase
          .from(_kTable)
          .select()
          .eq('id', id)
          .maybeSingle();
      if (response == null) return null;
      return MaintenanceRequest.fromMap(response, response['id'].toString());
    } catch (e) {
      debugPrint('DEBUG: Error al obtener mantenimiento por ID: $e');
      return null;
    }
  }

  // ── Actualizar estado (solo admin) ────────────────────────────────────────
  static Future<void> updateStatus(String id, MaintenanceStatus status) async {
    if (id.isEmpty) throw const ValidationException('ID de solicitud inválido');
    try {
      await supabase
          .from(_kTable)
          .update({'status': status.name})
          .eq('id', id);
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('permission') || msg.contains('policy')) {
        throw const AppAuthException('No tienes permiso. Solo administradores pueden cambiar el estado.');
      }
      throw ServiceException('Error al actualizar estado', e);
    }
  }

  // ── Eliminar foto de mantenimiento ─────────────────────────────────────────
  static Future<void> deleteMaintenancePhoto(String photoId) async {
    try {
      await supabase.from('maintenance_photos').delete().eq('id', photoId);
    } catch (e) {
      throw ServiceException('Error al eliminar la foto de evidencia', e);
    }
  }

  // ── Actualizar el orden de las fotos (modificando created_at de forma secuencial) ──
  static Future<void> updatePhotosOrder(List<MaintenancePhoto> orderedPhotos) async {
    try {
      final now = DateTime.now();
      for (int i = 0; i < orderedPhotos.length; i++) {
        final photo = orderedPhotos[i];
        if (photo.id == 'original' || photo.id == 'migrated') continue;
        
        final newCreatedAt = now.add(Duration(seconds: i));
        await supabase
            .from('maintenance_photos')
            .update({'created_at': newCreatedAt.toIso8601String()})
            .eq('id', photo.id);
      }
    } catch (e) {
      throw ServiceException('Error al guardar el orden de las fotos', e);
    }
  }

  // ── Eliminar foto de portada de la solicitud principal ────────────────────
  static Future<void> removeCoverPhoto(String id) async {
    try {
      await supabase.from('maintenance_requests').update({'photo_url': null}).eq('id', id);
    } catch (e) {
      throw ServiceException('Error al eliminar la foto de portada', e);
    }
  }

  // ── Migrar la foto de portada a la tabla de fotos de evidencia ──────────────
  static Future<void> migrateOriginalPhotoToEvidence(String maintenanceId, String photoUrl) async {
    try {
      final user = currentUser;
      if (user == null) return;
      
      // 1. Insertar en fotos de evidencia
      await supabase.from('maintenance_photos').insert({
        'maintenance_id': maintenanceId,
        'photo_url': photoUrl,
        'note': 'Foto de registro inicial',
        'added_by': user.id,
        'created_at': DateTime.now().subtract(const Duration(days: 365)).toIso8601String(),
      });
      // 2. Limpiar photo_url en la solicitud principal
      await removeCoverPhoto(maintenanceId);
    } catch (e) {
      throw ServiceException('Error al migrar la foto original a fotos de evidencia', e);
    }
  }

  // ── Validaciones ──────────────────────────────────────────────────────────
  static void _validateNotEmpty(String value, String message) {
    if (value.trim().isEmpty) throw ValidationException(message);
  }

  static void _validateEmail(String email) {
    if (email.trim().isEmpty) throw const ValidationException('El correo es obligatorio');
    final emailRegex = RegExp(r'^[\w\-.]+@([\w\-]+\.)+[\w\-]{2,}$');
    if (!emailRegex.hasMatch(email.trim())) {
      throw const ValidationException('Correo electrónico inválido');
    }
  }

  static void _validatePassword(String password) {
    if (password.isEmpty) throw const ValidationException('La contraseña es obligatoria');
    if (password.length < 6) {
      throw const ValidationException('La contraseña debe tener al menos 6 caracteres');
    }
  }

  static String _authMessage(String message) {
    final m = message.toLowerCase();
    if (m.contains('invalid login') || m.contains('invalid credentials')) {
      return 'Correo o contraseña incorrectos';
    }
    if (m.contains('already registered') || m.contains('already exists')) {
      return 'El correo ya está registrado';
    }
    if (m.contains('invalid email')) return 'Correo inválido';
    if (m.contains('rate limit'))    return 'Demasiados intentos. Espera un momento';
    if (m.contains('network'))       return 'Sin conexión a internet';
    return 'Error de autenticación: $message';
  }
}
