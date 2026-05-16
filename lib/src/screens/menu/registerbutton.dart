// register_page.dart (archivo completo corregido)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:camera_windows/camera_windows.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'pattern_lock_custom.dart';
import 'marcas.dart';
import './cobroequipo.dart';

const Color kPrmaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kFieldBg = Color(0xFF2C2C2C);
const Color kFieldText = Colors.white;
const Color kHintColor = Color(0xFF888888);

class RegisterPage extends StatefulWidget {
  const RegisterPage({Key? key}) : super(key: key);
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> with WidgetsBindingObserver {
  final String baseUrl = 'https://technicell-api-1.onrender.com';
  final _formKey = GlobalKey<FormState>();

  final _clienteNombreCtrl = TextEditingController();
  final _clienteNumeroCtrl = TextEditingController();
  final _clienteCorreoCtrl = TextEditingController();

  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _falloCtrl = TextEditingController();
  final _observCtrl = TextEditingController();
  final _claveCtrl = TextEditingController();
  final _imeiCtrl = TextEditingController();
  final _articuloCtrl = TextEditingController();

  String _tipoClave = 'PIN';
  List<String> articulos = [];
  bool _loading = false;
  String _loadingMessage = 'Guardando...';

  // <-- CORRECCIÓN: guardamos el patrón como String para evitar errores de tipo
  String _patron = '';
  // -----------------------------------------------------------------------
  File? _imagenTelefono;
  int? _lastEquipoId;

  final ImagePicker _picker = ImagePicker();

  CameraController? _cameraController;
  bool _cameraInitialized = false;
  bool _cameraError = false;
  bool _cameraDisposing = false;
  bool _cameraBusy = false; // lock for camera operations
  List<CameraDescription> _availableCameras = [];
  bool _isTakingPhotos = false;
  List<String> _lastSavedPhotoPaths = [];
  bool _readyForPhotos = false;

  // --- Countdown / aviso antes de cada captura ---
  bool _showCaptureCountdown = false;
  int _countdownNumber = 0;
  String _countdownLabel = '';
  // ------------------------------------------------

  final Map<String, Map<String, dynamic>> falloGroups = {
    'Pantalla': {
      'subfallos': ['No enciende', 'Pantalla rota', 'Manchas', 'Touch no responde'],
      'precio': 1500
    },
    'Batería': {
      'subfallos': ['No carga', 'Se descarga rápido', 'Batería hinchada'],
      'precio': 800
    },
    'Botones y puertos': {
      'subfallos': ['Botón encendido', 'Volumen', 'Puerto de carga suelto', 'Jack audio'],
      'precio': 600
    },
    'Software / Sistema': {
      'subfallos': ['Fallo arranque', 'Actualización', 'Limpieza software', 'Virus / Malware'],
      'precio': 400
    },
    'Cámara': {
      'subfallos': ['No enfoca', 'Manchas en lente', 'Cámara rota'],
      'precio': 900
    },
    'Otros': {
      'subfallos': ['Diagnóstico general', 'Revisión de componentes'],
      'precio': 300
    }
  };

  String? _selectedFalloGroup;
  int? _calculatedPrice;

  String safe(String? s) => (s ?? '').toString();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _clienteNombreCtrl.dispose();
    _clienteNumeroCtrl.dispose();
    _clienteCorreoCtrl.dispose();
    _marcaCtrl.dispose();
    _modeloCtrl.dispose();
    _falloCtrl.dispose();
    _observCtrl.dispose();
    _claveCtrl.dispose();
    _imeiCtrl.dispose();
    _articuloCtrl.dispose();

    _disposeCameraSafe();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _disposeCameraSafe();
      if (mounted) setState(() => _cameraInitialized = false);
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera();
    }
  }

  Future<void> _disposeCameraSafe() async {
    if (_cameraController == null) return;
    try {
      _cameraDisposing = true;
      await _cameraController?.dispose();
    } catch (_) {}
    _cameraController = null;
    _cameraDisposing = false;
    if (mounted) setState(() => _cameraInitialized = false);
  }

  // Initialize available cameras and start back camera.
  Future<void> _initializeCamera() async {
    try {
      if (kIsWeb) return;
      if (Platform.isWindows) {
        // camera_windows has a registerWith for some setups; ignore errors
        try {
          CameraWindows.registerWith();
        } catch (_) {}
      }
      _availableCameras = await availableCameras();
      if (_availableCameras.isNotEmpty) {
        await _startCamera(CameraLensDirection.back);
      } else {
        if (mounted) setState(() => _cameraError = true);
      }
    } catch (e) {
      debugPrint('Error inicializando cámaras: $e');
      if (mounted) setState(() => _cameraError = true);
    }
  }

  // Start camera safely with a simple lock to avoid concurrent operations and avoid using disposed controllers.
  Future<void> _startCamera(CameraLensDirection preferredLens) async {
    if (kIsWeb) return;
    if (_cameraBusy) return;
    _cameraBusy = true;
    try {
      if (_availableCameras.isEmpty) _availableCameras = await availableCameras();

      CameraDescription? cam;
      try {
        cam = _availableCameras.firstWhere((c) => c.lensDirection == preferredLens);
      } catch (_) {
        if (_availableCameras.isNotEmpty) cam = _availableCameras.first;
      }

      if (cam == null) {
        if (mounted) setState(() => _cameraError = true);
        return;
      }

      // If there is already an initialized controller for the same camera, reuse it.
      try {
        if (_cameraController != null && _cameraController!.value.isInitialized) {
          final desc = _cameraController!.description;
          if (desc.lensDirection == cam.lensDirection && desc.name == cam.name) {
            if (mounted) setState(() {
              _cameraInitialized = true;
              _cameraError = false;
            });
            return;
          }
        }
      } catch (_) {
        // proceed to recreate
      }

      await _disposeCameraSafe();
      if (mounted) setState(() => _cameraInitialized = false);

      _cameraController = CameraController(cam, ResolutionPreset.medium, enableAudio: false);

      // Initialize and handle CameraException gracefully.
      try {
        await _cameraController!.initialize();
        if (mounted) setState(() {
          _cameraInitialized = true;
          _cameraError = false;
        });
      } catch (e) {
        debugPrint('Camera initialize failed: $e');
        await _disposeCameraSafe();
        if (mounted) setState(() => _cameraError = true);
      }
    } catch (e, st) {
      debugPrint('Error en _startCamera: $e\n$st');
      if (mounted) setState(() => _cameraError = true);
    } finally {
      _cameraBusy = false;
    }
  }

  void _addArticulo() {
    final text = safe(_articuloCtrl.text).trim();
    if (text.isEmpty) return;
    if (mounted) setState(() {
      articulos.add(text);
      _articuloCtrl.clear();
    });
  }

  void _removeArticulo(int index) {
    if (mounted) setState(() => articulos.removeAt(index));
  }

  String _mimeFromExt(String filename) {
    final ext = filename.split('.').last.toLowerCase();
    if (ext == 'png') return 'png';
    if (ext == 'webp') return 'webp';
    if (ext == 'gif') return 'gif';
    return 'jpeg';
  }

  // Helper to show snackbars safely
  void _showSnack(String message, {Duration duration = const Duration(seconds: 2)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: duration));
  }

  // Loading helper
  void _setLoading(bool v, {String? message}) {
    if (!mounted) return;
    setState(() {
      _loading = v;
      if (message != null) _loadingMessage = message;
      else if (!v) _loadingMessage = 'Guardando...';
    });
  }

  // Error dialog with optional retry
  Future<void> _showErrorDialog(String title, String message, {bool allowRetry = false}) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1B1B),
          title: Text(title, style: const TextStyle(color: kPrmaryColor)),
          content: SingleChildScrollView(child: Text(message, style: const TextStyle(color: kTextColor))),
          actions: [
            TextButton(
              onPressed: () {
                // copy
                Clipboard.setData(ClipboardData(text: message));
                Navigator.of(context).pop();
                _showSnack('Detalles copiados al portapapeles');
              },
              child: const Text('Copiar detalles'),
            ),
            if (allowRetry)
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  // El llamador puede reintentar llamando a la función correspondiente.
                },
                child: const Text('Cerrar / Reintentar'),
              )
            else
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
          ],
        );
      },
    );
  }

  // Confirmación antes de cada captura (devuelve true si el usuario acepta)
  Future<bool> _confirmBeforeCapture(String sideLabel) async {
    if (!mounted) return false;
    final r = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1B1B1B),
          title: Text('Preparar foto $sideLabel', style: const TextStyle(color: kPrmaryColor)),
          content: Text('¿Listo para tomar la foto $sideLabel? Se mostrará un contador de 3 segundos.', style: const TextStyle(color: kTextColor)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kPrmaryColor),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Aceptar', style: TextStyle(color: Colors.black)),
            ),
          ],
        );
      },
    );
    return r == true;
  }

  // Upload two photos using your backend multipart endpoint (recommended for Desktop)
  Future<bool> _uploadTwoPhotosToUltimo({required File frontFile, required File backFile}) async {
    try {
      final uri = Uri.parse('$baseUrl/equipos/equipos/fotos/ultimo');
      final request = http.MultipartRequest('POST', uri);

      final frontName = path.basename(frontFile.path);
      final frontMime = _mimeFromExt(frontName);
      final frontPart = await http.MultipartFile.fromPath(
        'front',
        frontFile.path,
        filename: frontName,
        contentType: MediaType('image', frontMime),
      );

      final backName = path.basename(backFile.path);
      final backMime = _mimeFromExt(backName);
      final backPart = await http.MultipartFile.fromPath(
        'back',
        backFile.path,
        filename: backName,
        contentType: MediaType('image', backMime),
      );

      request.files.add(frontPart);
      request.files.add(backPart);

      final streamedResp = await request.send().timeout(const Duration(seconds: 60));
      final resp = await http.Response.fromStream(streamedResp);

      debugPrint('upload two resp: ${resp.statusCode} ${resp.body}');
      return (resp.statusCode == 200 || resp.statusCode == 201);
    } on TimeoutException catch (e) {
      debugPrint('Timeout en upload: $e');
      return false;
    } on SocketException catch (e) {
      debugPrint('SocketException en upload: $e');
      return false;
    } catch (e, st) {
      debugPrint('Error en _uploadTwoPhotosToUltimo: $e\n$st');
      return false;
    } finally {
      if (mounted) setState(() => _loadingMessage = 'Guardando...');
    }
  }

  Future<File> _saveBytesToFileFromBytes(Uint8List bytes, String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    final filePath = path.join(dir.path, filename);
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<File> _saveXFileToFile(XFile xfile, String filename) async {
    final bytes = await xfile.readAsBytes();
    return await _saveBytesToFileFromBytes(bytes, filename);
  }

  /// Choose upload strategy here. For Desktop (Windows) we use backend multipart.
  Future<bool> _uploadPhotos({required File front, required File back}) async {
    // Use backend endpoint by default (works on Windows, Android, iOS)
    return await _uploadTwoPhotosToUltimo(frontFile: front, backFile: back);
  }

  // Countdown helper: shows overlay + haptic + click sound
  Future<void> _startCaptureCountdown(int seconds, String label) async {
    if (seconds <= 0) return;
    if (!mounted) return;

    setState(() {
      _showCaptureCountdown = true;
      _countdownNumber = seconds;
      _countdownLabel = label;
    });

    for (int i = seconds; i > 0; i--) {
      if (!mounted) break;
      setState(() => _countdownNumber = i);

      // pequeño click sonoro (si la plataforma soporta) y háptico para dar feedback
      try {
        SystemSound.play(SystemSoundType.click);
        HapticFeedback.mediumImpact();
      } catch (_) {}

      await Future.delayed(const Duration(seconds: 1));
    }

    if (!mounted) return;
    setState(() {
      _showCaptureCountdown = false;
      _countdownNumber = 0;
      _countdownLabel = '';
    });

    // una micro-pausa para evitar solapamientos con la acción de captura
    await Future.delayed(const Duration(milliseconds: 150));
  }

  // Take two photos (back then front), save locally and upload if ready.
  Future<void> _takeTwoPhotosAndSaveAndUpload({bool showFeedback = true}) async {
    if (_isTakingPhotos) return;
    if (kIsWeb) {
      if (showFeedback) _showSnack('Captura no soportada en web por ahora.');
      return;
    }

    _isTakingPhotos = true;
    _lastSavedPhotoPaths.clear();

    try {
      final lenses = [CameraLensDirection.back, CameraLensDirection.front];
      File? backSaved;
      File? frontSaved;

      for (final lens in lenses) {
        final sideTexto = lens == CameraLensDirection.back ? 'trasera' : 'frontal';

        // pedir confirmación al usuario antes del countdown
        final accepted = await _confirmBeforeCapture(sideTexto);
        if (!accepted) {
          debugPrint('Usuario canceló la captura de $sideTexto');
          // Abortamos toda la secuencia cuando el usuario cancela
          break;
        }

        CameraDescription? cam;
        try {
          cam = _availableCameras.firstWhere((c) => c.lensDirection == lens);
        } catch (_) {
          if (_availableCameras.isNotEmpty) cam = _availableCameras.first;
        }
        if (cam == null) {
          debugPrint('No camera found for lens $lens');
          continue;
        }

        // avoid concurrent ops
        while (_cameraBusy) await Future.delayed(const Duration(milliseconds: 100));
        _cameraBusy = true;

        try {
          // Dispose previous controller then create new for selected lens
          await _disposeCameraSafe();
          _cameraController = CameraController(cam, ResolutionPreset.high, enableAudio: false);

          try {
            await _cameraController!.initialize();
            if (mounted) setState(() => _cameraInitialized = true);
          } catch (e) {
            debugPrint('Failed to initialize camera for lens $lens: $e');
            await _disposeCameraSafe();
            continue;
          }

          // small delay to stabilize
          await Future.delayed(const Duration(milliseconds: 250));

          if (_cameraController == null || !_cameraController!.value.isInitialized) {
            debugPrint('Camera controller not initialized for lens $lens');
            continue;
          }

          // take picture
          try {
            if (_cameraController!.value.isTakingPicture) {
              await Future.delayed(const Duration(milliseconds: 200));
              if (_cameraController!.value.isTakingPicture) {
                debugPrint('Controller busy, skipping capture for $lens');
                continue;
              }
            }

            // --- Antes de capturar, aviso + countdown ---
            try {
              await _startCaptureCountdown(3, "Acomoda el teléfono — foto $sideTexto");
            } catch (e) {
              debugPrint('Countdown failed: $e');
            }

            final XFile picture = await _cameraController!.takePicture();
            final timestamp = DateTime.now().millisecondsSinceEpoch;
            final side = lens == CameraLensDirection.back ? 'trasera' : 'frontal';
            final filename = 'equipo_${timestamp}_$side.jpg';
            final savedFile = await _saveXFileToFile(picture, filename);

            _lastSavedPhotoPaths.add(savedFile.path);
            if (mounted) setState(() => _imagenTelefono = savedFile);

            if (lens == CameraLensDirection.back) backSaved = savedFile;
            else frontSaved = savedFile;

            // little delay between captures
            await Future.delayed(const Duration(milliseconds: 300));
          } catch (e) {
            debugPrint('Error taking picture for lens $lens: $e');
            continue;
          } finally {
            // try to restore preview controller to back camera after each capture
            try {
              await _startCamera(CameraLensDirection.back);
            } catch (_) {}
          }
        } finally {
          _cameraBusy = false;
        }
      } // end for

      // Si tenemos ambas fotos y estamos listos para subir
      if (_readyForPhotos && backSaved != null && frontSaved != null) {
        if (showFeedback) _showSnack('Subiendo fotos (front + back)...', duration: const Duration(seconds: 4));
        if (mounted) _setLoading(true, message: 'Subiendo fotos...');
        try {
          final ok = await _uploadPhotos(front: frontSaved, back: backSaved);
          if (mounted) {
            if (ok) {
              if (showFeedback) _showSnack('Fotos enviadas correctamente.');
              setState(() => _readyForPhotos = false);
            } else {
              if (showFeedback) _showSnack('Error al enviar las fotos. Se quedaron guardadas localmente.', duration: const Duration(seconds: 4));
            }
          }
        } finally {
          if (mounted) _setLoading(false);
        }
      } else {
        if (showFeedback) _showSnack('Fotos guardadas localmente. (No se enviaron)');
      }
    } catch (e, st) {
      debugPrint('Error tomando fotos: $e\n$st');
      if (mounted && showFeedback) _showSnack('Error al tomar fotos: $e');
    } finally {
      _isTakingPhotos = false;
    }
  }

  Future<void> _pickImage() async {
    try {
      if (kIsWeb) {
        final picked = await _picker.pickImage(source: ImageSource.gallery);
        if (picked != null && mounted) _showSnack('Imagen seleccionada (web). Previsualización no disponible.');
        return;
      }

      if (Platform.isWindows && _cameraController != null && _cameraInitialized && !_cameraError) {
        final XFile picture = await _cameraController!.takePicture();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final filename = 'equipo_${timestamp}_win.jpg';
        final saved = await _saveXFileToFile(picture, filename);
        if (mounted) setState(() => _imagenTelefono = saved);
        _lastSavedPhotoPaths.add(saved.path);
      } else {
        final picked = await _picker.pickImage(source: ImageSource.camera);
        if (picked != null) {
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final filename = 'equipo_${timestamp}_pick.jpg';
          final saved = await _saveBytesToFileFromBytes(await picked.readAsBytes(), filename);
          if (mounted) setState(() => _imagenTelefono = saved);
          _lastSavedPhotoPaths.add(saved.path);
        }
      }

      if (_readyForPhotos && _lastSavedPhotoPaths.length >= 2) {
        final int n = _lastSavedPhotoPaths.length;
        final frontFile = File(_lastSavedPhotoPaths[n - 1]);
        final backFile = File(_lastSavedPhotoPaths[n - 2]);
        _showSnack('Subiendo 2 fotos guardadas (front + back)...', duration: const Duration(seconds: 4));
        if (mounted) _setLoading(true, message: 'Subiendo fotos...');
        try {
          final ok = await _uploadPhotos(front: frontFile, back: backFile);
          if (mounted) {
            if (ok) {
              _showSnack('Fotos enviadas correctamente.');
              setState(() => _readyForPhotos = false);
            } else {
              _showSnack('Error al enviar las fotos. Se quedaron guardadas localmente.', duration: const Duration(seconds: 4));
            }
          }
        } finally {
          if (mounted) _setLoading(false);
        }
      } else {
        _showSnack('Imagen guardada localmente. Para enviar en lote, se requieren 2 fotos y crear el equipo primero.');
      }
    } catch (e, st) {
      debugPrint('Error en _pickImage: $e\n$st');
      if (mounted) _showSnack('No se pudo obtener la imagen: $e');
    }
  }

  void _onFalloGroupChanged(String? group) {
    if (!mounted) return;
    setState(() {
      _selectedFalloGroup = group;
      if (group != null && falloGroups.containsKey(group)) {
        _calculatedPrice = falloGroups[group]!['precio'] as int?;
        _falloCtrl.text = safe(group);
      } else {
        _calculatedPrice = null;
      }
    });
  }

  // ----- NUEVAS FUNCIONES PARA EL PATRÓN (robustas) -----
  int _patternPointCount(String? patron) {
    if (patron == null || patron.trim().isEmpty) return 0;

    if (patron.contains(',')) {
      return patron.split(',').where((e) => e.trim().isNotEmpty).length;
    }

    if (patron.contains('-')) {
      return patron.split('-').where((e) => e.trim().isNotEmpty).length;
    }

    return 0;
  }

  String _normalizePatternToDash(String patternStr) {
    final p = (patternStr ?? '').toString().trim();
    if (p.isEmpty) return '';
    if (p.contains(',')) {
      return p.split(',').where((s) => s.trim().isNotEmpty).join('-');
    }
    if (RegExp(r'^\d+$').hasMatch(p)) {
      return p.split('').join('-');
    }
    // Extraer dígitos y unirlos
    final digits = RegExp(r'\d+').allMatches(p).map((m) => m.group(0)!).toList();
    if (digits.isNotEmpty) return digits.join('-');
    // Fallback: reemplazar separadores por '-'
    return p.replaceAll(RegExp(r'[^0-9A-Za-z]+'), '-');
  }
  // -------------------------------------------------------

  // ----------------- Validación centralizada de clave -----------------
  bool _validarClaveSegunTipo(String? clave) {
    switch (_tipoClave) {
      case 'Patrón':
        final count = _patternPointCount(clave);
        return count >= 4;
      case 'PIN':
        return clave != null && RegExp(r'^\d+$').hasMatch(clave);
      case 'Contraseña':
        return clave != null && clave.length >= 6;
      default:
        return true;
    }
  }

  // --------- Helpers robustos para parsear respuesta del backend ----------
  // Intenta extraer un id entero de una estructura dinámica (Map, List, String, int)
  int? _extractEquipoId(dynamic obj) {
    try {
      if (obj == null) return null;
      // si es int
      if (obj is int) return obj;
      // si es num
      if (obj is num) return obj.toInt();
      // si es string que contiene número
      if (obj is String) {
        final s = obj.trim();
        final n = int.tryParse(s);
        if (n != null) return n;
      }
      // si es Map -> busca claves comunes
      if (obj is Map) {
        final lowerKeys = obj.keys.map((k) => k.toString().toLowerCase()).toList();
        final Map<String, dynamic> map = {};
        obj.forEach((k, v) => map[k.toString().toLowerCase()] = v);

        final candidates = ['id', 'equipo_id', 'equipoid', 'pk', 'id_equipo', 'item_id'];
        for (final c in candidates) {
          if (map.containsKey(c)) {
            final v = map[c];
            final res = _extractEquipoId(v);
            if (res != null) return res;
          }
        }

        // keys with nested objects like 'data', 'result', 'equipo', 'payload'
        final nestedKeys = ['data', 'result', 'equipo', 'payload', 'response', 'item'];
        for (final nk in nestedKeys) {
          if (map.containsKey(nk)) {
            final v = map[nk];
            final res = _extractEquipoId(v);
            if (res != null) return res;
          }
        }

        // si no, recorrer todos los valores en busca de un entero
        for (final v in map.values) {
          final res = _extractEquipoId(v);
          if (res != null) return res;
        }
      }

      // si es List -> iterar
      if (obj is List) {
        for (final v in obj) {
          final res = _extractEquipoId(v);
          if (res != null) return res;
        }
      }
    } catch (e) {
      debugPrint('Error in _extractEquipoId: $e');
    }
    return null;
  }

  // Extrae un string de forma segura de una estructura dinámica (busca recursivamente la key)
  String? _extractStringByKey(dynamic obj, String key) {
    try {
      if (obj == null) return null;
      if (obj is String) return obj;
      if (obj is Map) {
        final lowerKey = key.toLowerCase();
        final map = <String, dynamic>{};
        obj.forEach((k, v) => map[k.toString().toLowerCase()] = v);
        if (map.containsKey(lowerKey)) {
          final v = map[lowerKey];
          if (v == null) return null;
          if (v is String) return v;
          if (v is num) return v.toString();
        }
        // buscar en claves comunes (data, result, equipo, payload)
        final nested = ['data', 'result', 'equipo', 'payload', 'response', 'item'];
        for (final n in nested) {
          if (map.containsKey(n)) {
            final found = _extractStringByKey(map[n], key);
            if (found != null) return found;
          }
        }
        // recorrer valores
        for (final v in map.values) {
          final found = _extractStringByKey(v, key);
          if (found != null) return found;
        }
      }
      if (obj is List) {
        for (final v in obj) {
          final found = _extractStringByKey(v, key);
          if (found != null) return found;
        }
      }
    } catch (e) {
      debugPrint('Error in _extractStringByKey: $e');
    }
    return null;
  }
  // -----------------------------------------------------------------------

  Future<void> _submit() async {
    if (_loading) return; // evitar doble envío
    if (!_formKey.currentState!.validate()) {
      _showSnack('Por favor revisa los campos requeridos');
      return;
    }
    _setLoading(true, message: 'Guardando registro...');

    try {
      // Si tipo = Patrón, normalizamos el patrón a "0-4-8-6"
      String? clave;
      if (_tipoClave == 'Patrón') {
        final puntos = _patternPointCount(_patron);
        if (puntos >= 4) {
          clave = _normalizePatternToDash(_patron);
        } else {
          clave = null;
        }
      } else if (_tipoClave != 'Patrón' && safe(_claveCtrl.text).isNotEmpty) {
        clave = safe(_claveCtrl.text).trim();
      }

      if (!_validarClaveSegunTipo(clave)) {
        if (clave == null || !_validarClaveSegunTipo(clave)) {
          if (!mounted) return;

          String mensaje;
          if (_tipoClave == 'Patrón') mensaje = 'Dibuja un patrón válido (al menos 4 puntos).';
          else if (_tipoClave == 'PIN') mensaje = 'PIN inválido: debe contener sólo dígitos.';
          else mensaje = 'La clave no cumple el formato requerido.';
          _showSnack(mensaje);
          _setLoading(false);
        }
        return;
      }

      final imeiText = safe(_imeiCtrl.text).trim();
      final String? imeiValue = imeiText.isEmpty ? null : imeiText;

      final Map<String, dynamic> body = {
        'cliente_nombre': safe(_clienteNombreCtrl.text).trim(),
        'cliente_numero': safe(_clienteNumeroCtrl.text).trim(),
        if (safe(_clienteCorreoCtrl.text).isNotEmpty) 'cliente_correo': safe(_clienteCorreoCtrl.text).trim(),
        if (safe(_marcaCtrl.text).isNotEmpty) 'marca': safe(_marcaCtrl.text).trim(),
        'modelo': safe(_modeloCtrl.text).trim(),
        'fallo': safe(_selectedFalloGroup ?? safe(_falloCtrl.text)).trim(),
        if (safe(_observCtrl.text).isNotEmpty) 'observaciones': safe(_observCtrl.text).trim(),
        'tipo_clave': safe(_tipoClave),
        if (clave != null) 'clave_bloqueo': clave,
        // Guardamos también en la columna 'pin' cuando el tipo es PIN o Patrón,
        if (clave != null && (_tipoClave == 'PIN' || _tipoClave == 'Patrón')) 'pin': clave,
        'imei': imeiValue,
        if (articulos.isNotEmpty) 'articulos_entregados': articulos,
        if (_calculatedPrice != null) 'precio_estimado': _calculatedPrice,
      };
      body.removeWhere((k, v) => v == null);

      debugPrint('Clave enviada (tipo: $_tipoClave): $clave');
      debugPrint('Campo pin enviado: ${body.containsKey('pin') ? body['pin'] : '(no)'}');
      debugPrint('JSON body -> ${jsonEncode(body)}');

      debugPrint('POST -> $baseUrl/equipos/equipos/  body: ${jsonEncode(body)}');

      http.Response createResp;
      try {
        createResp = await http
            .post(
              Uri.parse('$baseUrl/equipos/equipos/'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 100));
      } on TimeoutException catch (e) {
        debugPrint('Timeout en crear equipo: $e');
        await _showErrorDialog('Tiempo agotado', 'La solicitud tardó demasiado. Por favor revisa tu conexión e inténtalo de nuevo.', allowRetry: true);
        _setLoading(false);
        return;
      } on SocketException catch (e) {
        debugPrint('SocketException en crear equipo: $e');
        await _showErrorDialog('Sin conexión', 'No se pudo conectar con el servidor. Revisa tu red e inténtalo más tarde.', allowRetry: true);
        _setLoading(false);
        return;
      } catch (e, st) {
        debugPrint('Error en request crear equipo: $e\n$st');
        await _showErrorDialog('Error', 'Ocurrió un error desconocido al comunicarse con el servidor.\n$e', allowRetry: true);
        _setLoading(false);
        return;
      }

      debugPrint('Status Code: ${createResp.statusCode}');
      debugPrint('Body: ${createResp.body}');

      if (createResp.statusCode == 200 || createResp.statusCode == 201) {
        dynamic d;
        try {
          d = jsonDecode(createResp.body);
        } catch (e) {
          debugPrint('Parse createResp failed: $e');
          d = null;
        }

        // Obtener id de forma robusta
        int? equipoId = _extractEquipoId(d);
        debugPrint('ID extraído inicialmente: $equipoId from body');

        if (equipoId == null) {
          // intentar normalizar si la respuesta es lista y el primer elemento contiene id
          if (d is List && d.isNotEmpty) {
            equipoId = _extractEquipoId(d[0]);
            debugPrint('ID extraído desde la lista: $equipoId');
          }
        }

        if (equipoId == null) {
          // Intento final: buscar en strings del body completo (por si viene "id": "123")
          try {
            final regex = RegExp(r'"(?:id|equipo_id|pk)"\s*:\s*"?(\d+)"?', caseSensitive: false);
            final m = regex.firstMatch(createResp.body);
            if (m != null && m.groupCount >= 1) {
              equipoId = int.tryParse(m.group(1)!);
              debugPrint('ID extraído por regex: $equipoId');
            }
          } catch (e) {
            debugPrint('Regex extraction failed: $e');
          }
        }

        if (equipoId != null) {
          _lastEquipoId = equipoId;
        }

        if (equipoId == null) {
          // No hay id: abortamos antes de tomar fotos y volvemos mostrando error.
          debugPrint('❌ ID no encontrado en respuesta backend: $d');
          await _showErrorDialog('Error', 'No se pudo obtener el ID del equipo desde la respuesta del servidor. Revise respuesta: ${createResp.body}', allowRetry: true);
          _setLoading(false);
          return;
        }

        // Si llegamos aquí, tenemos equipoId válido: habilitar fotos y continuar.
        final safeQr = _extractStringByKey(d, 'qr_url') ?? _extractStringByKey(d, 'qr') ?? '';
        final safeFoto = _extractStringByKey(d, 'foto_url') ?? _extractStringByKey(d, 'foto') ?? '';

        final double precioSugerido = (_calculatedPrice is num) ? _calculatedPrice!.toDouble() : 0.0;

        final equipoFinal = {
          'id': equipoId,
          'equipo_id': equipoId,
          'cliente_nombre': safe(_clienteNombreCtrl.text),
          'cliente_numero': safe(_clienteNumeroCtrl.text),
          'marca': safe(_marcaCtrl.text),
          'modelo': safe(_modeloCtrl.text),
          'fallo': _selectedFalloGroup ?? safe(_falloCtrl.text),
          'precio_estimado': precioSugerido,
          'qr_url': safeQr,
          'foto_url': safeFoto,
        };

        _showSnack('Equipo registrado correctamente. Se tomarán las fotos ahora.');
        if (mounted) setState(() => _readyForPhotos = true);

        // tomar fotos y subir
        await _takeTwoPhotosAndSaveAndUpload(showFeedback: true);

        _showSnack('Fotos guardadas. Abriendo pantalla de cobro...');

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CobroEquipoPageMinimal(
              equipo: equipoFinal,
              precioSugerido: precioSugerido,
            ),
          ),
        );
      } else {
        _showSnack('Error al registrar el equipo (${createResp.statusCode})');
      }
    } catch (e, st) {
      debugPrint('Error general en _submit: $e\n$st');
      _showSnack('Ocurrió un error al guardar el equipo');
    } finally {
      _setLoading(false);
    }
  }

  // UI helpers
  InputDecoration _inputDecoration(String label, {String? hint}) {
    return InputDecoration(
      hintText: hint ?? label,
      hintStyle: const TextStyle(color: kHintColor),
      filled: true,
      fillColor: kFieldBg,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      labelText: label,
      labelStyle: const TextStyle(color: kSecondaryTextColor),
    );
  }

  Widget _buildCard({required String title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: kPrmaryColor, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...children
      ]),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    int maxLines = 1,
    bool digitsOnly = false,
    bool enabled = true,
  }) {
    final effectiveEnabled = enabled && !_loading;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        validator: validator,
        style: const TextStyle(color: kFieldText),
        enableInteractiveSelection: false,
        inputFormatters: digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: _inputDecoration(label),
        enabled: effectiveEnabled,
      ),
    );
  }

  Widget _buildAutocompleteField() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Autocomplete<String>(
        optionsBuilder: (TextEditingValue textEditingValue) {
          final q = safe(textEditingValue.text).toLowerCase();
          if (q.isEmpty) return const Iterable<String>.empty();
          return marcasDisponibles.where((m) => m.toLowerCase().contains(q)).take(10);
        },
        onSelected: (value) => _marcaCtrl.text = value,
        fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
          // No sobrescribimos controller.text cada build para evitar pérdida de cursor.
          if (_marcaCtrl.text.isNotEmpty && controller.text.isEmpty) {
            controller.text = _marcaCtrl.text;
            controller.selection = TextSelection.fromPosition(TextPosition(offset: controller.text.length));
          }
          return TextFormField(
            controller: controller,
            focusNode: focusNode,
            onEditingComplete: onEditingComplete,
            style: const TextStyle(color: kFieldText),
            enableInteractiveSelection: false,
            decoration: _inputDecoration('Marca'),
            validator: (v) => v == null || v.isEmpty ? 'Requerido' : null,
            onChanged: (v) => _marcaCtrl.text = v,
            enabled: !_loading,
          );
        },
        optionsViewBuilder: (context, onSelected, options) {
          return Align(
            alignment: Alignment.topLeft,
            child: Material(
              color: kFieldBg,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200, maxWidth: 360),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: options.map((opt) {
                    return ListTile(
                      title: Text(opt, style: const TextStyle(color: kTextColor)),
                      onTap: () => onSelected(opt),
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    );
                  }).toList(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      body: Stack(
        children: [
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxHeight = constraints.maxHeight;
                return SizedBox(
                  height: maxHeight,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          flex: 3,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 900),
                            child: SingleChildScrollView(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  IconButton(icon: const Icon(Icons.arrow_back, color: kPrmaryColor), onPressed: _loading ? null : () => Navigator.of(context).maybePop()),
                                  const SizedBox(width: 8),
                                  Text('REGISTRAR EQUIPO', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: kPrmaryColor)),
                                ]),
                                const SizedBox(height: 24),
                                Form(
                                  key: _formKey,
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    _buildCard(title: 'Datos del cliente', children: [
                                      _buildField(controller: _clienteNombreCtrl, label: 'Nombre del cliente', validator: (v) => v == null || v.isEmpty ? 'Requerido' : null),
                                      _buildField(controller: _clienteNumeroCtrl, label: 'Teléfono / Número', keyboardType: TextInputType.phone, validator: (v) => v == null || v.isEmpty ? 'Requerido' : null),
                                      _buildField(controller: _clienteCorreoCtrl, label: 'Correo (opcional)', keyboardType: TextInputType.emailAddress),
                                    ]),
                                    const SizedBox(height: 18),
                                    _buildCard(title: 'Datos del equipo', children: [
                                      _buildAutocompleteField(),
                                      _buildField(controller: _modeloCtrl, label: 'Modelo', validator: (v) => v == null || v.isEmpty ? 'Requerido' : null),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          const Text('Fallo reportado', style: TextStyle(color: kSecondaryTextColor, fontWeight: FontWeight.bold)),
                                          const SizedBox(height: 8),
                                          DropdownButtonFormField<String>(
                                            value: _selectedFalloGroup,
                                            dropdownColor: kFieldBg,
                                            decoration: InputDecoration(filled: true, fillColor: kFieldBg, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                                            hint: const Text('Selecciona un grupo de fallos', style: TextStyle(color: kHintColor)),
                                            items: falloGroups.keys.map((g) {
                                              final precio = falloGroups[g]?['precio'];
                                              return DropdownMenuItem(
                                                value: g,
                                                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                                  Text(g, style: const TextStyle(color: kTextColor)),
                                                  Text(precio != null ? '$precio' : '', style: const TextStyle(color: kSecondaryTextColor, fontSize: 12)),
                                                ]),
                                              );
                                            }).toList(),
                                            onChanged: _loading ? null : _onFalloGroupChanged,
                                            validator: (v) => v == null || v.isEmpty ? 'Selecciona un fallo' : null,
                                          ),
                                          const SizedBox(height: 6),
                                          if (_calculatedPrice != null) Text('Precio estimado: $_calculatedPrice', style: const TextStyle(color: kPrmaryColor, fontWeight: FontWeight.bold)),
                                        ]),
                                      ),
                                    ]),
                                    const SizedBox(height: 18),
                                    _buildCard(title: 'Detalles adicionales', children: [
                                      _buildField(controller: _observCtrl, label: 'Observaciones', maxLines: 2),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        child: Row(children: [
                                          const Text('Tipo de clave:', style: TextStyle(color: kSecondaryTextColor, fontWeight: FontWeight.bold)),
                                          const SizedBox(width: 16),
                                          DropdownButton<String>(
                                            value: _tipoClave,
                                            dropdownColor: kFieldBg,
                                            items: ['PIN', 'Contraseña', 'Patrón'].map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(color: kTextColor)))).toList(),
                                            onChanged: _loading
                                                ? null
                                                : (val) {
                                                    if (!mounted) return;
                                                    setState(() => _tipoClave = val!);
                                                  },
                                          ),
                                        ]),
                                      ),
                                      if (_tipoClave == 'Patrón')
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                          child: SizedBox(
                                            width: 100,
                                            height: 100,
                                            child: PatternLockCustom(
                                              selectedColor: kPrmaryColor,
                                              notSelectedColor: Colors.white24,
                                              pointRadius: 16,
                                              // <-- AQUI: onComplete recibe dynamic para mayor compatibilidad y normaliza siempre a String
                                              onComplete: (List<int> pattern) {
                                                debugPrint('PATRON RECIBIDO -> $pattern');

                                                final normalized = pattern.join(',');

                                                setState(() {
                                                  _patron = normalized;
                                                  _claveCtrl.text = normalized;
                                                });

                                                debugPrint('PATRON GUARDADO -> $_patron');
                                              },

                                            ),
                                          ),
                                        )
                                      else
                                        _buildField(
                                          controller: _claveCtrl,
                                          label: 'Clave de bloqueo',
                                          digitsOnly: _tipoClave == 'PIN',
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        child: TextFormField(
                                          controller: _imeiCtrl,
                                          keyboardType: TextInputType.number,
                                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                          maxLines: 1,
                                          style: const TextStyle(color: kFieldText),
                                          enableInteractiveSelection: false,
                                          decoration: _inputDecoration('IMEI'),
                                          validator: (v) {
                                            final s = safe(v).trim();
                                            if (s.isEmpty) return null;
                                            if (!RegExp(r'^\d+$').hasMatch(s)) return 'IMEI debe contener sólo números';
                                            return null;
                                          },
                                          enabled: !_loading,
                                        ),
                                      ),
                                    ]),
                                    const SizedBox(height: 18),
                                    _buildCard(title: 'Artículos entregados', children: [
                                      Row(children: [
                                        Expanded(
                                          child: TextFormField(
                                            controller: _articuloCtrl,
                                            style: const TextStyle(color: kFieldText),
                                            decoration: InputDecoration(
                                              hintText: 'Ej. Cargador, funda...',
                                              hintStyle: const TextStyle(color: kHintColor),
                                              filled: true,
                                              fillColor: kFieldBg,
                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            enableInteractiveSelection: false,
                                            enabled: !_loading,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: kPrmaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                          onPressed: _loading ? null : _addArticulo,
                                          child: const Icon(Icons.add, color: Colors.black),
                                        ),
                                      ]),
                                      const SizedBox(height: 8),
                                      ...List.generate(articulos.length, (index) {
                                        return ListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          title: Text(articulos[index], style: const TextStyle(color: kFieldText, fontWeight: FontWeight.w500)),
                                          trailing: IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: _loading ? null : () => _removeArticulo(index)),
                                        );
                                      }),
                                    ]),
                                    const SizedBox(height: 30),
                                    Center(
                                      child: SizedBox(
                                        width: 260,
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: kPrmaryColor, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                                          onPressed: _loading ? null : _submit,
                                          child: _loading
                                              ? Row(
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2)),
                                                    const SizedBox(width: 12),
                                                    Flexible(child: Text(_loadingMessage, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14))),
                                                  ],
                                                )
                                              : const Text('Guardar registro', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 16)),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                  ]),
                                ),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Flexible(
                          flex: 2,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420, minWidth: 240),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(16)),
                              child: Column(children: [
                                const Text('Vista del teléfono', style: TextStyle(color: kPrmaryColor, fontWeight: FontWeight.bold, fontSize: 18)),
                                const SizedBox(height: 16),
                                Expanded(
                                  child: Center(
                                    child: _imagenTelefono != null
                                        ? Image.file(_imagenTelefono!, fit: BoxFit.contain)
                                        : (kIsWeb
                                            ? Image.asset('assets/telefono.png', fit: BoxFit.contain)
                                            : (_cameraController != null && !_cameraDisposing && _cameraController!.value.isInitialized && !_cameraError)
                                                ? AspectRatio(
                                                    aspectRatio: _cameraController!.value.aspectRatio,
                                                    child: Stack(
                                                      fit: StackFit.expand,
                                                      children: [
                                                        CameraPreview(_cameraController!),
                                                        if (_showCaptureCountdown)
                                                          Positioned.fill(
                                                            child: Container(
                                                              color: Colors.black45,
                                                              child: Center(
                                                                child: Column(
                                                                  mainAxisSize: MainAxisSize.min,
                                                                  children: [
                                                                    Text(
                                                                      _countdownLabel,
                                                                      textAlign: TextAlign.center,
                                                                      style: const TextStyle(color: kPrmaryColor, fontSize: 18, fontWeight: FontWeight.bold),
                                                                    ),
                                                                    const SizedBox(height: 12),
                                                                    Text(
                                                                      '$_countdownNumber',
                                                                      style: const TextStyle(color: Colors.white, fontSize: 72, fontWeight: FontWeight.bold),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  )
                                                : Image.asset('assets/telefono.png', fit: BoxFit.contain)),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _readyForPhotos ? kPrmaryColor : Colors.grey,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                                  ),
                                  onPressed: (_isTakingPhotos || !_readyForPhotos || _loading) ? null : () => _takeTwoPhotosAndSaveAndUpload(showFeedback: true),
                                  icon: const Icon(Icons.camera_alt, color: Colors.black),
                                  label: Text(_isTakingPhotos ? 'Tomando fotos...' : (_readyForPhotos ? 'Tomar fotos (trasera + frontal)' : 'Crear equipo primero para habilitar fotos'), style: const TextStyle(color: Colors.black)),
                                ),
                                const SizedBox(height: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[850], shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16)),
                                  onPressed: _loading ? null : _pickImage,
                                  icon: const Icon(Icons.photo_library, color: kPrmaryColor),
                                  label: const Text('Seleccionar desde galería', style: TextStyle(color: kPrmaryColor)),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: const Color(0xFF121212), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    const Text('Resumen', style: TextStyle(color: kSecondaryTextColor, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 8),
                                    Text('Fallo: ${_selectedFalloGroup ?? 'No seleccionado'}', style: const TextStyle(color: kTextColor)),
                                    const SizedBox(height: 6),
                                    Text('Precio estimado: ${_calculatedPrice != null ? '$_calculatedPrice' : '—'}', style: const TextStyle(color: kPrmaryColor, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 8),
                                    if (_selectedFalloGroup != null)
                                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        const Text('Sub-fallos:', style: TextStyle(color: kSecondaryTextColor)),
                                        const SizedBox(height: 6),
                                        ...((falloGroups[_selectedFalloGroup]?['subfallos'] as List<dynamic>?) ?? []).cast<String>().take(3).map((s) => Text('• $s', style: const TextStyle(color: kTextColor))),
                                        if (((falloGroups[_selectedFalloGroup]?['subfallos'] as List<dynamic>?) ?? []).length > 3) const Text('...', style: TextStyle(color: kSecondaryTextColor)),
                                      ]),
                                  ]),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // Loading overlay
          if (_loading)
            Positioned.fill(
              child: AbsorbPointer(
                absorbing: true,
                child: Container(
                  color: Colors.black45,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(color: const Color(0xFF222222), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 4),
                          const SizedBox(height: 8),
                          const SizedBox(height: 8),
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(_loadingMessage, style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          const Text('Por favor espera...', style: TextStyle(color: kSecondaryTextColor)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
