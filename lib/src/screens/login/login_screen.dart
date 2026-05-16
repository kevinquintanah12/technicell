import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../constants.dart';

/// -------------------- TRANSICIÓN FADE + SCALE --------------------
class FadeScalePageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  FadeScalePageRoute({required this.page})
      : super(
          transitionDuration: const Duration(milliseconds: 450),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final fade = CurvedAnimation(parent: animation, curve: Curves.easeOut);
            final scale = Tween<double>(begin: 0.98, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOut),
            );
            return FadeTransition(
              opacity: fade,
              child: ScaleTransition(scale: scale, child: child),
            );
          },
        );
}

/// -------------------- WIDGET OVERLAY DE CARGA (MUY MINIMALISTA) --------------------
class LoadingOverlayWidget extends StatelessWidget {
  final String? message;
  const LoadingOverlayWidget({Key? key, this.message}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Fondo semitransparente que bloquea interacción.
    return Material(
      color: Colors.black.withOpacity(0.28),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14.0, horizontal: 18.0),
          constraints: const BoxConstraints(minWidth: 120, maxWidth: 260),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.65),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.25), blurRadius: 10, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.6, valueColor: AlwaysStoppedAnimation(Colors.white)),
              ),
              if (message != null) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    message!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// -------------------- PANTALLA DE LOGIN (modificada, sin timeout) --------------------
