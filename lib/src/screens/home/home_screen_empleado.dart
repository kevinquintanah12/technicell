import 'dart:math';
import 'package:flutter/material.dart';
import '../../constants.dart';

class HomeScreenEmpleado extends StatefulWidget {
  const HomeScreenEmpleado({Key? key}) : super(key: key);

  @override
  _HomeScreenEmpleadoState createState() => _HomeScreenEmpleadoState();
}

class _HomeScreenEmpleadoState extends State<HomeScreenEmpleado> {
  final Color backgroundColor = const Color(0xFF1E1E1E);
  final Color accentColor = const Color(0xFFFFC107);
  final Color textColor = Colors.white;

  // Lista inicial (puede contener elementos eliminables)
  final List<Map<String, dynamic>> buttons = [
    {'title': 'Registrar', 'icon': Icons.add, 'locked': false},
    {'title': 'Pendientes', 'icon': Icons.pending_actions, 'locked': false},
    {'title': 'Clientes', 'icon': Icons.people, 'locked': true},
    {'title': 'Punto de Venta', 'icon': Icons.point_of_sale, 'locked': true},
    {'title': 'Inventario', 'icon': Icons.list_alt, 'locked': true},
    {'title': 'Buscar', 'icon': Icons.search, 'locked': false},
    // Si alguien agregara 'Administrar Ventas' o 'Reportes' aquí, se eliminarán en initState.
  ];

  @override
  void initState() {
    super.initState();
    // Eliminamos 'Administrar Ventas' y 'Reportes' si existieran
    buttons.removeWhere((b) =>
        (b['title'] as String).toLowerCase() == 'administrar ventas' ||
        (b['title'] as String).toLowerCase() == 'reportes');
  }

  Future<void> _requestAccess(String title, String routeName) async {
    final TextEditingController codeController = TextEditingController();
    const String validCode = "2468"; // 🔐 Código de acceso

    final bool? authorized = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2A2A2A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Row(
          children: const [
            Icon(Icons.lock_outline, color: Colors.amber),
            SizedBox(width: 10),
            Text('Acceso restringido',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'El módulo "$title" está restringido.\n\n'
              'Ingresa el código de autorización para continuar.',
              style: const TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: codeController,
              obscureText: true,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Código de acceso',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: Colors.black26,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Colors.redAccent)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              if (codeController.text.trim() == validCode) {
                Navigator.of(context).pop(true);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Código incorrecto.'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            child: const Text('Ingresar', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (authorized == true) {
      Navigator.pushNamed(context, routeName);
    }
  }

  void _onButtonPressed(String title) {
    switch (title) {
      case 'Registrar':
        Navigator.pushNamed(context, registrarRoute);
        break;
      case 'Pendientes':
        Navigator.pushNamed(context, pendientesRoute);
        break;
      case 'Clientes':
        _requestAccess('Clientes', clientesRoute);
        break;
      case 'Punto de Venta':
        _requestAccess('Punto de Venta', productosRoute);
        break;
      case 'Inventario':
        _requestAccess('Inventario', inventarioRoute);
        break;
      case 'Buscar':
        Navigator.pushNamed(context, buscarRoute);
        break;
      default:
        print('Botón $title presionado');
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final padding = 24.0;
    final crossAxisCount = 2;
    final spacing = 24.0;

    final topBarHeight = kToolbarHeight + MediaQuery.of(context).padding.top;
    final rows = (buttons.length / crossAxisCount).ceil();

    final availableWidth =
        size.width - padding * 2 - spacing * (crossAxisCount - 1);
    final availableHeight =
        size.height - topBarHeight - padding * 2 - spacing * (rows - 1);

    final cellWidth = availableWidth / crossAxisCount;
    final cellHeight = max(0.0, availableHeight / rows);
    const labelHeight = 24.0 + 8.0;
    final circleSize = min(cellWidth, max(0.0, cellHeight - labelHeight));
    final childAspectRatio = (cellWidth / max(1.0, cellHeight));

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        title: const Text(
          'Panel Empleado',
          style: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: EdgeInsets.all(padding),
        child: GridView.count(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: spacing,
          crossAxisSpacing: spacing,
          childAspectRatio: childAspectRatio,
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          children: buttons.map((btn) {
            return _buildCircleButton(
              btn['title'],
              btn['icon'],
              circleSize,
              btn['locked'] ? Colors.grey.shade700 : accentColor,
              btn['locked'],
              () => _onButtonPressed(btn['title']),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCircleButton(
      String title, IconData icon, double size, Color color, bool locked, VoidCallback onPressed) {
    return GestureDetector(
      onTap: onPressed,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(icon,
                      color: locked ? Colors.white54 : Colors.black,
                      size: size * 0.5),
                ),
              ),
              if (locked) const Icon(Icons.lock, color: Colors.white70, size: 28),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
