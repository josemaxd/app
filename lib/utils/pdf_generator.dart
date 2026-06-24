import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:http/http.dart' as http;
import '../models/maintenance_photo.dart';
import '../models/maintenance_report.dart';

class PdfGenerator {
  static Future<pw.Document> buildReportPdf({
    required MaintenanceReport report,
    required bool isGeneralReport,
    required bool hideCosts,
    required List<MaintenancePhoto> photos,
    Uint8List? localTechSignature,
    Uint8List? localClientSignature,
    String? coverPhotoUrl,
    String? techName,
    String? techDni,
    String? clientName,
    String? clientDni,
    String? clientPhone,
    String? requestTitle,
    int? reportNumber,
  }) async {
    final pdf = pw.Document();
    // Cargar plantilla PDF como fondo si existe
    pw.MemoryImage? templateBackground;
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
    // Cargar logo TitanLift de assets si aplica
    pw.MemoryImage? titanLiftLogo;
    if (!isGeneralReport) {
      try {
        final logoData = await rootBundle.load('assets/logo_titanlift.png');
        titanLiftLogo = pw.MemoryImage(logoData.buffer.asUint8List());
      } catch (e) {
        debugPrint('Error cargando logo TitanLift: $e');
      }
    }

    // Cargar imagen de portada de red si existe
    pw.MemoryImage? coverImage;
    if (coverPhotoUrl != null && coverPhotoUrl.isNotEmpty) {
      try {
        final response = await http.get(Uri.parse(coverPhotoUrl));
        if (response.statusCode == 200) {
          coverImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        debugPrint('Error cargando imagen de portada de red: $e');
      }
    }

    // Cargar imágenes de la red para el PDF
    final List<Map<String, dynamic>> loadedPhotos = [];
    for (var p in photos) {
      if (p.photoUrl != null && p.photoUrl!.isNotEmpty) {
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

    // Firmas
    pw.MemoryImage? techSignatureImage;
    if (localTechSignature != null) {
      techSignatureImage = pw.MemoryImage(localTechSignature);
    } else if (report.techSignatureUrl != null && report.techSignatureUrl!.isNotEmpty) {
      try {
        final response = await http.get(Uri.parse(report.techSignatureUrl!));
        if (response.statusCode == 200) {
          techSignatureImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        debugPrint('Error cargando firma técnica de red: $e');
      }
    }

    pw.MemoryImage? clientSignatureImage;
    if (localClientSignature != null) {
      clientSignatureImage = pw.MemoryImage(localClientSignature);
    } else if (report.clientSignatureUrl != null && report.clientSignatureUrl!.isNotEmpty) {
      try {
        final response = await http.get(Uri.parse(report.clientSignatureUrl!));
        if (response.statusCode == 200) {
          clientSignatureImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        debugPrint('Error cargando firma de cliente de red: $e');
      }
    }
    const cellPadding = pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5);
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.black);
    const normalStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.black);
    final accentColor = isGeneralReport ? PdfColor.fromHex('#1B6F82') : PdfColor.fromHex('#A6CE39');

    // Cargar comprobantes de pago (facturas) de red si aplica
    final List<pw.MemoryImage> loadedInvoiceImages = [];
    if (!hideCosts && report.invoicePhotos != null) {
      for (var item in report.invoicePhotos!) {
        try {
          final response = await http.get(Uri.parse(item));
          if (response.statusCode == 200) {
            loadedInvoiceImages.add(pw.MemoryImage(response.bodyBytes));
          }
        } catch (e) {
          debugPrint('Error cargando factura de red: $e');
        }
      }
    }



    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: isGeneralReport 
          ? const pw.EdgeInsets.only(top: 80, bottom: 50, left: 40, right: 24)
          : const pw.EdgeInsets.only(top: 100, bottom: 50, left: 40, right: 24),
      buildBackground: (context) {
        if (isGeneralReport) {
          if (templateBackground != null) {
            return pw.FullPage(
              ignoreMargins: true,
              child: pw.Image(templateBackground, fit: pw.BoxFit.fill),
            );
          }
          return pw.FullPage(
            ignoreMargins: true,
            child: _buildPdfBackground(context, accentColor),
          );
        }
        if (templateBackground != null) {
          return pw.FullPage(
            ignoreMargins: true,
            child: pw.Stack(
              children: [
                pw.Image(templateBackground, fit: pw.BoxFit.fill),
                _buildTitanLiftBackground(context, titanLiftLogo, accentColor),
              ],
            ),
          );
        }
        return pw.FullPage(
          ignoreMargins: true,
          child: _buildTitanLiftBackground(context, titanLiftLogo, accentColor),
        );
      },
    );

    final meta = PdfReportMetadata.fromObservaciones(report.observaciones, defaultTechName: techName);
    final String displayTechName = techName ?? meta.techName;
    final String displayTechDni = techDni ?? meta.techDni;
    final String displayClientName = clientName ?? (meta.clientName.isNotEmpty ? meta.clientName : (report.cliente ?? ''));
    final String displayClientDni = clientDni ?? meta.clientDni;
    final String displayClientPhone = clientPhone ?? meta.clientPhone;
    final String obsText = meta.cleanObservaciones;
    final String recText = meta.cleanRecomendaciones;
    final String sugText = meta.cleanSugerencias;

    final String address = report.direccion ?? '';
    final String city = (report.ciudad != null && report.ciudad!.trim().isNotEmpty)
        ? report.ciudad!
        : (address.contains(',') ? address.split(',').last.trim() : 'Tacna');

    final String displayHora;
    if ((report.horaInicio == null || report.horaInicio!.isEmpty) &&
        (report.horaTermino == null || report.horaTermino!.isEmpty)) {
      displayHora = '';
    } else {
      displayHora = '${report.horaInicio ?? ''} - ${report.horaTermino ?? ''}';
    }

    // Rediseño dinámico con pw.MultiPage
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        header: (context) => pw.SizedBox(),
        footer: (context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Text(
                  'Página ${context.pageNumber} de ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                ),
              ],
            ),
          );
        },
        build: (context) => [
          // TÍTULO DEL INFORME
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.8),
            columnWidths: {
              0: const pw.FractionColumnWidth(0.75),
              1: const pw.FractionColumnWidth(0.25),
            },
            children: [
              pw.TableRow(
                children: [
                  pw.Container(
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    child: pw.Text(
                      isGeneralReport
                          ? 'INFORME TÉCNICO'
                          : 'INFORME TÉCNICO\nMANTENIMIENTO DE ASCENSORES',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                  pw.Container(
                    alignment: pw.Alignment.center,
                    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                    child: pw.Text(
                      'N° ${reportNumber != null ? reportNumber.toString().padLeft(3, '0') : '---'}',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          if (coverImage != null)
            pw.Table(
              columnWidths: {
                0: const pw.FractionColumnWidth(0.73),
                1: const pw.FractionColumnWidth(0.01),
                2: const pw.FractionColumnWidth(0.26),
              },
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
              children: [
                pw.TableRow(
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Container(
                          width: double.infinity,
                          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                          decoration: const pw.BoxDecoration(
                            color: PdfColors.grey300,
                            border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                          ),
                          child: pw.Text('I. DATOS GENERALES', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
                        ),
                        if (requestTitle != null && requestTitle.isNotEmpty)
                          pw.Table(
                            border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                            columnWidths: {
                              0: const pw.FractionColumnWidth(0.25),
                              1: const pw.FractionColumnWidth(0.75),
                            },
                            children: [
                              pw.TableRow(
                                children: [
                                  pw.Container(padding: cellPadding, child: pw.Text('PROYECTO:', style: boldStyle)),
                                  pw.Container(padding: cellPadding, child: pw.Text(requestTitle.toUpperCase(), style: normalStyle)),
                                ],
                              ),
                            ],
                          ),
                        pw.Table(
                          border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                          columnWidths: {
                            0: const pw.FractionColumnWidth(0.25),
                            1: const pw.FractionColumnWidth(0.25),
                            2: const pw.FractionColumnWidth(0.25),
                            3: const pw.FractionColumnWidth(0.25),
                          },
                          children: [
                            pw.TableRow(
                              children: [
                                pw.Container(padding: cellPadding, child: pw.Text('CLIENTE:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(report.cliente ?? '', style: normalStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text('FECHA:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(report.fecha ?? '', style: normalStyle)),
                              ],
                            ),
                            pw.TableRow(
                              children: [
                                pw.Container(padding: cellPadding, child: pw.Text('TELÉFONO:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(displayClientPhone, style: normalStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text('HORA:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(displayHora, style: normalStyle)),
                              ],
                            ),
                          ],
                        ),
                        pw.Table(
                          border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                          columnWidths: {
                            0: const pw.FractionColumnWidth(0.25),
                            1: const pw.FractionColumnWidth(0.75),
                          },
                          children: [
                            pw.TableRow(
                              children: [
                                pw.Container(padding: cellPadding, child: pw.Text('DIRECCIÓN:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(report.direccion ?? '', style: normalStyle)),
                              ],
                            ),
                          ],
                        ),
                        pw.Table(
                          border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                          columnWidths: {
                            0: const pw.FractionColumnWidth(0.25),
                            1: const pw.FractionColumnWidth(0.25),
                            2: const pw.FractionColumnWidth(0.25),
                            3: const pw.FractionColumnWidth(0.25),
                          },
                          children: [
                            pw.TableRow(
                              children: [
                                pw.Container(padding: cellPadding, child: pw.Text('IMPORTE:', style: boldStyle)),
                                pw.Container(
                                  padding: cellPadding,
                                  child: pw.Text(
                                    report.importeServicio != null && report.importeServicio!.trim().isNotEmpty
                                        ? (report.importeServicio!.trim().startsWith('S/') ? report.importeServicio!.trim() : 'S/. ${report.importeServicio!.trim()}')
                                        : '',
                                    style: normalStyle,
                                  ),
                                ),
                                pw.Container(padding: cellPadding, child: pw.Text('CIUDAD:', style: boldStyle)),
                                pw.Container(padding: cellPadding, child: pw.Text(city, style: normalStyle)),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    pw.SizedBox(),
                    pw.Container(
                      height: 84,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.black, width: 0.5),
                      ),
                      child: pw.ClipRRect(
                        horizontalRadius: 0,
                        verticalRadius: 0,
                        child: pw.Image(coverImage, fit: pw.BoxFit.cover),
                      ),
                    ),
                  ],
                ),
              ],
            )
          else
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.grey300,
                    border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                  ),
                  child: pw.Text('I. DATOS GENERALES', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
                ),
                if (requestTitle != null && requestTitle.isNotEmpty)
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                    columnWidths: {
                      0: const pw.FractionColumnWidth(0.25),
                      1: const pw.FractionColumnWidth(0.75),
                    },
                    children: [
                      pw.TableRow(
                        children: [
                          pw.Container(padding: cellPadding, child: pw.Text('PROYECTO:', style: boldStyle)),
                          pw.Container(padding: cellPadding, child: pw.Text(requestTitle.toUpperCase(), style: normalStyle)),
                        ],
                      ),
                    ],
                  ),
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                  columnWidths: {
                    0: const pw.FractionColumnWidth(0.25),
                    1: const pw.FractionColumnWidth(0.25),
                    2: const pw.FractionColumnWidth(0.25),
                    3: const pw.FractionColumnWidth(0.25),
                  },
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Container(padding: cellPadding, child: pw.Text('CLIENTE:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(report.cliente ?? '', style: normalStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text('FECHA:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(report.fecha ?? '', style: normalStyle)),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.Container(padding: cellPadding, child: pw.Text('TELÉFONO:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(displayClientPhone, style: normalStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text('HORA:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(displayHora, style: normalStyle)),
                      ],
                    ),
                  ],
                ),
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                  columnWidths: {
                    0: const pw.FractionColumnWidth(0.25),
                    1: const pw.FractionColumnWidth(0.75),
                  },
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Container(padding: cellPadding, child: pw.Text('DIRECCIÓN:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(report.direccion ?? '', style: normalStyle)),
                      ],
                    ),
                  ],
                ),
                pw.Table(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                  columnWidths: {
                    0: const pw.FractionColumnWidth(0.25),
                    1: const pw.FractionColumnWidth(0.25),
                    2: const pw.FractionColumnWidth(0.25),
                    3: const pw.FractionColumnWidth(0.25),
                  },
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Container(padding: cellPadding, child: pw.Text('IMPORTE:', style: boldStyle)),
                        pw.Container(
                          padding: cellPadding,
                          child: pw.Text(
                            report.importeServicio != null && report.importeServicio!.trim().isNotEmpty
                                ? (report.importeServicio!.trim().startsWith('S/') ? report.importeServicio!.trim() : 'S/. ${report.importeServicio!.trim()}')
                                : '',
                            style: normalStyle,
                          ),
                        ),
                        pw.Container(padding: cellPadding, child: pw.Text('CIUDAD:', style: boldStyle)),
                        pw.Container(padding: cellPadding, child: pw.Text(city, style: normalStyle)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          pw.SizedBox(height: 5),

          if (!isGeneralReport) ...[
            // II. DATOS DEL SERVICIO
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Center(
                child: pw.Text('II. DATOS DEL SERVICIO', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
              ),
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
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text('TIPO DE SERVICIO', style: boldStyle, textAlign: pw.TextAlign.center),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text('CÓDIGO DE ASCENSOR', style: boldStyle, textAlign: pw.TextAlign.center),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text('N° DE PARADAS', style: boldStyle, textAlign: pw.TextAlign.center),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                      child: pw.Text('MARCA/MODELO', style: boldStyle, textAlign: pw.TextAlign.center),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(vertical: 5.5, horizontal: 2),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              pw.Text('PREVENTIVO', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                              pw.SizedBox(width: 2),
                              pw.Container(
                                width: 8.5, height: 8.5,
                                decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                ),
                                child: report.checklist != null
                                    ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold)))
                                    : pw.SizedBox(),
                              ),
                            ],
                          ),
                          pw.SizedBox(width: 6),
                          pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              pw.Text('CORRECTIVO', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                              pw.SizedBox(width: 2),
                              pw.Container(
                                width: 8.5, height: 8.5,
                                decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                ),
                                child: pw.SizedBox(),
                              ),
                            ],
                          ),
                          pw.SizedBox(width: 6),
                          pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              pw.Text('EMERGENCIA', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.black)),
                              pw.SizedBox(width: 2),
                              pw.Container(
                                width: 8.5, height: 8.5,
                                decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: PdfColors.black, width: 0.5),
                                ),
                                child: pw.SizedBox(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      child: pw.Text(report.codigoAscensor ?? '', style: normalStyle, textAlign: pw.TextAlign.center),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      child: pw.Text(report.numParadas ?? '', style: normalStyle, textAlign: pw.TextAlign.center),
                    ),
                    pw.Container(
                      alignment: pw.Alignment.center,
                      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5.5),
                      child: pw.Text(report.marcaModelo ?? '', style: normalStyle, textAlign: pw.TextAlign.center),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 8),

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
            pw.SizedBox(height: 4),

            if (report.checklist != null)
              _buildPdfChecklistUnified(report.checklist!),
            pw.SizedBox(height: 6),
          ],

