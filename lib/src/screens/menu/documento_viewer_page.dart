import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart'; // <- para imprimir

const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;

class DocumentoViewerPage extends StatefulWidget {
  final String titulo;
  final int equipoId; // ID del equipo para construir el ticket

  const DocumentoViewerPage({
    Key? key,
    required this.titulo,
    required this.equipoId,
  }) : super(key: key);

  @override
  State<DocumentoViewerPage> createState() => _DocumentoViewerPageState();
}

class _DocumentoViewerPageState extends State<DocumentoViewerPage> {
  PdfController? _pdfController;
  bool loading = true;
  String? error;
  String? _localPath; // ruta local del PDF (para imprimir/reabrir)

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      const String _baseApi = 'https://technicell-api-1.onrender.com';

      // Nombre del ticket basado únicamente en el ID
      final ticketFileName = 'ticket_ingreso_reparacion_${widget.equipoId}.pdf';

      // Carpeta local para almacenar PDFs
      final dir = await getApplicationDocumentsDirectory();
      final localPath = '${dir.path}/$ticketFileName';
      _localPath = localPath;

      // 1) Abrir local si existe
      if (File(localPath).existsSync()) {
        _pdfController = PdfController(
          document: PdfDocument.openFile(localPath),
        );
        setState(() => loading = false);
        return;
      }

      // 2) Descargar desde el servidor
      final endpoint = '$_baseApi/ingreso/ingreso_reparacion/ticket/$ticketFileName';
      debugPrint('Descargando ticket desde: $endpoint');

      final res = await http.get(Uri.parse(endpoint));

      if (res.statusCode != 200) {
        setState(() {
          error = 'Error al cargar PDF del servidor: ${res.statusCode}';
          loading = false;
        });
        return;
      }

      final Uint8List bytes = res.bodyBytes;
      if (bytes.isEmpty) {
        setState(() {
          error = 'El PDF descargado está vacío.';
          loading = false;
        });
        return;
      }

      // Guardar PDF localmente
      final file = File(localPath);
      await file.writeAsBytes(bytes, flush: true);
      debugPrint('Ticket guardado en: $localPath');

      // Abrir PDF desde archivo guardado (PdfController para Windows)
      _pdfController = PdfController(
        document: PdfDocument.openFile(localPath),
      );

      setState(() => loading = false);
    } catch (e, st) {
      debugPrint('Error cargando PDF: $e\n$st');
      setState(() {
        error = 'Error al cargar PDF: $e';
        loading = false;
      });
    }
  }

  Future<void> _printPdf() async {
    if (_localPath == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Archivo no disponible para imprimir')));
      return;
    }

    final file = File(_localPath!);
    if (!file.existsSync()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Archivo local no encontrado')));
      return;
    }

    try {
      final bytes = await file.readAsBytes();

      // Muestra el diálogo de impresión nativo y envía los bytes
      // Nota: no tipamos el parámetro 'format' para evitar el error de clase no encontrada.
      await Printing.layoutPdf(
        onLayout: (format) async {
          return bytes;
        },
      );

      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impresión solicitada')));
    } catch (e) {
      debugPrint('Error imprimiendo PDF: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al imprimir: $e')));
    }
  }

  @override
  void dispose() {
    _pdfController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canPrint = !loading && error == null && _localPath != null && File(_localPath!).existsSync();

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(widget.titulo, style: const TextStyle(color: kTextColor)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kTextColor),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Imprimir',
            onPressed: canPrint ? _printPdf : null,
            color: canPrint ? kTextColor : kTextColor.withOpacity(0.4),
          ),
        ],
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        error!,
                        style: const TextStyle(color: kTextColor),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : (_pdfController == null
                    ? const Center(child: CircularProgressIndicator())
                    : PdfView(controller: _pdfController!)),
      ),
      // además, un FloatingActionButton opcional para imprimir rápido
      floatingActionButton: canPrint
          ? FloatingActionButton(
              backgroundColor: kPrimaryColor,
              foregroundColor: Colors.black,
              onPressed: _printPdf,
              child: const Icon(Icons.print),
            )
          : null,
    );
  }
}
