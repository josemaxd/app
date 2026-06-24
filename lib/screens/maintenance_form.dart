import 'dart:io' show File;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../models/maintenance_request.dart';
import '../providers/maintenance_providers.dart';
import '../utils/app_theme.dart';
import '../widgets/custom_widgets.dart';
import 'maintenance_report_screen.dart';
import '../services/supabase_service.dart';

class MaintenanceFormScreen extends ConsumerStatefulWidget {
  const MaintenanceFormScreen({super.key});

  @override
  ConsumerState<MaintenanceFormScreen> createState() =>
      _MaintenanceFormScreenState();
}

class _MaintenanceFormScreenState extends ConsumerState<MaintenanceFormScreen> {
  int _step = 1;
  String? _createdMaintenanceId;

  // ✅ Foto de portada y lista de XFiles para soporte de múltiples evidencias
  XFile? _coverPhoto;
  List<XFile> _photos = [];
  MaintenanceType   _type     = MaintenanceType.correctivo;
  MaintenanceStatus _status   = MaintenanceStatus.pendiente;
  MaintenancePriority _priority = MaintenancePriority.media;

  final _formKey   = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl  = TextEditingController();
  final _locCtrl   = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _locCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCoverPhoto(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source, imageQuality: 80);
    if (picked != null) {
      setState(() {
        _coverPhoto = picked;
      });
    }
  }

  void _showCoverPhotoOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.photo_camera_outlined, color: AppTheme.primary),
              ),
              title: const Text('Tomar foto de portada',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Usar la cámara ahora'),
              onTap: () { Navigator.pop(context); _pickCoverPhoto(ImageSource.camera); },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.photo_library_outlined, color: AppTheme.primary),
              ),
              title: const Text('Elegir de galería',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Seleccionar foto de portada'),
              onTap: () { Navigator.pop(context); _pickCoverPhoto(ImageSource.gallery); },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    if (source == ImageSource.camera) {
      final picked = await picker.pickImage(source: source, imageQuality: 80);
      if (picked != null) {
        setState(() {
          _photos.add(picked);
        });
      }
    } else {
      final pickedList = await picker.pickMultiImage(imageQuality: 80);
      if (pickedList.isNotEmpty) {
        setState(() {
          _photos.addAll(pickedList);
        });
      }
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.photo_camera_outlined, color: AppTheme.primary),
              ),
              title: const Text('Tomar foto',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Usar la cámara ahora'),
              onTap: () { Navigator.pop(context); _pickImage(ImageSource.camera); },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.photo_library_outlined, color: AppTheme.primary),
              ),
              title: const Text('Elegir de galería',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Seleccionar fotos existentes'),
              onTap: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final createdId = await ref.read(createMaintenanceProvider.notifier).create(
      title:       _titleCtrl.text.trim(),
      description: _titleCtrl.text.trim().length < 5
          ? '${_titleCtrl.text.trim()} (Mantenimiento)'
          : _titleCtrl.text.trim(),
      type:        _type,
      status:      _status,
      priority:    _priority,
      location:    _locCtrl.text.trim(),
      coverPhoto:  _coverPhoto,
      photos:      const [],
    );

    if (!mounted) return;

    final asyncVal = ref.read(createMaintenanceProvider);
    if (asyncVal.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.error_outline, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(asyncVal.error.toString())),
        ]),
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ));
    } else if (!asyncVal.isLoading) {
      try {
        if (createdId != null) {
          final request = await SupabaseService.getRequestById(createdId);
          if (request != null && mounted) {
            Navigator.pushReplacement(context, MaterialPageRoute(
              builder: (_) => MaintenanceReportScreen(request: request, isFromCreationFlow: true),
            ));
            return;
          }
        }
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSending = ref.watch(createMaintenanceProvider).isLoading;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _step < 3
          ? AppBar(
              title: const Text('Registrar Mantenimiento',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: () {
                  if (_step > 1) {
                    setState(() => _step--);
                  } else {
                    Navigator.pop(context);
                  }
                },
              ),
            )
          : null,
      body: Form(
        key: _formKey,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: _buildStep(isSending),
        ),
      ),
    );
  }

  void _reorderPhotos(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final photo = _photos.removeAt(oldIndex);
      _photos.insert(newIndex, photo);
    });
  }

  Widget _buildStep(bool isSending) {
    switch (_step) {
      case 1: return _Step1(
        key: const ValueKey(1),
        formKey: _formKey,
        coverPhoto: _coverPhoto,
        onPickCover: _showCoverPhotoOptions,
        onDeleteCover: () => setState(() => _coverPhoto = null),
        photos: _photos,
        onPhoto: _showPhotoOptions,
        onDeletePhoto: (index) => setState(() => _photos.removeAt(index)),
        onReorderPhotos: _reorderPhotos,
        titleCtrl: _titleCtrl,
        locCtrl: _locCtrl,
        type: _type,
        onTypeChange: (t) => setState(() => _type = t),
        priority: _priority,
        onPriorityChange: (p) => setState(() => _priority = p),
        status: _status,
        onStatusChange: (s) => setState(() => _status = s),
        onNext: () => setState(() => _step = 2),
      );
      case 2: return _Step2(
        key: const ValueKey(2),
        coverPhoto: _coverPhoto,
        photos: _photos,
        title: _titleCtrl.text,
        loc: _locCtrl.text,
        type: _type,
        status: _status,
        priority: _priority,
        sending: isSending,
        onSend: _submit,
      );
      case 3: return _SuccessScreen(
        key: const ValueKey(3),
        onDone: () => Navigator.pop(context),
        maintenanceId: _createdMaintenanceId,
      );
      default: return const SizedBox();
    }
  }
}

