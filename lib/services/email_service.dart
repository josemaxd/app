import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Servicio para enviar informes PDF por correo electrónico
/// usando el menú de compartir nativo del dispositivo.
/// ✅ SIN COSTO - No requiere API Key ni servicios externos.
/// ✅ COMPATIBLE con TODOS los dispositivos Android/iOS.
class EmailService {

  /// Guarda el PDF en un archivo temporal y abre el menú de compartir
  /// nativo del sistema. El usuario puede elegir Gmail, Outlook,
  /// WhatsApp, o cualquier otra app instalada.
  static Future<bool> sendReportWithPdf({
    required String subject,
    required String bodyText,
    required Uint8List pdfBytes,
    required String filename,
  }) async {
    try {
      // 1. Guardar el PDF en un archivo temporal
      final tempDir = await getTemporaryDirectory();
      final pdfFile = File('${tempDir.path}/$filename');
      await pdfFile.writeAsBytes(pdfBytes);

      // 2. Abrir el menú de compartir nativo con el PDF
      final result = await Share.shareXFiles(
        [XFile(pdfFile.path, mimeType: 'application/pdf')],
        subject: subject,
        text: bodyText,
      );
      
      debugPrint('EmailService: Menú de compartir abierto. Resultado: ${result.status}');
      return true;
    } catch (e) {
      debugPrint('EmailService Error: $e');
      return false;
    }
  }
}