          // IV. DESCRIPCIÓN DEL TRABAJO REALIZADO (Electromec)
          if (isGeneralReport) ...[
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text(
                'IV. DESCRIPCIÓN DEL TRABAJO REALIZADO',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
              ),
            ),
            pw.Container(
              width: double.infinity,
              height: 130,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(obsText, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),
          ],

          // PANEL FOTOGRÁFICO
          if (loadedPhotos.isNotEmpty) ...[
            if (!isGeneralReport) pw.NewPage(),
            for (int chunkStart = 0; chunkStart < loadedPhotos.length; chunkStart += (isGeneralReport ? 2 : 4)) ...[
              if (chunkStart > 0) pw.NewPage(),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                ),
                child: pw.Center(
                  child: pw.Text(
                    'PANEL FOTOGRÁFICO${chunkStart > 0 ? " (CONTINUACIÓN)" : ""}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
                  ),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Column(
                children: [
                  for (int i = chunkStart; i < chunkStart + (isGeneralReport ? 2 : 4) && i < loadedPhotos.length; i++) ...[
                    _buildPhotoRowItem(loadedPhotos[i], accentColor),
                    if (i < chunkStart + (isGeneralReport ? 1 : 3) && i + 1 < loadedPhotos.length) pw.SizedBox(height: 8),
                  ],
                ],
              ),
            ],
          ] else ...[
            if (!isGeneralReport) pw.NewPage(),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Center(
                child: pw.Text(
                  'PANEL FOTOGRÁFICO',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
                ),
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Container(
              alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 20),
              child: pw.Text(
                'No se registraron fotos de evidencia/proceso.',
                style: pw.TextStyle(fontSize: 8.5, fontStyle: pw.FontStyle.italic, color: PdfColors.grey600),
              ),
            ),
          ],
          pw.SizedBox(height: 10),

