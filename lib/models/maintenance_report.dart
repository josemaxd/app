class MaintenanceReport {
  final String maintenanceId;
  final String? cliente;
  final String? direccion;
  final String? fecha;
  final String? horaInicio;
  final String? horaTermino;
  final String? codigoAscensor;
  final String? numParadas;
  final String? marcaModelo;
  final List<Map<String, dynamic>>? checklist;
  final String? observaciones;
  final String? clientSignatureUrl;
  final String? techSignatureUrl;
  final List<Map<String, dynamic>>? costs;
  final List<String>? invoicePhotos;
  final String? pdfUrl;
  final String? ciudad;
  final String? importeServicio;
  final int? reportNumber;

  const MaintenanceReport({
    required this.maintenanceId,
    this.cliente,
    this.direccion,
    this.fecha,
    this.horaInicio,
    this.horaTermino,
    this.codigoAscensor,
    this.numParadas,
    this.marcaModelo,
    this.checklist,
    this.observaciones,
    this.clientSignatureUrl,
    this.techSignatureUrl,
    this.costs,
    this.invoicePhotos,
    this.pdfUrl,
    this.ciudad,
    this.importeServicio,
    this.reportNumber,
  });

  Map<String, dynamic> toMap() => {
        'maintenance_id': maintenanceId,
        'cliente': cliente,
        'direccion': direccion,
        'fecha': fecha,
        'hora_inicio': horaInicio,
        'hora_termino': horaTermino,
        'codigo_ascensor': codigoAscensor,
        'num_paradas': numParadas,
        'marca_modelo': marcaModelo,
        'checklist': checklist,
        'observaciones': observaciones,
        'client_signature_url': clientSignatureUrl,
        'tech_signature_url': techSignatureUrl,
        'costs': costs,
        'invoice_photos': invoicePhotos,
        'pdf_url': pdfUrl,
        'ciudad': ciudad,
        'importe_servicio': importeServicio,
        'report_number': reportNumber,
      };

  factory MaintenanceReport.fromMap(Map<String, dynamic> map) => MaintenanceReport(
        maintenanceId: map['maintenance_id'] as String,
        cliente: map['cliente'] as String?,
        direccion: map['direccion'] as String?,
        fecha: map['fecha'] as String?,
        horaInicio: map['hora_inicio'] as String?,
        horaTermino: map['hora_termino'] as String?,
        codigoAscensor: map['codigo_ascensor'] as String?,
        numParadas: map['num_paradas'] as String?,
        marcaModelo: map['marca_modelo'] as String?,
        checklist: map['checklist'] != null
            ? List<Map<String, dynamic>>.from(
                (map['checklist'] as List).map((x) => Map<String, dynamic>.from(x as Map)),
              )
            : null,
        observaciones: map['observaciones'] as String?,
        clientSignatureUrl: map['client_signature_url'] as String?,
        techSignatureUrl: map['tech_signature_url'] as String?,
        costs: map['costs'] != null
            ? List<Map<String, dynamic>>.from(
                (map['costs'] as List).map((x) => Map<String, dynamic>.from(x as Map)),
              )
            : null,
        invoicePhotos: map['invoice_photos'] != null
            ? List<String>.from(map['invoice_photos'] as List)
            : null,
        pdfUrl: map['pdf_url'] as String?,
        ciudad: map['ciudad'] as String?,
        importeServicio: map['importe_servicio'] as String?,
        reportNumber: map['report_number'] as int?,
      );
}
