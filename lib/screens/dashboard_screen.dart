import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/maintenance_request.dart';
import '../models/maintenance_report.dart';
import '../models/user_profile.dart';
import '../providers/maintenance_providers.dart';
import "../services/supabase_service.dart";
import '../utils/app_theme.dart';
import 'maintenance_details_screen.dart';
import 'maintenance_form.dart';
import 'admin/team_management_screen.dart'; // Importado
import 'calendar_screen.dart';
import '../widgets/custom_widgets.dart'; // Añadido

// ─────────────────────────────────────────────────────────────────────────────
// DashboardScreen — Solo para administradores
// StreamProvider (Riverpod) → datos en tiempo real via Supabase Realtime
// ─────────────────────────────────────────────────────────────────────────────
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Stream del perfil del admin (rol, nombre) — tiempo real desde Supabase
    final profileAsync  = ref.watch(userProfileProvider);
    // Stream de las solicitudes visibles según rol — conectado a Supabase Realtime
    final asyncRequests = ref.watch(visibleMaintenanceProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.build_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Dashboard',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary),
                  overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          // Indicador EN VIVO
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6, height: 6,
                    decoration: const BoxDecoration(
                        color: AppTheme.success, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 4),
                  const Text('EN VIVO',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.success,
                          letterSpacing: 0.5)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (profileAsync.valueOrNull != null)
            Center(child: _RoleBadge(profile: profileAsync.valueOrNull)),
          const NotificationBell(), // Añadido
          IconButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen())),
            icon: const Icon(Icons.calendar_month_rounded, color: AppTheme.primary, size: 22),
            tooltip: 'Calendario',
          ),
          IconButton(
            onPressed: () => SupabaseService.logout(),
            icon: const Icon(Icons.logout_rounded, color: AppTheme.error, size: 22),
            tooltip: 'Salir',
          ),
          const SizedBox(width: 4),
        ],
      ),

      // ── Body: maneja loading / error / datos del stream ──────────────────
      body: asyncRequests.when(
        loading: () => const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: AppTheme.primary),
              SizedBox(height: 16),
              Text('Cargando datos...',
                  style: TextStyle(color: AppTheme.textSecond)),
            ],
          ),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    color: AppTheme.error, size: 56),
                const SizedBox(height: 16),
                const Text('Error al obtener datos',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary)),
                const SizedBox(height: 8),
                Text(err.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.textSecond)),
              ],
            ),
          ),
        ),
        data: (requests) => _DashboardContent(requests: requests),
      ),

      // ── FAB para registrar mantenimiento ────────────────────────────────
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const MaintenanceFormScreen())),
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Nuevo Registro',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: AppTheme.primary,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Badge del rol en el AppBar
// ─────────────────────────────────────────────────────────────────────────────
class _RoleBadge extends StatelessWidget {
  final UserProfile? profile;
  const _RoleBadge({this.profile});

