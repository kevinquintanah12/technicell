import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'nuevo_producto.dart';

// 🎨 PALETA DE COLORES
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kCardColor = Color(0xFF1E1E1E);

// -----------------------------------------------------------------------------
// 📦 PANTALLA DE INVENTARIO (con filtro por categoría)
// -----------------------------------------------------------------------------
class InventarioPage extends StatefulWidget {
  const InventarioPage({Key? key}) : super(key: key);

  @override
  State<InventarioPage> createState() => _InventarioPageState();
}

class _InventarioPageState extends State<InventarioPage> {
  final List<Map<String, dynamic>> _productos = [];
  // guardamos lista de categorías como mapas {id:?, nombre: '...'}
  List<Map<String, dynamic>> _categorias = [];
  String? _categoriaSeleccionada;

  bool cargando = false;
  String? error;
  bool cargandoCategorias = false;
  bool falloCategorias = false;

  @override
  void initState() {
    super.initState();
    _fetchCategorias();
    _fetchProductos();
  }

  // ---------- Helpers ----------

  // Normaliza entrada de categoría que venga desde la API (puede ser String o Map)
  Map<String, dynamic> _normalizeCategoriaApi(dynamic c) {
    if (c == null) return {'id': null, 'nombre': '-'};
    if (c is String) {
      return {'id': null, 'nombre': c};
    }
    if (c is Map) {
      final name = (c['nombre'] ?? c['name'] ?? c['title'] ?? '');
      final id = c['id'] ?? c['pk'] ?? null;
      return {'id': id, 'nombre': name?.toString() ?? ''};
    }
    // fallback
    return {'id': null, 'nombre': c.toString()};
  }

  // Devuelve solo el nombre de la categoría sin importar el formato
  String _categoriaNombre(dynamic categoriaObj) {
    if (categoriaObj == null) return '-';
    if (categoriaObj is String) return categoriaObj;
    if (categoriaObj is Map) {
      return (categoriaObj['nombre'] ?? categoriaObj['name'] ?? '-').toString();
    }
    return categoriaObj.toString();
  }

  // Parseo robusto de precio: acepta num, "100", "100.50", "100,50", "$100", " 100 "
  double _parsePrecio(dynamic raw) {
    if (raw == null) return 0.0;
    if (raw is num) return raw.toDouble();
    final s = raw.toString();
    // eliminamos todo lo que no sea dígito o punto (mantener punto decimal)
    final cleaned = s.replaceAll(RegExp(r'[^0-9.]'), '').trim();
    if (cleaned.isEmpty) return 0.0;
    return double.tryParse(cleaned) ?? 0.0;
  }

