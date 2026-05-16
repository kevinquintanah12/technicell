// ========== File: buscar_por_camara_page.dart ==========

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'result_dashboard.dart'; // <--- importa la pantalla dividida

// ===== PALETA =====
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kCardColor = Color(0xFF1E1E1E);
const Color kSecondaryTextColor = Color(0xFFB0B0B0);

// ===== CONFIG API =====
const String backendBaseUrl = 'https://technicell-api-1.onrender.com';
const String qrDecodeEndpoint = 'equipos/equipos/qr/decode';
// Endpoint para búsqueda por texto (GET?q=...)
const String textSearchEndpoint = 'equipos/equipos/search';

// =========================
class BuscarPorCamaraPage extends StatefulWidget {
  const BuscarPorCamaraPage({Key? key}) : super(key: key);

  @override
  State<BuscarPorCamaraPage> createState() => _BuscarPorCamaraPageState();
}

class _BuscarPorCamaraPageState extends State<BuscarPorCamaraPage> {
  bool _busy = false;
  File? _ultimaImagen;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Buscar', style: TextStyle(color: kPrimaryColor)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Campo de búsqueda por texto
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (v) => _onSearchText(),
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      hintText: 'Buscar por texto (cliente, ticket, código...)',
                      hintStyle: const TextStyle(color: kSecondaryTextColor),
                      filled: true,
                      fillColor: kCardColor,
                      prefixIcon: const Icon(Icons.search, color: kSecondaryTextColor),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _busy ? null : _onSearchText,
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
                  child: const Icon(Icons.search),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Instrucción y botón de cámara
            const Text(
              'O bien, toma una foto del código o producto.',
              style: TextStyle(color: kSecondaryTextColor),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: 120,
              height: 120,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _busy
                    ? null
                    : () async {
                        final resultPath = await Navigator.of(context).push<String>(
                          MaterialPageRoute(builder: (_) => const CameraCaptureScreen()),
                        );
                        if (resultPath != null) {
                          setState(() => _ultimaImagen = File(resultPath));
                          await _sendAndShow(resultPath);
                        }
                      },
                child: const Icon(Icons.camera_alt, size: 48, color: Colors.black),
              ),
            ),
            const SizedBox(height: 12),
            // NOTE: Se removió la línea que mostraba el nombre/URL de la última foto
          ],
        ),
      ),
    );
  }

  Future<void> _onSearchText() async {
    final q = _searchController.text.trim();
    if (q.isEmpty) return _showSnack('Escribe algo para buscar.');
    setState(() => _busy = true);
    _showLoadingDialog();
    try {
      final result = await _searchByText(q);
      Navigator.of(context).pop(); // cerrar loading
      if (result != null) {
        await _showResultDashboard(result, null);
      } else {
        await _showErrorDialog('No se encontró información para "$q".');
      }
    } catch (e) {
      Navigator.of(context).pop();
      debugPrint('[SEARCH ERROR] $e');
      await _showErrorDialog('No se pudo obtener la información. Verifica tu conexión.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendAndShow(String imagePath) async {
    setState(() => _busy = true);
    _showLoadingDialog();
    try {
      final file = File(imagePath);
      final resp = await _sendImageToDecode(file);
      Navigator.of(context).pop(); // cerramos loading

      if (resp == null) {
        await _showErrorDialog('No se recibió información del servidor.');
        return;
      }

      // Si el backend devolvió un error lógico (e.g. NO_QR), muéstralo de forma amigable con posibilidad de reintento
      if (resp.containsKey('error') && resp['error'] == 'NO_QR') {
        final serverMsg = resp['server_message'] ?? 'No se encontró QR en la imagen.';
        await showDialog(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: kCardColor,
            title: Row(children: const [Icon(Icons.wifi_off, color: kPrimaryColor), SizedBox(width: 8), Text('No se detectó QR', style: TextStyle(color: kPrimaryColor))]),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // muestra la imagen enviada como referencia
                if (_ultimaImagen != null) ...[
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.file(_ultimaImagen!, height: 160)),
                  const SizedBox(height: 8),
                ],
                // Mensaje del servidor (si existe)
                if (serverMsg.isNotEmpty) ...[
                  Text(serverMsg, style: const TextStyle(color: kTextColor)),
                  const SizedBox(height: 8),
                ],
                const Text('Por favor vuelve a tomar la foto asegurándote de que el QR esté centrado y bien iluminado.', style: TextStyle(color: kTextColor)),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    // reabrir la cámara para reintento
                    final newPath = await Navigator.of(context).push<String>(
                      MaterialPageRoute(builder: (_) => const CameraCaptureScreen()),
                    );
                    if (newPath != null) {
                      setState(() => _ultimaImagen = File(newPath));
                      await _sendAndShow(newPath);
                    }
                  },
                  child: const Text('Volver a tomar foto')),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
            ],
          ),
        );
        return;
      }

      // Si llegó información válida, mostramos el dashboard profesional
      await _showResultDashboard(resp, imagePath);
    } catch (e) {
      Navigator.of(context).pop();
      debugPrint('[ERROR] Enviando imagen: $e');
      await _showErrorDialog('No se pudo obtener la información. Verifica tu conexión.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ----------------- BÚSQUEDA POR TEXTO (GET) -----------------
  Future<Map<String, dynamic>?> _searchByText(String q) async {
    final uri = _buildUri('$textSearchEndpoint?q=${Uri.encodeComponent(q)}');
    try {
      debugPrint('[HTTP] GET -> $uri');
      final resp = await http.get(uri).timeout(const Duration(seconds: 30));
      debugPrint('[HTTP] status ${resp.statusCode}');
      debugPrint('[HTTP] body ${resp.body}');
      if (resp.statusCode == 200) {
        final parsed = json.decode(resp.body);
        if (parsed is Map<String, dynamic>) return parsed;
        if (parsed is List && parsed.isNotEmpty && parsed[0] is Map<String, dynamic>) return parsed[0] as Map<String, dynamic>;
        return {'raw': parsed};
      }
      return null;
    } on TimeoutException catch (_) {
      throw Exception('timeout');
    } on SocketException catch (_) {
      throw Exception('socket');
    } catch (e) {
      debugPrint('[TEXT SEARCH ERROR] $e');
      rethrow;
    }
  }

  Future<void> _showResultDashboard(Map<String, dynamic> data, String? imagePath) async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResultDashboardScreen(data: data, imagePath: imagePath)));
  }

  Future<void> _handleMenuAction(String action, Map<String, dynamic> data) async {
    switch (action) {
      case 'ver':
        await _showFullDetailsDialog(data);
        break;
      case 'editar':
        _showSnack('Acción editar (implementar según tu flujo).');
        break;
      case 'marcar':
        _showSnack('Marcado como entregado (simulado).');
        break;
      case 'copiar':
        final code = _extractPossibleCode(data) ?? '';
        if (code.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: code));
          _showSnack('Código copiado.');
        } else {
          _showSnack('No se encontró código para copiar.');
        }
        break;
      case 'compartir':
        _showSnack('Compartir (implementar según plataforma).');
        break;
      default:
        _showSnack('Acción no reconocida.');
    }
  }

  Future<void> _showFullDetailsDialog(Map<String, dynamic> data) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kCardColor,
        title: Row(children: const [Icon(Icons.info, color: kPrimaryColor), SizedBox(width: 8), Text('Detalles completos', style: TextStyle(color: kPrimaryColor))]),
        content: SingleChildScrollView(child: Text(const JsonEncoder.withIndent('  ').convert(data), style: const TextStyle(fontFamily: 'monospace', color: kTextColor))),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
      ),
    );
  }

  String? _extractPossibleCode(Map<String, dynamic> jsonObj) {
    final lowerKeys = jsonObj.keys.map((k) => k.toLowerCase()).toList();
    if (lowerKeys.contains('codigo') && jsonObj['codigo'] != null) return jsonObj['codigo'].toString();
    if (lowerKeys.contains('codigo_qr') && jsonObj['codigo_qr'] != null) return jsonObj['codigo_qr'].toString();
    if (lowerKeys.contains('id') && jsonObj['id'] != null) return jsonObj['id'].toString();
    if (lowerKeys.contains('ticket') && jsonObj['ticket'] != null) return jsonObj['ticket'].toString();
    for (final k in ['equipo_id', 'ticket_id', 'pk']) {
      if (jsonObj.containsKey(k) && jsonObj[k] != null) return jsonObj[k].toString();
    }
    return null;
  }

  // ----------------- Envío al backend (multipart) -----------------
  Uri _buildUri(String endpoint) {
    // Normaliza base
    final base = backendBaseUrl.endsWith('/') ? backendBaseUrl.substring(0, backendBaseUrl.length - 1) : backendBaseUrl;
    // Asegura que endpoint empieza con '/'
    final ep = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final full = '$base$ep';
    debugPrint('[HTTP] Construyendo URI: $full');
    return Uri.parse(full);
  }

  Future<Map<String, dynamic>?> _sendImageToDecode(File imageFile) async {
    final uri = _buildUri(qrDecodeEndpoint);

    // DEBUG extra para confirmar que envías la imagen correcta:
    debugPrint("[API] Enviando archivo path: ${imageFile.path}");
    try {
      final len = await imageFile.length();
      debugPrint("[API] Tamaño archivo: $len bytes");
    } catch (_) {
      debugPrint("[API] No se pudo leer tamaño de archivo");
    }

    // opcional: mostrar primeros bytes para comprobar cambio de imagen
    try {
      final bytes = await imageFile.readAsBytes();
      final preview = bytes.length > 16 ? bytes.sublist(0, 16) : bytes;
      debugPrint("[API] Primeros bytes (preview): $preview");
    } catch (_) {
      debugPrint("[API] No se pudo leer bytes para preview");
    }

    try {
      debugPrint('[API] POST -> $uri');
      final request = http.MultipartRequest('POST', uri);

      // Anti-cache / identificador único por request
      request.fields['_ts'] = DateTime.now().millisecondsSinceEpoch.toString();
      request.headers['Cache-Control'] = 'no-cache';

      final filename = p.basename(imageFile.path);
      final ext = filename.split('.').last.toLowerCase();
      final mimeSub = (ext == 'png') ? 'png' : (ext == 'webp' ? 'webp' : 'jpeg');

      // IMPORTANTE: verifica que el backend espere 'file' como nombre del campo.
      final filePart = await http.MultipartFile.fromPath(
        'file',
        imageFile.path,
        filename: filename,
        contentType: MediaType('image', mimeSub),
      );
      request.files.add(filePart);

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final resp = await http.Response.fromStream(streamed);

      debugPrint('[API] status ${resp.statusCode}');
      debugPrint('[API] body ${resp.body}');

      if (resp.statusCode == 200) {
        final parsed = json.decode(resp.body);
        if (parsed is Map<String, dynamic>) return parsed;
        if (parsed is List && parsed.isNotEmpty && parsed[0] is Map<String, dynamic>) return parsed[0] as Map<String, dynamic>;
        return {'raw': parsed};
      }

      // Si el servidor responde 404 con mensaje explicativo, devolvemos un mapa con error lógico
      if (resp.statusCode == 404) {
        try {
          final parsed = json.decode(resp.body);
          final detail = parsed is Map && parsed.containsKey('detail') ? parsed['detail'].toString() : resp.body;
          return {'error': 'NO_QR', 'server_message': detail};
        } catch (_) {
          return {'error': 'NO_QR', 'server_message': resp.body};
        }
      }

      // Otros errores: rethrow para que el catch superior los maneje
      throw Exception('status ${resp.statusCode} - body: ${resp.body}');
    } on TimeoutException catch (_) {
      throw Exception('timeout');
    } on SocketException catch (_) {
      throw Exception('socket');
    } catch (e, st) {
      debugPrint('[API ERROR] ${e.toString()} ${st.toString()}');
      rethrow;
    }
  }

  // ----------------- Método para mostrar errores -----------------
  Future<void> _showErrorDialog(String message) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kCardColor,
        title: Row(
          children: const [
            Icon(Icons.error, color: kPrimaryColor),
            SizedBox(width: 8),
            Text('Error', style: TextStyle(color: kPrimaryColor)),
          ],
        ),
        content: SingleChildScrollView(
          child: Text(message, style: const TextStyle(color: kTextColor)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
        ],
      ),
    );
  }
}