          // PÁGINA DE CONFORMIDAD Y FIRMAS (En su propia página)
          pw.NewPage(),
          pw.SizedBox(height: 10),
          if (isGeneralReport) ...[
            // V. RECOMENDACIONES (Electromec)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text(
                'V. RECOMENDACIONES',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
              ),
            ),
            pw.Container(
              width: double.infinity,
              height: 130,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(recText, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),

            // VI. SUGERENCIAS (Electromec)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text(
                'VI. SUGERENCIAS',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
              ),
            ),
            pw.Container(
              width: double.infinity,
              height: 130,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(sugText, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),
          ] else ...[
            // IV. OBSERVACIONES (TitanLift)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text(
                'IV. OBSERVACIONES',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
              ),
            ),
            pw.Container(
              width: double.infinity,
              height: 100,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(obsText, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),

            // V. RECOMENDACIONES (TitanLift)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              decoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
              ),
              child: pw.Text(
                'V. RECOMENDACIONES',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0),
              ),
            ),
            pw.Container(
              width: double.infinity,
              height: 100,
              padding: const pw.EdgeInsets.all(5),
              decoration: const pw.BoxDecoration(
                border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
              ),
              child: pw.Text(recText, style: const pw.TextStyle(fontSize: 8.5)),
            ),
            pw.SizedBox(height: 10),
          ],
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                ),
                child: pw.Text(
                  isGeneralReport ? 'VII. CONFORMIDAD DEL SERVICIO' : 'VI. CONFORMIDAD DEL SERVICIO',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                ),
              ),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.5)),
                ),
                child: pw.Text(
                  'DECLARO QUE EL SERVICIO HA SIDO EJECUTADO CONFORME A LO INDICADO Y QUE SE ME HAN INFORMADO LAS RECOMENDACIONES TÉCNICAS Y SUGERENCIAS.',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 6.5),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 6),
              // TABLA DE FIRMAS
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
                      // Cliente
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            if (clientSignatureImage != null)
                              pw.Container(
                                height: 45,
                                alignment: pw.Alignment.center,
                                child: pw.Image(clientSignatureImage, fit: pw.BoxFit.contain),
                              )
                            else
                              pw.SizedBox(height: 45),
                            pw.SizedBox(height: 2),
                            pw.Container(width: 120, height: 0.6, color: PdfColors.black),
                            pw.SizedBox(height: 2),
                            pw.Text('FIRMA DEL CLIENTE', style: boldStyle),
                            pw.SizedBox(height: 2),
                            pw.Text('NOMBRE: ${displayClientName.toUpperCase()}', style: normalStyle),
                            pw.Text('DNI: $displayClientDni', style: normalStyle),
                          ],
                        ),
                      ),
                      // Técnico
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            if (techSignatureImage != null)
                              pw.Container(
                                height: 45,
                                alignment: pw.Alignment.center,
                                child: pw.Image(techSignatureImage, fit: pw.BoxFit.contain),
                              )
                            else
                              pw.SizedBox(height: 45),
                            pw.SizedBox(height: 2),
                            pw.Container(width: 120, height: 0.6, color: PdfColors.black),
                            pw.SizedBox(height: 2),
                            pw.Text('FIRMA DEL TÉCNICO RESPONSABLE', style: boldStyle),
                            pw.SizedBox(height: 2),
                            pw.Text('NOMBRE: ${displayTechName.toUpperCase()}', style: normalStyle),
                            pw.Text('DNI: $displayTechDni', style: normalStyle),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // PÁGINA DE ANEXO DE COSTOS Y COMPROBANTES (OPCIONAL)
          if (!hideCosts && ((report.costs != null && report.costs!.isNotEmpty) || loadedInvoiceImages.isNotEmpty)) ...[
            pw.NewPage(),
            // Anexo de Costos
            if (report.costs != null && report.costs!.isNotEmpty) ...[
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                  border: pw.Border.fromBorderSide(pw.BorderSide(color: PdfColors.black, width: 0.8)),
                ),
                child: pw.Text('ANEXO: COSTOS DE COMPRAS / INSUMOS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.0)),
              ),
              pw.SizedBox(height: 6),
              _buildPdfCostsTable(report.costs!),
            ],
            // Comprobantes adjuntos
            if (loadedInvoiceImages.isNotEmpty) ...[
              pw.SizedBox(height: 15),
              ...loadedInvoiceImages.map((invoiceImage) => _buildInvoicePhotoRow(invoiceImage)),
            ],
          ],
        ],
      ),
    );

    return pdf;
  }

  static pw.Widget _buildInvoicePhotoRow(pw.MemoryImage photoImage) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 14),
      child: pw.Image(photoImage, width: 320, height: 210, fit: pw.BoxFit.contain),
    );
  }

  static pw.Widget _buildPhotoRowItem(Map<String, dynamic> photoData, PdfColor accentColor) {
    final image = photoData['image'] as pw.MemoryImage;
    final note = photoData['note'] as String;
    return pw.Container(
      height: 130,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 0.5),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            width: 200,
            child: pw.Image(image, fit: pw.BoxFit.cover),
          ),
          pw.Container(
            width: 0.5,
            color: PdfColors.black,
          ),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.all(6),
              color: PdfColor.fromHex('#F9F9F9'),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'DESCRIPCIÓN:',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8.0,
                      color: accentColor,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Expanded(
                    child: pw.Text(
                      note,
                      style: const pw.TextStyle(fontSize: 8.0, color: PdfColors.black),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildPdfBackground(pw.Context context, PdfColor accentColor) {
    return pw.Stack(
      children: [
        pw.Positioned(
          top: 25, left: 24, right: 24,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text('Electromec', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: accentColor)),
              pw.Text('Soluciones Eléctricas', style: pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700, fontWeight: pw.FontWeight.bold)),
              pw.Text('RUC N° 20608141678', style: pw.TextStyle(fontSize: 7.5, color: accentColor, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              pw.Container(height: 1.2, color: accentColor),
            ],
          ),
        ),
        pw.Positioned.fill(
          child: pw.Center(
            child: pw.Opacity(
              opacity: 0.05,
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text('Electromec', style: pw.TextStyle(fontSize: 60, fontWeight: pw.FontWeight.bold, color: accentColor)),
                  pw.Text('Soluciones Eléctricas', style: pw.TextStyle(fontSize: 24, fontStyle: pw.FontStyle.italic, color: PdfColors.grey700)),
                ],
              ),
            ),
          ),
        ),
        pw.Positioned(
          bottom: 20, right: 24,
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
        pw.Positioned(
          bottom: 0, left: 0, right: 0,
          child: pw.Container(height: 12, color: accentColor),
        ),
      ],
    );
  }

  static pw.Widget _buildTitanLiftBackground(pw.Context context, pw.MemoryImage? titanLiftLogo, PdfColor accentColor) {
    return pw.Stack(
      children: [
        pw.Positioned.fill(
          child: pw.Center(
            child: pw.Opacity(
              opacity: 0.05,
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text('TITANLIFT', style: pw.TextStyle(fontSize: 60, fontWeight: pw.FontWeight.bold, color: accentColor)),
                  pw.Text('MANTENIMIENTO DE ASCENSORES', style: pw.TextStyle(fontSize: 18, fontStyle: pw.FontStyle.italic, color: PdfColors.grey700)),
                ],
              ),
            ),
          ),
        ),
        if (titanLiftLogo != null)
          pw.Positioned(
            top: 25, left: 24,
            child: pw.Image(titanLiftLogo, height: 36, fit: pw.BoxFit.contain),
          ),
      ],
    );
  }

  static pw.Widget _buildContactRow(String text) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 4, height: 4,
          decoration: const pw.BoxDecoration(color: PdfColors.teal, shape: pw.BoxShape.circle),
        ),
        pw.SizedBox(width: 5),
        pw.Text(text, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
      ],
    );
  }

  static pw.Widget _buildPdfChecklistColumn(List<dynamic> items, {String? initialSection}) {
    final List<pw.TableRow> rows = [];
    String? lastSection = initialSection;
    for (var item in items) {
      final itemSection = item['section'] as String?;
      // Add a section header row when the section changes
      if (itemSection != null && itemSection != lastSection) {
        lastSection = itemSection;
        rows.add(
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey300),
            children: [
              pw.Container(
                width: 15,
                padding: const pw.EdgeInsets.symmetric(vertical: 5.5, horizontal: 2.0),
                child: pw.SizedBox(),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 7.5, horizontal: 3.0),
                child: pw.Text(
                  itemSection,
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black),
                ),
              ),
              pw.Container(
                width: 18,
                padding: const pw.EdgeInsets.symmetric(vertical: 5.5, horizontal: 2.0),
                child: pw.SizedBox(),
              ),
            ],
          ),
        );
      }
      rows.add(
        pw.TableRow(
          children: [
            pw.Container(
              width: 15, alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 6.0, horizontal: 2.0),
              child: pw.Text('${item['id']}', style: const pw.TextStyle(fontSize: 7.8, color: PdfColors.black)),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 6.0, horizontal: 3.0),
              child: pw.Text(item['desc'] ?? '', style: const pw.TextStyle(fontSize: 7.8, color: PdfColors.black)),
            ),
            pw.Container(
              width: 18, alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 6.0, horizontal: 2.0),
              child: pw.Container(
                width: 12.0, height: 12.0,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.6)),
                child: item['checked'] == true
                     ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 9.0, fontWeight: pw.FontWeight.bold)))
                     : pw.SizedBox(),
              ),
            ),
          ],
        ),
      );
    }
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
      columnWidths: {
        0: const pw.FixedColumnWidth(15),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(18),
      },
      children: rows,
    );
  }

  /// Builds a unified 7-column checklist table where left and right items
  /// share the same row — guaranteeing all cells are perfectly aligned.
  static pw.Widget _buildPdfChecklistUnified(List<dynamic> allItems) {
    final int splitAt = allItems.length >= 15 ? 15 : allItems.length;
    final leftItems = allItems.sublist(0, splitAt);
    final rightItems = allItems.length > splitAt ? allItems.sublist(splitAt) : <dynamic>[];

    // Expand each half inserting section header sentinel maps
    List<Map<String, dynamic>> leftExp = _expandChecklistItems(leftItems, null);
    final String? lastLeftSection = leftItems.isNotEmpty ? leftItems.last['section'] as String? : null;
    List<Map<String, dynamic>> rightExp = _expandChecklistItems(rightItems, lastLeftSection);

    // Pad the shorter list with empty sentinels so both have equal length
    while (leftExp.length < rightExp.length) leftExp.add({'type': 'empty'});
    while (rightExp.length < leftExp.length) rightExp.add({'type': 'empty'});

    const vPad = pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 2.0);
    const descPad = pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 3.0);

    pw.Widget cellId(Map<String, dynamic> row) {
      if (row['type'] == 'item') {
        return pw.Container(
          alignment: pw.Alignment.center,
          padding: vPad,
          child: pw.Text('${row['id']}', style: const pw.TextStyle(fontSize: 7.8, color: PdfColors.black)),
        );
      }
      return pw.Container(padding: vPad, child: pw.SizedBox());
    }

    pw.Widget cellDesc(Map<String, dynamic> row) {
      if (row['type'] == 'header') {
        return pw.Container(
          padding: descPad,
          child: pw.Text(row['section'] as String, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
        );
      }
      if (row['type'] == 'item') {
        return pw.Container(
          padding: descPad,
          child: pw.Text(row['desc'] as String? ?? '', style: const pw.TextStyle(fontSize: 7.8, color: PdfColors.black)),
        );
      }
      return pw.Container(padding: descPad, child: pw.SizedBox());
    }

    pw.Widget cellCheck(Map<String, dynamic> row) {
      if (row['type'] == 'item') {
        return pw.Container(
          alignment: pw.Alignment.center,
          padding: vPad,
          child: pw.Container(
            width: 12.0, height: 12.0,
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.6)),
            child: row['checked'] == true
                ? pw.Center(child: pw.Text('x', style: pw.TextStyle(fontSize: 9.0, fontWeight: pw.FontWeight.bold)))
                : pw.SizedBox(),
          ),
        );
      }
      return pw.Container(padding: vPad, child: pw.SizedBox());
    }

    final List<pw.TableRow> tableRows = [];
    for (int i = 0; i < leftExp.length; i++) {
      final l = leftExp[i];
      final r = rightExp[i];
      final isHeader = l['type'] == 'header' || r['type'] == 'header';
      tableRows.add(pw.TableRow(
        decoration: isHeader ? const pw.BoxDecoration(color: PdfColors.grey300) : null,
        children: [
          cellId(l),
          cellDesc(l),
          cellCheck(l),
          pw.Container(), // separator column
          cellId(r),
          cellDesc(r),
          cellCheck(r),
        ],
      ));
    }

    return pw.Table(
      border: pw.TableBorder(
        left: const pw.BorderSide(color: PdfColors.black, width: 0.5),
        right: const pw.BorderSide(color: PdfColors.black, width: 0.5),
        top: const pw.BorderSide(color: PdfColors.black, width: 0.5),
        bottom: const pw.BorderSide(color: PdfColors.black, width: 0.5),
        horizontalInside: const pw.BorderSide(color: PdfColors.black, width: 0.5),
        verticalInside: const pw.BorderSide(color: PdfColors.black, width: 0.5),
      ),
      columnWidths: {
        0: const pw.FixedColumnWidth(15),
        1: const pw.FlexColumnWidth(),
        2: const pw.FixedColumnWidth(18),
        3: const pw.FixedColumnWidth(5),
        4: const pw.FixedColumnWidth(15),
        5: const pw.FlexColumnWidth(),
        6: const pw.FixedColumnWidth(18),
      },
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: tableRows,
    );
  }

  static List<Map<String, dynamic>> _expandChecklistItems(
      List<dynamic> items, String? initialSection) {
    final result = <Map<String, dynamic>>[];
    String? lastSection = initialSection;
    for (var item in items) {
      final section = item['section'] as String?;
      if (section != null && section != lastSection) {
        lastSection = section;
        result.add({'type': 'header', 'section': section});
      }
      result.add({
        'type': 'item',
        'id': item['id'],
        'desc': item['desc'],
        'checked': item['checked'],
      });
    }
    return result;
  }

  static pw.Widget _buildPdfCostsTable(List<dynamic> costs) {
    const cellPadding = pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5);
    final boldStyle = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5, color: PdfColors.black);
    const normalStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.black);

    final List<pw.TableRow> costRows = [];
    costRows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey300),
        children: [
          pw.Container(padding: cellPadding, child: pw.Text('DESCRIPCIÓN DEL REPUESTO / INSUMO', style: boldStyle)),
          pw.Container(alignment: pw.Alignment.centerRight, padding: cellPadding, child: pw.Text('COSTO', style: boldStyle)),
        ],
      ),
    );

    double total = 0.0;
    for (var item in costs) {
      final descText = item['desc']?.toString() ?? '';
      final costText = item['cost']?.toString() ?? '';
      final costVal = double.tryParse(costText) ?? 0.0;
      total += costVal;

      costRows.add(
        pw.TableRow(
          children: [
            pw.Container(padding: cellPadding, child: pw.Text(descText.isNotEmpty ? descText : 'Repuesto / Insumo', style: normalStyle)),
            pw.Container(alignment: pw.Alignment.centerRight, padding: cellPadding, child: pw.Text('S/. ${costVal.toStringAsFixed(2)}', style: normalStyle)),
          ],
        ),
      );
    }

    costRows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: PdfColors.grey100),
        children: [
          pw.Container(alignment: pw.Alignment.centerRight, padding: cellPadding, child: pw.Text('TOTAL:', style: boldStyle)),
          pw.Container(alignment: pw.Alignment.centerRight, padding: cellPadding, child: pw.Text('S/. ${total.toStringAsFixed(2)}', style: boldStyle)),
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
}

