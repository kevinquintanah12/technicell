import 'package:flutter/material.dart';
import 'package:flutter_starter/src/screens/menu/user_management.dart';

import 'constants.dart';
import 'screens/home/home_screen.dart';
import 'screens/home/home_screen_empleado.dart';
import 'screens/login/launchscreen.dart';

import 'screens/login/login_screen.dart';
import 'screens/menu/registerbutton.dart';
import 'screens/menu/clientes.dart';
import 'screens/menu/productos.dart';
import 'screens/menu/nuevo_producto.dart';
import 'screens/menu/inventario_catalogo_page.dart';
import 'screens/menu/buscar.dart';
import 'screens/menu/pendientes.dart';


class MainApplication extends StatelessWidget {
  const MainApplication({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Flutter Starter',

      // ✅ Define las rutas principales
      routes: {
        homeRoute: (_) => const HomeScreen(),
        homeEmpleadoRoute: (_) => const HomeScreenEmpleado(),
        UserManagement: (_) => const UserManagementScreen(),

        loginRoute: (_) =>  LoginScreen(),
        registrarRoute: (_) =>  RegisterPage(),
        clientesRoute: (_) =>  ClientesPage(),
        productosRoute: (_) =>  ProductosPage(),
        productosNuevoRoute: (_) =>  NuevoProductoPage(),
        inventarioRoute: (_) =>  InventarioPage(),
        buscarRoute: (_) =>  BuscarPorCamaraPage(),
        pendientesRoute: (_) =>  PendientesPage(),
        launchRoute:  (_) =>  LaunchScreen(),







      },

      // ✅ Indica cuál será la primera pantalla
      initialRoute: launchRoute, // Muestra primero el LoginScreen
    );
  }
}
