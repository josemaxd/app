import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_profile.dart';
import '../providers/maintenance_providers.dart';
import '../services/supabase_service.dart';
import '../utils/app_theme.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isSaving = false;

  Future<void> _updateDisplayName(String currentName) async {
    final nameCtrl = TextEditingController(text: currentName);
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.edit_rounded, color: AppTheme.primary),
            SizedBox(width: 8),
            Text('Editar Nombre', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameCtrl,
            decoration: InputDecoration(
              labelText: 'Nombre de usuario',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (v) => v == null || v.trim().isEmpty ? 'Ingresa un nombre' : null,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx);
                setState(() => _isSaving = true);
                try {
                  final uid = SupabaseService.currentUser?.id;
                  if (uid != null) {
                    await supabase
                        .from('user_profiles')
                        .update({'display_name': nameCtrl.text.trim()})
                        .eq('id', uid);
                    
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nombre actualizado con éxito'), backgroundColor: AppTheme.success),
                      );
                    }
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error al actualizar nombre: $e'), backgroundColor: AppTheme.error),
                    );
                  }
                } finally {
                  if (mounted) setState(() => _isSaving = false);
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('Guardar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _updatePassword() async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool obscurePass = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.lock_rounded, color: AppTheme.primary),
              SizedBox(width: 8),
              Text('Cambiar Contraseña', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: passCtrl,
                  obscureText: obscurePass,
                  decoration: InputDecoration(
                    labelText: 'Nueva Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(obscurePass ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.grey),
                      onPressed: () => setDialogState(() => obscurePass = !obscurePass),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (v) => v == null || v.length < 6 ? 'Mínimo 6 caracteres' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: confirmCtrl,
                  obscureText: obscurePass,
                  decoration: InputDecoration(
                    labelText: 'Confirmar Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (v) => v != passCtrl.text ? 'Las contraseñas no coinciden' : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(ctx);
                  setState(() => _isSaving = true);
                  try {
                    await supabase.auth.updateUser(
                      UserAttributes(password: passCtrl.text),
                    );
                    if (mounted) {
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Contraseña actualizada con éxito'), backgroundColor: AppTheme.success),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('Error al actualizar contraseña: $e'), backgroundColor: AppTheme.error),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _isSaving = false);
                  }
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
              child: const Text('Actualizar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateEmail(String currentEmail) async {
    final emailCtrl = TextEditingController(text: currentEmail);
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.email_rounded, color: AppTheme.primary),
            SizedBox(width: 8),
            Text('Cambiar Correo', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Nota: Se enviará un enlace de confirmación al nuevo correo para completar el cambio.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Nuevo Correo Electrónico',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Ingresa un correo';
                  if (!v.contains('@') || !v.contains('.')) return 'Ingresa un correo válido';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                final newEmail = emailCtrl.text.trim();
                Navigator.pop(ctx);
                setState(() => _isSaving = true);
                try {
                  // 1. Actualizar el email en Supabase Auth
                  await supabase.auth.updateUser(
                    UserAttributes(email: newEmail),
                  );

                  // 2. Actualizar en user_profiles
                  final uid = SupabaseService.currentUser?.id;
                  if (uid != null) {
                    await supabase
                        .from('user_profiles')
                        .update({'email': newEmail})
                        .eq('id', uid);
                  }

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Correo solicitado. Por favor confirma en tu bandeja de entrada.'),
                        backgroundColor: AppTheme.success,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error al cambiar correo: $e'), backgroundColor: AppTheme.error),
                    );
                  }
                } finally {
                  if (mounted) setState(() => _isSaving = false);
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text('Guardar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.currentUser;
    final email = user?.email ?? '';
    final name = email.split('@').first;
    final initials = name.length >= 2
        ? name.substring(0, 2).toUpperCase()
        : name.toUpperCase();

    final profile = ref.watch(userProfileProvider).valueOrNull;
    final roleLabel = profile?.isAdmin == true
        ? 'Administrador'
        : (profile?.role == UserRole.superadmin ? 'Super Administrador' : 'Técnico de Mantenimiento');
    final displayName = profile?.displayName ?? name;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Perfil',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      ),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  // Avatar
                  Container(
                    width: 84, height: 84,
                    decoration: const BoxDecoration(
                        color: AppTheme.primary, shape: BoxShape.circle),
                    child: Center(
                      child: Text(initials,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(displayName,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary)),
                  const SizedBox(height: 4),
                  Text(email,
                      style: const TextStyle(fontSize: 14, color: AppTheme.textSecond)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(roleLabel,
                        style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 28),

                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('OPCIONES DE CUENTA',
                          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecond, fontSize: 11, letterSpacing: 1.1)),
                    ),
                  ),

                  _Section(items: [
                    _Item(
                      icon: Icons.person_outline_rounded,
                      label: 'Editar Nombre de Perfil',
                      onTap: () => _updateDisplayName(displayName),
                    ),
                    _Item(
                      icon: Icons.email_outlined,
                      label: 'Actualizar Correo Electrónico',
                      onTap: () => _updateEmail(email),
                    ),
                    _Item(
                      icon: Icons.lock_outline_rounded,
                      label: 'Cambiar Contraseña',
                      onTap: _updatePassword,
                    ),
                  ]),
                  
                  const SizedBox(height: 20),
                  
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('SESIÓN Y SISTEMA',
                          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.textSecond, fontSize: 11, letterSpacing: 1.1)),
                    ),
                  ),

                  _Section(items: [
                    _Item(icon: Icons.info_outline, label: 'Versión 1.0.0', onTap: () {}),
                    _Item(
                      icon: Icons.logout_rounded,
                      label: 'Cerrar sesión',
                      color: AppTheme.error,
                      onTap: () async => await SupabaseService.logout(),
                    ),
                  ]),
                ],
              ),
            ),
    );
  }
}

class _Section extends StatelessWidget {
  final List<_Item> items;
  const _Section({required this.items});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          children: items.asMap().entries.map((e) {
            final item = e.value;
            final isLast = e.key == items.length - 1;
            return Column(children: [
              ListTile(
                leading: Icon(item.icon,
                    color: item.color ?? AppTheme.textPrimary, size: 22),
                title: Text(item.label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: item.color ?? AppTheme.textPrimary)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.textSecond, size: 20),
                onTap: item.onTap,
              ),
              if (!isLast)
                const Divider(height: 1, indent: 52, color: AppTheme.border),
            ]);
          }).toList(),
        ),
      );
}

class _Item {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback? onTap;
  const _Item({required this.icon, required this.label, this.color, this.onTap});
}
