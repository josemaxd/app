import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:signature/signature.dart';
import '../models/maintenance_request.dart';
import '../models/maintenance_photo.dart';
import '../models/maintenance_report.dart';
import '../services/supabase_service.dart';
import '../utils/app_theme.dart';
import '../utils/pdf_generator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'dart:io' show File, Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:math' as math;
import '../widgets/custom_widgets.dart';

class MaintenanceReportScreen extends StatefulWidget {
  final MaintenanceRequest request;
  final bool isFromCreationFlow;

  const MaintenanceReportScreen({super.key, required this.request, this.isFromCreationFlow = false});

  @override
  State<MaintenanceReportScreen> createState() => _MaintenanceReportScreenState();
}

class _MaintenanceReportScreenState extends State<MaintenanceReportScreen> {
  final SignatureController _techSignatureController = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.black,
    exportPenColor: Colors.black,
    exportBackgroundColor: Colors.white,
  );

  final SignatureController _clientSignatureController = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.black,
    exportPenColor: Colors.black,
    exportBackgroundColor: Colors.white,
  );

  Uint8List? _techSignatureImage;
  Uint8List? _clientSignatureImage;
  bool _isGenerating = false;

  // Controladores para los campos editables del informe
  late TextEditingController _clienteController;
  late TextEditingController _direccionController;
  late TextEditingController _ciudadController;
  late TextEditingController _importeServicioController;
  late TextEditingController _fechaController;
  late TextEditingController _horaInicioController;
  late TextEditingController _horaTerminoController;
  
  late TextEditingController _codigoAscensorController;
  late TextEditingController _numParadasController;
  late TextEditingController _marcaModeloController;
  
  late TextEditingController _techNombreController;
  late TextEditingController _techDniController;
  late TextEditingController _clientNombreController;
  late TextEditingController _clientDniController;
  late TextEditingController _clientTelefonoController;
  
  late TextEditingController _observacionesController;
  late TextEditingController _recomendacionesController;
  late TextEditingController _sugerenciasController;
  // Estado del checklist (28 actividades)
  late List<Map<String, dynamic>> _checklistItems;

  // Tipo de servicio seleccionado
  late String _tipoServicio; // 'preventivo', 'correctivo', 'emergencia'

  // Para agregar fotos directamente en esta pantalla
  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadingPhoto = false;

  bool _isGeneralReport = false;
  Color get _currentBrandColor => _isGeneralReport ? const Color(0xFF1B6F82) : const Color(0xFFA6CE39);
  bool _hideCosts = true;
  List<MaintenancePhoto>? _orderedPhotos;
  final List<Map<String, dynamic>> _costItems = [];
  final List<dynamic> _invoicePhotos = [];

  bool _isSendingWhatsApp = false;
  bool _isLoadingReport = false;
  bool _isLoadingPhotos = false;
  bool _isReportSaved = false;
  bool _isFinalizing = false;
  String? _existingPdfUrl;
  int? _reportNumber;

  @override
  void initState() {
    super.initState();
    
    // Inicializar controladores con valores por defecto del request
    _clienteController = TextEditingController(text: ''); 
    final String initialLocation = widget.request.location;
    _direccionController = TextEditingController(text: initialLocation);
    String initialCity = 'Tacna';
    if (initialLocation.contains(',')) {
      initialCity = initialLocation.split(',').last.trim();
    }
    _ciudadController = TextEditingController(text: initialCity);
    _importeServicioController = TextEditingController();
    _fechaController = TextEditingController(text: DateFormat('dd/MM/yyyy').format(widget.request.createdAt));
    _horaInicioController = TextEditingController(text: DateFormat('hh:mm a').format(widget.request.createdAt).toLowerCase());
    _horaTerminoController = TextEditingController(text: DateFormat('hh:mm a').format(DateTime.now()).toLowerCase());
    
    _codigoAscensorController = TextEditingController();
    _numParadasController = TextEditingController();
    _marcaModeloController = TextEditingController();
    
    _techNombreController = TextEditingController(text: widget.request.techName);
    _techDniController = TextEditingController();
    _clientNombreController = TextEditingController();
    _clientDniController = TextEditingController();
    _clientTelefonoController = TextEditingController();
    
    _observacionesController = TextEditingController(text: '');
    _recomendacionesController = TextEditingController(text: '');
    _sugerenciasController = TextEditingController(text: '');
    
    _tipoServicio = widget.request.type.name; // 'preventivo' o 'correctivo'
    // Inicializar checklist de 30 actividades
    _checklistItems = [
      // A. DUCTO
      {'id': 1, 'section': 'A. DUCTO', 'desc': 'LIMPIEZA Y LUBRICACIÓN DE RIELES', 'checked': false},
      {'id': 2, 'section': 'A. DUCTO', 'desc': 'VERIFICACIÓN Y AJUSTE DE GUIADORES DE CABINA Y CONTRAPESO', 'checked': false},
      {'id': 3, 'section': 'A. DUCTO', 'desc': 'REVISIÓN Y AJUSTE DEL SISTEMA DE SEGURIDAD (CONTACTOS, MICROSWITCH, FINALES DE CARRERA, INDUCTORES)', 'checked': false},
      {'id': 4, 'section': 'A. DUCTO', 'desc': 'REVISIÓN DE POLEA TENSORA Y CABLES DEL LIMITADOR DE VELOCIDAD', 'checked': false},
      {'id': 5, 'section': 'A. DUCTO', 'desc': 'LIMPIEZA DE PIT', 'checked': false},
      {'id': 6, 'section': 'A. DUCTO', 'desc': 'LIMPIEZA DE TECHO DE CABINA', 'checked': false},
      
      // B. CABINA
      {'id': 7, 'section': 'B. CABINA', 'desc': 'VERIFICACIÓN DE BOTONERA Y FUNCIONAMIENTO DE PULSADORES E INTERRUPTORES', 'checked': false},
      {'id': 8, 'section': 'B. CABINA', 'desc': 'REVISIÓN Y AJUSTES DE PATINES DE PUERTA', 'checked': false},
      {'id': 9, 'section': 'B. CABINA', 'desc': 'REVISIÓN Y LIMPIEZA DE CONTACTOS ELÉCTRICOS DEL OPERADOR DE PUERTA', 'checked': false},
      {'id': 10, 'section': 'B. CABINA', 'desc': 'PRUEBAS DEL SISTEMA DE APERTURA Y CIERRE DE PUERTAS', 'checked': false},
      {'id': 11, 'section': 'B. CABINA', 'desc': 'VERIFICACIÓN DE NIVELACIÓN DE CABINA EN CADA PISO', 'checked': false},
      {'id': 12, 'section': 'B. CABINA', 'desc': 'REVISIÓN Y AJUSTE DE PASAMANOS', 'checked': false},
      {'id': 13, 'section': 'B. CABINA', 'desc': 'VERIFICACIÓN DEL SISTEMA DE ILUMINACIÓN Y VENTILACIÓN', 'checked': false},
      {'id': 14, 'section': 'B. CABINA', 'desc': 'AJUSTE DE PERNERÍA', 'checked': false},
      {'id': 15, 'section': 'B. CABINA', 'desc': 'LIMPIEZA DE FALSO TECHO', 'checked': false},
      {'id': 16, 'section': 'B. CABINA', 'desc': 'LIMPIEZA DE PISADERAS', 'checked': false},

      // C. EXTERIORES
      {'id': 17, 'section': 'C. EXTERIORES', 'desc': 'REVISIÓN DE BOTONERAS Y FUNCIONAMIENTO DE PULSADORES DE LLAMADA', 'checked': false},
      {'id': 18, 'section': 'C. EXTERIORES', 'desc': 'VERIFICACIÓN DE DISPLAY INDICADOR DE PISO', 'checked': false},
      {'id': 19, 'section': 'C. EXTERIORES', 'desc': 'REVISIÓN Y LIMPIEZA DE CONTACTOS DE PUERTAS DE HALL', 'checked': false},
      {'id': 20, 'section': 'C. EXTERIORES', 'desc': 'REVISIÓN DE PATINES DE LAS PUERTAS DEL HALL', 'checked': false},

      // D. CUARTO DE MÁQUINAS
      {'id': 21, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'VERIFICACIÓN DE COMPONENTES ELECTRÓNICOS (TARJETA, VARIADOR, CONTACTORES, RELÉ DE FASE, GUARDAMOTOR, ITM, ETC.)', 'checked': false},
      {'id': 22, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'VERIFICACIÓN DEL NIVEL DE ACEITE DE LA MÁQUINA', 'checked': false},
      {'id': 23, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'REVISIÓN DEL MOTOR DE TRACCIÓN', 'checked': false},
      {'id': 24, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'REVISIÓN Y AJUSTE DEL FRENO (ZAPATAS)', 'checked': false},
      {'id': 25, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'REVISIÓN DE RANURAS DE POLEA DE TRACCIÓN', 'checked': false},
      {'id': 26, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'VERIFICACIÓN DEL ESTADO DE CABLES DE TRACCIÓN Y LIMITADOR DE VELOCIDAD', 'checked': false},
      {'id': 27, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'PRUEBA DEL SISTEMA DE PARACAÍDAS Y REGULADOR DE VELOCIDAD', 'checked': false},
      {'id': 28, 'section': 'D. CUARTO DE MÁQUINAS', 'desc': 'LIMPIEZA DE CUARTO DE MÁQUINAS', 'checked': false},
    ];
    _reportNumber = widget.request.reportNumber;
    _loadReportIfExists();
    _loadPhotos();
  }

  void _addCostItem({String? desc, String? cost}) {
    final descCtrl = TextEditingController(text: desc);
    String costVal = '';
    if (cost != null && cost.isNotEmpty) {
      final parsed = double.tryParse(cost);
      if (parsed != null) {
        costVal = parsed.toStringAsFixed(2);
      } else {
        costVal = cost;
      }
    }
    final costCtrl = TextEditingController(text: costVal);
    final focusNode = FocusNode();
    
    focusNode.addListener(() {
      if (!focusNode.hasFocus) {
        final text = costCtrl.text.trim();
        if (text.isNotEmpty) {
          final val = double.tryParse(text);
          if (val != null) {
            costCtrl.text = val.toStringAsFixed(2);
            setState(() {});
          }
        }
      }
    });

    _costItems.add({
      'desc': descCtrl,
      'cost': costCtrl,
      'focus': focusNode,
    });
  }

  @override
  void dispose() {
    _clienteController.dispose();
    _direccionController.dispose();
    _ciudadController.dispose();
    _importeServicioController.dispose();
    _fechaController.dispose();
    _horaInicioController.dispose();
    _horaTerminoController.dispose();
    
    _codigoAscensorController.dispose();
    _numParadasController.dispose();
    _marcaModeloController.dispose();
    
    _techNombreController.dispose();
    _techDniController.dispose();
    _clientNombreController.dispose();
    _clientDniController.dispose();
    _clientTelefonoController.dispose();
    
    _observacionesController.dispose();
    _recomendacionesController.dispose();
    _sugerenciasController.dispose();
    
    _techSignatureController.dispose();
    _clientSignatureController.dispose();
    for (var item in _costItems) {
      (item['desc'] as TextEditingController).dispose();
      (item['cost'] as TextEditingController).dispose();
      (item['focus'] as FocusNode?)?.dispose();
    }
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context, TextEditingController controller) async {
    DateTime initialDate = DateTime.now();
    final text = controller.text.trim();
    if (text.isNotEmpty) {
      try {
        initialDate = DateFormat('dd/MM/yyyy').parse(text);
      } catch (_) {}
    }

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: _currentBrandColor,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      controller.text = DateFormat('dd/MM/yyyy').format(picked);
    }
  }

  Future<void> _selectTime(BuildContext context, TextEditingController controller) async {
    TimeOfDay initialTime = TimeOfDay.now();
    final text = controller.text.trim();
    if (text.isNotEmpty) {
      try {
        final parts = text.split(' ');
        final timeParts = parts[0].split(':');
        int hour = int.parse(timeParts[0]);
        int minute = int.parse(timeParts[1]);
        if (parts.length > 1) {
          final marker = parts[1].toLowerCase();
          if (marker.contains('pm') && hour < 12) {
            hour += 12;
          } else if (marker.contains('am') && hour == 12) {
            hour = 0;
          }
        }
        initialTime = TimeOfDay(hour: hour, minute: minute);
      } catch (_) {}
    }

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: _currentBrandColor,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      final now = DateTime.now();
      final dt = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
      controller.text = DateFormat('hh:mm a').format(dt).toLowerCase();
    }
  }

  Future<void> _showSignatureDialog({required bool isTech}) async {
    final controller = isTech ? _techSignatureController : _clientSignatureController;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          padding: const EdgeInsets.all(20),
          width: MediaQuery.of(context).size.width * 0.9,
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isTech ? 'Firma del Técnico' : 'Firma de Conformidad (Cliente)', 
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _currentBrandColor),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                height: 220,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade300, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Signature(
                  controller: controller,
                  width: double.infinity,
                  height: 220,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.gesture_rounded, size: 16, color: Colors.grey),
                  SizedBox(width: 6),
                  Text(
                    'Firme con el dedo dentro del recuadro', 
                    style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w500)
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        controller.clear();
                        setState(() {
                          if (isTech) {
                            _techSignatureImage = null;
                          } else {
                            _clientSignatureImage = null;
                          }
                        });
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.grey),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Limpiar', style: TextStyle(color: Colors.black87)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final export = await controller.toPngBytes();
                        if (export != null && export.isNotEmpty) {
                          if (context.mounted) {
                            setState(() {
                              if (isTech) {
                                _techSignatureImage = export;
                              } else {
                                _clientSignatureImage = export;
                              }
                            });
                          }
                        }
                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _currentBrandColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadReportIfExists() async {
    setState(() => _isLoadingReport = true);
    try {
      final report = await SupabaseService.getReportByMaintenanceId(widget.request.id);
      if (report != null) {
        setState(() {
          _isReportSaved = true;
          _existingPdfUrl = report.pdfUrl;
          _reportNumber = report.reportNumber;
          if (report.cliente != null) _clienteController.text = report.cliente!;
          if (report.direccion != null) _direccionController.text = report.direccion!;
          if (report.ciudad != null) {
            _ciudadController.text = report.ciudad!;
          } else {
            final String address = report.direccion ?? '';
            if (address.contains(',')) {
              _ciudadController.text = address.split(',').last.trim();
            } else {
              _ciudadController.text = 'Tacna';
            }
          }
          if (report.importeServicio != null) _importeServicioController.text = report.importeServicio!;
          if (report.fecha != null) _fechaController.text = report.fecha!;
          if (report.horaInicio != null) {
            String raw = report.horaInicio!;
            try {
              if (!raw.toLowerCase().contains('am') && !raw.toLowerCase().contains('pm')) {
                final dt = DateFormat('HH:mm').parse(raw);
                _horaInicioController.text = DateFormat('hh:mm a').format(dt).toLowerCase();
              } else {
                _horaInicioController.text = raw.toLowerCase();
              }
            } catch (_) {
              _horaInicioController.text = raw;
            }
          }
          if (report.horaTermino != null) {
            String raw = report.horaTermino!;
            try {
              if (!raw.toLowerCase().contains('am') && !raw.toLowerCase().contains('pm')) {
                final dt = DateFormat('HH:mm').parse(raw);
                _horaTerminoController.text = DateFormat('hh:mm a').format(dt).toLowerCase();
              } else {
                _horaTerminoController.text = raw.toLowerCase();
              }
            } catch (_) {
              _horaTerminoController.text = raw;
            }
          }
          if (report.codigoAscensor != null) _codigoAscensorController.text = report.codigoAscensor!;
          if (report.numParadas != null) _numParadasController.text = report.numParadas!;
          if (report.marcaModelo != null) _marcaModeloController.text = report.marcaModelo!;
          if (report.observaciones != null) {
            final meta = PdfReportMetadata.fromObservaciones(report.observaciones, defaultTechName: widget.request.techName);
            _observacionesController.text = meta.cleanObservaciones;
            _recomendacionesController.text = meta.cleanRecomendaciones;
            _sugerenciasController.text = meta.cleanSugerencias;
            _techNombreController.text = meta.techName;
            _techDniController.text = meta.techDni;
            _clientNombreController.text = meta.clientName;
            _clientDniController.text = meta.clientDni;
            _clientTelefonoController.text = meta.clientPhone;
          }
          
          if (report.checklist != null) {
            _checklistItems = report.checklist!;
          }

          // Cargar costos
          if (report.costs != null) {
            _costItems.clear();
            for (var cost in report.costs!) {
              _addCostItem(
                desc: cost['desc']?.toString(),
                cost: cost['cost']?.toString(),
              );
            }
          }

          // Cargar fotos de facturas (strings/urls de red)
          if (report.invoicePhotos != null) {
            _invoicePhotos.clear();
            _invoicePhotos.addAll(report.invoicePhotos!);
          }
        });

        // Cargar firmas
        if (report.techSignatureUrl != null) {
          try {
            final res = await http.get(Uri.parse(report.techSignatureUrl!));
            if (res.statusCode == 200) {
              setState(() {
                _techSignatureImage = res.bodyBytes;
              });
            }
          } catch (e) {
            debugPrint('Error cargando firma del técnico: $e');
          }
        }
        if (report.clientSignatureUrl != null) {
          try {
            final res = await http.get(Uri.parse(report.clientSignatureUrl!));
            if (res.statusCode == 200) {
              setState(() {
                _clientSignatureImage = res.bodyBytes;
              });
            }
          } catch (e) {
            debugPrint('Error cargando firma del cliente: $e');
          }
        }
      }
    } catch (e) {
      debugPrint('Error al cargar el reporte: $e');
    } finally {
      setState(() => _isLoadingReport = false);
    }
  }

  Future<void> _loadPhotos() async {
    setState(() => _isLoadingPhotos = true);
    try {
      final list = await SupabaseService.getPhotosForMaintenanceFuture(widget.request.id);
      setState(() {
        _orderedPhotos = List.from(list);
      });
    } catch (e) {
      debugPrint('Error cargando fotos: $e');
    } finally {
      setState(() => _isLoadingPhotos = false);
    }
  }

  Future<void> _saveReportInternal({String? pdfUrl}) async {
    String? techSigUrl;
    String? clientSigUrl;

    // Subir firmas si existen
    if (_techSignatureImage != null) {
      final path = 'informes/${widget.request.id}/firma_tecnico.png';
      techSigUrl = await SupabaseService.uploadBytes(_techSignatureImage!, path, 'image/png');
    }
    if (_clientSignatureImage != null) {
      final path = 'informes/${widget.request.id}/firma_cliente.png';
      clientSigUrl = await SupabaseService.uploadBytes(_clientSignatureImage!, path, 'image/png');
    }

    // Subir fotos de facturas locales
    final List<String> invoiceUrls = [];
    for (var photo in _invoicePhotos) {
      if (photo is File) {
        final xfile = XFile(photo.path);
        final url = await SupabaseService.uploadPhoto(xfile);
        invoiceUrls.add(url);
      } else if (photo is String) {
        invoiceUrls.add(photo);
      }
    }

    // Costos
    final List<Map<String, dynamic>> costsData = _costItems.map((item) {
      return {
        'desc': (item['desc'] as TextEditingController).text,
        'cost': (item['cost'] as TextEditingController).text,
      };
    }).toList();

    if (pdfUrl != null) {
      _existingPdfUrl = pdfUrl;
    }

    final report = MaintenanceReport(
      maintenanceId: widget.request.id,
      cliente: _clienteController.text,
      direccion: _direccionController.text,
      ciudad: _ciudadController.text,
      importeServicio: _importeServicioController.text,
      fecha: _fechaController.text,
      horaInicio: _horaInicioController.text,
      horaTermino: _horaTerminoController.text,
      codigoAscensor: _codigoAscensorController.text,
      numParadas: _numParadasController.text,
      marcaModelo: _marcaModeloController.text,
      checklist: _checklistItems,
      observaciones: [
        _observacionesController.text.trim(),
        if (_recomendacionesController.text.trim().isNotEmpty)
          '===RECOMENDACIONES===\n${_recomendacionesController.text.trim()}',
        if (_sugerenciasController.text.trim().isNotEmpty)
          '===SUGERENCIAS===\n${_sugerenciasController.text.trim()}',
        '===TECH_NAME===\n${_techNombreController.text.trim()}',
        '===TECH_DNI===\n${_techDniController.text.trim()}',
        '===CLIENT_NAME===\n${_clientNombreController.text.trim()}',
        '===CLIENT_DNI===\n${_clientDniController.text.trim()}',
        '===CLIENT_PHONE===\n${_clientTelefonoController.text.trim()}',
      ].join('\n\n'),
      clientSignatureUrl: clientSigUrl,
      techSignatureUrl: techSigUrl,
      costs: costsData,
      invoicePhotos: invoiceUrls,
      pdfUrl: _existingPdfUrl,
      reportNumber: _reportNumber,
    );

    final savedNumber = await SupabaseService.saveMaintenanceReport(report);

    setState(() {
      _reportNumber = savedNumber;
      _isReportSaved = true;
      _invoicePhotos.clear();
      _invoicePhotos.addAll(invoiceUrls);
    });
  }


  String? _validateReportFields() {
    if (!_isGeneralReport) {
      if (_codigoAscensorController.text.trim().isEmpty) {
        return 'Por favor, ingrese el Código de Ascensor.';
      }
    }
    if (_clientNombreController.text.trim().isEmpty) {
      return 'Por favor, ingrese el Nombre del Cliente.';
    }
    if (_clientDniController.text.trim().isEmpty) {
      return 'Por favor, ingrese el DNI del Cliente.';
    }
    if (_clientDniController.text.trim().length != 8) {
      return 'El DNI del Cliente debe tener exactamente 8 dígitos.';
    }
    if (_techNombreController.text.trim().isEmpty) {
      return 'Por favor, ingrese el Nombre del Técnico.';
    }
    if (_techDniController.text.trim().isEmpty) {
      return 'Por favor, ingrese el DNI del Técnico.';
    }
    if (_techDniController.text.trim().length != 8) {
      return 'El DNI del Técnico debe tener exactamente 8 dígitos.';
    }
    
    if (!_isGeneralReport) {
      // Validar checklist completo
      final uncheckedItems = _checklistItems.where((item) => item['checked'] == false).toList();
      if (uncheckedItems.isNotEmpty) {
        return 'Debe completar y marcar todas las actividades del Checklist de Mantenimiento (${_checklistItems.length - uncheckedItems.length}/${_checklistItems.length} completados).';
      }
    }

    if (_techSignatureImage == null) {
      return 'Falta la firma del Técnico Responsable.';
    }
    if (_clientSignatureImage == null) {
      return 'Falta la firma de conformidad del Cliente.';
    }

    return null;
  }

  Future<void> _generatePDF(List<MaintenancePhoto> photos) async {
    final validationError = _validateReportFields();
    if (validationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationError),
          backgroundColor: AppTheme.error,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    setState(() => _isGenerating = true);
    try {
      try {
        await _saveReportInternal();
      } catch (e) {
        debugPrint('Error al auto-guardar informe: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al guardar el informe: $e'),
              backgroundColor: AppTheme.error,
              duration: const Duration(seconds: 4),
            ),
          );
        }
        return; // Detener generación si falla el guardado
      }
      final pdfPhotos = _orderedPhotos ?? photos;
      final pdf = await _buildPdfDocument(pdfPhotos);
      await Printing.layoutPdf(onLayout: (format) async => pdf.save());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al generar PDF: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<void> _finalizeReport(List<MaintenancePhoto> photos) async {
    final validationError = _validateReportFields();
    if (validationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationError),
          backgroundColor: AppTheme.error,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    setState(() => _isFinalizing = true);
    try {
      // 1. Guardar informe internamente (subir firmas, facturas, guardar campos)
      await _saveReportInternal();

      // 2. Generar PDF
      final pdfPhotos = _orderedPhotos ?? photos;
      final pdf = await _buildPdfDocument(pdfPhotos);
      final pdfBytes = await pdf.save();

      // 3. Subir PDF a Supabase Storage
      final path = 'informes/${widget.request.id}/informe.pdf';
      final pdfUrl = await SupabaseService.uploadBytes(pdfBytes, path, 'application/pdf');

      // 4. Guardar informe con pdfUrl
      await _saveReportInternal(pdfUrl: pdfUrl);

      // 5. Finalizar la solicitud de mantenimiento
      await SupabaseService.updateStatus(widget.request.id, MaintenanceStatus.finalizado);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Informe finalizado y guardado con éxito.'), backgroundColor: AppTheme.success),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al finalizar el informe: $e'), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isFinalizing = false);
      }
    }
  }


  pw.Widget _buildContactRow(String text) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 4,
          height: 4,
          decoration: const pw.BoxDecoration(
            color: PdfColors.teal,
            shape: pw.BoxShape.circle,
          ),
        ),
        pw.SizedBox(width: 5),
        pw.Text(
          text,
          style: const pw.TextStyle(
            fontSize: 7.5,
            color: PdfColors.grey700,
          ),
        ),
      ],
    );
  }

  pw.Widget _buildPdfBackground(pw.Context context, PdfColor accentColor) {
    return pw.Stack(
      children: [
        // Header content
        pw.Positioned(
          top: 25,
          left: 24,
          right: 24,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'Electromec',
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  color: accentColor,
                ),
              ),
              pw.Text(
                'Soluciones Eléctricas',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: PdfColors.grey700,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'RUC N° 20608141678',
                style: pw.TextStyle(
                  fontSize: 7.5,
                  color: accentColor,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Container(
                height: 1.2,
                color: accentColor,
              ),
            ],
          ),
        ),
        // Watermark in the middle
        pw.Positioned.fill(
          child: pw.Center(
            child: pw.Opacity(
              opacity: 0.05,
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    'Electromec',
                    style: pw.TextStyle(
                      fontSize: 60,
                      fontWeight: pw.FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                  pw.Text(
                    'Soluciones Eléctricas',
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontStyle: pw.FontStyle.italic,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Gear on bottom left
        pw.Positioned(
          bottom: -5,
          left: -10,
          child: pw.Container(
            width: 80,
            height: 80,
            child: pw.Opacity(
              opacity: 0.08,
              child: pw.CustomPaint(
                painter: (canvas, size) {
                  final centerX = size.x / 2;
                  final centerY = size.y / 2;
                  canvas.setStrokeColor(accentColor);
                  canvas.setLineWidth(1.5);
                  // Draw outer circle
                  canvas.drawEllipse(centerX, centerY, 24, 24);
                  canvas.strokePath();
                  // Draw inner circle
                  canvas.drawEllipse(centerX, centerY, 12, 12);
                  canvas.strokePath();
                  // Draw spokes
                  for (var i = 0; i < 8; i++) {
                    final angle = i * math.pi / 4;
                    final cos = math.cos(angle);
                    final sin = math.sin(angle);
                    canvas.moveTo(centerX + 24 * cos, centerY + 24 * sin);
                    canvas.lineTo(centerX + 32 * cos, centerY + 32 * sin);
                    canvas.strokePath();
                  }
                },
              ),
            ),
          ),
        ),
        // Footer text
        pw.Positioned(
          bottom: 20,
          right: 24,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _buildContactRow('grupoelectromecperu@gmail.com'),
              pw.SizedBox(height: 2),
              _buildContactRow('996 338 880'),
              pw.SizedBox(height: 2),
              _buildContactRow('Av. Internacional 264, Alto de la Alianza, Tacna - Perú'),
            ],
          ),
        ),
        // Footer Teal Bar
        pw.Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: pw.Container(
            height: 12,
            color: accentColor,
          ),
        ),
      ],
    );
  }

  Future<pw.Document> _buildPdfDocument(List<MaintenancePhoto> photos) async {
    final reportData = MaintenanceReport(
      maintenanceId: widget.request.id,
      cliente: _clienteController.text,
      direccion: _direccionController.text,
      ciudad: _ciudadController.text,
      importeServicio: _importeServicioController.text,
      fecha: _fechaController.text,
      horaInicio: _horaInicioController.text,
      horaTermino: _horaTerminoController.text,
      codigoAscensor: _codigoAscensorController.text,
      numParadas: _numParadasController.text,
      marcaModelo: _marcaModeloController.text,
      checklist: _checklistItems,
      observaciones: [
        _observacionesController.text.trim(),
        if (_recomendacionesController.text.trim().isNotEmpty)
          '===RECOMENDACIONES===\n${_recomendacionesController.text.trim()}',
        if (_sugerenciasController.text.trim().isNotEmpty)
          '===SUGERENCIAS===\n${_sugerenciasController.text.trim()}',
        '===TECH_NAME===\n${_techNombreController.text.trim()}',
        '===TECH_DNI===\n${_techDniController.text.trim()}',
        '===CLIENT_NAME===\n${_clientNombreController.text.trim()}',
        '===CLIENT_DNI===\n${_clientDniController.text.trim()}',
        '===CLIENT_PHONE===\n${_clientTelefonoController.text.trim()}',
      ].join('\n\n'),
      costs: _costItems.map((item) => {
        'desc': (item['desc'] as TextEditingController).text,
        'cost': (item['cost'] as TextEditingController).text,
      }).toList(),
      invoicePhotos: _invoicePhotos.whereType<String>().toList(),
      reportNumber: _reportNumber,
    );

    return PdfGenerator.buildReportPdf(
      report: reportData,
      isGeneralReport: _isGeneralReport,
      hideCosts: _hideCosts,
      photos: photos,
      localTechSignature: _techSignatureImage,
      localClientSignature: _clientSignatureImage,
      coverPhotoUrl: widget.request.photoUrl,
      techName: _techNombreController.text.trim(),
      techDni: _techDniController.text.trim(),
      clientName: _clientNombreController.text.trim(),
      clientDni: _clientDniController.text.trim(),
      clientPhone: _clientTelefonoController.text.trim(),
      requestTitle: widget.request.title,
      reportNumber: _reportNumber,
    );
  }

  // ignore: unused_element
  Future<pw.Document> _buildPdfDocumentOld(List<MaintenancePhoto> photos) async {
    final pdf = pw.Document();

    // Cargar plantilla PDF como fondo si existe
    pw.MemoryImage? templateBackground;
    if (!_isGeneralReport) {
      try {
        final templateData = await rootBundle.load('assets/plantilla.pdf');
        final templateBytes = templateData.buffer.asUint8List();
        await for (final page in Printing.raster(templateBytes, pages: [0], dpi: 150)) {
          final pngBytes = await page.toPng();
          templateBackground = pw.MemoryImage(pngBytes);
          break;
        }
      } catch (e) {
        debugPrint('Error cargando plantilla.pdf de assets: $e');
      }
    }

    // Cargar imágenes de la red para el PDF
    final List<Map<String, dynamic>> loadedPhotos = [];
    for (var p in photos) {
      if (p.photoUrl != null) {
        try {
          final response = await http.get(Uri.parse(p.photoUrl!));
          if (response.statusCode == 200) {
            final image = pw.MemoryImage(response.bodyBytes);
            loadedPhotos.add({
              'image': image,
              'note': p.note ?? 'Sin descripción',
            });
          }
        } catch (e) {
          debugPrint('Error cargando imagen para PDF: $e');
        }
      }
    }

    pw.MemoryImage? techSignatureImage;
    if (_techSignatureImage != null) {
      techSignatureImage = pw.MemoryImage(_techSignatureImage!);
    }

    pw.MemoryImage? clientSignatureImage;
    if (_clientSignatureImage != null) {
      clientSignatureImage = pw.MemoryImage(_clientSignatureImage!);
    }

    const cellPadding = pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5);
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.black);
    const normalStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.black);
    final accentColor = _isGeneralReport ? PdfColor.fromHex('#1B6F82') : PdfColor.fromHex('#A6CE39');

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: _isGeneralReport 
          ? const pw.EdgeInsets.only(top: 80, bottom: 50, left: 24, right: 24)
          : const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      buildBackground: (context) {
        if (!_isGeneralReport && templateBackground != null) {
          return pw.FullPage(
            ignoreMargins: true,
            child: pw.Image(templateBackground, fit: pw.BoxFit.fill),
          );
        }
        if (!_isGeneralReport) return pw.SizedBox();
        return _buildPdfBackground(context, accentColor);
      },
    );

    // Página 1: Informe Principal
    pdf.addPage(
      pw.Page(
        pageTheme: pageTheme,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // LOGO & TITULO HEADER
            _isGeneralReport
                ? pw.Container(
                    width: double.infinity,
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.black, width: 0.8),
                    ),
                    child: pw.Text(
                      _hideCosts ? 'INFORME TÉCNICO' : 'INFORME TÉCNICO\n(CON ANEXO DE COSTOS)',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                    ),
                  )
                : pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.black, width: 0.8),
                    columnWidths: {
                      0: const pw.FractionColumnWidth(0.35),
                      1: const pw.FractionColumnWidth(0.65),
                    },
                    children: [
                      pw.TableRow(
                        children: [
                          pw.Container(
                            alignment: pw.Alignment.center,
                            padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                            child: pw.Column(
                              children: [
                                pw.Text('Electromec', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: accentColor)),
                                pw.Text('Soluciones Eléctricas', style: pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700, fontStyle: pw.FontStyle.italic)),
                              ],
                            ),
                          ),
                          pw.Container(
                            alignment: pw.Alignment.center,
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text(
                              'INFORME TITANLIFT\nMANTENIMIENTO DE ASCENSORES',
                              textAlign: pw.TextAlign.center,
                              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
            pw.SizedBox(height: 10),

            // I. DATOS GENERALES
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text('I. DATOS GENERALES', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
            ),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
              columnWidths: {
                0: const pw.FractionColumnWidth(0.12),
                1: const pw.FractionColumnWidth(0.38),
                2: const pw.FractionColumnWidth(0.18),
                3: const pw.FractionColumnWidth(0.12),
                4: const pw.FractionColumnWidth(0.10),
                5: const pw.FractionColumnWidth(0.10),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(padding: cellPadding, child: pw.Text('CLIENTE:', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text(_clienteController.text, style: normalStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text('HORA DE INICIO:', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text(_horaInicioController.text, style: normalStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text('FECHA:', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text(_fechaController.text, style: normalStyle)),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Container(padding: cellPadding, child: pw.Text('DIRECCIÓN:', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text(_direccionController.text, style: normalStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text('HORA DE TÉRMINO:', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text(_horaTerminoController.text, style: normalStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text('', style: boldStyle)),
                    pw.Container(padding: cellPadding, child: pw.Text('', style: normalStyle)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),

            if (!_isGeneralReport) ...[
              // II. DATOS DEL SERVICIO
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                ),
                child: pw.Text('II. DATOS DEL SERVICIO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
              ),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                columnWidths: {
                  0: const pw.FractionColumnWidth(0.40),
                  1: const pw.FractionColumnWidth(0.20),
                  2: const pw.FractionColumnWidth(0.15),
                  3: const pw.FractionColumnWidth(0.25),
                },
                children: [
                  pw.TableRow(
                    children: [
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                        child: pw.Text('TIPO DE SERVICIO', style: boldStyle),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                        child: pw.Text('CÓDIGO DE ASCENSOR', style: boldStyle),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                        child: pw.Text('N° DE PARADAS', style: boldStyle),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                        child: pw.Text('MARCA/MODELO', style: boldStyle),
                      ),
                    ],
                  ),
                  pw.TableRow(
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 2),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                          children: [
                            pw.Row(
                              children: [
                                pw.Text('PREVENTIVO', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                                pw.SizedBox(width: 2),
                                pw.Container(
                                  width: 8.5, height: 8.5,
                                  decoration: pw.BoxDecoration(
                                    border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                  ),
                                  child: _tipoServicio == 'preventivo'
                                      ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)))
                                      : pw.SizedBox(),
                                ),
                              ],
                            ),
                            pw.Row(
                              children: [
                                pw.Text('CORRECTIVO', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                                pw.SizedBox(width: 2),
                                pw.Container(
                                  width: 8.5, height: 8.5,
                                  decoration: pw.BoxDecoration(
                                    border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                  ),
                                  child: _tipoServicio == 'correctivo'
                                      ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)))
                                      : pw.SizedBox(),
                                ),
                              ],
                            ),
                            pw.Row(
                              children: [
                                pw.Text('EMERGENCIA', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                                pw.SizedBox(width: 2),
                                pw.Container(
                                  width: 8.5, height: 8.5,
                                  decoration: pw.BoxDecoration(
                                    border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                  ),
                                  child: _tipoServicio == 'emergencia'
                                      ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)))
                                      : pw.SizedBox(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        child: pw.Text(_codigoAscensorController.text, style: normalStyle),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        child: pw.Text(_numParadasController.text, style: normalStyle),
                      ),
                      pw.Container(
                        alignment: pw.Alignment.center,
                        padding: cellPadding,
                        child: pw.Text(_marcaModeloController.text, style: normalStyle),
                      ),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 10),

              // III. CHECKLIST DE MANTENIMIENTO
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                ),
                child: pw.Text('III. CHECKLIST DE MANTENIMIENTO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
              ),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text('Marcar [x] las actividades realizadas.', style: pw.TextStyle(fontSize: 7.0, fontStyle: pw.FontStyle.italic)),
              ),

              // DOS COLUMNAS DE CHECKLIST PARALELAS
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: _buildPdfChecklistColumn(_checklistItems.sublist(0, 14)),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: _buildPdfChecklistColumn(_checklistItems.sublist(14, 28)),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
            ] else ...[
              // ANEXO DE COSTOS
              if (!_hideCosts) ...[
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.grey300,
                    border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                  ),
                  child: pw.Text('ANEXO DE COSTOS (COMPRAS / INSUMOS)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
                ),
                pw.SizedBox(height: 4),
                _buildPdfCostsTable(),
                pw.SizedBox(height: 10),
              ],
            ],

            // IV. OBSERVACIONES Y TRABAJOS REALIZADOS
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text('IV. OBSERVACIONES Y TRABAJOS REALIZADOS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
            ),
            pw.Container(
              width: double.infinity,
              height: _isGeneralReport ? 60 : 35,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(_observacionesController.text, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 5),

            // V. RECOMENDACIONES
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text('V. RECOMENDACIONES Y SUGERENCIAS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
            ),
            pw.Container(
              width: double.infinity,
              height: _isGeneralReport ? 60 : 35,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(_recomendacionesController.text, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),

            // VI. CONFORMIDAD DEL SERVICIO
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text('VI. CONFORMIDAD DEL SERVICIO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
            ),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(
                'DECLARO QUE EL SERVICIO HA SIDO EJECUTADO CONFORME A LO INDICADO Y QUE SE ME HAN INFORMADO LAS RECOMENDACIONES TÉCNICAS.',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 7.0),
                textAlign: pw.TextAlign.center,
              ),
            ),
            
            // TABLA DE FIRMAS Y DATOS DE CONFORMIDAD
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
              columnWidths: {
                0: const pw.FractionColumnWidth(0.5),
                1: const pw.FractionColumnWidth(0.5),
              },
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: PdfColor.fromHex('#FFF2CC')),
                  children: [
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.all(3),
                      child: pw.Text('CLIENTE', style: boldStyle),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.all(3),
                      child: pw.Text('TÉCNICO RESPONSABLE', style: boldStyle),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    // Cliente fields
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          if (clientSignatureImage != null)
                            pw.Container(
                              height: 50,
                              alignment: pw.Alignment.center,
                              child: pw.Image(clientSignatureImage, fit: pw.BoxFit.contain),
                            )
                          else
                            pw.SizedBox(height: 50),
                          pw.SizedBox(height: 2),
                          pw.Container(
                            width: 150,
                            height: 0.8,
                            color: PdfColors.black,
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text('FIRMA DEL CLIENTE', style: boldStyle),
                          pw.SizedBox(height: 4),
                          pw.Text('NOMBRE: ${_clientNombreController.text.toUpperCase()}', style: normalStyle),
                          pw.Text('DNI: ${_clientDniController.text}', style: normalStyle),
                        ],
                      ),
                    ),
                    // Técnico fields
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          if (techSignatureImage != null)
                            pw.Container(
                              height: 50,
                              alignment: pw.Alignment.center,
                              child: pw.Image(techSignatureImage, fit: pw.BoxFit.contain),
                            )
                          else
                            pw.SizedBox(height: 50),
                          pw.SizedBox(height: 2),
                          pw.Container(
                            width: 150,
                            height: 0.8,
                            color: PdfColors.black,
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text('FIRMA DEL TÉCNICO RESPONSABLE', style: boldStyle),
                          pw.SizedBox(height: 4),
                          pw.Text('NOMBRE: ${_techNombreController.text.toUpperCase()}', style: normalStyle),
                          pw.Text('DNI: ${_techDniController.text}', style: normalStyle),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Páginas de fotos de evidencias (4 por página)
    if (loadedPhotos.isNotEmpty) {
      final List<List<Map<String, dynamic>>> chunks = [];
      for (var i = 0; i < loadedPhotos.length; i += 4) {
        chunks.add(loadedPhotos.sublist(i, i + 4 > loadedPhotos.length ? loadedPhotos.length : i + 4));
      }

      for (var chunkIndex = 0; chunkIndex < chunks.length; chunkIndex++) {
        final chunk = chunks[chunkIndex];
        pdf.addPage(
          pw.Page(
            pageTheme: pageTheme,
            build: (context) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Header(
                  level: 0,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Center(
                        child: pw.Text(
                          'PANEL FOTOGRÁFICO',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14, color: accentColor),
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Center(
                        child: pw.Text(
                          'Reporte ID: ${widget.request.id.substring(0, 8).toUpperCase()} - Pág. ${chunkIndex + 2}',
                          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey),
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 16),
                ...chunk.map((item) {
                  final photoImage = item['image'] as pw.MemoryImage;
                  final photoNote = item['note'] as String;
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 14),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: 200,
                          height: 135,
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                          ),
                          child: pw.ClipRRect(
                            horizontalRadius: 6,
                            verticalRadius: 6,
                            child: pw.Image(photoImage, fit: pw.BoxFit.cover),
                          ),
                        ),
                        pw.SizedBox(width: 14),
                        pw.Expanded(
                          child: pw.Container(
                            height: 135,
                            padding: const pw.EdgeInsets.all(8),
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                              color: PdfColor.fromHex('#F9FAFB'),
                            ),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text('NOTA DE CAMPO:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: accentColor)),
                                pw.SizedBox(height: 6),
                                pw.Expanded(
                                  child: pw.Text(
                                    photoNote,
                                    style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.black),
                                    overflow: pw.TextOverflow.clip,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      }
    }

    // Páginas de fotos de facturas/comprobantes (4 por página)
    if (_isGeneralReport && !_hideCosts && _invoicePhotos.isNotEmpty) {
      final List<List<dynamic>> chunks = [];
      for (var i = 0; i < _invoicePhotos.length; i += 4) {
        chunks.add(_invoicePhotos.sublist(i, i + 4 > _invoicePhotos.length ? _invoicePhotos.length : i + 4));
      }

      for (var chunkIndex = 0; chunkIndex < chunks.length; chunkIndex++) {
        final chunk = chunks[chunkIndex];
        final List<pw.MemoryImage> loadedChunkImages = [];
        for (var item in chunk) {
          if (item is File) {
            try {
              loadedChunkImages.add(pw.MemoryImage(item.readAsBytesSync()));
            } catch (e) {
              debugPrint('Error leyendo archivo local de factura: $e');
            }
          } else if (item is String) {
            try {
              final response = await http.get(Uri.parse(item));
              if (response.statusCode == 200) {
                loadedChunkImages.add(pw.MemoryImage(response.bodyBytes));
              }
            } catch (e) {
              debugPrint('Error cargando factura de red para PDF: $e');
            }
          }
        }

        if (loadedChunkImages.isNotEmpty) {
          pdf.addPage(
            pw.Page(
              pageTheme: pageTheme,
              build: (context) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Header(
                    level: 0,
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('ANEXO: FACTURAS / COMPROBANTES', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14, color: PdfColors.blueGrey800)),
                        pw.Text('Pág. ${loadedPhotos.isNotEmpty ? chunkIndex + 2 + ((loadedPhotos.length / 4).ceil()) : chunkIndex + 2}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  ...loadedChunkImages.map((photoImage) {
                    return pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 14),
                      child: pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Container(
                            width: 250,
                            height: 160,
                            decoration: pw.BoxDecoration(
                              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                            ),
                            child: pw.ClipRRect(
                              horizontalRadius: 6,
                              verticalRadius: 6,
                              child: pw.Image(photoImage, fit: pw.BoxFit.cover),
                            ),
                          ),
                          pw.SizedBox(width: 14),
                          pw.Expanded(
                            child: pw.Container(
                              height: 160,
                              padding: const pw.EdgeInsets.all(10),
                              decoration: pw.BoxDecoration(
                                border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                                color: PdfColor.fromHex('#F9FAFB'),
                              ),
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text('COMPROBANTE ADJUNTO:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0, color: PdfColors.blueGrey800)),
                                  pw.SizedBox(height: 8),
                                  pw.Text('Documento digitalizado de factura, boleta o recibo de compra de insumos/repuestos.', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          );
        }
      }
    }

    return pdf;
  }

  pw.Widget _buildPdfCostsTable() {
    const cellPadding = pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5);
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.black);
    const normalStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.black);

    final List<pw.TableRow> costRows = [];
    costRows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [
          pw.Container(
            padding: cellPadding,
            child: pw.Text('DESCRIPCIÓN DEL REPUESTO / INSUMO', style: boldStyle),
          ),
          pw.Container(
            alignment: pw.Alignment.centerRight,
            padding: cellPadding,
            child: pw.Text('COSTO', style: boldStyle),
          ),
        ],
      ),
    );

    double total = 0.0;
    for (var item in _costItems) {
      final descText = (item['desc'] as TextEditingController).text;
      final costText = (item['cost'] as TextEditingController).text;
      final costVal = double.tryParse(costText) ?? 0.0;
      total += costVal;

      costRows.add(
        pw.TableRow(
          children: [
            pw.Container(
              padding: cellPadding,
              child: pw.Text(descText.isNotEmpty ? descText : 'Repuesto / Insumo', style: normalStyle),
            ),
            pw.Container(
              alignment: pw.Alignment.centerRight,
              padding: cellPadding,
              child: pw.Text('S/. ${costVal.toStringAsFixed(2)}', style: normalStyle),
            ),
          ],
        ),
      );
    }

    // Add Total row
    costRows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey100),
        children: [
          pw.Container(
            alignment: pw.Alignment.centerRight,
            padding: cellPadding,
            child: pw.Text('TOTAL:', style: boldStyle),
          ),
          pw.Container(
            alignment: pw.Alignment.centerRight,
            padding: cellPadding,
            child: pw.Text('S/. ${total.toStringAsFixed(2)}', style: boldStyle),
          ),
        ],
      ),
    );
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
      columnWidths: {
        0: const pw.FixedColumnWidth(180),
        1: const pw.FixedColumnWidth(60),
      },
      children: costRows,
    );
  }

  /// Muestra un diálogo para ingresar el número de WhatsApp y enviar el PDF
  void _showWhatsAppDialog(List<MaintenancePhoto> photos) {
    String initialPhone = '51';
    final rawPhone = _clientTelefonoController.text.trim();
    if (rawPhone.isNotEmpty) {
      final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleaned.startsWith('51') && cleaned.length >= 9) {
        initialPhone = cleaned;
      } else if (cleaned.length >= 9) {
        initialPhone = '51$cleaned';
      } else {
        initialPhone = cleaned;
      }
    }
    final phoneController = TextEditingController(text: initialPhone);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.message_rounded, color: Color(0xFF25D366), size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Enviar por WhatsApp',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ingresa el número de teléfono con código de país (sin espacios ni guiones).',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Número de WhatsApp',
                    hintText: 'Ej: 51999888777',
                    prefixIcon: const Icon(Icons.phone, color: Color(0xFF25D366)),
                    prefixText: '+',
                    prefixStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF25D366), width: 2),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa un número de teléfono';
                    }
                    final cleaned = value.replaceAll(RegExp(r'[^0-9]'), '');
                    if (cleaned.length < 8 || cleaned.length > 15) {
                      return 'Número inválido (8-15 dígitos)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FFF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF25D366).withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Color(0xFF25D366)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'No necesita estar en tus contactos. Incluye código de país (ej: 51 para Perú).',
                          style: TextStyle(fontSize: 11, color: Colors.black87),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final cleanNumber = phoneController.text.replaceAll(RegExp(r'[^0-9]'), '');
                  Navigator.pop(ctx);
                  _sendToWhatsApp(photos, cleanNumber);
                }
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Enviar', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Genera el PDF y lo envía directamente a WhatsApp al número indicado
  Future<void> _sendToWhatsApp(List<MaintenancePhoto> photos, String phoneNumber) async {
    final validationError = _validateReportFields();
    if (validationError != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(validationError), backgroundColor: AppTheme.error, duration: const Duration(seconds: 4)),
        );
      }
      return;
    }

    setState(() => _isSendingWhatsApp = true);
    try {
      try {
        await _saveReportInternal();
      } catch (e) {
        debugPrint('Error al auto-guardar informe en WhatsApp: $e');
      }

      final pdfPhotos = _orderedPhotos ?? photos;
      final originalHideCosts = _hideCosts;
      _hideCosts = true; // Forzar sin costos para WhatsApp (clientes)
      
      final pdf = await _buildPdfDocument(pdfPhotos);
      final pdfBytes = await pdf.save();
      
      final tempDir = await getTemporaryDirectory();
      // Como forzamos _hideCosts = true, el pdfFileName y subjectText siempre serán sin costos
      final pdfFileName = _isGeneralReport
          ? 'informe_tecnico_cliente_${widget.request.id.substring(0, 8)}.pdf'
          : 'informe_titanlift_${widget.request.id.substring(0, 8)}.pdf';
      final pdfFile = File('${tempDir.path}/$pdfFileName');
      await pdfFile.writeAsBytes(pdfBytes);

      final subjectText = _isGeneralReport 
          ? 'Informe Técnico (Cliente) - ${_clienteController.text}'
          : 'Informe TitanLift - Ascensor Código ${_codigoAscensorController.text}';
          
      _hideCosts = originalHideCosts; // Restaurar el valor original para la UI

      if (!kIsWeb && Platform.isAndroid) {
        const platform = MethodChannel('com.example.mantrack/whatsapp');
        try {
          // Guardar PDF en descargas públicas para facilitar el envío a contactos no agregados
          try {
            await platform.invokeMethod('saveFileToDownloads', {
              'filePath': pdfFile.path,
              'fileName': pdfFileName,
            });
          } catch (e) {
            debugPrint('Error al guardar copia en descargas: $e');
          }

          await platform.invokeMethod('shareToWhatsApp', {
            'filePath': pdfFile.path,
            'phoneNumber': phoneNumber,
            'text': 'Le envío el informe de servicio técnico.',
          });
        } on PlatformException catch (e) {
          debugPrint('Error en canal nativo de WhatsApp: $e');
          await Share.shareXFiles(
            [XFile(pdfFile.path, mimeType: 'application/pdf')],
            subject: subjectText,
            text: 'Informe de servicio técnico para el número +$phoneNumber',
          );
        }
      } else {
        await Share.shareXFiles(
          [XFile(pdfFile.path, mimeType: 'application/pdf')],
          subject: subjectText,
          text: 'Informe de servicio técnico para el número +$phoneNumber',
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text('¡PDF generado! Selecciona WhatsApp para enviar.')),
              ],
            ),
            backgroundColor: Color(0xFF25D366),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al enviar por WhatsApp: $e'), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSendingWhatsApp = false);
      }
    }
  }

  pw.Widget _buildPdfChecklistColumn(List<Map<String, dynamic>> items) {
    final List<pw.TableRow> rows = [];
    
    int index = 0;
    while (index < items.length) {
      final item = items[index];
      
      // Si llegamos a una nueva sección, agregar el encabezado de sección
      if (item['id'] == 1) {
        rows.add(_buildPdfSectionHeader('A. DUCTO'));
      } else if (item['id'] == 7) {
        rows.add(_buildPdfSectionHeader('B. CABINA'));
      } else if (item['id'] == 18) {
        rows.add(_buildPdfSectionHeader('C. EXTERIORES'));
      } else if (item['id'] == 22) {
        rows.add(_buildPdfSectionHeader('D. CUARTO DE MÁQUINAS'));
      }
      
      rows.add(
        pw.TableRow(
          children: [
            pw.Container(
              width: 12,
              alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 2.0, horizontal: 1.5),
              child: pw.Text('${item['id']}', style: const pw.TextStyle(fontSize: 6.5, color: PdfColors.black)),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 2.0, horizontal: 2),
              child: pw.Text(item['desc'], style: const pw.TextStyle(fontSize: 6.5, color: PdfColors.black)),
            ),
            pw.Container(
              width: 14,
              alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 2.0, horizontal: 1.5),
              child: pw.Container(
                width: 7.5, height: 7.5,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: 0.6),
                ),
                child: item['checked'] == true
                    ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 5.5, fontWeight: pw.FontWeight.bold)))
                    : pw.SizedBox(),
              ),
            ),
          ],
        ),
      );
      
      index++;
    }
    
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
      columnWidths: {
        0: const pw.FixedColumnWidth(12),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(14),
      },
      children: rows,
    );
  }

  pw.TableRow _buildPdfSectionHeader(String title) {
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: PdfColor.fromHex('#FFF2CC')),
      children: [
        pw.Container(height: 8),
        pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(vertical: 1.0),
          child: pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 6.5)),
        ),
        pw.Container(height: 8),
      ],
    );
  }

  Future<void> _showAddPhotoBottomSheet() async {
    XFile? pickedPhoto;
    final noteController = TextEditingController();
    
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pick(ImageSource source) async {
              final picked = await _imagePicker.pickImage(source: source, imageQuality: 70);
              if (picked != null) {
                setModalState(() => pickedPhoto = picked);
              }
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Agregar Foto de Evidencia',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _currentBrandColor),
                  ),
                  const SizedBox(height: 16),
                  if (pickedPhoto == null)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => pick(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt),
                            label: const Text('Cámara'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade100,
                              foregroundColor: Colors.black87,
                              elevation: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => pick(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Galería'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade100,
                              foregroundColor: Colors.black87,
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        Container(
                          height: 150,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: kIsWeb 
                            ? Image.network(pickedPhoto!.path, fit: BoxFit.cover)
                            : Image.file(File(pickedPhoto!.path), fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () => setModalState(() => pickedPhoto = null),
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          label: const Text('Eliminar y cambiar', style: TextStyle(color: Colors.red)),
                        ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      labelText: 'Descripción / Nota de la foto',
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                     width: double.infinity,
                     height: 48,
                     child: ElevatedButton(
                       onPressed: _isUploadingPhoto ? null : () async {
                         if (pickedPhoto == null) {
                           ScaffoldMessenger.of(context).showSnackBar(
                             const SnackBar(content: Text('Por favor, selecciona una foto primero')),
                           );
                           return;
                         }
                         setModalState(() => _isUploadingPhoto = true);
                         try {
                           await SupabaseService.addUpdateToMaintenance(
                             widget.request.id,
                             photos: [pickedPhoto!],
                             note: noteController.text.trim().isNotEmpty ? noteController.text : null,
                           );
                           await _loadPhotos();
                           if (context.mounted) {
                             Navigator.pop(context);
                             ScaffoldMessenger.of(context).showSnackBar(
                               const SnackBar(content: Text('Foto agregada exitosamente')),
                             );
                           }
                         } catch (e) {
                           if (context.mounted) {
                             ScaffoldMessenger.of(context).showSnackBar(
                               SnackBar(content: Text('Error al subir: $e'), backgroundColor: Colors.red),
                             );
                           }
                         } finally {
                           setModalState(() => _isUploadingPhoto = false);
                         }
                       },
                       style: ElevatedButton.styleFrom(
                         backgroundColor: _currentBrandColor,
                         foregroundColor: Colors.white,
                       ),
                       child: _isUploadingPhoto 
                         ? const CircularProgressIndicator(color: Colors.white)
                         : const Text('Guardar Evidencia', style: TextStyle(fontWeight: FontWeight.bold)),
                     ),
                   ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = _orderedPhotos ?? [];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Informe de Servicio', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        bottom: widget.isFromCreationFlow
            ? const PreferredSize(
                preferredSize: Size.fromHeight(60),
                child: StepIndicator(currentStep: 3),
              )
            : null,
      ),
      body: (_isLoadingReport || _isLoadingPhotos)
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: _currentBrandColor),
                    const SizedBox(height: 16),
                    const Text('Cargando informe guardado...', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const Divider(height: 24, thickness: 1.5),

                // Selector de Tipo de Informe
                Container(
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200, width: 1.5),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isGeneralReport = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: !_isGeneralReport ? const Color(0xFFA6CE39) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: !_isGeneralReport
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFFA6CE39).withValues(alpha: 0.3),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'Informe TitanLift',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: !_isGeneralReport ? Colors.white : Colors.grey.shade700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _isGeneralReport = true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: _isGeneralReport ? const Color(0xFF1B6F82) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: _isGeneralReport
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFF1B6F82).withValues(alpha: 0.3),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      )
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                'Informe Técnico',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _isGeneralReport ? Colors.white : Colors.grey.shade700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: SwitchListTile(
                    title: const Text(
                      'Agregar Costo (Anexo de Costos)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Despliega la sección para ingresar costos e insumos en el informe',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    activeThumbColor: _currentBrandColor,
                    value: !_hideCosts,
                    onChanged: (bool value) {
                      setState(() {
                        _hideCosts = !value;
                      });
                    },
                  ),
                ),

                // I. DATOS GENERALES FORM
                _buildFormSectionTitle('I. DATOS GENERALES'),
                _buildTextField(
                  controller: _clienteController, 
                  label: 'Cliente', 
                  icon: Icons.business,
                  onChanged: (val) {
                    _clientNombreController.text = val;
                  },
                ),
                _buildTextField(controller: _direccionController, label: 'Dirección', icon: Icons.location_on_outlined),
                _buildTextField(controller: _ciudadController, label: 'Ciudad', icon: Icons.location_city_outlined),
                _buildTextField(
                  controller: _importeServicioController,
                  label: 'Importe del Servicio',
                  icon: Icons.payments_outlined,
                  keyboardType: TextInputType.number,
                  prefixText: 'S/. ',
                ),
                _buildTextField(
                  controller: _clientTelefonoController, 
                  label: 'Teléfono Cliente', 
                  icon: Icons.phone,
                  keyboardType: TextInputType.phone,
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isMobile = constraints.maxWidth < 600;
                    if (isMobile) {
                      return Column(
                        children: [
                          _buildTextField(
                            controller: _fechaController, 
                            label: 'Fecha (DD/MM/YYYY)', 
                            icon: Icons.calendar_today,
                            readOnly: true,
                            onTap: () => _selectDate(context, _fechaController),
                          ),
                          _buildTextField(
                            controller: _horaInicioController, 
                            label: 'Hora de Inicio', 
                            icon: Icons.play_arrow_rounded,
                            readOnly: true,
                            onTap: () => _selectTime(context, _horaInicioController),
                          ),
                          _buildTextField(
                            controller: _horaTerminoController, 
                            label: 'Hora de Término', 
                            icon: Icons.stop_rounded,
                            readOnly: true,
                            onTap: () => _selectTime(context, _horaTerminoController),
                          ),
                        ],
                      );
                    } else {
                      return Row(
                        children: [
                          Expanded(
                            child: _buildTextField(
                              controller: _fechaController, 
                              label: 'Fecha (DD/MM/YYYY)', 
                              icon: Icons.calendar_today,
                              readOnly: true,
                              onTap: () => _selectDate(context, _fechaController),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTextField(
                              controller: _horaInicioController, 
                              label: 'Hora de Inicio', 
                              icon: Icons.play_arrow_rounded,
                              readOnly: true,
                              onTap: () => _selectTime(context, _horaInicioController),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTextField(
                              controller: _horaTerminoController, 
                              label: 'Hora de Término', 
                              icon: Icons.stop_rounded,
                              readOnly: true,
                              onTap: () => _selectTime(context, _horaTerminoController),
                            ),
                          ),
                        ],
                      );
                    }
                  }
                ),
                const SizedBox(height: 16),

                if (!_isGeneralReport) ...[
                  // II. DATOS DEL SERVICIO FORM
                  _buildFormSectionTitle('II. DATOS DEL SERVICIO'),
                  _buildTipoServicioSelector(),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isMobile = constraints.maxWidth < 600;
                      if (isMobile) {
                        return Column(
                          children: [
                            _buildTextField(controller: _codigoAscensorController, label: 'Código de Ascensor', icon: Icons.qr_code_scanner),
                            _buildTextField(controller: _numParadasController, label: 'N° de Paradas', icon: Icons.format_list_numbered, keyboardType: TextInputType.number),
                            _buildTextField(controller: _marcaModeloController, label: 'Marca / Modelo', icon: Icons.branding_watermark_outlined),
                          ],
                        );
                      } else {
                        return Row(
                          children: [
                            Expanded(child: _buildTextField(controller: _codigoAscensorController, label: 'Código de Ascensor', icon: Icons.qr_code_scanner)),
                            const SizedBox(width: 12),
                            Expanded(child: _buildTextField(controller: _numParadasController, label: 'N° de Paradas', icon: Icons.format_list_numbered, keyboardType: TextInputType.number)),
                            const SizedBox(width: 12),
                            Expanded(child: _buildTextField(controller: _marcaModeloController, label: 'Marca / Modelo', icon: Icons.branding_watermark_outlined)),
                          ],
                        );
                      }
                    }
                  ),
                  const SizedBox(height: 16),

                  // III. CHECKLIST DE MANTENIMIENTO INTERACTIVO
                  _buildChecklistUI(),
                  const SizedBox(height: 24),
                ],

                // IV. OBSERVACIONES FORM
                _buildFormSectionTitle('IV. OBSERVACIONES Y TRABAJOS REALIZADOS'),
                _buildTextField(
                  controller: _observacionesController,
                  label: 'Observaciones / Trabajos Realizados',
                  icon: Icons.edit_note,
                  keyboardType: TextInputType.multiline,
                ),
                const SizedBox(height: 16),

                // V. RECOMENDACIONES FORM
                _buildFormSectionTitle('V. RECOMENDACIONES'),
                _buildTextField(
                  controller: _recomendacionesController,
                  label: 'Recomendaciones',
                  icon: Icons.lightbulb_outline,
                  keyboardType: TextInputType.multiline,
                ),
                const SizedBox(height: 16),

                // VI. SUGERENCIAS FORM
                _buildFormSectionTitle('VI. SUGERENCIAS'),
                _buildTextField(
                  controller: _sugerenciasController,
                  label: 'Sugerencias',
                  icon: Icons.comment_outlined,
                  keyboardType: TextInputType.multiline,
                ),
                const SizedBox(height: 16),

                // EVIDENCIAS FOTOGRÁFICAS DIRECTAS
                _buildPhotoEvidenceSection(photos),

                if (!_hideCosts) ...[
                  _buildCostsAnnexUI(),
                  const SizedBox(height: 16),
                  _buildInvoicePhotosUI(),
                ],

                // VII. CONFORMIDAD DEL SERVICIO
                _buildFormSectionTitle('VII. CONFORMIDAD DEL SERVICIO'),
                const Text(
                  'DECLARO QUE EL SERVICIO HA SIDO EJECUTADO CONFORME A LO INDICADO Y QUE SE ME HAN INFORMADO LAS RECOMENDACIONES TÉCNICAS.',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey),
                  textAlign: TextAlign.center,
                ),
                // CLIENTE Y TECNICO CONFORMIDAD
                _buildConformidadSection(),
                const SizedBox(height: 24),

                _buildFormSectionTitle('ACCIONES DEL INFORME TÉCNICO'),
                
                // BOTÓN GENERAR PDF / VISUALIZAR INFORME (Primero)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isGenerating ? null : () => _generatePDF(photos),
                    icon: _isGenerating 
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
                    label: Text(_isGenerating ? 'GENERANDO REPORTE...' : 'CREAR INFORME', 
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 1.1)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _currentBrandColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 4,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // BOTÓN ENVIAR POR WHATSAPP (Luego)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isSendingWhatsApp ? null : () => _showWhatsAppDialog(photos),
                    icon: _isSendingWhatsApp 
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.message_rounded, color: Colors.white),
                    label: Text(_isSendingWhatsApp ? 'ENVIANDO A WHATSAPP...' : 'ENVIAR POR WHATSAPP', 
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 1.1)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 4,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text(
                    'Ingresa un número y envía el PDF directo por WhatsApp',
                    style: TextStyle(fontSize: 11, color: Colors.grey, fontStyle: FontStyle.italic),
                  ),
                ),

                if (widget.request.status != MaintenanceStatus.finalizado) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: _isFinalizing ? null : () => _finalizeReport(photos),
                      icon: _isFinalizing
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.check_circle_outline, color: Colors.white),
                      label: Text(_isFinalizing ? 'FINALIZANDO...' : 'FINALIZAR INFORME', 
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 1.1)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.success,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 4,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 40),
              ],
            ),
          ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('INFORME TÉCNICO', 
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _currentBrandColor)),
            Text('ID: ${widget.request.id.substring(0, 8).toUpperCase()}', 
              style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ],
        ),
        Icon(Icons.build_circle_outlined, size: 48, color: _currentBrandColor),
      ],
    );
  }

  Widget _buildFormSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          title, 
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _currentBrandColor, letterSpacing: 1.1),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    int? maxLength,
    bool readOnly = false,
    VoidCallback? onTap,
    ValueChanged<String>? onChanged,
    String? prefixText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: readOnly,
        onTap: onTap,
        onChanged: onChanged,
        maxLines: keyboardType == TextInputType.multiline ? 4 : 1,
        inputFormatters: inputFormatters,
        maxLength: maxLength,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: _currentBrandColor, size: 20),
          prefixText: prefixText,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          counterText: maxLength != null ? '' : null,
        ),
      ),
    );
  }

  Widget _buildTipoServicioSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tipo de Servicio',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 600;
            if (isMobile) {
              return Column(
                children: [
                  Row(children: [_buildChip('preventivo', 'Preventivo', Icons.build_outlined)]),
                  const SizedBox(height: 6),
                  Row(children: [_buildChip('correctivo', 'Correctivo', Icons.flash_on)]),
                  const SizedBox(height: 6),
                  Row(children: [_buildChip('emergencia', 'Emergencia', Icons.warning_amber_rounded)]),
                ],
              );
            } else {
              return Row(
                children: [
                  _buildChip('preventivo', 'Preventivo', Icons.build_outlined),
                  const SizedBox(width: 8),
                  _buildChip('correctivo', 'Correctivo', Icons.flash_on),
                  const SizedBox(width: 8),
                  _buildChip('emergencia', 'Emergencia', Icons.warning_amber_rounded),
                ],
              );
            }
          }
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildChip(String type, String label, IconData icon) {
    final isSelected = _tipoServicio == type;
    return Expanded(
      child: ChoiceChip(
        avatar: Icon(icon, color: isSelected ? Colors.white : _currentBrandColor, size: 16),
        label: Text(label, style: TextStyle(color: isSelected ? Colors.white : Colors.black87, fontWeight: FontWeight.bold, fontSize: 12)),
        selected: isSelected,
        onSelected: (bool selected) {
          if (selected) {
            setState(() {
              _tipoServicio = type;
            });
          }
        },
        selectedColor: _currentBrandColor,
        backgroundColor: Colors.grey.shade100,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildChecklistUI() {
    // Agrupar actividades por sección
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var item in _checklistItems) {
      grouped.putIfAbsent(item['section'], () => []).add(item);
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: false,
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFFFF2CC),
            child: Icon(Icons.playlist_add_check_rounded, color: Colors.orange),
          ),
          title: const Text('Checklist de Mantenimiento', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          subtitle: const Text('Revisar y marcar las actividades realizadas', style: TextStyle(fontSize: 12, color: Colors.grey)),
          children: grouped.entries.map((entry) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: const Color(0xFFFFF9E6),
                  child: Text(
                    entry.key,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.brown),
                  ),
                ),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: entry.value.length,
                  itemBuilder: (context, index) {
                    final item = entry.value[index];
                    return CheckboxListTile(
                      activeColor: _currentBrandColor,
                      title: Text(
                        '${item['id']}. ${item['desc']}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                      value: item['checked'],
                      onChanged: (bool? val) {
                        setState(() {
                          item['checked'] = val ?? false;
                        });
                      },
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                    );
                  },
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCostsAnnexUI() {
    double total = 0.0;
    for (var item in _costItems) {
      final costText = (item['cost'] as TextEditingController).text;
      final costVal = double.tryParse(costText) ?? 0.0;
      total += costVal;
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'VI. ANEXO DE COSTOS',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _currentBrandColor),
            ),
            const Divider(height: 16),
            if (_costItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No hay insumos o costos registrados aún.',
                    style: TextStyle(color: Colors.grey.shade500, fontStyle: FontStyle.italic, fontSize: 13),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _costItems.length,
                itemBuilder: (context, index) {
                  final item = _costItems[index];
                  final descCtrl = item['desc'] as TextEditingController;
                  final costCtrl = item['cost'] as TextEditingController;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: descCtrl,
                            decoration: InputDecoration(
                              hintText: 'Descripción del repuesto / insumo',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: TextField(
                            controller: costCtrl,
                            focusNode: item['focus'] as FocusNode?,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              hintText: 'Costo',
                              prefixText: 'S/. ',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            style: const TextStyle(fontSize: 13),
                            onChanged: (val) {
                              setState(() {});
                            },
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () {
                            setState(() {
                              final removed = _costItems.removeAt(index);
                              (removed['desc'] as TextEditingController).dispose();
                              (removed['cost'] as TextEditingController).dispose();
                              (removed['focus'] as FocusNode?)?.dispose();
                            });
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () {
                  setState(() {
                    _addCostItem();
                  });
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar Insumo'),
                style: TextButton.styleFrom(
                  foregroundColor: _currentBrandColor,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL ESTIMADO:',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Colors.black87),
                ),
                Text(
                  'S/. ${total.toStringAsFixed(2)}',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: _currentBrandColor),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvoicePhotosUI() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: _buildSectionTitle('VII. FOTOS DE LAS FACTURAS / COMPROBANTES'),
            ),
            IconButton(
              onPressed: _pickInvoicePhoto,
              icon: Icon(Icons.add_photo_alternate_outlined, color: _currentBrandColor),
              tooltip: 'Agregar Factura',
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_invoicePhotos.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                const Icon(Icons.receipt_long_outlined, size: 40, color: Colors.grey),
                const SizedBox(height: 8),
                const Text('No hay fotos de facturas registradas', style: TextStyle(color: Colors.grey, fontSize: 13)),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _pickInvoicePhoto,
                  icon: const Icon(Icons.add_a_photo_rounded),
                  label: const Text('Agregar Factura / Boleta'),
                  style: TextButton.styleFrom(foregroundColor: _currentBrandColor),
                ),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.1,
            ),
            itemCount: _invoicePhotos.length,
            itemBuilder: (context, index) {
              final photoFile = _invoicePhotos[index];
              return Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: photoFile is String
                        ? Image.network(
                            photoFile,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => const Center(
                              child: Icon(Icons.broken_image, color: Colors.grey, size: 24),
                            ),
                          )
                        : (kIsWeb
                            ? Image.network(
                                (photoFile as File).path,
                                fit: BoxFit.cover,
                              )
                            : Image.file(
                                photoFile as File,
                                fit: BoxFit.cover,
                              )),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: CircleAvatar(
                      backgroundColor: Colors.red.withValues(alpha: 0.8),
                      radius: 16,
                      child: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.white, size: 14),
                        onPressed: () {
                          setState(() {
                            _invoicePhotos.removeAt(index);
                          });
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _pickInvoicePhoto() async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Agregar Foto de Factura / Boleta',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _currentBrandColor),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        final picked = await _imagePicker.pickImage(source: ImageSource.camera, imageQuality: 70);
                        if (picked != null) {
                          setState(() {
                            _invoicePhotos.add(File(picked.path));
                          });
                        }
                      },
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Cámara'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade100,
                        foregroundColor: Colors.black87,
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        final picked = await _imagePicker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                        if (picked != null) {
                          setState(() {
                            _invoicePhotos.add(File(picked.path));
                          });
                        }
                      },
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Galería'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade100,
                        foregroundColor: Colors.black87,
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAddPhotoCard() {
    return InkWell(
      onTap: _showAddPhotoBottomSheet,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _currentBrandColor.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _currentBrandColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.camera_alt_rounded,
                color: _currentBrandColor,
                size: 28,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Agregar Foto',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: _currentBrandColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePhoto(MaintenancePhoto photo) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Foto'),
        content: const Text('¿Estás seguro de que deseas eliminar esta foto de evidencia?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        if (photo.id == 'original' || photo.id == 'migrated') {
          await SupabaseService.removeCoverPhoto(widget.request.id);
          setState(() {
            if (_orderedPhotos != null) {
              _orderedPhotos!.removeWhere((p) => p.id == photo.id);
            }
          });
        } else {
          await SupabaseService.deleteMaintenancePhoto(photo.id);
          setState(() {
            if (_orderedPhotos != null) {
              _orderedPhotos!.removeWhere((p) => p.id == photo.id);
            }
          });
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Foto de evidencia eliminada')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al eliminar: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Widget _buildPhotoEvidenceSection(List<MaintenancePhoto> photos) {
    if (_orderedPhotos == null || _orderedPhotos!.length != photos.length) {
      _orderedPhotos = List.from(photos);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('EVIDENCIAS Y SEGUIMIENTO'),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.1,
          ),
          itemCount: _orderedPhotos!.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _buildAddPhotoCard();
            }
            
            final photoIndex = index - 1;
            final photo = _orderedPhotos![photoIndex];
            
            return DragTarget<int>(
              onAcceptWithDetails: (details) async {
                final draggedIndex = details.data;
                final originalPhoto = _orderedPhotos![draggedIndex];
                final targetPhoto = _orderedPhotos![photoIndex];
                
                setState(() {
                  final draggedPhoto = _orderedPhotos!.removeAt(draggedIndex);
                  _orderedPhotos!.insert(photoIndex, draggedPhoto);
                });

                if (originalPhoto.id == 'original' || targetPhoto.id == 'original') {
                  final origIdx = _orderedPhotos!.indexWhere((p) => p.id == 'original');
                  if (origIdx != 0) {
                    final origPhoto = _orderedPhotos![origIdx];
                    await SupabaseService.migrateOriginalPhotoToEvidence(widget.request.id, origPhoto.photoUrl!);
                    setState(() {
                      _orderedPhotos![origIdx] = MaintenancePhoto(
                        id: 'migrated',
                        maintenanceId: origPhoto.maintenanceId,
                        photoUrl: origPhoto.photoUrl,
                        note: origPhoto.note,
                        addedBy: origPhoto.addedBy,
                        createdAt: origPhoto.createdAt,
                      );
                    });
                  }
                }
                
                try {
                  await SupabaseService.updatePhotosOrder(
                    _orderedPhotos!.where((p) => p.id != 'original' && p.id != 'migrated').toList()
                  );
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error al guardar orden: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              builder: (context, candidateData, rejectedData) {
                final isOver = candidateData.isNotEmpty;
                return LongPressDraggable<int>(
                  data: photoIndex,
                  feedback: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: SizedBox(
                      width: 150,
                      height: 150,
                      child: _buildPhotoEvidence(photo, isDragging: true),
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.3,
                    child: _buildPhotoEvidence(photo),
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      border: isOver ? Border.all(color: _currentBrandColor, width: 2) : null,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: _buildPhotoEvidence(photo),
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildPhotoEvidence(MaintenancePhoto photo, {bool isDragging = false}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDragging ? 0.15 : 0.02),
            blurRadius: isDragging ? 10 : 4,
            offset: Offset(0, isDragging ? 6 : 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (photo.photoUrl != null)
                Expanded(
                  child: Image.network(
                    photo.photoUrl!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Icon(Icons.broken_image, color: Colors.grey, size: 24),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  photo.note ?? 'Sin descripción',
                  style: const TextStyle(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: () => _deletePhoto(photo),
              child: CircleAvatar(
                backgroundColor: Colors.red.withValues(alpha: 0.8),
                radius: 14,
                child: const Icon(
                  Icons.close,
                  color: Colors.white,
                  size: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title, 
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _currentBrandColor, letterSpacing: 1.1),
    );
  }

  Widget _buildConformidadSection() {
    return Row(
      children: [
        // CLIENTE
        Expanded(
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('CLIENTE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _currentBrandColor)),
                  const SizedBox(height: 12),
                  _buildTextField(
                    controller: _clientNombreController,
                    label: 'Nombre Cliente',
                    icon: Icons.person_outline,
                    onChanged: (val) {
                      _clienteController.text = val;
                    },
                  ),
                  _buildTextField(controller: _clientDniController, label: 'DNI Cliente', icon: Icons.badge_outlined, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 8),
                  const SizedBox(height: 8),
                  const Text('Firma del Cliente', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => _showSignatureDialog(isTech: false),
                    child: Container(
                      width: double.infinity,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        border: Border.all(color: Colors.grey.shade200),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _clientSignatureImage != null 
                        ? Image.memory(_clientSignatureImage!)
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.edit_note_rounded, color: Colors.grey, size: 28),
                              Text('Firmar aquí', style: TextStyle(color: Colors.grey, fontSize: 10)),
                            ],
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // TECNICO
        Expanded(
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TÉCNICO RESPONSABLE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _currentBrandColor)),
                  const SizedBox(height: 12),
                  _buildTextField(controller: _techNombreController, label: 'Nombre Técnico', icon: Icons.engineering_outlined),
                  _buildTextField(controller: _techDniController, label: 'DNI Técnico', icon: Icons.badge_outlined, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 8),
                  const SizedBox(height: 8),
                  const Text('Firma del Técnico', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => _showSignatureDialog(isTech: true),
                    child: Container(
                      width: double.infinity,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        border: Border.all(color: Colors.grey.shade200),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _techSignatureImage != null 
                        ? Image.memory(_techSignatureImage!)
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.edit_note_rounded, color: Colors.grey, size: 28),
                              Text('Firmar aquí', style: TextStyle(color: Colors.grey, fontSize: 10)),
                            ],
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
