import '../models/app_notification.dart';
import 'supabase_service.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  static const _kTable = 'notifications';

  // ── Stream de notificaciones en tiempo real para el usuario actual ────────
  static Stream<List<AppNotification>> getNotificationsStream(String userId) {
    return supabase
        .from(_kTable)
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((row) => AppNotification.fromMap(row, row['id'].toString()))
            .toList());
  }

  // ── Marcar una notificación como leída ────────────────────────────────────
  static Future<void> markAsRead(String id) async {
    try {
      await supabase
          .from(_kTable)
          .update({'read': true})
          .eq('id', id);
    } catch (e) {
      debugPrint('Error al marcar notificación como leída: $e');
    }
  }

  // ── Marcar todas como leídas ──────────────────────────────────────────────
  static Future<void> markAllAsRead(String userId) async {
    try {
      await supabase
          .from(_kTable)
          .update({'read': true})
          .eq('user_id', userId)
          .eq('read', false);
    } catch (e) {
      debugPrint('Error al marcar todas como leídas: $e');
    }
  }

  // ── Eliminar una notificación ─────────────────────────────────────────────
  static Future<void> deleteNotification(String id) async {
    try {
      await supabase
          .from(_kTable)
          .delete()
          .eq('id', id);
    } catch (e) {
      debugPrint('Error al eliminar notificación: $e');
    }
  }

  // ── Crear una notificación (usado internamente por la app si no se usa triggers) ─
  static Future<void> createNotification({
    required String userId,
    required String title,
    required String message,
    required String type,
    String? maintenanceId,
  }) async {
    try {
      await supabase.from(_kTable).insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': type,
        'maintenance_id': maintenanceId,
      });
    } catch (e) {
      debugPrint('Error al crear notificación: $e');
    }
  }
}
