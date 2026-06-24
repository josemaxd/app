import 'package:flutter/foundation.dart';
import 'dart:io' show Platform;
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'supabase_service.dart';

class PushNotificationService {
  // ── CONFIGURACIÓN DE ONESIGNAL ─────────────────────────────────────────────
  // ⚠️ REEMPLAZA con tu OneSignal App ID obtenido de la consola de OneSignal
  static const String oneSignalAppId = '80345472-c9e7-4431-bde0-b08717397b96';
  
  // ⚠️ REEMPLAZA con tu REST API Key (solo para pruebas directas desde la app)
  // Nota de Seguridad: Para producción comercial, se recomienda hacer el envío 
  // desde un Webhook en Supabase para no exponer este token en el celular.
  static const String restApiKey = 'TU_ONESIGNAL_REST_API_KEY';

  // ── Auxiliar para comprobar si la plataforma soporta OneSignal ───────────────
  static bool get _supportsOneSignal {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  // ── Inicializar OneSignal ──────────────────────────────────────────────────
  static Future<void> initialize() async {
    // Si no es un dispositivo móvil (Android/iOS), salir para evitar error de plugin
    if (!_supportsOneSignal) {
      debugPrint('DEBUG Push: OneSignal no se inicializa en esta plataforma (solo móvil nativo Android/iOS).');
      return;
    }

    // 1. Configurar logs de debug para consola
    OneSignal.Debug.setLogLevel(OSLogLevel.warn);

    // 2. Inicializar OneSignal con tu App ID
    OneSignal.initialize(oneSignalAppId);

    // 3. Solicitar permisos de notificación (Muestra el pop-up del sistema)
    await OneSignal.Notifications.requestPermission(true);

    // 4. Si hay un usuario ya logueado en Supabase, vincularlo con OneSignal
    final currentUser = SupabaseService.currentUser;
    if (currentUser != null) {
      await login(currentUser.id);
    }
  }

  // ── Vincular usuario autenticado ───────────────────────────────────────────
  // Vincula el UUID de Supabase con el ID externo de OneSignal para enviarle push directos
  static Future<void> login(String supabaseUid) async {
    if (!_supportsOneSignal) return;
    try {
      await OneSignal.login(supabaseUid);
      debugPrint('DEBUG Push: Usuario $supabaseUid vinculado con éxito a OneSignal');
    } catch (e) {
      debugPrint('DEBUG Push: Error al iniciar sesión en OneSignal: $e');
    }
  }

  // ── Desvincular usuario al hacer logout ─────────────────────────────────────
  static Future<void> logout() async {
    if (!_supportsOneSignal) return;
    try {
      await OneSignal.logout();
      debugPrint('DEBUG Push: Usuario desvinculado de OneSignal');
    } catch (e) {
      debugPrint('DEBUG Push: Error al desvincular de OneSignal: $e');
    }
  }

  // ── Enviar Notificación Push directamente a un usuario ──────────────────────
  // Envía una notificación push directamente a la barra del teléfono del técnico.
  // Permite opcionalmente 'sendAfter' para programar recordatorios en el futuro (ej: el día de la tarea).
  static Future<bool> sendPushNotification({
    required String targetUserId, // El UUID del técnico en Supabase
    required String title,
    required String message,
    String? maintenanceId,
    DateTime? sendAfter, // ✅ Recordatorios programados
  }) async {
    if (oneSignalAppId == 'TU_ONESIGNAL_APP_ID' || restApiKey == 'TU_ONESIGNAL_REST_API_KEY') {
      debugPrint('DEBUG Push: Configuración de llaves incompleta en PushNotificationService.');
      return false;
    }

    final url = Uri.parse('https://onesignal.com/api/v1/notifications');
    final headers = {
      'Content-Type': 'application/json; charset=utf-8',
      'Authorization': 'Basic $restApiKey',
    };

    final body = jsonEncode({
      'app_id': oneSignalAppId,
      // Indicamos que le envíe la alerta al dispositivo vinculado con este ID
      'include_aliases': {
        'external_id': [targetUserId]
      },
      'target_channel': 'push',
      'headings': {'en': title, 'es': title},
      'contents': {'en': message, 'es': message},
      if (sendAfter != null)
        'send_after': sendAfter.toUtc().toIso8601String(), // ✅ Envía en la fecha programada
      'data': {
        'maintenance_id': maintenanceId,
      },
    });

    try {
      final response = await http.post(url, headers: headers, body: body);
      if (response.statusCode == 200) {
        debugPrint('DEBUG Push: Notificación Push enviada/programada exitosamente.');
        return true;
      } else {
        debugPrint('DEBUG Push: Error al enviar. Código: ${response.statusCode}, Body: ${response.body}');
        return false;
      }
    } catch (e) {
      debugPrint('DEBUG Push: Excepción al enviar Push: $e');
      return false;
    }
  }
}