  @override
  Widget build(BuildContext context) {
    if (profile == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.shield_rounded, size: 12, color: AppTheme.primary),
          const SizedBox(width: 4),
          Text(profile!.isAdmin ? 'Admin' : profile!.role.label,
              style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Contenido principal del dashboard
// ─────────────────────────────────────────────────────────────────────────────
class _DashboardContent extends ConsumerStatefulWidget {
  final List<MaintenanceRequest> requests;
  const _DashboardContent({required this.requests});

  @override
  ConsumerState<_DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends ConsumerState<_DashboardContent> {
  String _filter = 'all';
  String _brandFilter = 'all';
  bool _hideCompleted = false;

  List<MaintenanceRequest> _applyFilters(
    List<MaintenanceRequest> allItems,
    Map<String, MaintenanceReport> reportsMap,
    Map<String, String> orgsMap,
  ) {
    var list = allItems;

    // 1. Ocultar finalizados si el toggle está activo (salvo si el chip activo es 'finalizado')
    if (_hideCompleted && _filter != 'finalizado') {
      list = list.where((r) => r.status != MaintenanceStatus.finalizado).toList();
    }

    // 2. Aplicar filtro de chip
    list = _filter == 'all'
        ? list
        : list.where((r) {
            if (_filter == 'correctivo') return r.type == MaintenanceType.correctivo;
            if (_filter == 'preventivo') return r.type == MaintenanceType.preventivo;
            if (_filter == 'pendiente')  return r.status == MaintenanceStatus.pendiente;
            if (_filter == 'enProceso')  return r.status == MaintenanceStatus.enProceso;
            if (_filter == 'finalizado') return r.status == MaintenanceStatus.finalizado;
            return true;
          }).toList();

    // 3. Aplicar filtro de empresa (Electromec vs TitanLift)
    if (_brandFilter != 'all') {
      list = list.where((r) {
        final report = reportsMap[r.id];
        if (report != null) {
          final isElectromec = report.codigoAscensor == null || report.codigoAscensor!.isEmpty;
          if (_brandFilter == 'electromec') return isElectromec;
          if (_brandFilter == 'titanlift') return !isElectromec;
        } else {
          final orgName = orgsMap[r.organizationId] ?? '';
          final isTitanLift = orgName.contains('titan') || r.title.toLowerCase().contains('titan');
          if (_brandFilter == 'electromec') return !isTitanLift;
          if (_brandFilter == 'titanlift') return isTitanLift;
        }
        return true;
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final reportsMap = ref.watch(allReportsProvider).valueOrNull ?? {};
    final orgsMap = ref.watch(allOrganizationsProvider).valueOrNull ?? {};

    // Aplicar filtros a la lista de solicitudes
    final filteredList = _applyFilters(widget.requests, reportsMap, orgsMap);

    // Calcular KPIs basados en la lista filtrada
    final pending    = filteredList.where((r) => r.status == MaintenanceStatus.pendiente).length;
    final inProgress = filteredList.where((r) => r.status == MaintenanceStatus.enProceso).length;
    final done       = filteredList.where((r) => r.status == MaintenanceStatus.finalizado).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Panel de Control',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.textPrimary)),
          const SizedBox(height: 4),
          const Text('Gestiona y supervisa todas las solicitudes en tiempo real',
              style: TextStyle(fontSize: 14, color: AppTheme.textSecond)),
          const SizedBox(height: 24),

          // ── Sección de Equipo para Admin ─────────────────────────────────
          _buildTeamCard(context, ref),
          
          const SizedBox(height: 24),

          // ── KPI Cards ────────────────────────────────────────────────────
          LayoutBuilder(builder: (context, constraints) {
            final isWide = constraints.maxWidth > 700;
            final cards = [
              _KpiCard(label: 'Pendientes', count: pending,
                  color: AppTheme.warning, icon: Icons.hourglass_empty_rounded),
              _KpiCard(label: 'En Proceso', count: inProgress,
                  color: const Color(0xFF3B82F6), icon: Icons.engineering_rounded),
              _KpiCard(label: 'Finalizados', count: done,
                  color: AppTheme.success, icon: Icons.check_circle_rounded),
              _KpiCard(label: 'Total', count: filteredList.length,
                  color: AppTheme.primary, icon: Icons.list_alt_rounded),
            ];
            return isWide
                ? Row(
                    children: cards.map((c) => Expanded(
                        child: Padding(padding: const EdgeInsets.only(right: 12), child: c))).toList())
                : Column(
                    children: cards.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 12), child: c)).toList());
          }),
          const SizedBox(height: 28),

          // ── FILTROS DE ESTADO / TIPO ──────────────────────────────
          const Text('Filtrar solicitudes',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _DashboardFilterChip(label: 'Todos',      value: 'all',        current: _filter, onTap: (v) => setState(() => _filter = v)),
                _DashboardFilterChip(label: 'Correctivo', value: 'correctivo', current: _filter, onTap: (v) => setState(() => _filter = v)),
                _DashboardFilterChip(label: 'Preventivo', value: 'preventivo', current: _filter, onTap: (v) => setState(() => _filter = v)),
                _DashboardFilterChip(label: 'Pendiente',  value: 'pendiente',  current: _filter, onTap: (v) => setState(() => _filter = v)),
                _DashboardFilterChip(label: 'En Proceso', value: 'enProceso',  current: _filter, onTap: (v) => setState(() => _filter = v)),
                _DashboardFilterChip(label: 'Finalizado', value: 'finalizado', current: _filter, onTap: (v) => setState(() => _filter = v)),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // ── FILTROS DE MARCA ──────────────────────────────────────
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _DashboardFilterChip(label: 'Todas las marcas', value: 'all',        current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
                _DashboardFilterChip(label: 'Electromec',       value: 'electromec', current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
                _DashboardFilterChip(label: 'TitanLift',        value: 'titanlift',  current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── CONTROLES ADICIONALES (TOGGLE OCULTAR FINALIZADOS) ─────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.visibility_off_outlined, size: 18, color: AppTheme.textSecond),
                    SizedBox(width: 8),
                    Text(
                      'Ocultar Finalizados',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                  ],
                ),
                Switch(
                  value: _hideCompleted,
                  activeColor: AppTheme.primary,
                  onChanged: (val) => setState(() => _hideCompleted = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── Encabezado de lista ──────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Text('Solicitudes de Mantenimiento',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary)),
              ),
              const SizedBox(width: 8),
              Text('(${filteredList.length})',
                  style: const TextStyle(fontSize: 14, color: AppTheme.textSecond)),
            ],
          ),
          const SizedBox(height: 6),
          const Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 14, color: AppTheme.textSecond),
              SizedBox(width: 6),
              Expanded(
                child: Text('Solo los administradores pueden cambiar el estado',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecond)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (filteredList.isEmpty)
            const _EmptyState()
          else
            ...filteredList.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => MaintenanceDetailsScreen(request: r),
                  )),
                  child: _RequestCard(request: r),
                ))),
        ],
      ),
    );
  }

  Widget _buildTeamCard(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    if (profile == null || profile.organizationId == null) return const SizedBox.shrink();

    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => TeamManagementScreen(
            organizationId: profile.organizationId!,
            organizationName: 'Mi Equipo',
          ),
        ));
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF475569), Color(0xFF1E293B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.people_alt_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gestión de Personal',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  Text(
                    'Mira y administra a tus técnicos',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white54, size: 16),
          ],
        ),
      ),
    );
  }
}