// ─── PASO 1 — DETALLES Y EVIDENCIA ───────────────────────────────────────────
class _Step1 extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final XFile? coverPhoto;
  final VoidCallback onPickCover;
  final VoidCallback onDeleteCover;
  final List<XFile> photos;
  final VoidCallback onPhoto;
  final ValueChanged<int> onDeletePhoto;
  final Function(int, int) onReorderPhotos;
  final TextEditingController titleCtrl, locCtrl;
  final MaintenanceType type;
  final ValueChanged<MaintenanceType> onTypeChange;
  final MaintenancePriority priority;
  final ValueChanged<MaintenancePriority> onPriorityChange;
  final MaintenanceStatus status;
  final ValueChanged<MaintenanceStatus> onStatusChange;
  final VoidCallback onNext;

  const _Step1({
    super.key,
    required this.formKey,
    required this.coverPhoto,
    required this.onPickCover,
    required this.onDeleteCover,
    required this.photos,
    required this.onPhoto,
    required this.onDeletePhoto,
    required this.onReorderPhotos,
    required this.titleCtrl,
    required this.locCtrl,
    required this.type,
    required this.onTypeChange,
    required this.priority,
    required this.onPriorityChange,
    required this.status,
    required this.onStatusChange,
    required this.onNext,
  });

  static const _priorityColors = {
    MaintenancePriority.urgente: Color(0xFFEF4444),
    MaintenancePriority.alta:    Color(0xFFF97316),
    MaintenancePriority.media:   Color(0xFFEAB308),
    MaintenancePriority.baja:    Color(0xFF22C55E),
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(children: [
        const StepIndicator(currentStep: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Foto de Portada
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Foto de Portada',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Esta foto identificará el mantenimiento en el historial (opcional)',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecond)),
              const SizedBox(height: 20),
              coverPhoto == null
                  ? SizedBox(
                      width: double.infinity,
                      height: 120,
                      child: GestureDetector(
                        onTap: onPickCover,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.border,
                              width: 1.5,
                            ),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_photo_alternate_outlined, color: AppTheme.primary, size: 32),
                              SizedBox(height: 6),
                              Text(
                                'Añadir Foto de Portada',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textSecond),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Se mostrará en la lista del historial',
                                style: TextStyle(fontSize: 11, color: AppTheme.textSecond),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: kIsWeb
                              ? Image.network(coverPhoto!.path, height: 160, width: double.infinity, fit: BoxFit.cover)
                              : Image.file(File(coverPhoto!.path), height: 160, width: double.infinity, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: 8,
                          top: 8,
                          child: GestureDetector(
                            onTap: onDeleteCover,
                            child: CircleAvatar(
                              backgroundColor: Colors.black.withValues(alpha: 0.6),
                              radius: 16,
                              child: const Icon(Icons.close, color: Colors.white, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
            ])),
            const SizedBox(height: 16),

            // Detalles del mantenimiento
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Detalles del mantenimiento',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              TextFormField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Título *',
                  hintText: 'Ej: Falla en compresor #3',
                  prefixIcon: Icon(Icons.title_rounded, color: AppTheme.textSecond),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'El título es obligatorio';
                  if (v.trim().length < 3) return 'Mínimo 3 caracteres';
                  if (v.trim().length > 100) return 'Máximo 100 caracteres';
                  return null;
                },
              ),

              const SizedBox(height: 12),
              TextFormField(
                controller: locCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ubicación (opcional)',
                  hintText: 'Ej: Piso 2 - Compresor #3',
                  prefixIcon: Icon(Icons.location_on_outlined, color: AppTheme.textSecond),
                ),
              ),
            ])),
            const SizedBox(height: 16),

            // Tipo de mantenimiento
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tipo de mantenimiento',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: MaintenanceType.values.map((t) {
                final selected = type == t;
                final color = t == MaintenanceType.correctivo
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF6366F1);
                final label = t == MaintenanceType.correctivo ? '⚡ Correctivo' : '🔧 Preventivo';
                return Expanded(child: GestureDetector(
                  onTap: () => onTypeChange(t),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: EdgeInsets.only(right: t == MaintenanceType.correctivo ? 8 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: selected ? color.withValues(alpha: 0.12) : AppTheme.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: selected ? color : AppTheme.border, width: selected ? 2 : 1),
                    ),
                    child: Text(label, textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                            color: selected ? color : AppTheme.textSecond)),
                  ),
                ));
              }).toList()),
            ])),
            const SizedBox(height: 16),

            // Selector de Prioridad
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Prioridad',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('¿Qué tan urgente es este mantenimiento?',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecond)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MaintenancePriority.values.map((p) {
                  final selected = priority == p;
                  final color = _priorityColors[p]!;
                  return GestureDetector(
                    onTap: () => onPriorityChange(p),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: selected ? color.withValues(alpha: 0.15) : AppTheme.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? color : AppTheme.border,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(p.icon, style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 6),
                          Text(p.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: selected ? color : AppTheme.textSecond,
                              )),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ])),
            const SizedBox(height: 16),

            // Estado inicial
            _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Estado inicial',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: MaintenanceStatus.values.map((s) {
                final selected = status == s;
                final colors = {
                  MaintenanceStatus.pendiente:  AppTheme.warning,
                  MaintenanceStatus.enProceso:  const Color(0xFF3B82F6),
                  MaintenanceStatus.finalizado: AppTheme.success,
                };
                final labels = {
                  MaintenanceStatus.pendiente:  'Pendiente',
                  MaintenanceStatus.enProceso:  'En Proceso',
                  MaintenanceStatus.finalizado: 'Finalizado',
                };
                final color = colors[s]!;
                return Expanded(child: GestureDetector(
                  onTap: () => onStatusChange(s),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: EdgeInsets.only(right: s != MaintenanceStatus.finalizado ? 6 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: selected ? color.withValues(alpha: 0.12) : AppTheme.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: selected ? color : AppTheme.border, width: selected ? 2 : 1),
                    ),
                    child: Text(labels[s]!, textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                            color: selected ? color : AppTheme.textSecond)),
                  ),
                ));
              }).toList()),
            ])),
            const SizedBox(height: 24),

            // Botón de Siguiente Paso
            SizedBox(width: double.infinity, height: 54,
              child: ElevatedButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) onNext();
                },
                child: const Text('Revisar y Guardar →'),
              ),
            ),
            const SizedBox(height: 30),
          ]),
        ),
      ]),
    );
  }
}

