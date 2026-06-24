import 'dart:io' show File, Platform;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../models/maintenance_request.dart';
import '../models/maintenance_report.dart';
import '../providers/maintenance_providers.dart';
import '../services/supabase_service.dart';
import '../utils/app_theme.dart';
import '../models/maintenance_photo.dart';
import '../utils/pdf_generator.dart';
import 'maintenance_report_screen.dart'; // Importado
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import '../utils/web_download_helper.dart' if (dart.library.html) '../utils/web_download_helper_web.dart';

class MaintenanceDetailsScreen extends ConsumerStatefulWidget {
  final MaintenanceRequest request;
  const MaintenanceDetailsScreen({super.key, required this.request});

  @override
  ConsumerState<MaintenanceDetailsScreen> createState() => _MaintenanceDetailsScreenState();
}

class _MaintenanceDetailsScreenState extends ConsumerState<MaintenanceDetailsScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _noteCtrl = TextEditingController();
  bool _isUploading = false;
  List<XFile> _pendingPhotos = []; // Lista para múltiples fotos

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  // ── Elegir foto (cámara o galería) ─────────────────────────────────────────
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
            Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.camera_alt_outlined, color: AppTheme.primary)),
              title: const Text('Tomar foto', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Usar la cámara ahora'),
              onTap: () { Navigator.pop(context); _pickImage(ImageSource.camera); },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFF3F4F6),
                child: Icon(Icons.photo_library_outlined, color: AppTheme.primary)),
              title: const Text('Elegir de galería', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Seleccionar fotos existentes'),
              onTap: () { Navigator.pop(context); _pickImage(ImageSource.gallery); },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.camera) {
      final picked = await _picker.pickImage(source: source, imageQuality: 70);
      if (picked != null) {
        setState(() => _pendingPhotos.add(picked));
      }
    } else {
      final pickedList = await _picker.pickMultiImage(imageQuality: 70);
      if (pickedList.isNotEmpty) {
        setState(() => _pendingPhotos.addAll(pickedList));
      }
    }
  }

  void _removePendingPhoto(int index) => setState(() => _pendingPhotos.removeAt(index));

  // ── Enviar actualización (foto y/o nota) ──────────────────────────────────
  Future<void> _submitUpdate() async {
    final note = _noteCtrl.text.trim();
    if (_pendingPhotos.isEmpty && note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Agrega una foto o una descripción')),
      );
      return;
    }

    setState(() => _isUploading = true);
    try {
      await SupabaseService.addUpdateToMaintenance(
        widget.request.id,
        photos: _pendingPhotos.isNotEmpty ? _pendingPhotos : null,
        note: note.isNotEmpty ? note : null,
      );
      _noteCtrl.clear();
      setState(() => _pendingPhotos = []);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Actualización agregada')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  // ── Finalizar mantenimiento (solo admin) ──────────────────────────────────
  Future<void> _finalizeMaintenance() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Finalizar mantenimiento?'),
        content: const Text('Una vez finalizado, no se podrán agregar más actualizaciones.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.success),
            child: const Text('Sí, Finalizar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await SupabaseService.updateStatus(widget.request.id, MaintenanceStatus.finalizado);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mantenimiento finalizado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  // ── Ver foto en pantalla completa ─────────────────────────────────────────
  void _openFullPhoto(String url) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => _FullScreenPhoto(url: url),
    ));
  }

  Future<void> _downloadAllPhotos(List<String> urls) async {
    if (urls.isEmpty) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Comprimiendo y descargando ${urls.length} fotos...'), duration: const Duration(seconds: 2)),
    );

    try {
      final dateStr = DateFormat('dd-MM-yyyy').format(widget.request.createdAt);
      final archive = Archive();

      for (int i = 0; i < urls.length; i++) {
        final url = urls[i];
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200) {
          final bytes = response.bodyBytes;
          final fileExtension = url.toLowerCase().contains('.png') ? 'png' : 'jpg';
          final archiveFile = ArchiveFile(
            'Evidencia_${dateStr}_${i + 1}.$fileExtension',
            bytes.length,
            bytes,
          );
          archive.addFile(archiveFile);
        }
      }

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null || zipBytes.isEmpty) {
        throw Exception('Error al comprimir las imágenes.');
      }

      if (kIsWeb) {
        downloadZipWeb(zipBytes, 'Evidencias_$dateStr.zip');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('¡Descarga iniciada!'), backgroundColor: AppTheme.success),
          );
        }
      } else {
        final tempDir = await getTemporaryDirectory();
        final zipFile = File('${tempDir.path}/Evidencias_$dateStr.zip');
        await zipFile.writeAsBytes(zipBytes);

        if (Platform.isAndroid) {
          const platform = MethodChannel('com.example.mantrack/whatsapp');
          try {
            final success = await platform.invokeMethod<bool>('saveFileToDownloads', {
              'filePath': zipFile.path,
              'fileName': 'Evidencias_$dateStr.zip',
            });
            if (success == true) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('¡Descargado! Archivo Evidencias_$dateStr.zip guardado en la carpeta Descargas.'),
                    backgroundColor: AppTheme.success,
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
              return;
            }
          } catch (e) {
            debugPrint('Error en guardado nativo: $e');
          }
        }

        // Fallback a compartir
        if (mounted) {
          await Share.shareXFiles(
            [XFile(zipFile.path, mimeType: 'application/zip')],
            subject: 'Evidencia Fotográfica $dateStr',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al descargar fotos: $e'), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    final photosAsync = ref.watch(maintenancePhotosProvider(widget.request.id));
    final isFinalizado = widget.request.status == MaintenanceStatus.finalizado;
    final reportAsync = ref.watch(maintenanceReportProvider(widget.request.id));

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Detalles del Mantenimiento',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      ),
      body: Column(
        children: [
          // ── Contenido con scroll ──────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Info principal ────────────────────────────────────────
                  _InfoCard(request: widget.request),
                  const SizedBox(height: 12),

                  // ── Sección de Informe Técnico ──────────────────────────
                  reportAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary)),
                    ),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('Error al cargar reporte: $err', style: const TextStyle(color: AppTheme.error)),
                    ),
                    data: (report) {
                      if (report != null) {
                        return photosAsync.maybeWhen(
                          data: (photos) => Padding(
                            padding: const EdgeInsets.only(bottom: 20.0),
                            child: _ReportCard(
                              report: report,
                              request: widget.request,
                              isAdmin: isAdmin,
                              photos: photos,
                            ),
                          ),
                          orElse: () => Padding(
                            padding: const EdgeInsets.only(bottom: 20.0),
                            child: _ReportCard(
                              report: report,
                              request: widget.request,
                              isAdmin: isAdmin,
                              photos: const [],
                            ),
                          ),
                        );
                      }
                      return const SizedBox();
                    },
                  ),

                  // ── Foto de portada (si existe) ────────────────────────────
                  if (widget.request.photoUrl != null &&
                      widget.request.photoUrl!.isNotEmpty) ...[
                    const Text('Foto de Portada',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () => _openFullPhoto(widget.request.photoUrl!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          widget.request.photoUrl!,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 100, color: AppTheme.border,
                            child: const Center(child: Icon(Icons.broken_image, color: AppTheme.textSecond)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Timeline de actualizaciones ────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Actualizaciones',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        photosAsync.maybeWhen(
                          data: (updates) {
                            final urls = updates
                                .where((u) => u.photoUrl != null && u.photoUrl!.isNotEmpty)
                                .map((u) => u.photoUrl!)
                                .toList();
                            
                            if (widget.request.photoUrl != null && widget.request.photoUrl!.isNotEmpty) {
                              urls.insert(0, widget.request.photoUrl!);
                            }

                            if (urls.isEmpty) return const SizedBox();

                            return TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.primary,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => _downloadAllPhotos(urls),
                              icon: const Icon(Icons.download_for_offline_rounded, size: 18),
                              label: const Text('Descargar fotos', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            );
                          },
                          orElse: () => const SizedBox(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    photosAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                      ),
                      error: (err, _) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text('Error al cargar: $err',
                            style: const TextStyle(color: AppTheme.error)),
                      ),
                      data: (updates) {
                        if (updates.isEmpty) {
                          return Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: const Column(
                              children: [
                                Icon(Icons.update, size: 36, color: AppTheme.textSecond),
                                SizedBox(height: 8),
                                Text('Sin actualizaciones aún',
                                    style: TextStyle(color: AppTheme.textSecond, fontSize: 13)),
                                SizedBox(height: 4),
                                Text('Agrega fotos o descripciones abajo',
                                    style: TextStyle(color: AppTheme.textSecond, fontSize: 12)),
                              ],
                            ),
                          );
                        }

                        return ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: updates.length,
                          itemBuilder: (_, i) {
                            final u = updates[i];
                            return _UpdateCard(
                              photoUrl: u.photoUrl,
                              note: u.note,
                              addedBy: u.addedBy,
                              createdAt: u.createdAt,
                              onPhotoTap: u.photoUrl != null ? () => _openFullPhoto(u.photoUrl!) : null,
                            );
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                  // ── Botón de admin (Finalizar) ───────────────────────────
                  if (isAdmin && !isFinalizado) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _finalizeMaintenance,
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Finalizar Mantenimiento'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.success,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          ),

          // ── Barra inferior: Agregar actualización ────────────────────────
          if (!isFinalizado)
            _AddUpdateBar(
              noteCtrl: _noteCtrl,
              pendingPhotos: _pendingPhotos,
              isUploading: _isUploading,
              onPickPhoto: _showPhotoOptions,
              onRemovePhoto: _removePendingPhoto,
              onSubmit: _submitUpdate,
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// WIDGETS PRIVADOS
// ═══════════════════════════════════════════════════════════════════════════════

// ── Tarjeta de info principal ───────────────────────────────────────────────
class _InfoCard extends StatelessWidget {
  final MaintenanceRequest request;
  const _InfoCard({required this.request});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(request.title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              _PriorityBadge(priority: request.priority),
              const SizedBox(width: 6),
              _StatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: 10),
          Text(request.description,
              style: const TextStyle(fontSize: 14, color: AppTheme.textPrimary, height: 1.4)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _IconLabel(icon: Icons.person_outline, text: request.techName),
              _IconLabel(icon: Icons.location_on_outlined, text: request.location),
              _IconLabel(icon: Icons.calendar_today_outlined, text: _fmtDate(request.createdAt)),
              _IconLabel(
                icon: request.type == MaintenanceType.correctivo ? Icons.flash_on : Icons.build_outlined,
                text: request.type.label,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class _StatusBadge extends StatelessWidget {
  final MaintenanceStatus status;
  const _StatusBadge({required this.status});

  Color get _color {
    switch (status) {
      case MaintenanceStatus.pendiente: return AppTheme.warning;
      case MaintenanceStatus.enProceso: return const Color(0xFF3B82F6);
      case MaintenanceStatus.finalizado: return AppTheme.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(status.label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _color)),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  final MaintenancePriority priority;
  const _PriorityBadge({required this.priority});

  static const _colors = {
    MaintenancePriority.urgente: Color(0xFFEF4444),
    MaintenancePriority.alta:    Color(0xFFF97316),
    MaintenancePriority.media:   Color(0xFFEAB308),
    MaintenancePriority.baja:    Color(0xFF22C55E),
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[priority] ?? AppTheme.textSecond;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('${priority.icon} ${priority.label}',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
    );
  }
}

class _IconLabel extends StatelessWidget {
  final IconData icon;
  final String text;
  const _IconLabel({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.textSecond),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, color: AppTheme.textSecond)),
      ],
    );
  }
}

// ── Tarjeta de actualización (timeline) ─────────────────────────────────────
class _UpdateCard extends StatelessWidget {
  final String? photoUrl;
  final String? note;
  final String addedBy;
  final DateTime createdAt;
  final VoidCallback? onPhotoTap;

  const _UpdateCard({
    this.photoUrl,
    this.note,
    required this.addedBy,
    required this.createdAt,
    this.onPhotoTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Foto (si hay)
          if (photoUrl != null && photoUrl!.isNotEmpty)
            GestureDetector(
              onTap: onPhotoTap,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  photoUrl!,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 80, color: AppTheme.border,
                    child: const Center(child: Icon(Icons.broken_image, color: AppTheme.textSecond)),
                  ),
                ),
              ),
            ),
          if (photoUrl != null && photoUrl!.isNotEmpty && note != null && note!.isNotEmpty)
            const SizedBox(height: 8),

          // Nota de texto (si hay)
          if (note != null && note!.isNotEmpty)
            Text(note!, style: const TextStyle(fontSize: 14, height: 1.4, color: AppTheme.textPrimary)),

          const SizedBox(height: 8),
          // Autor y fecha
          Row(
            children: [
              const Icon(Icons.access_time, size: 12, color: AppTheme.textSecond),
              const SizedBox(width: 4),
              Text(_fmtTime(createdAt),
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecond)),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtTime(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ── Barra inferior para agregar actualización ───────────────────────────────
class _AddUpdateBar extends StatelessWidget {
  final TextEditingController noteCtrl;
  final List<XFile> pendingPhotos;
  final bool isUploading;
  final VoidCallback onPickPhoto;
  final ValueChanged<int> onRemovePhoto;
  final VoidCallback onSubmit;

  const _AddUpdateBar({
    required this.noteCtrl,
    required this.pendingPhotos,
    required this.isUploading,
    required this.onPickPhoto,
    required this.onRemovePhoto,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Preview de fotos pendientes
            if (pendingPhotos.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                height: 80,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: pendingPhotos.length,
                  itemBuilder: (context, index) {
                    final photo = pendingPhotos[index];
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      width: 100,
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: kIsWeb
                                ? Image.network(photo.path, height: 80, width: 100, fit: BoxFit.cover)
                                : Image.file(File(photo.path), height: 80, width: 100, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: 2, right: 2,
                            child: GestureDetector(
                              onTap: () => onRemovePhoto(index),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: AppTheme.error,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, color: Colors.white, size: 14),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

            // Campo de texto + botones
            Row(
              children: [
                // Botón de foto
                IconButton(
                  onPressed: isUploading ? null : onPickPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  color: AppTheme.primary,
                  splashRadius: 22,
                ),

                // Campo de texto
                Expanded(
                  child: TextField(
                    controller: noteCtrl,
                    maxLines: 1,
                    enabled: !isUploading,
                    decoration: InputDecoration(
                      hintText: 'Agregar descripción...',
                      hintStyle: const TextStyle(fontSize: 14, color: AppTheme.textSecond),
                      filled: true,
                      fillColor: AppTheme.background,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Botón de enviar
                isUploading
                    ? const SizedBox(
                        width: 40, height: 40,
                        child: Padding(
                          padding: EdgeInsets.all(8),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : Container(
                        decoration: const BoxDecoration(
                          color: AppTheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          onPressed: onSubmit,
                          icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                          splashRadius: 22,
                        ),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Pantalla de foto completa ───────────────────────────────────────────────
class _FullScreenPhoto extends StatelessWidget {
  final String url;
  const _FullScreenPhoto({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white54, size: 64),
          ),
        ),
      ),
    );
  }
}

// ── Tarjeta de Informe Técnico para Detalles ──────────────────────────────
class _ReportCard extends StatelessWidget {
  final MaintenanceReport report;
  final MaintenanceRequest request;
  final bool isAdmin;
  final List<MaintenancePhoto> photos;
  
  const _ReportCard({
    required this.report,
    required this.request,
    required this.isAdmin,
    required this.photos,
  });

  @override
  Widget build(BuildContext context) {
    final isElectromec = report.codigoAscensor == null || report.codigoAscensor!.isEmpty;
    final accentColor = isElectromec ? const Color(0xFF1B6F82) : const Color(0xFFA6CE39);
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_turned_in_outlined, color: accentColor, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isElectromec ? 'INFORME TÉCNICO' : 'INFORME TITANLIFT',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Registrado',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.success),
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          _row('Cliente:', report.cliente ?? 'No especificado'),
          if (report.codigoAscensor != null && report.codigoAscensor!.isNotEmpty)
            _row('Cód. Ascensor:', report.codigoAscensor!),
          _row('Fecha / Hora:', '${report.fecha ?? ''} (${report.horaInicio ?? ''} - ${report.horaTermino ?? ''})'),
          if (report.observaciones != null && report.observaciones!.isNotEmpty) ...[
            (() {
              final parts = report.observaciones!.split('\n\n===RECOMENDACIONES===\n');
              final obs = parts[0];
              final recFull = parts.length > 1 ? parts[1] : '';
              final rec = recFull.split('\n\n===')[0];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (obs.isNotEmpty) _row('Observaciones:', obs),
                  if (rec.isNotEmpty) _row('Recomendaciones:', rec),
                ],
              );
            })(),
          ],
            
          if (isAdmin && report.costs != null && report.costs!.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Detalle de Costos:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecond),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...report.costs!.map((c) {
                    final desc = c['desc']?.toString() ?? '';
                    final costStr = c['cost']?.toString() ?? '';
                    final costVal = double.tryParse(costStr) ?? 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              desc.isNotEmpty ? desc : 'Repuesto / Insumo',
                              style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                            ),
                          ),
                          Text(
                            'S/. ${costVal.toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Estimado:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      Text(
                        'S/. ${_calculateTotal(report.costs!).toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: accentColor),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (report.pdfUrl != null && report.pdfUrl!.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Archivo del Informe PDF:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecond),
            ),
            const SizedBox(height: 8),
            // Informe del Cliente (Sin Costos)
            _buildPdfDownloadItem(
              context,
              title: isElectromec ? 'Informe del Cliente (Sin Costos)' : 'Informe TitanLift (Sin Costos)',
              subtitle: isElectromec ? 'Documento PDF para entregar al cliente' : 'Documento PDF para el cliente',
              hideCosts: true,
              accentColor: accentColor,
            ),
            const SizedBox(height: 8),
            // Informe General (Con Costos)
            _buildPdfDownloadItem(
              context,
              title: isElectromec ? 'Informe General (Con Costos)' : 'Informe TitanLift (Con Costos)',
              subtitle: isElectromec ? 'Documento PDF interno con detalles de costos' : 'Documento PDF interno con costos',
              hideCosts: false,
              accentColor: accentColor,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MaintenanceReportScreen(request: request),
                      ),
                    );
                  },
                  icon: Icon(
                    request.status == MaintenanceStatus.finalizado 
                      ? Icons.visibility_outlined 
                      : Icons.edit_note_rounded, 
                    size: 18
                  ),
                  label: Text(
                    request.status == MaintenanceStatus.finalizado 
                      ? 'Ver Detalle del Informe' 
                      : 'Crear / Editar Informe Técnico', 
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.background,
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.border),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPdfDownloadItem(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool hideCosts,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf_rounded, color: Colors.redAccent, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: AppTheme.textSecond),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _downloadPdf(context, hideCosts: hideCosts),
            icon: Icon(Icons.file_download_rounded, color: accentColor),
            tooltip: 'Descargar PDF',
          ),
        ],
      ),
    );
  }

  Future<void> _downloadPdf(BuildContext context, {required bool hideCosts}) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Generando PDF...'), duration: Duration(seconds: 2)),
    );

    try {
      final isElectromec = report.codigoAscensor == null || report.codigoAscensor!.isEmpty;
      final pdf = await PdfGenerator.buildReportPdf(
        report: report,
        isGeneralReport: isElectromec,
        hideCosts: hideCosts,
        photos: photos,
        coverPhotoUrl: request.photoUrl,
        techName: request.techName,
        requestTitle: request.title,
        reportNumber: report.reportNumber ?? request.reportNumber,
      );
      final bytes = await pdf.save();
      final dateStr = report.fecha?.replaceAll('/', '-') ?? DateFormat('dd-MM-yyyy').format(request.createdAt);
      final name = isElectromec 
        ? (hideCosts ? 'Informe_Cliente_$dateStr.pdf' : 'Informe_General_$dateStr.pdf')
        : 'Informe_TitanLift_$dateStr.pdf';

      if (!kIsWeb) {
        final tempDir = await getTemporaryDirectory();
        final pdfFile = File('${tempDir.path}/$name');
        await pdfFile.writeAsBytes(bytes);

        if (Platform.isAndroid) {
          const platform = MethodChannel('com.example.mantrack/whatsapp');
          try {
            final success = await platform.invokeMethod<bool>('saveFileToDownloads', {
              'filePath': pdfFile.path,
              'fileName': name,
            });
            if (success == true) {
              messenger.showSnackBar(
                SnackBar(
                  content: Text('¡Descargado! Archivo $name guardado en la carpeta Descargas.'),
                  backgroundColor: AppTheme.success,
                  duration: const Duration(seconds: 4),
                ),
              );
              return;
            }
          } catch (e) {
            debugPrint('Error en guardado nativo PDF: $e');
          }
        }
      }

      await Printing.sharePdf(bytes: bytes, filename: name);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Error al generar PDF: $e'), backgroundColor: AppTheme.error),
      );
    }
  }

  double _calculateTotal(List<dynamic> costs) {
    double total = 0.0;
    for (var c in costs) {
      total += double.tryParse(c['cost']?.toString() ?? '') ?? 0.0;
    }
    return total;
  }

  Widget _row(String label, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textSecond),
            ),
          ),
          Expanded(
            child: Text(
              val,
              style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
