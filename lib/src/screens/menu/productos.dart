import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';

// 🎨 PALETA DE COLORES
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kCardColor = Color(0xFF1E1E1E);

class ProductosPage extends StatefulWidget {
  const ProductosPage({Key? key}) : super(key: key);

  @override
  State<ProductosPage> createState() => _ProductosPageState();
}

class _ProductosPageState extends State<ProductosPage> {
  List<Map<String, dynamic>> productos = [];
  List<Map<String, dynamic>> productosFiltrados = [];
  List<Map<String, dynamic>> carrito = [];

  final TextEditingController _buscadorController = TextEditingController();
  bool cargando = false;
  bool enviando = false;
  String? error;

  // UI state
  String? ultimoAgregadoNombre;
  Timer? _ultimoAgregadoTimer;
  bool isCartOpen = false;

  // Cambia esta base si tu servidor es otra ruta
  final String _baseApi = 'https://technicell-api-1.onrender.com';

  @override
  void initState() {
    super.initState();
    _fetchProductos();
  }

  @override
  void dispose() {
    _ultimoAgregadoTimer?.cancel();
    _buscadorController.dispose();
    super.dispose();
  }

  // 🌐 Cargar productos desde el backend
  Future<void> _fetchProductos() async {
    setState(() {
      cargando = true;
      error = null;
    });

    try {
      final response = await http.get(
        Uri.parse('$_baseApi/productos/productos/'),
      );

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);

        setState(() {
          productos = data.map<Map<String, dynamic>>((p) {
            final double precio = (p['precio_venta'] != null)
                ? (p['precio_venta'] as num).toDouble()
                : 0.0;

            final int stock = (() {
              final dynamic v = p['stock_actual'];
              if (v == null) return 0;
              if (v is num) return v.toInt();
              if (v is String) return int.tryParse(v) ?? 0;
              return 0;
            })();

            return {
              'id': p['id'],
              'nombre': p['nombre'] ?? 'Sin nombre',
              'precio': precio,
              'stock': stock,
            };
          }).toList();

          productosFiltrados =
              productos.map((p) => Map<String, dynamic>.from(p)).toList();
        });
      } else {
        setState(() {
          error = 'Error al cargar productos (${response.statusCode})';
        });
      }
    } catch (e) {
      setState(() {
        error = 'Error de conexión: $e';
      });
    } finally {
      setState(() => cargando = false);
    }
  }

  void _filtrarProductos(String query) {
    setState(() {
      if (query.isEmpty) {
        productosFiltrados =
            productos.map((p) => Map<String, dynamic>.from(p)).toList();
      } else {
        productosFiltrados = productos
            .where((p) =>
                p['nombre'].toString().toLowerCase().contains(query.toLowerCase()))
            .map((p) => Map<String, dynamic>.from(p))
            .toList();
      }
    });
  }

  // Muestra un pequeño badge en la parte superior con el nombre del producto agregado
  void _mostrarBadgeProductoAgregado(String nombre) {
    _ultimoAgregadoTimer?.cancel();
    setState(() {
      ultimoAgregadoNombre = nombre;
    });
    _ultimoAgregadoTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() {
          ultimoAgregadoNombre = null;
        });
      }
    });
  }

  void _agregarAlCarrito(Map<String, dynamic> producto) {
    final int id = producto['id'] as int;
    final prodIndex = productos.indexWhere((x) => x['id'] == id);
    if (prodIndex == -1) return;

    if ((productos[prodIndex]['stock'] as int) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay stock disponible')),
      );
      return;
    }

    setState(() {
      productos[prodIndex]['stock'] = (productos[prodIndex]['stock'] as int) - 1;

      carrito.add({
        'id': producto['id'],
        'nombre': producto['nombre'],
        'precio': producto['precio'],
      });

      _filtrarProductos(_buscadorController.text);
    });

    // EN LUGAR DE SnackBar inferior, mostramos badge superior
    _mostrarBadgeProductoAgregado(producto['nombre']);
  }

  void _quitarDelCarritoAt(int index) {
    if (index < 0 || index >= carrito.length) return;
    final producto = carrito[index];
    setState(() {
      carrito.removeAt(index);

      final int id = producto['id'] as int;
      final prodIndex = productos.indexWhere((x) => x['id'] == id);
      if (prodIndex != -1) {
        productos[prodIndex]['stock'] = (productos[prodIndex]['stock'] as int) + 1;
      }

      _filtrarProductos(_buscadorController.text);
    });
  }

  double get totalVenta =>
      carrito.fold(0.0, (sum, item) => sum + ((item['precio'] ?? 0) as double));

  // Construye el payload agrupando productos y cantidades (corregido)
  List<Map<String, dynamic>> _construirPayloadDesdeCarrito() {
    final Map<int, int> conteo = {};
    for (final item in carrito) {
      final int id = item['id'] as int;
      conteo[id] = (conteo[id] ?? 0) + 1;
    }
    return conteo.entries
        .map((e) => {'producto_id': e.key, 'cantidad': e.value})
        .toList();
  }

  // ---------- NUEVA VERSIÓN: envía, recibe ticket, descarga y abre PDF ----------
  Future<String?> _enviarDetalleCobroToFastApi({
    required List<Map<String, dynamic>> payloadProductos,
    required String paymentType,
    required double amountReceived,
  }) async {
    if (payloadProductos.isEmpty) return null;

    setState(() {
      enviando = true;
    });

    try {
      final uri = Uri.parse('$_baseApi/detalle-cobro/detalle_cobro/'); // endpoint: base + prefix
      // Construimos body JSON (estándar): { detalles: [...], tipo_pago: ..., monto_recibido: ... }
      final body = {
        'detalles': payloadProductos,
        'tipo_pago': paymentType,
        'monto_recibido': amountReceived,
      };

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Map<String, dynamic> map = json.decode(response.body);

        final String? ticketUrlFromApi = (map['ticket_url'] as String?) ?? (map['ticket'] as String?);

        if (ticketUrlFromApi == null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Venta registrada pero no se recibió ticket_url')),
            );
          }
          return null;
        }

        final ok = await _downloadAndOpenTicketFromUrl(ticketUrlFromApi);
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Venta registrada, pero no se pudo abrir ticket')),
          );
        }

        return ticketUrlFromApi.split('/').last;
      } else {
        await _fetchProductos();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error en venta: ${response.statusCode}')),
          );
        }
        return null;
      }
    } catch (e) {
      await _fetchProductos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error de conexión al enviar venta: $e')),
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }

  Future<bool> _downloadAndOpenTicketFromUrl(String ticketUrl) async {
    try {
      debugPrint('--- Inicio descarga ticket ---');
      debugPrint('Ticket URL recibida: $ticketUrl');

      // Intentamos parsear la URI y detectar si es absoluta
      Uri ticketUri;
      try {
        ticketUri = Uri.parse(ticketUrl);
      } catch (e) {
        // Si la URL no se puede parsear, imprimimos y devolvemos false
        debugPrint('FormatException al parsear la URL: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('URL de ticket mal formada: $ticketUrl')),
          );
        }
        return false;
      }

      debugPrint('URI parseada: $ticketUri (isAbsolute: ${ticketUri.isAbsolute})');

      // Si la URL es relativa (no tiene esquema), intentamos prefijar la base API
      if (!ticketUri.isAbsolute) {
        final fixed = '$_baseApi${ticketUrl.startsWith('/') ? '' : '/'}$ticketUrl';
        debugPrint('La URL parece relativa. Intentando con base: $fixed');
        ticketUri = Uri.parse(fixed);
        debugPrint('URI final usada: $ticketUri');
      }

      final resp = await http.get(ticketUri);

      debugPrint('HTTP GET completado');
      debugPrint('Status code: ${resp.statusCode}');
      debugPrint('Headers: ${resp.headers}');

      // Imprimimos un prefijo del body para diagnóstico (no imprimir todo si es muy grande)
      try {
        final bodyPreview = resp.body.length > 1000 ? resp.body.substring(0, 1000) + '...' : resp.body;
        debugPrint('Body (primeros 1000 chars): $bodyPreview');
      } catch (_) {
        debugPrint('No se pudo leer body como string (probablemente binario).');
      }

      if (resp.statusCode != 200) {
        debugPrint('❌ No se pudo descargar el ticket. Status: ${resp.statusCode}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No se pudo descargar el ticket (${resp.statusCode})')),
          );
        }
        return false;
      }

      final bytes = resp.bodyBytes;
      debugPrint('Bytes recibidos: ${bytes.length}');

      final dir = await getApplicationDocumentsDirectory();
      debugPrint('Directorio de guardado: ${dir.path}');

      final filename = ticketUri.pathSegments.isNotEmpty ? ticketUri.pathSegments.last : 'ticket.pdf';
      final file = File('${dir.path}/$filename');

      await file.writeAsBytes(bytes);
      debugPrint('Archivo guardado en: ${file.path}');
      debugPrint('Tamaño del archivo guardado: ${await file.length()} bytes');

      final openResult = await OpenFile.open(file.path);
      debugPrint('OpenFile result: ${openResult.type} - ${openResult.message}');

      debugPrint('--- Fin descarga ticket ---');
      return true;
    } catch (e, st) {
      debugPrint('❌ EXCEPCIÓN al descargar/abrir ticket: $e');
      debugPrint('StackTrace: $st');

      // Mensajes extra útiles para diagnóstico
      if (e is FormatException) {
        debugPrint('→ FormatException: probablemente la URL está mal formada o es relativa.');
        debugPrint('→ Valor ticketUrl: $ticketUrl');
      } else if (e is SocketException) {
        debugPrint('→ SocketException: error de red (DNS, conexión, bloqueo, etc.).');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al descargar/abrir ticket: $e')),
        );
      }
      return false;
    }
  }

  // Wrapper que prepara payload y llama al endpoint FastAPI; limpia carrito y muestra ticket
  Future<void> _procesarVentaYImprimir({
    required String paymentType,
    required double amountReceived,
    required List<Map<String, dynamic>> itemsSnapshot,
  }) async {
    final payloadProductos = _construirPayloadDesdeCarrito();

    final double snapshotTotal = itemsSnapshot.fold<double>(
        0.0, (s, it) => s + ((it['precio'] ?? 0) as double));

    final ticketFilename = await _enviarDetalleCobroToFastApi(
      payloadProductos: payloadProductos,
      paymentType: paymentType,
      amountReceived: amountReceived,
    );

    if (ticketFilename != null) {
      // éxito: limpiar carrito en la UI (ya se descontó stock en DB)
      setState(() {
        carrito.clear();
        isCartOpen = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Venta registrada en servidor ✅')),
        );
      }

      final change = (paymentType.toLowerCase() == 'efectivo') ? (amountReceived - snapshotTotal) : 0.0;

      await _imprimirTicket(
        items: itemsSnapshot,
        paymentType: paymentType,
        amountReceived: (paymentType.toLowerCase() == 'efectivo') ? amountReceived : 0.0,
        change: change < 0 ? 0.0 : change,
      );

      await _fetchProductos();
    } else {
      // fallo: mensajes ya manejados en la función de envío
    }
  }

  // Genera una cadena con el ticket y "simula" la impresión con print().
  Future<void> _imprimirTicket({
    required List<Map<String, dynamic>> items,
    required String paymentType,
    required double amountReceived,
    required double change,
  }) async {
    final buffer = StringBuffer();

    final now = DateTime.now();
    final formattedDate =
        '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    buffer.writeln('------- TICKET -------');
    buffer.writeln('Fecha: $formattedDate');
    buffer.writeln('');
    buffer.writeln('Productos:');

    final Map<int, int> conteo = {};
    final Map<int, Map<String, dynamic>> infoProd = {};
    for (final it in items) {
      final id = it['id'] as int;
      conteo[id] = (conteo[id] ?? 0) + 1;
      infoProd[id] = {'nombre': it['nombre'], 'precio': it['precio']};
    }
    for (final entry in conteo.entries) {
      final id = entry.key;
      final cantidad = entry.value;
      final nombre = infoProd[id]!['nombre'];
      final precio = (infoProd[id]!['precio'] as double);
      buffer.writeln(
          '$nombre x$cantidad  -  \$${(precio * cantidad).toStringAsFixed(2)}');
    }
    final total = items.fold<double>(
        0.0, (s, it) => s + ((it['precio'] ?? 0) as double));
    buffer.writeln('');
    buffer.writeln('Total: \$${total.toStringAsFixed(2)}');
    buffer.writeln('Tipo de pago: $paymentType');
    if (paymentType.toLowerCase() == 'efectivo') {
      buffer.writeln('Monto recibido: \$${amountReceived.toStringAsFixed(2)}');
      buffer.writeln('Cambio: \$${change.toStringAsFixed(2)}');
    }
    buffer.writeln('----------------------');

    final ticket = buffer.toString();

    print(ticket);

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kCardColor,
        title: const Text('Vista previa del ticket', style: TextStyle(color: kPrimaryColor)),
        content: SingleChildScrollView(
          child: Text(ticket, style: const TextStyle(color: kTextColor)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar', style: TextStyle(color: kSecondaryTextColor))),
        ],
      ),
    );
  }

  // Muestra diálogo de pago con opciones "Continuar comprando" y "Finalizar y cobrar"
  void _mostrarDialogoPago() {
    if (carrito.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El carrito está vacío')),
      );
      return;
    }

    String paymentType = 'Efectivo';
    final TextEditingController recibidoController =
        TextEditingController(text: totalVenta.toStringAsFixed(2));

    final List<Map<String, dynamic>> carritoSnapshot = carrito
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          double montoRecibido = double.tryParse(recibidoController.text) ?? 0.0;
          double cambio = (montoRecibido - totalVenta);
          if (cambio < 0) cambio = 0.0;

          Widget _paymentChip() {
            if (paymentType == 'Efectivo') {
              return Row(
                children: const [
                  Icon(Icons.money, color: kPrimaryColor),
                  SizedBox(width: 8),
                  Text('Efectivo', style: TextStyle(color: kTextColor)),
                ],
              );
            } else {
              return Row(
                children: const [
                  Icon(Icons.credit_card, color: kPrimaryColor),
                  SizedBox(width: 8),
                  Text('Tarjeta', style: TextStyle(color: kTextColor)),
                ],
              );
            }
          }

          return AlertDialog(
            backgroundColor: kCardColor,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: const Text('Seleccionar tipo de pago', style: TextStyle(color: kPrimaryColor)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total:', style: TextStyle(color: kTextColor)),
                    Text('\$${totalVenta.toStringAsFixed(2)}',
                        style: const TextStyle(
                            color: kTextColor, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: paymentType,
                  style: const TextStyle(color: kTextColor),
                  iconEnabledColor: kPrimaryColor,
                  dropdownColor: kCardColor,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: kCardColor,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Efectivo',
                      child: Text('Efectivo', style: TextStyle(color: kTextColor)),
                    ),
                    DropdownMenuItem(
                      value: 'Tarjeta',
                      child: Text('Tarjeta', style: TextStyle(color: kTextColor)),
                    ),
                  ],
                  onChanged: (v) {
                    setStateDialog(() {
                      paymentType = v ?? 'Efectivo';
                    });
                  },
                ),
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerLeft, child: _paymentChip()),
                const SizedBox(height: 12),
                if (paymentType == 'Efectivo') ...[
                  TextField(
                    controller: recibidoController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      labelText: 'Monto recibido',
                      labelStyle: const TextStyle(color: kSecondaryTextColor),
                      filled: true,
                      fillColor: kCardColor,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none),
                    ),
                    onChanged: (_) {
                      setStateDialog(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Cambio:', style: TextStyle(color: kTextColor)),
                      Text(
                        '\$${((double.tryParse(recibidoController.text) ?? 0.0) - totalVenta).clamp(0.0, double.infinity).toStringAsFixed(2)}',
                        style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar', style: TextStyle(color: kSecondaryTextColor)),
              ),
              // Continuar comprando: cierra el diálogo y permite seguir agregando productos
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('Continuar comprando', style: TextStyle(color: kPrimaryColor)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
                onPressed: () async {
                  final received = double.tryParse(recibidoController.text) ?? 0.0;
                  if (paymentType == 'Efectivo' && received < totalVenta) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('El monto recibido debe ser mayor o igual al total')),
                    );
                    return;
                  }

                  // Pregunta de confirmación final (más profesional)
                  final confirmar = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      backgroundColor: kCardColor,
                      title: const Text('Confirmar venta', style: TextStyle(color: kPrimaryColor)),
                      content: Text('Total: \$${totalVenta.toStringAsFixed(2)}\n¿Deseas finalizar la venta?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No', style: TextStyle(color: kSecondaryTextColor))),
                        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí')),
                      ],
                    ),
                  );

                  if (confirmar != true) return;

                  Navigator.pop(context);

                  await _procesarVentaYImprimir(
                    paymentType: paymentType,
                    amountReceived: received,
                    itemsSnapshot: carritoSnapshot,
                  );
                },
                child: (enviando) ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.0)) : const Text('Finalizar y cobrar'),
              ),
            ],
          );
        });
      },
    );
  }

  void _cobrar() {
    _mostrarDialogoPago();
  }

  Widget _buildTopBadge() {
    if (ultimoAgregadoNombre == null) return const SizedBox.shrink();
    return Positioned(
      top: 12,
      left: 0,
      right: 0,
      child: Center(
        child: AnimatedOpacity(
          opacity: ultimoAgregadoNombre == null ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 250),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: kCardColor.withOpacity(0.95),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.grey.shade800),
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 6)],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle, color: kPrimaryColor),
                const SizedBox(width: 8),
                Text('Producto agregado: $ultimoAgregadoNombre', style: const TextStyle(color: kTextColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCollapsedCart() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Carrito', style: TextStyle(color: kPrimaryColor, fontSize: 20, fontWeight: FontWeight.bold)),
        const Divider(color: Colors.grey),
        const SizedBox(height: 8),
        Row(
          children: [
            Stack(
              children: [
                IconButton(
                  iconSize: 36,
                  onPressed: () {
                    setState(() => isCartOpen = true);
                  },
                  icon: const Icon(Icons.shopping_cart, color: kPrimaryColor),
                ),
                if (carrito.isNotEmpty)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: kPrimaryColor, shape: BoxShape.circle),
                      child: Text('${carrito.length}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                carrito.isEmpty ? 'Sin productos' : '${carrito.length} producto(s) agregado(s)',
                style: const TextStyle(color: kSecondaryTextColor),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Total: \$${totalVenta.toStringAsFixed(2)}', style: const TextStyle(color: kTextColor, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: carrito.isEmpty ? null : _mostrarDialogoPago,
          icon: const Icon(Icons.attach_money, color: Colors.black),
          label: const Text('Pagar', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, minimumSize: const Size(double.infinity, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: carrito.isEmpty ? null : () => setState(() => isCartOpen = true),
          child: const Text('Ver carrito'),
          style: OutlinedButton.styleFrom(
            foregroundColor: kPrimaryColor,
            side: BorderSide(color: Colors.grey.shade800),
            minimumSize: const Size(double.infinity, 44),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedCart() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Carrito', style: TextStyle(color: kPrimaryColor, fontSize: 20, fontWeight: FontWeight.bold))),
            IconButton(
              onPressed: () => setState(() => isCartOpen = false),
              icon: Icon(Icons.close, color: kSecondaryTextColor),
            )
          ],
        ),
        const Divider(color: Colors.grey),
        Expanded(
          child: carrito.isEmpty
              ? const Center(child: Text('Sin productos', style: TextStyle(color: kSecondaryTextColor)))
              : ListView.builder(
                  itemCount: carrito.length,
                  itemBuilder: (context, index) {
                    final producto = carrito[index];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(producto['nombre'], style: const TextStyle(color: kTextColor)),
                      subtitle: Text('\$${producto['precio'].toStringAsFixed(2)}', style: const TextStyle(color: kSecondaryTextColor)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () => _quitarDelCarritoAt(index),
                      ),
                    );
                  },
                ),
        ),
        const Divider(color: Colors.grey),
        Text('Total: \$${totalVenta.toStringAsFixed(2)}', style: const TextStyle(color: kTextColor, fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: carrito.isEmpty ? null : _mostrarDialogoPago,
          icon: enviando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.0)) : const Icon(Icons.attach_money, color: Colors.black),
          label: Text(enviando ? 'Enviando...' : 'Cobrar', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, minimumSize: const Size(double.infinity, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Punto de Venta', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          cargando
              ? const Center(child: CircularProgressIndicator(color: kPrimaryColor))
              : error != null
                  ? Center(child: Text(error!, style: const TextStyle(color: Colors.redAccent)))
                  : Row(
                      children: [
                        // Lista de productos
                        Expanded(
                          flex: 3,
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                child: TextField(
                                  controller: _buscadorController,
                                  onChanged: _filtrarProductos,
                                  style: const TextStyle(color: kTextColor),
                                  decoration: InputDecoration(
                                    hintText: 'Buscar producto...',
                                    hintStyle: const TextStyle(color: kSecondaryTextColor),
                                    prefixIcon: const Icon(Icons.search, color: kSecondaryTextColor),
                                    filled: true,
                                    fillColor: kCardColor,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(color: kCardColor, borderRadius: BorderRadius.circular(12)),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.vertical,
                                    child: DataTable(
                                      headingTextStyle: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: 16),
                                      dataTextStyle: const TextStyle(color: kTextColor, fontSize: 14),
                                      columns: const [
                                        DataColumn(label: Text('Producto')),
                                        DataColumn(label: Text('Precio')),
                                        DataColumn(label: Text('Stock')),
                                        DataColumn(label: Text('Acción')),
                                      ],
                                      rows: productosFiltrados.map((p) {
                                        return DataRow(
                                          cells: [
                                            DataCell(Text(p['nombre'])),
                                            DataCell(
                                              Text(
                                                p['precio'] > 0 ? '\$${p['precio'].toStringAsFixed(2)}' : 'No disponible',
                                                style: TextStyle(color: p['precio'] > 0 ? kTextColor : Colors.redAccent),
                                              ),
                                            ),
                                            DataCell(
                                              Text(
                                                '${p['stock']}',
                                                style: TextStyle(color: (p['stock'] as int) == 0 ? Colors.redAccent : kTextColor),
                                              ),
                                            ),
                                            DataCell(
                                              ElevatedButton(
                                                onPressed: (p['stock'] as int) > 0 ? () => _agregarAlCarrito(p) : null,
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: kPrimaryColor,
                                                  foregroundColor: Colors.black,
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                ),
                                                child: const Text('Agregar'),
                                              ),
                                            ),
                                          ],
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Carrito (columna derecha)
                        Container(
                          width: 340,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: kCardColor, border: Border(left: BorderSide(color: Colors.grey.shade800))),
                          child: isCartOpen ? _buildExpandedCart() : _buildCollapsedCart(),
                        ),
                      ],
                    ),
          // badge top-center para 'producto agregado'
          _buildTopBadge(),
        ],
      ),
    );
  }
}