// ─── PASO 2 — CONFIRMAR Y GUARDAR ────────────────────────────────────────────
class _Step2 extends StatelessWidget {
  final XFile? coverPhoto;
  final List<XFile> photos;
  final String title, loc;
  final MaintenanceType type;
  final MaintenanceStatus status;
  final MaintenancePriority priority;
  final bool sending;
  final VoidCallback onSend;

  const _Step2({
    super.key,
    this.coverPhoto,
    required this.photos,
    required this.title,
    required this.loc,
    required this.type,
    required this.status,
    required this.priority,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(children: [
        const StepIndicator(currentStep: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (coverPhoto != null) ...[
              const Text('Foto de Portada',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textSecond)),
              const SizedBox(height: 8),
              SizedBox(
                height: 130,
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: kIsWeb
                      ? Image.network(coverPhoto!.path, height: 130, width: double.infinity, fit: BoxFit.cover)
                      : Image.file(File(coverPhoto!.path), height: 130, width: double.infinity, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 16),
            ],
            _card(child: Column(children: [
              _InfoRow(label: 'Título',      value: title),
              _InfoRow(label: 'Tipo',        value: type.label),
              _InfoRow(label: 'Prioridad',   value: '${priority.icon} ${priority.label}'),
              _InfoRow(label: 'Estado',      value: status.label),
              _InfoRow(label: 'Ubicación',   value: loc.isEmpty ? 'Sin especificar' : loc, isLast: true),
            ])),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, height: 54,
              child: sending
                  ? const Center(child: CircularProgressIndicator())
                  : ElevatedButton.icon(
                      onPressed: onSend,
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: const Text('Registrar y Crear Informe'),
                    ),
            ),
            const SizedBox(height: 30),
          ]),
        ),
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label, value;
  final bool isLast;
  const _InfoRow({required this.label, required this.value, this.isLast = false});

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 90, child: Text(label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecond))),
        Expanded(child: Text(value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary))),
      ]),
    ),
    if (!isLast) const Divider(height: 1, color: AppTheme.border),
  ]);
}