// ── Metadata parsing class ───────────────────────────────────────────────
class PdfReportMetadata {
  final String techName;
  final String techDni;
  final String clientName;
  final String clientDni;
  final String clientPhone;
  final String cleanObservaciones;
  final String cleanRecomendaciones;
  final String cleanSugerencias;

  PdfReportMetadata({
    required this.techName,
    required this.techDni,
    required this.clientName,
    required this.clientDni,
    required this.clientPhone,
    required this.cleanObservaciones,
    required this.cleanRecomendaciones,
    required this.cleanSugerencias,
  });

  factory PdfReportMetadata.fromObservaciones(String? observaciones, {String? defaultTechName}) {
    String obs = observaciones ?? '';
    String rec = '';
    String sug = '';
    String techName = defaultTechName ?? '';
    String techDni = '';
    String clientName = '';
    String clientDni = '';
    String clientPhone = '';

    // Extract Client Phone
    if (obs.contains('\n\n===CLIENT_PHONE===\n')) {
      final parts = obs.split('\n\n===CLIENT_PHONE===\n');
      obs = parts[0];
      if (parts.length > 1) {
        clientPhone = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Client DNI
    if (obs.contains('\n\n===CLIENT_DNI===\n')) {
      final parts = obs.split('\n\n===CLIENT_DNI===\n');
      obs = parts[0];
      if (parts.length > 1) {
        clientDni = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Client Name
    if (obs.contains('\n\n===CLIENT_NAME===\n')) {
      final parts = obs.split('\n\n===CLIENT_NAME===\n');
      obs = parts[0];
      if (parts.length > 1) {
        clientName = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Tech DNI
    if (obs.contains('\n\n===TECH_DNI===\n')) {
      final parts = obs.split('\n\n===TECH_DNI===\n');
      obs = parts[0];
      if (parts.length > 1) {
        techDni = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Tech Name
    if (obs.contains('\n\n===TECH_NAME===\n')) {
      final parts = obs.split('\n\n===TECH_NAME===\n');
      obs = parts[0];
      if (parts.length > 1) {
        techName = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Sugerencias
    if (obs.contains('\n\n===SUGERENCIAS===\n')) {
      final parts = obs.split('\n\n===SUGERENCIAS===\n');
      obs = parts[0];
      if (parts.length > 1) {
        sug = parts[1].split('\n\n===')[0];
      }
    }
    // Extract Recomendaciones
    if (obs.contains('\n\n===RECOMENDACIONES===\n')) {
      final parts = obs.split('\n\n===RECOMENDACIONES===\n');
      obs = parts[0];
      if (parts.length > 1) {
        rec = parts[1].split('\n\n===')[0];
      }
    }

    return PdfReportMetadata(
      techName: techName,
      techDni: techDni,
      clientName: clientName,
      clientDni: clientDni,
      clientPhone: clientPhone,
      cleanObservaciones: obs.trim(),
      cleanRecomendaciones: rec.trim(),
      cleanSugerencias: sug.trim(),
    );
  }
}
