// cobroequipo_minimal.dart (modificado)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kCardColor = Color(0xFF1E1E1E);
const Color kSecondaryTextColor = Color(0xFFB0B0B0);

class CobroEquipoPageMinimal extends StatefulWidget {
  final Map<String, dynamic> equipo;
  final double precioSugerido;

  const CobroEquipoPageMinimal({
    Key? key,
    required this.equipo,
    required this.precioSugerido,
  }) : super(key: key);

  @override
  State<CobroEquipoPageMinimal> createState() => _CobroEquipoPageMinimalState();
}

class _CobroEquipoPageMinimalState extends State<CobroEquipoPageMinimal> {
  late TextEditingController precioController;
  late TextEditingController anticipoController;
  bool enviando = false;

  final String _baseApi = 'https://technicell-api-1.onrender.com';

  @override
  void initState() {
    super.initState();
    precioController = TextEditingController(text: widget.precioSugerido.toStringAsFixed(2));
    final defaultAnt = (widget.precioSugerido * 0.50);
    anticipoController = TextEditingController(text: defaultAnt.toStringAsFixed(2));
  }

  @override
  void dispose() {
    precioController.dispose();
    anticipoController.dispose();
    super.dispose();
  }

  String? _extractQrUrlFromEquipo() {
    final map = widget.equipo;
    final candidates = ['qr_url', 'qr', 'codigo_qr', 'qrUrl', 'codigoQr', 'qr_url'];
    for (final k in candidates) {
      if (map.containsKey(k) && map[k] != null && map[k].toString().isNotEmpty) return map[k].toString();
    }
    for (final e in map.entries) {
      final lk = e.key.toLowerCase();
      if (lk.contains('qr') && e.value != null && e.value.toString().isNotEmpty) return e.value.toString();
    }
    return null;
  }

