import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/maintenance_request.dart';
import '../models/maintenance_report.dart';
import '../providers/maintenance_providers.dart';
import '../utils/app_theme.dart';
import '../widgets/custom_widgets.dart';
import 'maintenance_details_screen.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _filter = 'all';
  String _brandFilter = 'all'; // 'all', 'electromec', 'titanlift'
  String _searchQuery = '';
  bool _showSearch = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<MaintenanceRequest> _applyFilters(
    List<MaintenanceRequest> allItems,
    Set<String> hiddenIds,
    bool hideCompleted,
    bool viewHiddenOnly,
    Map<String, MaintenanceReport> reportsMap,
    Map<String, String> orgsMap,
  ) {
    // 1. Filtrar los archivados manualmente
    var list = allItems;
    if (viewHiddenOnly) {
      list = list.where((r) => hiddenIds.contains(r.id)).toList();
    } else {
      list = list.where((r) => !hiddenIds.contains(r.id)).toList();

      // Ocultar finalizados si el toggle está activo (salvo si el chip activo es 'finalizado')
      if (hideCompleted && _filter != 'finalizado') {
        list = list.where((r) => r.status != MaintenanceStatus.finalizado).toList();
      }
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
          // Si no tiene reporte aún, usamos el mapeo de organizaciones
          final orgName = orgsMap[r.organizationId] ?? '';
          final isTitanLift = orgName.contains('titan') || r.title.toLowerCase().contains('titan');
          if (_brandFilter == 'electromec') return !isTitanLift;
          if (_brandFilter == 'titanlift') return isTitanLift;
        }
        return true;
      }).toList();
    }

    // 4. Aplicar búsqueda de texto
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((r) {
        return r.title.toLowerCase().contains(q) ||
            r.description.toLowerCase().contains(q) ||
            r.techName.toLowerCase().contains(q) ||
            r.location.toLowerCase().contains(q);
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final asyncRequests = ref.watch(visibleMaintenanceProvider);
    final hiddenIds = ref.watch(hiddenRequestsProvider);
    final hideCompleted = ref.watch(hideCompletedProvider);
    final viewHiddenOnly = ref.watch(viewHiddenOnlyProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: _showSearch
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar por título, técnico, ubicación...',
                  hintStyle: TextStyle(fontSize: 14, color: AppTheme.textSecond),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
                style: const TextStyle(fontSize: 15),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
              )
            : const Text('Historial',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            icon: Icon(_showSearch ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          const NotificationBell(), // Añadido
        ],
      ),
      body: Column(
        children: [
          // ── Filtros de Estado/Tipo ──────────────────────────────────────────
          SizedBox(
            height: 44,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(label: 'Todos',      value: 'all',        current: _filter, onTap: (v) => setState(() => _filter = v)),
                _FilterChip(label: 'Correctivo', value: 'correctivo', current: _filter, onTap: (v) => setState(() => _filter = v)),
                _FilterChip(label: 'Preventivo', value: 'preventivo', current: _filter, onTap: (v) => setState(() => _filter = v)),
                _FilterChip(label: 'Pendiente',  value: 'pendiente',  current: _filter, onTap: (v) => setState(() => _filter = v)),
                _FilterChip(label: 'En Proceso', value: 'enProceso',  current: _filter, onTap: (v) => setState(() => _filter = v)),
                _FilterChip(label: 'Finalizado', value: 'finalizado', current: _filter, onTap: (v) => setState(() => _filter = v)),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // ── Filtro de Empresa ──────────────────────────────────────────
          SizedBox(
            height: 44,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(label: 'Todas las empresas', value: 'all',        current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
                _FilterChip(label: 'Electromec',         value: 'electromec', current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
                _FilterChip(label: 'TitanLift',          value: 'titanlift',  current: _brandFilter, onTap: (v) => setState(() => _brandFilter = v)),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // ── Barra de controles de Ocultar / Archivar ────────────────────
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      viewHiddenOnly ? Icons.visibility_outlined : Icons.visibility_off_rounded,
                      size: 16,
                      color: viewHiddenOnly ? AppTheme.primary : AppTheme.textSecond,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      viewHiddenOnly ? 'Mostrando Ocultos' : 'Ocultar Finalizados',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    if (!viewHiddenOnly) ...[
                      Transform.scale(
                        scale: 0.8,
                        child: Switch(
                          value: hideCompleted,
                          onChanged: (val) {
                            ref.read(hideCompletedProvider.notifier).toggle(val);
                          },
                          activeColor: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        height: 16,
                        width: 1,
                        color: AppTheme.border,
                      ),
                      const SizedBox(width: 4),
                    ],
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        ref.read(viewHiddenOnlyProvider.notifier).state = !viewHiddenOnly;
                      },
                      child: Text(
                        viewHiddenOnly
                            ? 'Volver al Historial'
                            : (hiddenIds.isNotEmpty
                                ? '${hiddenIds.length} ocultos'
                                : 'Ver ocultos'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: viewHiddenOnly ? AppTheme.primary : AppTheme.textSecond,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // ── Lista en tiempo real ───────────────────────────────────────
          Expanded(
            child: asyncRequests.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppTheme.primary),
              ),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cloud_off_rounded,
                          color: AppTheme.error, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        err.toString(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.textSecond),
                      ),
                    ],
                  ),
                ),
              ),
              data: (allItems) {
                final reportsMap = ref.watch(allReportsProvider).valueOrNull ?? {};
                final orgsMap = ref.watch(allOrganizationsProvider).valueOrNull ?? {};
                final list = _applyFilters(allItems, hiddenIds, hideCompleted, viewHiddenOnly, reportsMap, orgsMap);

                if (list.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _searchQuery.isNotEmpty
                              ? Icons.search_off_rounded
                              : (viewHiddenOnly ? Icons.visibility_outlined : Icons.inbox_outlined),
                          size: 56,
                          color: AppTheme.textSecond,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'No se encontraron resultados'
                              : (viewHiddenOnly ? 'No tienes registros ocultos' : 'Sin registros'),
                          style: const TextStyle(
                              fontSize: 16, color: AppTheme.textSecond),
                        ),
                        if (_searchQuery.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Intenta con otro término de búsqueda',
                            style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecond.withValues(alpha: 0.7)),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final item = list[i];
                    final report = reportsMap[item.id];
                    return MaintenanceCard(
                      request: item,
                      reportNumber: report?.reportNumber,
                      onTap: () {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  MaintenanceDetailsScreen(request: item),
                            ));
                      },
                      trailing: PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: AppTheme.textSecond,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (value) async {
                          if (value == 'hide') {
                            await ref.read(hiddenRequestsProvider.notifier).hideRequest(item.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Mantenimiento ocultado de la lista'),
                                  backgroundColor: AppTheme.primary,
                                  behavior: SnackBarBehavior.floating,
                                  action: SnackBarAction(
                                    label: 'Deshacer',
                                    textColor: Colors.white,
                                    onPressed: () {
                                      ref.read(hiddenRequestsProvider.notifier).showRequest(item.id);
                                    },
                                  ),
                                ),
                              );
                            }
                          } else if (value == 'show') {
                            await ref.read(hiddenRequestsProvider.notifier).showRequest(item.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Mantenimiento restaurado a la lista'),
                                  backgroundColor: AppTheme.success,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        },
                        itemBuilder: (BuildContext context) {
                          return [
                            if (!viewHiddenOnly)
                              const PopupMenuItem<String>(
                                value: 'hide',
                                child: Row(
                                  children: [
                                    Icon(Icons.visibility_off_outlined, size: 18, color: AppTheme.textSecond),
                                    const SizedBox(width: 8),
                                    Text('Ocultar registro'),
                                  ],
                                ),
                              )
                            else
                              const PopupMenuItem<String>(
                                value: 'show',
                                child: Row(
                                  children: [
                                    Icon(Icons.visibility_outlined, size: 18, color: AppTheme.textSecond),
                                    const SizedBox(width: 8),
                                    Text('Mostrar de nuevo'),
                                  ],
                                ),
                              ),
                          ];
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Chip de filtro ─────────────────────────────────────────────────────────────
class _FilterChip extends StatelessWidget {
  final String label, value, current;
  final ValueChanged<String> onTap;
  const _FilterChip({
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
          color: active ? AppTheme.primary : AppTheme.surface,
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
