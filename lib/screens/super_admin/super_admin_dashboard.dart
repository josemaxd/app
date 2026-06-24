import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/organization.dart';
import '../../services/super_admin_service.dart';
import '../../utils/app_theme.dart';
import 'organization_details_screen.dart'; // Importado

class SuperAdminDashboard extends StatefulWidget {
  const SuperAdminDashboard({super.key});

  @override
  State<SuperAdminDashboard> createState() => _SuperAdminDashboardState();
}

class _SuperAdminDashboardState extends State<SuperAdminDashboard> {
  bool _isLoading = true;
  List<Organization> _orgs = [];
  Map<String, int> _stats = {
    'total_orgs': 0,
    'active_orgs': 0,
    'suspended_orgs': 0,
    'total_requests': 0,
  };

  final TextEditingController _searchController = TextEditingController();
  String _selectedStatus = 'Todas'; // 'Todas', 'Activas', 'Suspendidas'

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {});
    });
    _refreshData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Organization> get _filteredOrgs {
    final query = _searchController.text.toLowerCase().trim();
    return _orgs.where((org) {
      // 1. Filtrar por búsqueda (nombre o correo de contacto)
      final matchesSearch = query.isEmpty ||
          org.name.toLowerCase().contains(query) ||
          (org.contactEmail?.toLowerCase().contains(query) ?? false);

      // 2. Filtrar por estado
      bool matchesStatus = true;
      if (_selectedStatus == 'Activas') {
        matchesStatus = org.isActive;
      } else if (_selectedStatus == 'Suspendidas') {
        matchesStatus = !org.isActive;
      }

      return matchesSearch && matchesStatus;
    }).toList();
  }

  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    try {
      final orgs = await SuperAdminService.getAllOrganizations();
      final stats = await SuperAdminService.getGlobalStats();
      setState(() {
        _orgs = orgs;
        _stats = stats;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleStatus(Organization org) async {
    try {
      final newStatus = org.status == 'active' ? 'suspended' : 'active';
      await SuperAdminService.updateOrganizationStatus(org.id, newStatus);
      await _refreshData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Estatus actualizado correctamente'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al actualizar: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _confirmDeleteOrganization(Organization org) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            SizedBox(width: 10),
            Text('¿Eliminar Empresa?', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Esta acción eliminará de forma permanente a la empresa "${org.name}" y todos sus datos relacionados.',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            const Text(
              '⚠️ ADVERTENCIA: Esta acción no se puede deshacer. Se desactivarán todos los usuarios vinculados a esta organización.',
              style: TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Eliminar Permanente', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (!mounted) return;
      // Mostrar spinner de carga
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(color: AppTheme.primary),
        ),
      );

      final messenger = ScaffoldMessenger.of(context);
      try {
        await SuperAdminService.deleteOrganization(org.id);
        
        if (mounted) {
          Navigator.pop(context); // Quitar spinner
          await _refreshData();
          if (mounted) {
            messenger.showSnackBar(
              SnackBar(
                content: Text('La empresa "${org.name}" ha sido eliminada con éxito.'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          Navigator.pop(context); // Quitar spinner
          messenger.showSnackBar(
            SnackBar(
              content: Text('Error al eliminar la empresa: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showAddOrgDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final adminNameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final limitCtrl = TextEditingController(text: '10');
    final formKey = GlobalKey<FormState>();
    bool obscurePassword = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Alta de Nuevo Cliente', style: TextStyle(fontWeight: FontWeight.w900)),
              Text('Configura la empresa y su administrador', style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.normal)),
            ],
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nombre de la Empresa',
                      prefixIcon: const Icon(Icons.business_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Ingresa el nombre de la empresa' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: adminNameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nombre Completo del Admin',
                      prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Ingresa el nombre del administrador' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Email del Administrador',
                      hintText: 'ejemplo@correo.com',
                      prefixIcon: const Icon(Icons.email_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Ingresa el correo';
                      if (!v.contains('@') || !v.contains('.')) return 'Ingresa un correo válido';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Contraseña Temporal',
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: Colors.grey,
                          size: 20,
                        ),
                        onPressed: () => setDialogState(() => obscurePassword = !obscurePassword),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || v.length < 6 ? 'Mínimo 6 caracteres' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: limitCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Límite de Trabajadores',
                      prefixIcon: const Icon(Icons.group_add_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || int.tryParse(v) == null ? 'Ingresa un número válido' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) {
                  return;
                }

                // Mostrar indicador de carga translúcido
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (context) => const Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                );

                final messenger = ScaffoldMessenger.of(context);
                try {
                  await SuperAdminService.createOrganization(
                    nameCtrl.text,
                    contactEmail: emailCtrl.text,
                    adminName: adminNameCtrl.text,
                    password: passCtrl.text,
                    maxEmployees: int.tryParse(limitCtrl.text) ?? 10,
                  );
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx); // Cerrar diálogo principal
                  }
                  if (context.mounted) {
                    Navigator.pop(context); // Quitar spinner de carga
                  }
                  await _refreshData();
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Cliente y administrador configurados correctamente'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    Navigator.pop(context); // Quitar spinner en caso de error
                  }
                  if (dialogCtx.mounted) {
                    ScaffoldMessenger.of(dialogCtx).showSnackBar(
                      SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              child: const Text('Confirmar Alta', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      body: CustomScrollView(
        slivers: [
          _buildAppBar(),
          SliverToBoxAdapter(child: _buildStatsGrid()),
          _buildSearchAndFilterPanel(),
          _isLoading 
            ? const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            : _buildOrgsList(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddOrgDialog,
        backgroundColor: AppTheme.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Nuevo Cliente', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 140,
      pinned: true,
      backgroundColor: AppTheme.primary,
      flexibleSpace: FlexibleSpaceBar(
        title: const Text('SaaS Control Center', style: TextStyle(fontWeight: FontWeight.w900)),
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.primary, Color(0xFFB34A00)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          onPressed: () => Supabase.instance.client.auth.signOut(),
          icon: const Icon(Icons.logout, color: Colors.white),
        )
      ],
    );
  }

  Widget _buildStatsGrid() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.6,
        children: [
          _statCard('Empresas', _stats['total_orgs'].toString(), Icons.business_center, Colors.blue),
          _statCard('Activas', _stats['active_orgs'].toString(), Icons.check_circle, Colors.green),
          _statCard('Suspendidas', _stats['suspended_orgs'].toString(), Icons.pause_circle, Colors.orange),
          _statCard('Tickets Totales', _stats['total_requests'].toString(), Icons.assignment, Colors.purple),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 20),
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ],
          ),
          Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterPanel() {
    final totalCount = _orgs.length;
    final activeCount = _orgs.where((o) => o.isActive).length;
    final suspendedCount = _orgs.where((o) => !o.isActive).length;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'MIS CLIENTES', 
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppTheme.textSecond, letterSpacing: 1.2, fontSize: 13)
                ),
                const Spacer(),
                IconButton(
                  onPressed: _refreshData, 
                  icon: const Icon(Icons.refresh, size: 20),
                  tooltip: 'Refrescar Datos',
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Barra de Búsqueda
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Buscar por nombre o correo...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                  prefixIcon: const Icon(Icons.search_rounded, color: Colors.grey, size: 20),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, color: Colors.grey, size: 18),
                          onPressed: () => _searchController.clear(),
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Chips de Filtro
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip('Todas', totalCount),
                  const SizedBox(width: 8),
                  _filterChip('Activas', activeCount),
                  const SizedBox(width: 8),
                  _filterChip('Suspendidas', suspendedCount),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, int count) {
    final isSelected = _selectedStatus == label;
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label, 
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.white : Colors.black87,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isSelected ? Colors.white.withValues(alpha: 0.2) : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              count.toString(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
      selected: isSelected,
      onSelected: (val) {
        if (val) {
          setState(() {
            _selectedStatus = label;
          });
        }
      },
      selectedColor: AppTheme.primary,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: isSelected ? Colors.transparent : Colors.grey.shade300),
      ),
      showCheckmark: false,
    );
  }

  Widget _buildOrgsList() {
    final filtered = _filteredOrgs;
    if (filtered.isEmpty) {
      return const SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.search_off_rounded, size: 48, color: Colors.grey),
              SizedBox(height: 12),
              Text(
                'No se encontraron clientes para tu búsqueda',
                style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          final org = filtered[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: ListTile(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => OrganizationDetailsScreen(organization: org),
                )),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: org.isActive ? Colors.green.shade50 : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    org.isActive ? Icons.business : Icons.business_outlined,
                    color: org.isActive ? Colors.green : Colors.red,
                  ),
                ),
                title: Text(org.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Row(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: org.isActive ? Colors.green.shade100 : Colors.red.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        org.status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10, 
                          fontWeight: FontWeight.bold,
                          color: org.isActive ? Colors.green.shade800 : Colors.red.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch.adaptive(
                      value: org.isActive,
                      activeTrackColor: AppTheme.primary,
                      onChanged: (val) => _toggleStatus(org),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                      tooltip: 'Eliminar Empresa',
                      onPressed: () => _confirmDeleteOrganization(org),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        childCount: filtered.length,
      ),
    );
  }
}