// =========================
// Pantalla de captura: preview cuadrado, toma manual, devuelve la ruta del archivo capturado.
// No existe detección automática, ni streams, ni procesamiento en vivo.
class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({Key? key}) : super(key: key);

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _initialized = false;
  bool _taking = false;
  final ImagePicker _picker = ImagePicker();
  List<CameraDescription> _cameras = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _controller?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (kIsWeb) return; // en web fallback a image_picker
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      final cam = _cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => _cameras.first);
      _controller = CameraController(cam, ResolutionPreset.medium, enableAudio: false);
      await _controller!.initialize();
      if (mounted) setState(() => _initialized = true);
    } catch (e) {
      debugPrint('[CAM INIT ERROR] $e');
      // no crash: dejamos initialized false y el UI mostrará fallback info
    }
  }

  Future<String?> _takePicture() async {
    final filename = 'cap_${DateTime.now().millisecondsSinceEpoch}.jpg'; // <-- interpolación correcta

    if (kIsWeb) {
      final XFile? picked = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
      if (picked == null) return null;
      final saved = await _saveXFileToFile(picked, filename);
      return saved.path;
    }

    if (_controller != null && _initialized) {
      try {
        setState(() => _taking = true);
        final XFile file = await _controller!.takePicture();
        final saved = await _saveXFileToFile(file, filename);
        return saved.path;
      } catch (e) {
        debugPrint('[TAKE PIC ERROR] $e');
        return null;
      } finally {
        setState(() => _taking = false);
      }
    } else {
      // Fallback: usar image_picker
      final XFile? picked = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
      if (picked == null) return null;
      final saved = await _saveXFileToFile(picked, filename);
      return saved.path;
    }
  }

  Future<File> _saveXFileToFile(XFile xfile, String filename) async {
    final bytes = await xfile.readAsBytes();
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, filename);
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    debugPrint('[CAM] Imagen guardada en: $path (bytes: ${bytes.length})');
    return file;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Capturar imagen', style: TextStyle(color: kPrimaryColor)),
        iconTheme: const IconThemeData(color: kPrimaryColor),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            Expanded(child: _buildPreview()),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.camera_alt),
                  label: Text(_taking ? 'Tomando...' : 'Tomar foto'),
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
                  onPressed: _taking
                      ? null
                      : () async {
                          final path = await _takePicture();
                          if (path == null) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se tomó la foto')));
                            return;
                          }
                          Navigator.of(context).pop(path);
                        },
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview() {
    if (kIsWeb) {
      return const Center(child: Text('La vista previa no está disponible en Web. Se abrirá la cámara del sistema.'));
    }

    if (_controller == null || !_initialized) {
      return Center(child: Text('Presiona "Tomar foto" para abrir la cámara', style: TextStyle(color: kSecondaryTextColor)));
    }

    return LayoutBuilder(builder: (context, constraints) {
      // Tomamos el lado menor para el cuadrado y centramos
      final side = (constraints.maxWidth < constraints.maxHeight) ? constraints.maxWidth : constraints.maxHeight;
      final displaySide = side * 0.92; // algo de padding
      return Center(
        child: SizedBox(
          width: displaySide,
          height: displaySide,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: CameraPreview(_controller!),
          ),
        ),
      );
    });
  }
}

// ========== File: result_dashboard_screen.dart ==========
