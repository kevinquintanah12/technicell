import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// 🎨 PALETA
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kCardColor = Color(0xFF1E1E1E);

class ClientesPage extends StatefulWidget {
  const ClientesPage({Key? key}) : super(key: key);

  @override
  State<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends State<ClientesPage> {
  final String baseUrl = 'https://api.tu-dominio.com';
  bool _loading = false;

  // 👇 Datos de ejemplo para mostrar diseño aunque no haya API
  List<dynamic> clientes = [
    {
      'nombre': 'Juan Pérez',
      'telefono': '555-123-4567',
      'correo': 'juanperez@mail.com',
      'direccion': 'Av. Central #102, CDMX',
      'fecha_registro': '2025-10-13',
      'comentarios': 'Cliente frecuente, solicita cotizaciones mensuales'
    },
    {
      'nombre': 'María López',
      'telefono': '555-987-6543',
      'correo': 'marialopez@mail.com',
      'direccion': 'Calle Reforma #22, Puebla',
      'fecha_registro': '2025-09-27',
      'comentarios': 'Prefiere contacto por WhatsApp'
    },
    {
      'nombre': 'Carlos Sánchez',
      'telefono': '555-333-1122',
      'correo': 'carloss@mail.com',
      'direccion': 'Blvd. Hidalgo #315, León',
      'fecha_registro': '2025-08-15',
      'comentarios': 'Cliente nuevo'
    },
  ];

  @override
  void initState() {
    super.initState();
    // Desactiva temporalmente el fetch de API para mostrar el diseño mock
    // _fetchClientes();
  }

  // 🔄 Ejemplo de cómo sería el fetch real si luego quieres activarlo
  Future<void> _fetchClientes() async {
    setState(() => _loading = true);
    try {
      final response = await http.get(Uri.parse('$baseUrl/clientes'));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (mounted) setState(() => clientes = data);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text('Error al cargar clientes: ${response.statusCode}'),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error al obtener clientes: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    // Aquí solo simula un refresco visual
    await Future.delayed(const Duration(seconds: 1));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Lista de clientes actualizada')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text(
          'Clientes registrados',
          style:
              TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 2,
      ),
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: kPrimaryColor),
              )
            : RefreshIndicator(
                color: kPrimaryColor,
                onRefresh: _refresh,
                child: clientes.isEmpty
                    ? const Center(
                        child: Text(
                          'No hay clientes registrados.',
                          style: TextStyle(
                              color: kSecondaryTextColor, fontSize: 16),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: clientes.length,
                        itemBuilder: (context, index) {
                          final cliente = clientes[index];
                          return _buildClienteCard(cliente);
                        },
                      ),
              ),
      ),
    );
  }

  Widget _buildClienteCard(dynamic cliente) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: kCardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: kPrimaryColor.withOpacity(0.8),
          child: Text(
            cliente['nombre'] != null && cliente['nombre'].isNotEmpty
                ? cliente['nombre'][0].toUpperCase()
                : '?',
            style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 20),
          ),
        ),
        title: Text(
          cliente['nombre'] ?? 'Sin nombre',
          style: const TextStyle(
              color: kTextColor, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            if (cliente['telefono'] != null)
              Text(
                'Tel: ${cliente['telefono']}',
                style: const TextStyle(color: kSecondaryTextColor),
              ),
            if (cliente['correo'] != null)
              Text(
                cliente['correo'],
                style: const TextStyle(color: kSecondaryTextColor),
              ),
            if (cliente['fecha_registro'] != null)
              Text(
                'Registrado: ${cliente['fecha_registro']}',
                style: const TextStyle(
                    color: kSecondaryTextColor, fontSize: 13),
              ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.info_outline, color: kPrimaryColor),
          onPressed: () => _mostrarDetalles(cliente),
        ),
      ),
    );
  }

  void _mostrarDetalles(dynamic cliente) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kCardColor,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          cliente['nombre'] ?? 'Cliente',
          style: const TextStyle(
              color: kPrimaryColor, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detalle('Teléfono', cliente['telefono']),
              _detalle('Correo', cliente['correo']),
              _detalle('Dirección', cliente['direccion']),
              _detalle('Fecha registro', cliente['fecha_registro']),
              _detalle('Comentarios', cliente['comentarios']),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar',
                style: TextStyle(color: kPrimaryColor)),
          ),
        ],
      ),
    );
  }

  Widget _detalle(String label, dynamic value) {
    if (value == null || value.toString().isEmpty)
      return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$label: $value',
        style: const TextStyle(color: kTextColor, fontSize: 14),
      ),
    );
  }
}