  // Parseo robusto de enteros para stock: acepta int, double, "10", " 0 ", etc.
  int _parseInt(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is double) return raw.toInt();
    final s = raw.toString().trim();
    if (s.isEmpty) return 0;
    // Extraer signo y dígitos (por si vienen caracteres)
    final cleaned = s.replaceAll(RegExp(r'[^0-9-]'), '');
    if (cleaned.isEmpty) return 0;
    return int.tryParse(cleaned) ?? 0;
  }

  // Mostrar SnackBar rápido
  void _showMessage(String msg, {Color background = Colors.green}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: background),
    );
  }

  // ---------- Fetch categorías ----------
  Future<void> _fetchCategorias() async {
    setState(() {
      cargandoCategorias = true;
      falloCategorias = false;
    });

    const url = 'https://technicell-api-1.onrender.com/categorias/categorias';
    try {
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final List data = json.decode(resp.body);
        final List<Map<String, dynamic>> parsed = data.map<Map<String, dynamic>>((c) {
          return _normalizeCategoriaApi(c);
        }).toList();

        setState(() {
          _categorias = parsed;
          falloCategorias = parsed.isEmpty;
        });
      } else {
        // no romper, solo marcar fallo
        setState(() {
          _categorias = [];
          falloCategorias = true;
        });
      }
    } catch (e) {
      // silencio: no lanzamos excepción a UI, solo indicamos fallo y dejamos reintento
      setState(() {
        _categorias = [];
        falloCategorias = true;
      });
    } finally {
      setState(() {
        cargandoCategorias = false;
      });
    }
  }

  // ---------- Fetch productos ----------
  Future<void> _fetchProductos({String? categoriaNombre}) async {
    setState(() {
      cargando = true;
      error = null;
    });

    try {
      String url = 'https://technicell-api-1.onrender.com/productos/productos';
      if (categoriaNombre != null && categoriaNombre.isNotEmpty) {
        final encoded = Uri.encodeQueryComponent(categoriaNombre);
        url += '?categoria_nombre=$encoded';
      }

      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final List data = json.decode(resp.body);
        setState(() {
          _productos
            ..clear()
            ..addAll(data.map((p) {
              // normalizamos el campo categoría para que siempre sea STRING con el nombre
              final categoriaNombre = _categoriaNombre(p['categoria']);
              final dynamic rawPrecio = p['precio'] ?? p['precio_venta'] ?? p['price'];
              final double precio = _parsePrecio(rawPrecio);

              // <-- AQUÍ: priorizamos explícitamente stock_actual (incluso si es 0)
              final int stockParsed = p.containsKey('stock_actual')
                  ? _parseInt(p['stock_actual'])
                  : _parseInt(p['stock'] ?? p['stock_actual'] ?? 0);

              return {
                'id': p['id'],
                'categoria': categoriaNombre, // <-- siempre string
                'codigo': p['codigo'] ?? '-',
                'nombre': p['nombre'] ?? '-',
                'precio': precio,
                'stock': stockParsed,
              };
            }).toList());
        });
      } else {
        setState(() {
          error = 'Error al cargar productos (${resp.statusCode})';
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

  // ---------- Agregar nuevo producto (viene desde NuevoProductoPage) ----------
  void _agregarProducto() async {
    final nuevo = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const NuevoProductoPage()),
    );

    if (nuevo != null && nuevo is Map<String, dynamic>) {
      // Extraemos sólo el nombre de la categoría aunque venga como objeto
      final String categoriaNombre = _categoriaNombre(nuevo['categoria'] ?? nuevo['categoria_nombre'] ?? nuevo['categoria_id']);
      // parseo robusto del precio (mantener lo que venías usando pero mejorado)
      final dynamic rawPrecio = nuevo['precio'] ?? nuevo['precio_venta'] ?? nuevo['price'];
      final double precio = _parsePrecio(rawPrecio);

      // <-- AQUÍ: si viene stock_actual lo usamos (incluso si es 0), si no, intentamos stock
      final dynamic rawStock = nuevo.containsKey('stock_actual')
          ? nuevo['stock_actual']
          : (nuevo['stock'] ?? nuevo['stock_actual'] ?? 0);
      final int stock = _parseInt(rawStock);

      setState(() => _productos.add({
            'id': nuevo['id'] ?? DateTime.now().millisecondsSinceEpoch,
            'categoria': categoriaNombre,
            'codigo': nuevo['codigo'] ?? '-',
            'nombre': nuevo['nombre'] ?? 'Sin nombre',
            'precio': precio,
            'stock': stock,
          }));
    }
  }

  // -------------------- NUEVO: eliminar en servidor --------------------
  Future<bool> _eliminarProductoServidor(dynamic productoId) async {
    // Aceptamos dynamic por si el id viene como String o int
    final idStr = productoId.toString();
    final uri = Uri.parse('https://technicell-api-1.onrender.com/productos/productos/$idStr');

    try {
      // Enviar headers típicos por si el servidor los requiere
      final resp = await http
          .delete(uri, headers: {'Accept': 'application/json', 'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 8));

      // Log útil para debugging (ver consola)
      debugPrint('DELETE $uri -> ${resp.statusCode} ${resp.body}');

      // Aceptar 200, 202 (accepted) o 204 (no content) como éxito
      if (resp.statusCode == 204 || resp.statusCode == 200 || resp.statusCode == 202) {
        return true;
      } else {
        // si devuelve otro status, considerarlo fallo (puedes loggear body para ver detalle)
        debugPrint('DELETE failed: ${resp.statusCode}: ${resp.body}');
        return false;
      }
    } catch (e) {
      debugPrint('Exception during DELETE: $e');
      return false;
    }
  }

  // -------------------- NUEVO: editar en servidor --------------------
  Future<Map<String, dynamic>?> _editarProductoServidor(int productoId, Map<String, dynamic> body) async {
    final url = 'https://technicell-api-1.onrender.com/productos/productos/$productoId';
    try {
      final resp = await http.put(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode(body),
      ).timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final Map<String, dynamic> data = json.decode(resp.body);
        return data;
      } else {
        // puede devolver 400 con detalles en body
        debugPrint('PUT failed ${resp.statusCode}: ${resp.body}');
        return null;
      }
    } catch (e) {
      debugPrint('Exception during PUT: $e');
      return null;
    }
  }

  // -------------------- NUEVO: confirmar y eliminar --------------------
  void _confirmarYEliminar(int index) async {
    final producto = _productos[index];
    final bool confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Eliminar producto'),
            content: Text('¿Eliminar "${producto['nombre']}"? Esta acción no se puede deshacer.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
              TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Eliminar')),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    // show loader (usar rootNavigator para evitar problemas si hay múltiples Navigators)
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
    );

    final success = await _eliminarProductoServidor(producto['id']);

    // cerrar loader si el widget sigue montado
    if (mounted) {
      try {
        Navigator.of(context, rootNavigator: true).pop(); // cerrar loader
      } catch (e) {
        // si ocurre algún fallo al cerrar, lo ignoramos para no romper la UI
        debugPrint('Error cerrando loader: $e');
      }
    }

    if (success) {
      if (mounted) {
        setState(() {
          _productos.removeAt(index);
        });
      }
      _showMessage('Producto eliminado', background: Colors.green);
    } else {
      // Intentar dar más info al usuario (si quieres puedes mostrar código de error viendo logs)
      _showMessage('No se pudo eliminar el producto. Revisa la conexión o los permisos del API.', background: Colors.red);
    }
  }

  // -------------------- NUEVO: editar producto (UI + PUT) --------------------
  void _editarProducto(int index) async {
    final producto = _productos[index];

    // controllers prellenados
    final TextEditingController nombreCtrl = TextEditingController(text: producto['nombre']?.toString() ?? '');
    final TextEditingController precioCtrl = TextEditingController(text: producto['precio']?.toString() ?? '');
    final TextEditingController codigoCtrl = TextEditingController(text: producto['codigo']?.toString() ?? '');
    final TextEditingController stockActualCtrl = TextEditingController(text: producto['stock']?.toString() ?? '0');
    final TextEditingController stockMinCtrl = TextEditingController(text: producto['stock_minimo']?.toString() ?? '');

    // categoria seleccionada por id (si tenemos)
    int? selectedCategoriaId;
    if (_categorias.isNotEmpty) {
      // intentar mapear por nombre
      final match = _categorias.firstWhere(
          (c) => (c['nombre']?.toString() ?? '') == (producto['categoria']?.toString() ?? ''),
          orElse: () => {});
      if (match.isNotEmpty) selectedCategoriaId = match['id'] as int?;
    }

    // form key
    final _editFormKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Editar producto'),
        content: StatefulBuilder(
          builder: (context, setStateDialog) {
            return SingleChildScrollView(
              child: Form(
                key: _editFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Nombre
                    TextFormField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Ingrese nombre' : null,
                    ),
                    const SizedBox(height: 8),
                    // Precio
                    TextFormField(
                      controller: precioCtrl,
                      keyboardType: TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Precio (venta)'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Ingrese precio';
                        final parsed = double.tryParse(v.replaceAll(',', '.'));
                        if (parsed == null || parsed <= 0) return 'Ingrese precio válido > 0';
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    // Stock actual
                    TextFormField(
                      controller: stockActualCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Stock actual'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Ingrese stock actual';
                        final parsed = int.tryParse(v);
                        if (parsed == null || parsed < 0) return 'Número entero >= 0';
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    // Stock mínimo
                    TextFormField(
                      controller: stockMinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Stock mínimo'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Ingrese stock mínimo';
                        final parsedMin = int.tryParse(v);
                        final parsedAct = int.tryParse(stockActualCtrl.text);
                        if (parsedMin == null || parsedMin < 0) return 'Número entero >= 0';
                        if (parsedAct != null && parsedMin > parsedAct) return 'Stock mínimo no puede ser mayor que stock actual';
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    // Código
                    TextFormField(
                      controller: codigoCtrl,
                      decoration: const InputDecoration(labelText: 'Código de barras'),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Ingrese código' : null,
                    ),
                    const SizedBox(height: 8),
                    // Categoria (dropdown)
                    if (_categorias.isNotEmpty)
                      DropdownButtonFormField<int>(
                        value: selectedCategoriaId,
                        items: _categorias.map((cat) {
                          return DropdownMenuItem<int>(
                            value: cat['id'] as int?,
                            child: Text(cat['nombre']?.toString() ?? '-'),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setStateDialog(() => selectedCategoriaId = val);
                        },
                        decoration: const InputDecoration(labelText: 'Categoría'),
                        validator: (v) => v == null ? 'Seleccione categoría' : null,
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.only(top: 8.0),
                        child: Text('Categorías no disponibles', style: TextStyle(color: kSecondaryTextColor)),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              if (!_editFormKey.currentState!.validate()) return;
              // cerrar dialog y proceder
              Navigator.of(context).pop(true);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (result != true) return;

    // preparar payload
    final int productoId = producto['id'];
    final String nombre = nombreCtrl.text.trim();
    final double precio = double.tryParse(precioCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final String codigo = codigoCtrl.text.trim();
    final int stockActual = int.tryParse(stockActualCtrl.text) ?? 0;
    final int stockMinimo = int.tryParse(stockMinCtrl.text) ?? 0;

    final Map<String, dynamic> payload = {
      'nombre': nombre,
      'precio_venta': precio,
      'codigo': codigo,
      'stock_actual': stockActual,
      'stock_minimo': stockMinimo,
      if (selectedCategoriaId != null) 'categoria_id': selectedCategoriaId,
    };

    // mostrar loader
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
    );

    final Map<String, dynamic>? updated = await _editarProductoServidor(productoId, payload);

    if (mounted) {
      try {
        Navigator.of(context, rootNavigator: true).pop(); // cerrar loader
      } catch (e) {
        debugPrint('Error cerrando loader despues de PUT: $e');
      }
    }

    if (updated != null) {
      // actualizar en lista local manteniendo formato que usa la UI
      setState(() {
        _productos[index] = {
          'id': updated['id'] ?? producto['id'],
          'categoria': _categoriaNombre(updated['categoria'] ?? (selectedCategoriaId != null ? _categorias.firstWhere((c) => c['id'] == selectedCategoriaId)['nombre'] : producto['categoria'])),
          'codigo': updated['codigo'] ?? codigo,
          'nombre': updated['nombre'] ?? nombre,
          'precio': updated['precio_venta'] ?? updated['precio'] ?? precio,
          'stock': updated['stock_actual'] ?? stockActual,
        };
      });
      _showMessage('Producto actualizado', background: Colors.green);
    } else {
      _showMessage('Error al actualizar producto', background: Colors.red);
    }
  }

  void _abrirCatalogo() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CatalogoPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Inventario de Productos',
            style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kPrimaryColor),
        actions: [
          IconButton(
            icon: const Icon(Icons.list_alt_outlined, color: kPrimaryColor),
            tooltip: 'Ver Catálogo',
            onPressed: _abrirCatalogo,
          )
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: kPrimaryColor,
        onPressed: _agregarProducto,
        child: const Icon(Icons.add, color: Colors.black),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // Dropdown para filtrar por categoría (usamos String? para permitir 'Todas')
            DropdownButtonFormField<String?>(
              value: _categoriaSeleccionada,
              dropdownColor: kCardColor,
              decoration: const InputDecoration(
                labelText: 'Filtrar por categoría',
                labelStyle: TextStyle(color: kSecondaryTextColor),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: kPrimaryColor),
                ),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: const Text('Todas', style: TextStyle(color: kTextColor)),
                ),
                // construimos items guardando solo el nombre (string)
                ..._categorias.map((cat) => DropdownMenuItem<String?>(
                      value: cat['nombre']?.toString(),
                      child: Text(cat['nombre']?.toString() ?? '-', style: const TextStyle(color: kTextColor)),
                    )),
              ],
              onChanged: (value) {
                setState(() => _categoriaSeleccionada = value);
                _fetchProductos(categoriaNombre: value);
              },
            ),
            const SizedBox(height: 10),

            // Mensaje si fallaron las categorías y botón reintentar (no rompe la app)
            if (falloCategorias)
              Row(
                children: [
                  const Icon(Icons.cloud_off, color: kSecondaryTextColor, size: 16),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'No se pudieron cargar las categorías. Reintente.',
                      style: TextStyle(color: kSecondaryTextColor, fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reintentar',
                    icon: const Icon(Icons.refresh, color: kPrimaryColor),
                    onPressed: cargandoCategorias ? null : _fetchCategorias,
                  )
                ],
              ),

            const SizedBox(height: 10),
            Expanded(
              child: cargando
                  ? const Center(child: CircularProgressIndicator(color: kPrimaryColor))
                  : error != null
                      ? Center(child: Text(error!, style: const TextStyle(color: Colors.redAccent)))
                      : _productos.isEmpty
                          ? const Center(
                              child: Text('No hay productos registrados aún',
                                  style: TextStyle(color: kSecondaryTextColor, fontSize: 16)))
                          : _buildFullWidthTable(context),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------- TABLA FULL WIDTH -----------------------
  Widget _buildFullWidthTable(BuildContext context) {
    final rows = List<DataRow>.generate(_productos.length, (index) {
      final producto = _productos[index];
      final double precio = producto['precio'] is num
          ? producto['precio'].toDouble()
          : double.tryParse(producto['precio'].toString()) ?? 0.0;
      final int stock = producto['stock'] is int
          ? producto['stock'] as int
          : int.tryParse(producto['stock'].toString()) ?? 0;

      return DataRow(
        cells: [
          // categoría ya es string — se asegura que muestre sólo el nombre
          DataCell(Text(producto['categoria'].toString(), style: const TextStyle(color: kTextColor))),
          DataCell(Text(producto['codigo'].toString(), style: const TextStyle(color: kTextColor))),
          DataCell(Text(producto['nombre'].toString(), style: const TextStyle(color: kTextColor))),
          DataCell(Text('\$${precio.toStringAsFixed(2)}', style: const TextStyle(color: kTextColor))),
          DataCell(Text(stock.toString(), style: const TextStyle(color: kTextColor))),
          DataCell(IconButton(icon: const Icon(Icons.edit, color: kPrimaryColor), onPressed: () => _editarProducto(index))),
          DataCell(IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: () => _confirmarYEliminar(index))),
        ],
      );
    });

    final columns = <DataColumn>[
      DataColumn(label: Text('Categoría', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Código', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Nombre', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Precio', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Stock', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Editar', style: TextStyle(color: kPrimaryColor))),
      DataColumn(label: Text('Eliminar', style: TextStyle(color: kPrimaryColor))),
    ];

    final double screenWidth = MediaQuery.of(context).size.width;
    return Card(
      color: kCardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: screenWidth),
            child: DataTable(columns: columns, rows: rows),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 🧩 PANTALLA DE CATÁLOGO (sin cambios)
// -----------------------------------------------------------------------------
class CatalogoPage extends StatelessWidget {
  const CatalogoPage({Key? key}) : super(key: key);

  final String driveUrl = 'https://drive.google.com/drive/folders/XXXXXXXXXXXXXXX';

  Future<void> _abrirEnlace() async {
    final uri = Uri.parse(driveUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw Exception('No se pudo abrir el enlace');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Catálogo de Piezas',
            style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kPrimaryColor),
      ),
      body: Center(
        child: ElevatedButton.icon(
          onPressed: _abrirEnlace,
          icon: const Icon(Icons.open_in_new, color: Colors.black),
          label: const Text('Abrir Catálogo en Drive', style: TextStyle(color: Colors.black)),
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
        ),
      ),
    );
  }
}
