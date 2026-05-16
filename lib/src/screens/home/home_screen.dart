import 'dart:math';
import 'package:flutter/material.dart';
import '../../constants.dart'; // Asumiendo que esta ruta es correcta

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Paleta de colores minimalista
  final Color backgroundColor = const Color(0xFF1E1E1E); // Negro/Gris oscuro
  final Color accentColor = const Color(0xFFFFC107);     // Amarillo (Botón central)
  final Color textColor = Colors.white;                 // Blanco (Texto y íconos)

  // Colores para los botones normales (Gris muy oscuro sobre fondo Negro)
  final Color buttonBackgroundColor = const Color(0xFF2C2C2C);
  final Color buttonIconColor = Colors.white;

  // Colores para el botón central destacado (Registrar)
  final Color centralButtonBgColor = const Color(0xFFFFC107); // Amarillo (accentColor)
  final Color centralButtonIconColor = Colors.black; // El ícono es negro.

  // Reorganizamos los botones para que 'Registrar' quede en la posición central (índice 4)
  final List<Map<String, dynamic>> allButtons = [
    // Fila 1
    {'title': 'Punto de Venta', 'icon': Icons.point_of_sale, 'route': productosRoute, 'locked': false},
    {'title': 'Administrar Ventas', 'icon': Icons.sell, 'route': "", 'locked': true}, // BLOQUEADO (sin candado visual)
    {'title': 'Buscar', 'icon': Icons.search, 'route': buscarRoute, 'locked': false},
    // Fila 2
    {'title': 'Pendientes', 'icon': Icons.pending_actions, 'route': pendientesRoute, 'locked': false},
    {'title': 'Registrar', 'icon': Icons.app_registration, 'route': registrarRoute, 'locked': false}, // BOTÓN CENTRAL AMARILLO
    {'title': 'Clientes', 'icon': Icons.people, 'route': clientesRoute, 'locked': true}, // AHORA BLOQUEADO
    // Fila 3
    {'title': 'Inventario', 'icon': Icons.list_alt, 'route': inventarioRoute, 'locked': false},
    {'title': 'Mostrar Empleados', 'icon': Icons.manage_accounts, 'route': UserManagement, 'locked': true}, // RENOMBRADO
    {'title': 'Reportes', 'icon': Icons.analytics, 'route': "", 'locked': true}, // BLOQUEADO (sin candado visual)
  ];

  void _onButtonPressed(Map<String, dynamic> btn) {
    final bool locked = btn['locked'] ?? false;
    final String title = btn['title'] ?? 'Función';

    if (locked) {
      // Mensaje claro para funciones en desarrollo
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$title — En desarrollo. Pronto disponible.'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    if (btn['route'] != "") {
      Navigator.pushNamed(context, btn['route']);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ruta para $title no definida')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const double basePadding = 24.0;
    const double preferredGap = 16.0;
    const int itemsPerRow = 3;
    // Ya no usamos scale global para mantener alineación

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        title: Text(
          'Panel Gerente',
          style: TextStyle(color: textColor, fontSize: 24, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final double availableHeight = constraints.maxHeight;
          final int totalRows = (allButtons.length / itemsPerRow).ceil();

          // Cálculo para el ajuste de pantalla completa sin scroll
          final double totalVerticalSpacing = preferredGap * (totalRows - 1) + basePadding * 2;
          final double availableButtonHeight = availableHeight - totalVerticalSpacing;
          final double itemHeight = availableButtonHeight / totalRows;

          final double availableWidth = constraints.maxWidth - basePadding * 2;
          final double itemWidth = (availableWidth - preferredGap * (itemsPerRow - 1)) / itemsPerRow;

          final double calculatedAspectRatio = itemWidth / itemHeight;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: basePadding, vertical: basePadding),
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(), // Evita el scroll
              shrinkWrap: true,
              itemCount: allButtons.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: itemsPerRow,
                crossAxisSpacing: preferredGap,
                mainAxisSpacing: preferredGap,
                childAspectRatio: calculatedAspectRatio, // Ajuste dinámico para llenar la pantalla
              ),
              itemBuilder: (context, index) {
                final Map<String, dynamic> item = allButtons[index];
                final bool isCentralButton = index == 4;
                final bool locked = item['locked'] ?? false;

                return _buildSquareButton(
                  item['title'],
                  item['icon'],
                  () => _onButtonPressed(item),
                  isCentralButton: isCentralButton,
                  locked: locked,
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildSquareButton(
    String title,
    IconData icon,
    VoidCallback onPressed, {
    bool isCentralButton = false,
    bool locked = false,
  }) {
    // Ajustes internos: el botón central tiene un ícono más grande pero SIN cambiar el layout del Grid
    final double iconFactor = isCentralButton ? 0.72 : 0.55; // Fracción del tamaño del contenedor
    final double fontSize = isCentralButton ? 15.0 : 14.0;
    final double borderRadiusFactor = isCentralButton ? 0.18 : 0.22;

    // Colores basados en si es el botón central (Amarillo/Negro) o normal (Gris Oscuro/Blanco)
    Color baseBgColor = isCentralButton ? centralButtonBgColor : buttonBackgroundColor;
    Color baseIconColor = isCentralButton ? centralButtonIconColor : buttonIconColor;

    // Si está bloqueado, atenuamos la apariencia (solo atenuación visual, sin candado)
    if (locked) {
      baseBgColor = baseBgColor.withOpacity(0.55);
      baseIconColor = baseIconColor.withOpacity(0.6);
    }

    // Texto en blanco siempre (se puede ajustar si quieres gris cuando está bloqueado)
    final Color currentTextColor = textColor.withOpacity(locked ? 0.7 : 1.0);

    return GestureDetector(
      onTap: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Contenedor del ícono
          Flexible(
            flex: 4,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Usamos el tamaño mínimo para que quede cuadrado dentro de la celda
                final double size = min(constraints.maxWidth, constraints.maxHeight);
                final double borderRadius = size * borderRadiusFactor;
                final double iconSize = size * iconFactor;

                return Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: baseBgColor,
                    borderRadius: BorderRadius.circular(borderRadius),
                  ),
                  child: Center(
                    child: Icon(icon, color: baseIconColor, size: iconSize),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          // El texto
          Flexible(
            flex: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: Text(
                title,
                style: TextStyle(
                  color: currentTextColor,
                  fontWeight: isCentralButton ? FontWeight.bold : FontWeight.w600,
                  fontSize: fontSize,
                  letterSpacing: 0.2,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
