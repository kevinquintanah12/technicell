import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants.dart';

class LaunchScreen extends StatefulWidget {
  const LaunchScreen({Key? key}) : super(key: key);

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slideLeft;
  late final Animation<Offset> _slideRight;
  late final Animation<double> _scaleCard;

  static const String _illustration = 'assets/launchimagen.jpg';

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);

    _slideLeft = Tween<Offset>(
      begin: const Offset(-0.14, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _slideRight = Tween<Offset>(
      begin: const Offset(0.14, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _scaleCard = Tween<double>(begin: 0.995, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxW = media.size.width;
    final maxH = media.size.height;

    final cardWidth =
        maxW > 1200 ? 1100.0 : (maxW * 0.92).clamp(600.0, maxW);
    final cardHeight =
        maxH > 800 ? maxH * 0.78 : (maxH * 0.78).clamp(420.0, maxH);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFB703),
              Color(0xFFFB8500),
            ],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _scaleCard,
              child: Container(
                width: cardWidth,
                height: cardHeight,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.20),
                      blurRadius: 40,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // ================= LEFT PANEL =================
                    Expanded(
                      flex: 6,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 48,
                          vertical: 36,
                        ),
                        child: SlideTransition(
                          position: _slideLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Technicell',
                                style: GoogleFonts.bebasNeue(
                                  textStyle: const TextStyle(
                                    fontSize: 72,
                                    height: 1.0,
                                    color: Color(0xFF023047),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'CONTROL DE NEGOCIO · PUNTO DE VENTA',
                                style: TextStyle(
                                  color: Colors.black87,
                                  fontSize: 14,
                                  letterSpacing: 1.8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 24),
                              const SizedBox(
                                width: 520,
                                child: Text(
                                  'Plataforma integral para gestionar ventas, inventarios, cajas y reportes en tiempo real. '
                                  'Diseñada para comercios que exigen velocidad, seguridad y control administrativo.',
                                  style: TextStyle(
                                    color: Colors.black54,
                                    fontSize: 16,
                                    height: 1.6,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 40),

                              // ===== BOTÓN ÚNICO =====
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      const Color(0xFF023047),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 36,
                                    vertical: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(14),
                                  ),
                                  elevation: 10,
                                ),
                                onPressed: () {
                                  Navigator.pushReplacementNamed(
                                      context, loginRoute);
                                },
                                child: const Text(
                                  'Continuar',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white, // 👈 texto blanco

                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Divider
                    Container(width: 1, color: Colors.black12),

                    // ================= RIGHT PANEL =================
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 24,
                        ),
                        child: SlideTransition(
                          position: _slideRight,
                          child: Column(
                            children: [
                              Expanded(
                                child: Image.asset(
                                  _illustration,
                                  width: double.infinity,
                                  height: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  'Diseñado para empresas',
                                  style: TextStyle(
                                    color: Colors.black45,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
