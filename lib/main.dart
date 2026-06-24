import 'package:flutter/material.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'services/secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/user_profile.dart';
import 'providers/maintenance_providers.dart';
import 'services/push_notification_service.dart';
import 'utils/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/suspended_screen.dart';
import 'screens/super_admin/super_admin_dashboard.dart';
import 'providers/connectivity_provider.dart'; // Importado

// ⚠️  REEMPLAZA con los valores de tu proyecto Supabase
const String _supabaseUrl = 'https://ftwafxciqxqiekfafalv.supabase.co';
const String _supabaseAnonKey = 'sb_publishable_UgtKJv4GtVZjjD7SpKW22w_SW6-fpF7';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize Supabase with PKCE auth flow using secure storage
  final secureStorage = SecureLocalStorage(const FlutterSecureStorage());
  await Supabase.initialize(
    url: _supabaseUrl,
    anonKey: _supabaseAnonKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      pkceAsyncStorage: secureStorage,
    ),
  );
  
  // Inicializar Notificaciones Push con OneSignal
  await PushNotificationService.initialize();

  runApp(const ProviderScope(child: ManTrackApp()));
}

class ManTrackApp extends StatelessWidget {
  const ManTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final connectivity = ref.watch(connectivityProvider);
        
        return MaterialApp(
          title: 'ManTrack',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: const _AuthGate(),
          builder: (context, child) {
            return Column(
              children: [
                if (connectivity == ConnectivityStatus.isDisconnected)
                  Material(
                    color: AppTheme.error,
                    child: SafeArea(
                      bottom: false,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
                            SizedBox(width: 8),
                            Text(
                              'Sin conexión a internet',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(child: child!),
              ],
            );
          },
        );
      },
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authStateProvider);

    return authAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      ),
      error: (_, __) => const LoginScreen(),
      data: (session) {
        if (session == null) return const LoginScreen();

        final profileAsync = ref.watch(userProfileProvider);

        return profileAsync.when(
          loading: () => const _LoadingScreen(),
          error: (_, __) => const HomeScreen(),
          data: (UserProfile? profile) {
            if (profile == null) return const _LoadingScreen();

            // DEBUG: Ver qué datos está recibiendo la app
            debugPrint('DEBUG: Usuario: ${profile.email} | Role: ${profile.role} | OrgId: ${profile.organizationId}');

            // 1. Si es SUPER ADMIN, tiene pase libre total
            if (profile.isSuperAdmin) {
              debugPrint('DEBUG: Acceso concedido como SuperAdmin');
              return const SuperAdminDashboard();
            }

            // 2. Si no tiene organización asignada (y no es superadmin), algo está mal
            if (profile.organizationId == null) {
              debugPrint('DEBUG: Bloqueado - No tiene organization_id');
              return const SuspendedScreen();
            }

            // 3. Verificar estatus de la empresa reactivamente con Riverpod
            final orgAsync = ref.watch(organizationProvider(profile.organizationId!));

            return orgAsync.when(
              loading: () => const _LoadingScreen(),
              error: (err, _) {
                debugPrint('DEBUG: Error al cargar organización: $err');
                return const SuspendedScreen();
              },
              data: (org) {
                if (org == null) {
                  debugPrint('DEBUG: Bloqueado - Empresa no encontrada en la BD');
                  return const SuspendedScreen();
                }

                if (!org.isActive) {
                  debugPrint('DEBUG: Bloqueado - Empresa suspendida (Status: ${org.status})');
                  return const SuspendedScreen();
                }

                debugPrint('DEBUG: Acceso concedido a la empresa ${org.name}');
                // 4. Empresa activa -> Dashboard para admin, Home para técnico
                return profile.isAdmin
                    ? const DashboardScreen()
                    : const HomeScreen();
              },
            );
          },
        );
      },
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: AppTheme.primary),
            SizedBox(height: 16),
            Text('Verificando accesos...', style: TextStyle(color: AppTheme.textSecond)),
          ],
        ),
      ),
    );
  }
}