// ─── PANTALLA DE ÉXITO ───────────────────────────────────────────────────────
class _SuccessScreen extends StatefulWidget {
  final VoidCallback onDone;
  final String? maintenanceId;
  const _SuccessScreen({super.key, required this.onDone, this.maintenanceId});

  @override
  State<_SuccessScreen> createState() => _SuccessScreenState();
}

class _SuccessScreenState extends State<_SuccessScreen> {
  bool _loadingReport = false;

  Future<void> _goToReport() async {
    if (widget.maintenanceId == null) return;
    setState(() => _loadingReport = true);
    try {
      final request = await SupabaseService.getRequestById(widget.maintenanceId!);
      if (request != null && mounted) {
        // Navegar a la pantalla de informe
        await Navigator.push(context, MaterialPageRoute(
          builder: (_) => MaintenanceReportScreen(request: request, isFromCreationFlow: true),
        ));
        // Al volver, regresar a la pantalla de inicio
        widget.onDone();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo encontrar el mantenimiento creado.'),
            backgroundColor: AppTheme.error,
          ));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: AppTheme.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _loadingReport = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.background,
    body: Center(child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 90, height: 90,
            decoration: const BoxDecoration(color: AppTheme.success, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 50)),
        const SizedBox(height: 24),
        const Text('¡Registrado con éxito!',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
        const SizedBox(height: 10),
        const Text('El supervisor recibirá tu reporte de inmediato.',
            style: TextStyle(fontSize: 14, color: AppTheme.textSecond), textAlign: TextAlign.center),
        const SizedBox(height: 40),
        if (widget.maintenanceId != null) ...[
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _loadingReport ? null : _goToReport,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: _loadingReport
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.description_outlined),
              label: const Text('Crear Informe Técnico Ahora',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(width: double.infinity, height: 54,
          child: OutlinedButton(
            onPressed: widget.onDone,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppTheme.border),
              foregroundColor: AppTheme.textPrimary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('Volver al inicio', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    )),
  );
}

Widget _card({required Widget child}) => Container(
  padding: const EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: AppTheme.surface,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: AppTheme.border),
  ),
  child: child,
);
