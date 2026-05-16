import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'dart:convert';

// 🎨 PALETA DE COLORES
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kCardColor = Color(0xFF1E1E1E);

class NuevoProductoPage extends StatefulWidget {
  const NuevoProductoPage({Key? key}) : super(key: key);

  @override
  State<NuevoProductoPage> createState() => _NuevoProductoPageState();
}

class _NuevoProductoPageState extends State<NuevoProductoPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _precioController = TextEditingController();
  final TextEditingController _stockActualController = TextEditingController();
  final TextEditingController _stockMinimoController = TextEditingController();
  final TextEditingController _codigoBarrasController = TextEditingController();

  // Lista de categorías
  List<Map<String, dynamic>> _categorias = [];
  Map<String, dynamic>? _categoriaSeleccionada;

  bool _isLoadingCategories = false;
  bool _loadCategoriesFailed = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _cargarCategorias();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _precioController.dispose();
    _stockActualController.dispose();
    _stockMinimoController.dispose();
    _codigoBarrasController.dispose();
    super.dispose();
  }

  // 🔢 Generar código de barras aleatorio (13 dígitos)
  void _generarCodigoBarras() {
    final random = Random();
    String codigo = '';
    for (int i = 0; i < 13; i++) {
      codigo += random.nextInt(10).toString();
    }
    setState(() {
      _codigoBarrasController.text = codigo;
    });
  }

  // 🌐 Cargar categorías desde el backend (manejo silencioso de errores)
  Future<void> _cargarCategorias() async {
    setState(() {
      _isLoadingCategories = true;
      _loadCategoriesFailed = false;
      _categorias = [];
      _categoriaSeleccionada = null;
    });

    const String url = 'https://technicell-api-1.onrender.com/categorias/categorias';
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final List data = json.decode(response.body);
        setState(() {
          _categorias = data.map((e) => e as Map<String, dynamic>).toList();
          _loadCategoriesFailed = false;
        });
      } else {
        // No mostramos SnackBar para que no "de error"; solo marcamos fallo y dejamos la UI preparada
        setState(() {
          _categorias = [];
          _loadCategoriesFailed = true;
        });
      }
    } catch (e) {
      // Manejo silencioso: guardamos el fallo para mostrar un mensaje inline y permitir reintento
      setState(() {
        _categorias = [];
        _loadCategoriesFailed = true;
      });
    } finally {
      setState(() => _isLoadingCategories = false);
    }
  }

  // 🚀 Enviar producto al servidor (retorna el producto creado si todo va bien)
  Future<Map<String, dynamic>?> _enviarProductoAlServidor(Map<String, dynamic> producto) async {
    setState(() => _isSaving = true);
    const String url = 'https://technicell-api-1.onrender.com/productos/productos/';

    try {
      final response = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(producto),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 201 || response.statusCode == 200) {
        final Map<String, dynamic> created = json.decode(response.body);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Producto registrado exitosamente'),
            backgroundColor: Colors.green,
          ),
        );
        return created;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error al registrar: ${response.statusCode}'),
            backgroundColor: Colors.red,
          ),
        );
        return null;
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⚠️ Error de conexión: $e'),
          backgroundColor: Colors.red,
        ),
      );
      return null;
    } finally {
      setState(() => _isSaving = false);
    }
  }

  // 💾 Guardar producto (valida y hace POST)
  void _guardarProducto() async {
    // Primero validaciones del formulario individual
    if (!_formKey.currentState!.validate()) return;

    // Validación cruzada: stock_minimo <= stock_actual
    final int stockActual = int.tryParse(_stockActualController.text.trim()) ?? -1;
    final int stockMinimo = int.tryParse(_stockMinimoController.text.trim()) ?? -1;
    if (stockActual >= 0 && stockMinimo >= 0 && stockMinimo > stockActual) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El stock mínimo no puede ser mayor que el stock actual.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Validar que exista categoría seleccionada
    if (_categoriaSeleccionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Seleccione una categoría antes de guardar.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final nuevoProducto = {
      'nombre': _nombreController.text.trim(),
      'precio_venta': double.parse(_precioController.text.trim()),
      'stock_actual': int.parse(_stockActualController.text.trim()),
      'stock_minimo': int.parse(_stockMinimoController.text.trim()),
      'codigo': _codigoBarrasController.text.trim(),
      'categoria_id': _categoriaSeleccionada!['id'],
      // 'activo' y 'descripcion' se omitieron por indicación
    };

    final created = await _enviarProductoAlServidor(nuevoProducto);

    if (created != null) {
      // Devuelve el producto creado a la pantalla anterior
      Navigator.pop(context, created);
    }
  }

  // Helpers de validación
  bool _containsLetter(String s) {
    return RegExp(r'[A-Za-zÁÉÍÓÚáéíóúÑñ]').hasMatch(s);
  }

  @override
  Widget build(BuildContext context) {
    // Theme override so the dropdown menu uses the dark background
    final ThemeData dropdownTheme = Theme.of(context).copyWith(
      canvasColor: kCardColor,
      highlightColor: kPrimaryColor.withOpacity(0.2),
    );

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text(
          'Nuevo Producto',
          style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kPrimaryColor),
      ),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: kCardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // (Se eliminó el título interno "Registrar nuevo producto", el AppBar ya tiene título)
                  const SizedBox(height: 4),

                  // Nombre (REQUIRED, debe contener letras, no solo números)
                  TextFormField(
                    controller: _nombreController,
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      labelText: 'Nombre del producto',
                      labelStyle: const TextStyle(color: kSecondaryTextColor),
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Ingrese un nombre';
                      }
                      final trimmed = value.trim();
                      // Evitar que sea solo números
                      if (!_containsLetter(trimmed)) {
                        return 'El nombre debe contener letras';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Precio (REQUIRED, número decimal, > 0)
                  TextFormField(
                    controller: _precioController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      labelText: 'Precio (venta)',
                      labelStyle: const TextStyle(color: kSecondaryTextColor),
                      hintText: 'Ej. 199.99',
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Ingrese un precio';
                      }
                      final double? val = double.tryParse(value.trim());
                      if (val == null) {
                        return 'Ingrese un número válido';
                      }
                      if (val <= 0) {
                        return 'El precio debe ser mayor a 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Stock actual (REQUIRED, entero, >= 0)
                  TextFormField(
                    controller: _stockActualController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      labelText: 'Stock actual',
                      labelStyle: const TextStyle(color: kSecondaryTextColor),
                      hintText: 'Ej. 10',
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Ingrese el stock actual';
                      }
                      final int? val = int.tryParse(value.trim());
                      if (val == null) {
                        return 'Ingrese un número entero válido';
                      }
                      if (val < 0) {
                        return 'El stock debe ser 0 o mayor';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Stock mínimo (REQUIRED, entero, >= 0, <= stock actual)
                  TextFormField(
                    controller: _stockMinimoController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: kTextColor),
                    decoration: InputDecoration(
                      labelText: 'Stock mínimo',
                      labelStyle: const TextStyle(color: kSecondaryTextColor),
                      hintText: 'Ej. 5',
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Ingrese el stock mínimo';
                      }
                      final int? minVal = int.tryParse(value.trim());
                      if (minVal == null) {
                        return 'Ingrese un número entero válido';
                      }
                      if (minVal < 0) {
                        return 'El stock mínimo debe ser 0 o mayor';
                      }
                      // Comprobamos contra stock actual (si está cargado)
                      final int? actualVal = int.tryParse(_stockActualController.text.trim());
                      if (actualVal != null && minVal > actualVal) {
                        return 'El stock mínimo no puede ser mayor que el stock actual';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Dropdown Categoría (manejo de fallo de carga sin romper la app)
                  Theme(
                    data: dropdownTheme,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<Map<String, dynamic>>(
                          isExpanded: true,
                          value: _categoriaSeleccionada,
                          dropdownColor: kCardColor,
                          iconEnabledColor: kPrimaryColor,
                          style: const TextStyle(color: kTextColor),
                          items: _categorias.map((categoria) {
                            return DropdownMenuItem<Map<String, dynamic>>(
                              value: categoria,
                              child: Text(
                                categoria['nombre'] ?? '',
                                style: const TextStyle(color: kTextColor),
                              ),
                            );
                          }).toList(),
                          onChanged: (_isLoadingCategories || _categorias.isEmpty)
                              ? null
                              : (value) {
                                  setState(() => _categoriaSeleccionada = value);
                                },
                          decoration: InputDecoration(
                            labelText: 'Categoría',
                            labelStyle: const TextStyle(color: kSecondaryTextColor),
                            filled: true,
                            fillColor: Colors.black26,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          validator: (value) => value == null ? 'Seleccione una categoría' : null,
                          hint: _isLoadingCategories
                              ? Row(
                                  children: const [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                    SizedBox(width: 8),
                                    Text('Cargando categorías...', style: TextStyle(color: kSecondaryTextColor)),
                                  ],
                                )
                              : (_loadCategoriesFailed
                                  ? const Text('No se pudieron cargar categorías (offline). Reintente.', style: TextStyle(color: kSecondaryTextColor))
                                  : const Text('Seleccione una categoría', style: TextStyle(color: kSecondaryTextColor))),
                        ),
                        if (_loadCategoriesFailed)
                          Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Row(
                              children: [
                                const Icon(Icons.cloud_off, color: kSecondaryTextColor, size: 16),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'No se pudieron cargar las categorías. Reintente o verifique su conexión.',
                                    style: TextStyle(color: kSecondaryTextColor, fontSize: 12),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Reintentar',
                                  icon: const Icon(Icons.refresh, color: kPrimaryColor),
                                  onPressed: _isLoadingCategories ? null : _cargarCategorias,
                                )
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Código de barras + generar (REQUIRED, dígitos, min 8)
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _codigoBarrasController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: const TextStyle(color: kTextColor),
                          decoration: InputDecoration(
                            labelText: 'Código de barras',
                            labelStyle: const TextStyle(color: kSecondaryTextColor),
                            hintText: 'Mínimo 8 dígitos',
                            filled: true,
                            fillColor: Colors.black26,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Ingrese o genere un código';
                            }
                            final val = value.trim();
                            if (val.length < 8) {
                              return 'El código debe tener al menos 8 dígitos';
                            }
                            if (!RegExp(r'^[0-9]+$').hasMatch(val)) {
                              return 'El código sólo debe contener dígitos';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.qr_code, color: kPrimaryColor),
                        tooltip: 'Generar código de barras',
                        onPressed: _generarCodigoBarras,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // BOTÓN GUARDAR
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _guardarProducto,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save, color: Colors.black),
                      label: Text(
                        _isSaving ? 'Guardando...' : 'Guardar Producto',
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