  Future<String?> _downloadQrToFile(String qrUrl, {int? equipoId}) async {
    try {
      final base = _baseApi.replaceAll(RegExp(r'/$'), '');
      Uri uri;
      if (qrUrl.startsWith('http')) uri = Uri.parse(qrUrl);
      else if (qrUrl.startsWith('/')) uri = Uri.parse('$base$qrUrl');
      else uri = Uri.parse('$base/$qrUrl');

      final resp = await http.get(uri);
      if (resp.statusCode != 200) return null;
      final bytes = resp.bodyBytes;
      final dir = await getApplicationDocumentsDirectory();
      final idPart = equipoId?.toString() ?? (widget.equipo['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString());
      String ext = '.png';
      final ct = resp.headers['content-type'] ?? '';
      if (ct.contains('jpeg') || ct.contains('jpg')) ext = '.jpg';
      else if (ct.contains('webp')) ext = '.webp';
      final file = File('${dir.path}/qr_equip_$idPart$ext');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (e) {
      if (kDebugMode) debugPrint('Error downloading QR: $e');
      return null;
    }
  }

  Future<Uint8List> _buildQrPdf(Uint8List imageBytes, {double sizeMm = 40}) async {
    final doc = pw.Document();
    final image = pw.MemoryImage(imageBytes);
    final pageFormat = PdfPageFormat(sizeMm * PdfPageFormat.mm, sizeMm * PdfPageFormat.mm);

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.all(4),
        build: (ctx) {
          return pw.Center(
            child: pw.Image(image, width: pageFormat.width * 0.85, height: pageFormat.width * 0.85, fit: pw.BoxFit.contain),
          );
        },
      ),
    );
    return doc.save();
  }

  Future<void> _printQr(String qrUrl) async {
    try {
      final resp = await http.get(Uri.parse(qrUrl));
      if (resp.statusCode != 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo descargar QR')));
        return;
      }
      final bytes = resp.bodyBytes;
      final pdfBytes = await _buildQrPdf(bytes, sizeMm: 40);

      await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
    } catch (e) {
      if (kDebugMode) debugPrint('Error printing QR: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error imprimiendo QR')));
    }
  }

  Future<void> _saveAndOpenQr(String qrUrl) async {
    final equipoId = widget.equipo['id'] is int ? widget.equipo['id'] as int : int.tryParse(widget.equipo['id']?.toString() ?? '' );
    final path = await _downloadQrToFile(qrUrl, equipoId: equipoId);
    if (path != null) {
      await OpenFile.open(path);
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error guardando QR')));
    }
  }

  // ==== CORRECCIÓN PRINCIPAL: incluir equipo_id y falla_reportada en el body ====
  Future<bool> _enviarCobroToFastApi({
    required int equipoId,
    required double precioFinal,
    required double anticipoCobrado,
    required String tipoPago,
  }) async {
    setState(() => enviando = true);
    try {
      final uri = Uri.parse('$_baseApi/ingreso/ingreso_reparacion/');
      // asegúrate de enviar los campos que el backend espera:
      final clienteNombre = (widget.equipo['cliente_nombre'] ?? widget.equipo['cliente'] ?? '').toString();
      final fallaReportada = (widget.equipo['fallo'] ?? widget.equipo['falla'] ?? widget.equipo['descripcion'] ?? '').toString();

      final body = {
        'equipo_id': equipoId, // campo requerido por el backend
        'cliente_nombre': clienteNombre, // campo requerido por el backend
        'falla_reportada': fallaReportada, // campo requerido por el backend
        'equipo': widget.equipo['modelo'] ?? widget.equipo['marca'] ?? 'Equipo',
        'total_estimado': precioFinal,
        'anticipo': anticipoCobrado,
        'tipo_pago': tipoPago,
        'monto_recibido': anticipoCobrado,
      };

      if (kDebugMode) debugPrint('-> Enviando cobro body: ${json.encode(body)}');

      final resp = await http.post(uri, headers: {'Content-Type': 'application/json'}, body: json.encode(body));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        if (kDebugMode) debugPrint('Cobro success: ${resp.statusCode} ${resp.body}');
        return true;
      } else {
        if (kDebugMode) debugPrint('Cobro failed: ${resp.statusCode} ${resp.body}');
        return false;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error sending payment: $e');
      return false;
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }

  // Muestra modal grande de éxito y luego navega al Home.
  void _showSuccessAndGoHome() {
    if (!mounted) return;

    // Mostrar diálogo modal no dismissible
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return WillPopScope(
          onWillPop: () async => false,
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Animated scale check icon
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.6, end: 1.0),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, scale, _) {
                      return Transform.scale(
                        scale: scale,
                        child: Container(
                          decoration: BoxDecoration(
                            color: kCardColor,
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(18),
                          child: Icon(Icons.check_circle, size: 120 * scale, color: kPrimaryColor),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  Text('Cobro exitoso', style: TextStyle(color: kTextColor, fontSize: 28, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text('Gracias — operación registrada correctamente', style: TextStyle(color: kSecondaryTextColor)),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Después de un breve delay, cerrar modal y navegar al Home.
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      // cerrar el diálogo (usar rootNavigator para asegurarse)
      try {
        Navigator.of(context, rootNavigator: true).pop();
      } catch (_) {}

      // Intentar navegar por nombre a '/home' (ajusta si tu ruta es otra)
      try {
        Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
        return;
      } catch (e) {
        if (kDebugMode) debugPrint('pushNamedAndRemoveUntil("/home") falló: $e');
      }

      // Fallback: pop hasta la primera ruta
      try {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } catch (e) {
        if (kDebugMode) debugPrint('popUntil first failed: $e');
      }
    });
  }

  void _onCobrarPressed() async {
    final precioFinal = double.tryParse(precioController.text.replaceAll(',', '.')) ?? widget.precioSugerido;
    final anticipo = double.tryParse(anticipoController.text.replaceAll(',', '.')) ?? (precioFinal * 0.5);
    final equipoId = widget.equipo['id'] is int ? widget.equipo['id'] as int : int.tryParse(widget.equipo['id']?.toString() ?? '0') ?? 0;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: kCardColor,
        title: const Text('Confirmar cobro', style: TextStyle(color: kPrimaryColor)),
        content: Text('Cobrar \$${anticipo.toStringAsFixed(2)} (anticipo) del equipo #$equipoId ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirmar')),
        ],
      ),
    );

    if (confirmed != true) return;

    final ok = await _enviarCobroToFastApi(equipoId: equipoId, precioFinal: precioFinal, anticipoCobrado: anticipo, tipoPago: 'Efectivo');
    if (ok) {
      if (mounted) {
        // En lugar del snackbar y pop simple, mostramos el modal grande y vamos al home.
        _showSuccessAndGoHome();
      }
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error al registrar cobro')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final qrUrl = _extractQrUrlFromEquipo();
    final cliente = widget.equipo['cliente_nombre'] ?? widget.equipo['cliente'] ?? '';
    final modelo = '${widget.equipo['marca'] ?? ''} ${widget.equipo['modelo'] ?? ''}'.trim();

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Cobro • Minimal', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kPrimaryColor),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Simple header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(cliente, style: const TextStyle(color: kTextColor, fontWeight: FontWeight.w600))),
                const SizedBox(width: 8),
                Text(modelo, style: const TextStyle(color: kSecondaryTextColor)),
              ],
            ),
            const SizedBox(height: 16),

            // QR preview
            Expanded(
              child: Center(
                child: qrUrl != null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // big qr preview
                          SizedBox(height: 200, child: Image.network(qrUrl, errorBuilder: (c, e, st) => const Icon(Icons.qr_code, size: 120, color: Colors.white24))),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () => _saveAndOpenQr(qrUrl),
                                icon: const Icon(Icons.download, color: Colors.black),
                                label: const Text('Guardar', style: TextStyle(color: Colors.black)),
                                style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton.icon(
                                onPressed: () => _printQr(qrUrl),
                                icon: const Icon(Icons.print, color: kPrimaryColor),
                                label: const Text('Imprimir', style: TextStyle(color: kPrimaryColor)),
                                style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white12), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                              ),
                            ],
                          )
                        ],
                      )
                    : const Text('No hay QR para este equipo', style: TextStyle(color: kSecondaryTextColor)),
              ),
            ),

            // Compact cobro card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: kCardColor, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Cobro', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: precioController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: kTextColor, fontSize: 20, fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(border: InputBorder.none, prefixText: '\$', prefixStyle: TextStyle(color: kTextColor)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: anticipoController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: kTextColor),
                    decoration: const InputDecoration(labelText: 'Anticipo (mín 50%)', labelStyle: TextStyle(color: kSecondaryTextColor), prefixIcon: Icon(Icons.attach_money, color: kPrimaryColor)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: enviando ? null : _onCobrarPressed,
                          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: enviando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.0)) : const Text('Cobrar', style: TextStyle(color: Colors.black)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white12), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: const Text('Cancelar', style: TextStyle(color: kTextColor)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
