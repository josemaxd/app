import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/app_notification.dart';
import '../providers/maintenance_providers.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../utils/app_theme.dart';
import 'maintenance_details_screen.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Notificaciones',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary)),
        actions: [
          TextButton(
            onPressed: () {
              final uid = ref.read(userProfileProvider).valueOrNull?.uid;
              if (uid != null) {
                NotificationService.markAllAsRead(uid);
              }
            },
            child: const Text('Marcar todas como leídas'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (notifications) {
          if (notifications.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none_rounded,
                      size: 64, color: AppTheme.textSecond),
                  SizedBox(height: 16),
                  Text('No tienes notificaciones',
                      style: TextStyle(color: AppTheme.textSecond)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: notifications.length,
            itemBuilder: (context, index) {
              final n = notifications[index];
              return _NotificationCard(notification: n);
            },
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final AppNotification notification;
  const _NotificationCard({required this.notification});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: notification.read ? Colors.white : AppTheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: notification.read ? AppTheme.border : AppTheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _getTypeColor(notification.type).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            _getTypeIcon(notification.type),
            color: _getTypeColor(notification.type),
            size: 20,
          ),
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            fontWeight: notification.read ? FontWeight.w600 : FontWeight.w800,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              notification.message,
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecond),
            ),
            const SizedBox(height: 8),
            Text(
              DateFormat('dd/MM/yyyy HH:mm').format(notification.createdAt),
              style: TextStyle(fontSize: 11, color: AppTheme.textSecond.withValues(alpha: 0.7)),
            ),
          ],
        ),
        onTap: () async {
          if (!notification.read) {
            NotificationService.markAsRead(notification.id);
          }
          if (notification.maintenanceId != null) {
            // Mostrar indicador de carga translúcido
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (context) => const Center(
                child: CircularProgressIndicator(color: AppTheme.primary),
              ),
            );

            try {
              final request = await SupabaseService.getRequestById(notification.maintenanceId!);
              
              if (context.mounted) {
                Navigator.pop(context); // Quitar indicador de carga
              }

              if (request != null && context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MaintenanceDetailsScreen(request: request),
                  ),
                );
              } else if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('No se pudo encontrar el detalle del mantenimiento o fue eliminado.'),
                    backgroundColor: AppTheme.error,
                  ),
                );
              }
            } catch (e) {
              if (context.mounted) {
                Navigator.pop(context); // Quitar indicador de carga en caso de error
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error al cargar detalles: $e'),
                    backgroundColor: AppTheme.error,
                  ),
                );
              }
            }
          }
        },
        trailing: notification.read 
          ? null 
          : Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppTheme.primary,
                shape: BoxShape.circle,
              ),
            ),
      ),
    );
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case 'assignment': return Icons.assignment_turned_in_rounded;
      default: return Icons.notifications_rounded;
    }
  }

  Color _getTypeColor(String type) {
    switch (type) {
      case 'assignment': return AppTheme.primary;
      default: return Colors.blue;
    }
  }
}