class _DashboardFilterChip extends StatelessWidget {
  final String label, value, current;
  final ValueChanged<String> onTap;
  const _DashboardFilterChip({
    required this.label,
    required this.value,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = value == current;
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: active ? AppTheme.primary : AppTheme.border),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : AppTheme.textSecond,
            )),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KPI Card
// ─────────────────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  final String label;
  final int    count;
  final Color  color;
  final IconData icon;

  const _KpiCard({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppTheme.border),
      boxShadow: [BoxShadow(color: color.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4))],
    ),
    child: Row(
      children: [
        Container(
          width: 48, height: 48,
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$count',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: color)),
            Text(label,
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecond)),
          ],
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// _RequestCard — ConsumerStatefulWidget con loading POR CARD (no global)
//
// ✅ BUG CORREGIDO: el original usaba `updateStatusProvider` (AsyncNotifier
//    GLOBAL), haciendo que TODOS los cards mostraran loading cuando UNO
//    actualizaba. Ahora cada card tiene su propio `_loading` local.
// ─────────────────────────────────────────────────────────────────────────────
class _RequestCard extends ConsumerStatefulWidget {
  final MaintenanceRequest request;
  const _RequestCard({required this.request});

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  // ✅ Estado de loading LOCAL — solo este card se bloquea
  bool _loading = false;

  static const _statusColors = {
    MaintenanceStatus.pendiente:  Color(0xFFF59E0B),
    MaintenanceStatus.enProceso:  Color(0xFF3B82F6),
    MaintenanceStatus.finalizado: Color(0xFF22C55E),
  };

  Future<void> _updateStatus(MaintenanceStatus nextStatus) async {
    if (_loading) return; // Evitar doble-tap
    setState(() => _loading = true);

    try {
      await SupabaseService.updateStatus(widget.request.id, nextStatus);

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Row(children: [
              const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
              const SizedBox(width: 10),
              Text('Estado actualizado → ${nextStatus.label}'),
            ]),
            backgroundColor: AppTheme.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Row(children: [
              const Icon(Icons.error_outline, color: Colors.white, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(e.toString())),
            ]),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ));
      }
    } finally {
      // ✅ Solo este card sale de loading — los demás no se afectaron
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request    = widget.request;
    final color      = _statusColors[request.status] ?? AppTheme.primary;
    final nextStatus = request.status.next;
    final reportsMap = ref.watch(allReportsProvider).valueOrNull ?? {};
    final report = reportsMap[request.id];
    final displayReportNumber = report?.reportNumber ?? request.reportNumber;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Barra de color lateral
          Container(
            width: 4, height: 70,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Título y Chips (ahora en Column para evitar que el título se exprima)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                     Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _StatusBadge(
                          label: request.type.label,
                          color: AppTheme.primary,
                        ),
                        if (displayReportNumber != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B), // Dark slate/blue
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF334155), width: 1.5),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.assignment_outlined,
                                  size: 10,
                                  color: Colors.amber,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'INFORME N°$displayReportNumber',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        _StatusBadge(
                          label: '${request.priority.icon} ${request.priority.label}',
                          color: const {
                            MaintenancePriority.urgente: Color(0xFFEF4444),
                            MaintenancePriority.alta:    Color(0xFFF97316),
                            MaintenancePriority.media:   Color(0xFFEAB308),
                            MaintenancePriority.baja:    Color(0xFF22C55E),
                          }[request.priority] ?? AppTheme.textSecond,
                        ),
                        _StatusBadge(
                          label: request.status.label,
                          color: color,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(request.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecond)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    _MetaChip(icon: Icons.person_outline_rounded, text: request.techName),
                    _MetaChip(
                        icon: Icons.access_time_rounded,
                        text: DateFormat('dd/MM/yyyy HH:mm').format(request.createdAt)),
                    if (request.location.isNotEmpty && request.location != 'Sin especificar')
                      _MetaChip(icon: Icons.location_on_outlined, text: request.location),
                  ],
                ),
              ],
            ),
          ),

          // ── Botón de avance de estado ─────────────────────────────────
          if (nextStatus != null) ...[
            const SizedBox(width: 12),
            if (_loading)
              const SizedBox(
                  width: 24, height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))
            else
              Tooltip(
                message: 'Pasar a: ${nextStatus.label}',
                child: ElevatedButton(
                  // ✅ Se deshabilita SOLO este botón mientras su update carga
                  onPressed: () => _updateStatus(nextStatus),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.arrow_forward_rounded, size: 14),
                      const SizedBox(width: 4),
                      Text(nextStatus.label,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _MetaChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 180), // Evita que nombres largos rompan el Row
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.textSecond),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecond),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ],
    ),
  );
}

// Widget auxiliar para los badges de estado/tipo
class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(48),
    alignment: Alignment.center,
    child: Column(
      children: [
        Icon(Icons.inbox_rounded, size: 56, color: Colors.grey.shade300),
        const SizedBox(height: 16),
        const Text('Sin solicitudes aún',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textSecond)),
        const SizedBox(height: 8),
        const Text('Las solicitudes aparecerán aquí en tiempo real.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecond),
            textAlign: TextAlign.center),
      ],
    ),
  );
}