class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with TickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();

  bool _isLoading = false;

  List<String> _savedUsers = [];
  String? _selectedUser;

  // Control de vistas:
  bool _showAuth = false; // true -> vista de auth
  bool _isNewUser = false; // true -> email+password, false -> solo contraseña

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  static const String _savedUsersKey = 'saved_users';

  @override
  void initState() {
    super.initState();
    _loadSavedUsers();
    _checkAutoLogin();
  }

  Future<void> _loadSavedUsers() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedUsers = prefs.getStringList(_savedUsersKey) ?? [];
    });
  }

  Future<void> _saveUserEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_savedUsersKey) ?? [];
    if (!list.contains(email)) {
      list.insert(0, email);
      await prefs.setStringList(_savedUsersKey, list);
    }
  }

  Future<void> _checkAutoLogin() async {
    final token = await _secureStorage.read(key: 'auth_token');
    final role = await _secureStorage.read(key: 'auth_role');
    if (token != null && role != null && mounted) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        homeRoute,
        (route) => false,
        arguments: {'role': role},
      );
    }
  }

  // -------------------- LOGIN con overlay (sin timeout) --------------------
  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showSnack('Ingresa correo y contraseña');
      return;
    }

    OverlayEntry? overlayEntry;
    setState(() => _isLoading = true);

    try {
      // mostrar overlay minimal
      overlayEntry = OverlayEntry(builder: (context) {
        return const LoadingOverlayWidget(message: 'Cargando...');
      });
      Overlay.of(context)!.insert(overlayEntry);

      // petición HTTP (sin .timeout para evitar TimeoutException)
      final response = await http.post(
        Uri.parse('https://technicell-api-1.onrender.com/users/users/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );

      // breve pausa para mejor UX (opcional)
      await Future.delayed(const Duration(milliseconds: 220));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final role = data['role'].toString().toLowerCase();
        final token = data['token'];

        await _saveUserEmail(email);
        await _secureStorage.write(key: 'auth_token', value: token);
        await _secureStorage.write(key: 'auth_role', value: role);

        // removemos overlay y navegamos
        try {
          overlayEntry?.remove();
        } catch (_) {}
        if (!mounted) return;

        Navigator.of(context).pushNamedAndRemoveUntil(
          homeRoute,
          (route) => false,
          arguments: {'role': role},
        );
      } else {
        // credenciales incorrectas u otro status
        try {
          overlayEntry?.remove();
        } catch (_) {}
        _showSnack('Credenciales incorrectas');
      }
    } on SocketException {
      try {
        overlayEntry?.remove();
      } catch (_) {}
      _showSnack('Sin conexión a internet');
    } catch (e) {
      try {
        overlayEntry?.remove();
      } catch (_) {}
      _showSnack('Error: $e');
    } finally {
      // por seguridad, intentamos remover overlay si quedó
      try {
        overlayEntry?.remove();
      } catch (_) {}
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  // Seleccionar usuario guardado -> abrir auth (solo contraseña)
  void _selectUser(String user) {
    setState(() {
      _selectedUser = user;
      _emailController.text = user;
      _isNewUser = false;
      _showAuth = true;
    });
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) _passwordFocus.requestFocus();
    });
  }

  // Ingresar nuevo -> abrir auth (mostrar email + contraseña)
  void _enterNewUser() {
    setState(() {
      _selectedUser = null;
      _emailController.clear();
      _passwordController.clear();
      _isNewUser = true;
      _showAuth = true;
    });
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  // Volver al chooser
  void _backToChooser() {
    setState(() {
      _showAuth = false;
      _isNewUser = false;
      _passwordController.clear();
    });
  }

  InputDecoration _inputDecoration(IconData icon, {String? hint}) {
    return InputDecoration(
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.grey.shade100,
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _userAvatar(String email, {double radius = 28}) {
    final initials = email.isNotEmpty
        ? email.trim().split('@')[0].split('.').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase()
        : '?';
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.blueGrey.shade700,
      child: Text(initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // colores y dimensiones
    const backgroundGray = Color(0xFFF4F6F8);
    const darkBlue = Color(0xFF21325E);
    const yellow = Color(0xFFF1D00A);

    final maxWidth = MediaQuery.of(context).size.width;
    final cardWidth = maxWidth > 900 ? 760.0 : (maxWidth > 700 ? 640.0 : maxWidth * 0.94);

    return Scaffold(
      backgroundColor: backgroundGray,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: cardWidth),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: _showAuth ? _buildAuthView(darkBlue, yellow) : _buildChooserView(darkBlue),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ========== VISTA CHOOSER REQUERIDA: lista de usuarios (izq) y "Ingresar nuevo" (der) ==========
  Widget _buildChooserView(Color darkBlue) {
    // si no hay usuarios guardados mostramos solo el panel de Ingresar nuevo centrado
    if (_savedUsers.isEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Ingresa', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: darkBlue)),
          const SizedBox(height: 8),
          Text('No hay cuentas guardadas. Ingresa una nueva.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: _enterNewUser,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_add_alt_1, size: 30),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ingresar nuevo', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('Usa otro correo para acceder', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Si hay usuarios: layout responsive (Row en ancho, Column en móvil)
    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth > 600;

      // Panel izquierdo: lista de usuarios (si varios)
      final usersPanel = Container(
        width: isWide ? (constraints.maxWidth * 0.52) : double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cuentas guardadas', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: isWide ? 320 : 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _savedUsers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final u = _savedUsers[i];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectUser(u),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            _userAvatar(u, radius: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(u, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text('Último acceso', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                                ],
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_right, color: Colors.grey),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );

      // Panel derecho: tarjeta "Ingresar nuevo"
      final enterPanel = GestureDetector(
        onTap: _enterNewUser,
        child: Container(
          width: isWide ? (constraints.maxWidth * 0.38) : double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.person_add_alt_1, size: 34),
              ),
              const SizedBox(height: 12),
              const Text('Ingresar nuevo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              Text('Usa otro correo para acceder', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _enterNewUser,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Usar otro correo'),
                ),
              ),
            ],
          ),
        ),
      );

      if (isWide) {
        // Row: users left, enter right
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Ingresa', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: darkBlue)),
            const SizedBox(height: 8),
            Text('Selecciona tu cuenta o usa otro correo', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // left
                Expanded(flex: 6, child: usersPanel),
                const SizedBox(width: 16),
                // right
                Expanded(flex: 4, child: enterPanel),
              ],
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () {
                // opción administrar cuentas
              },
              child: Text('Administrar cuentas guardadas', style: TextStyle(color: Colors.grey.shade700)),
            ),
          ],
        );
      } else {
        // Column: users then enter
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Ingresa', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: darkBlue)),
            const SizedBox(height: 8),
            Text('Selecciona tu cuenta o usa otro correo', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 14),
            usersPanel,
            const SizedBox(height: 12),
            enterPanel,
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                // opción administrar cuentas
              },
              child: Text('Administrar cuentas guardadas', style: TextStyle(color: Colors.grey.shade700)),
            ),
          ],
        );
      }
    });
  }

  // Vista de autenticación (email+password o solo contraseña)
  Widget _buildAuthView(Color darkBlue, Color yellow) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header con botón volver
        Row(
          children: [
            IconButton(
              onPressed: _backToChooser,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 6),
            Text(
              'Ingresa',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: darkBlue),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _isNewUser ? 'Escribe tu correo y contraseña' : 'Continúa con tu contraseña',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 14),

        // Si es nuevo: campo correo; si es usuario seleccionado: tarjeta del usuario
        AnimatedCrossFade(
          firstChild: Column(
            children: [
              TextField(
                controller: _emailController,
                focusNode: _emailFocus,
                decoration: _inputDecoration(Icons.email_outlined, hint: 'Correo electrónico'),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              const SizedBox(height: 12),
            ],
          ),
          secondChild: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    _userAvatar(_selectedUser ?? '', radius: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedUser ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text('Cuenta guardada', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _backToChooser,
                      child: const Text('Cambiar', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
          crossFadeState: _isNewUser ? CrossFadeState.showFirst : CrossFadeState.showSecond,
          duration: const Duration(milliseconds: 260),
          firstCurve: Curves.easeInOut,
          secondCurve: Curves.easeInOut,
        ),

        // Campo contraseña
        TextField(
          controller: _passwordController,
          focusNode: _passwordFocus,
          obscureText: true,
          decoration: _inputDecoration(Icons.lock_outline, hint: 'Contraseña'),
          onSubmitted: (_) => _isLoading ? null : _login(),
        ),
        const SizedBox(height: 18),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _login,
            style: ElevatedButton.styleFrom(
              backgroundColor: yellow,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Ingresa',
              style: TextStyle(
                color: Colors.black,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              // acción recuperar contraseña
            },
            child: Text('¿Olvidaste tu contraseña?', style: TextStyle(color: Colors.grey.shade700)),
          ),
        ),
      ],
    );
  }
}

/// -------------------- WIDGET DUMMY PARA EJEMPLO DE NAVEGACIÓN --------------------
/// Reemplaza por tu pantalla real (homeRoute/homeEmpleadoRoute) en tu app.
class _HomeDummy extends StatelessWidget {
  final String title;
  const _HomeDummy({Key? key, required this.title}) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: const Center(child: Text('Bienvenido al Dashboard')),
    );
  }
}
