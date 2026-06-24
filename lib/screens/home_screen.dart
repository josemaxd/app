import 'package:flutter/material.dart';
import '../utils/app_theme.dart';
import 'maintenance_form.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import '../widgets/custom_widgets.dart'; // Añadido

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 1;

  final List<Widget> _screens = const [
    HistoryScreen(),
    _RegisterTab(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: _BottomNav(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
      ),
    );
  }
}

class _RegisterTab extends StatelessWidget {
  const _RegisterTab();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Registrar Mantenimiento',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        actions: const [
          NotificationBell(),
          SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100, height: 100,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.build_circle_outlined,
                    size: 48, color: AppTheme.primary),
              ),
              const SizedBox(height: 24),
              const Text('¿Hay un mantenimiento que registrar?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'Registra el mantenimiento, agrega descripciones y fotos, y envía en menos de 1 minuto.',
                style: TextStyle(fontSize: 14, color: AppTheme.textSecond),
                textAlign: TextAlign.center),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity, height: 54,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(
                          builder: (_) => const MaintenanceFormScreen())),
                  icon: const Icon(Icons.add_rounded, size: 22),
                  label: const Text('Nuevo Registro'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  const _BottomNav({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(children: [
          _NavItem(icon: Icons.list_alt_outlined,  activeIcon: Icons.list_alt,   label: 'Historial', index: 0, current: currentIndex, onTap: onTap),
          _NavItem(icon: Icons.add_circle_outline, activeIcon: Icons.add_circle, label: 'Registrar', index: 1, current: currentIndex, onTap: onTap, isMain: true),
          _NavItem(icon: Icons.person_outline,     activeIcon: Icons.person,     label: 'Perfil',    index: 2, current: currentIndex, onTap: onTap),
        ]),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon, activeIcon;
  final String label;
  final int index, current;
  final ValueChanged<int> onTap;
  final bool isMain;

  const _NavItem({
    required this.icon, required this.activeIcon,
    required this.label, required this.index,
    required this.current, required this.onTap,
    this.isMain = false,
  });

  @override
  Widget build(BuildContext context) {
    final active = current == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(index),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(active ? activeIcon : icon,
                size: isMain ? 32 : 24,
                color: active ? AppTheme.primary : AppTheme.textSecond),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: active ? AppTheme.primary : AppTheme.textSecond)),
          ]),
        ),
      ),
    );
  }
}
