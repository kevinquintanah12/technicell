// result_dashboard_screen.dart (modificado) — v2
// Diseñado para colocarse junto a buscar_por_camara_page.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ===== PALETA ajustada a blancos, amarillos, negros y grises =====
const Color kPrimaryColor = Color(0xFFFFC107); // amarillo/acento
const Color kSidebarColor = Color(0xFF111111); // casi negro para sidebar (ya no se mostrará)
const Color kBackgroundLight = Color(0xFFF7F7F7); // fondo principal claro/gris
const Color kCardColorLight = Colors.white;
const Color kTextDark = Color(0xFF111111);
const Color kTextColor = Color(0xFF222222);
const double sidebarWidth = 220;

class ResultDashboardScreen extends StatelessWidget {
  final Map<String, dynamic> data;
  final String? imagePath;

  // Callbacks opcionales que el consumidor del widget puede pasar
  final void Function(String id)? onLiquidarConfirm;
  final void Function(dynamic it)? onMarcarReparando;
  final void Function(dynamic payload)? onShowActions;

  const ResultDashboardScreen({
    Key? key,
    required this.data,
    this.imagePath,
    this.onLiquidarConfirm,
    this.onMarcarReparando,
    this.onShowActions,
  }) : super(key: key);

  // Etiquetas amigables
  static const Map<String, String> _friendlyLabels = {
    'nombre': 'Nombre',
    'title': 'Nombre',
    'codigo': 'Código',
    'codigo_qr': 'Código QR',
    'id': 'ID',
    'ticket': 'Ticket',
    'estado': 'Estado',
    'status': 'Estado',
    'descripcion': 'Descripción',
    'detalle': 'Detalle',
    'cliente': 'Cliente',
    'ubicacion': 'Ubicación',
    'fecha': 'Fecha',
    'creado_en': 'Creado',
    'actualizado_en': 'Última actualización',
  };

  @override
  Widget build(BuildContext context) {
    final visibleFields = <MapEntry<String, String>>[];
    final otherFields = <MapEntry<String, dynamic>>[];
    final imageUrls = <String>[];

    data.forEach((k, v) {
      final keyLower = k.toLowerCase();
      if (_friendlyLabels.containsKey(keyLower)) {
        visibleFields.add(MapEntry(_friendlyLabels[keyLower]!, v?.toString() ?? ''));
      } else {
        otherFields.add(MapEntry(k, v));
      }

      if (keyLower == 'foto_url' || keyLower == 'fotourls' || keyLower == 'fotos' || keyLower == 'imagenes') {
        if (v is String) {
          try {
            final decoded = jsonDecode(v);
            if (decoded is Map) {
              for (final val in decoded.values) {
                if (val is String && (val.startsWith('http://') || val.startsWith('https://'))) imageUrls.add(val);
              }
            } else if (decoded is List) {
              for (final it in decoded) {
                if (it is String && (it.startsWith('http://') || it.startsWith('https://'))) imageUrls.add(it);
              }
            } else if (v.startsWith('http://') || v.startsWith('https://')) {
              imageUrls.add(v);
            }
          } catch (_) {
            if (v.startsWith('http://') || v.startsWith('https://')) imageUrls.add(v);
          }
        } else if (v is Map) {
          for (final val in v.values) {
            if (val is String && (val.startsWith('http://') || val.startsWith('https://'))) imageUrls.add(val);
          }
        } else if (v is List) {
          for (final it in v) {
            if (it is String && (it.startsWith('http://') || it.startsWith('https://'))) imageUrls.add(it);
          }
        }
      }

      if (keyLower.contains('img') || keyLower.contains('foto') || keyLower.contains('image') || keyLower.contains('imagen') || keyLower.contains('photos')) {
        if (v is String && (v.startsWith('http://') || v.startsWith('https://'))) imageUrls.add(v);
        if (v is List) {
          for (final it in v) {
            if (it is String && (it.startsWith('http://') || it.startsWith('https://'))) imageUrls.add(it);
          }
        }
      }
    });

    if (imagePath != null) {
      imageUrls.insert(0, 'file://$imagePath');
    }

    void _openImageDialog(String urlOrFile) {
      showDialog(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Hero(
              tag: urlOrFile,
              child: urlOrFile.startsWith('file://')
                  ? Image.file(File(urlOrFile.replaceFirst('file://', '')), fit: BoxFit.contain)
                  : Image.network(urlOrFile, fit: BoxFit.contain),
            ),
          ),
        ),
      );
    }

    Future<void> _onMenuSelected(String v, {String? id, dynamic it}) async {
      // Nuevas acciones: ver_ticket, abonar, borrar; mantenemos reparar/liquidar
      if (v == 'liquidar') {
        final targetId = id ?? _findCode()?.toString();
        if (onLiquidarConfirm != null && targetId != null) {
          onLiquidarConfirm!(targetId);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Liquidar: ${targetId ?? 'sin id'}')));
        }
      } else if (v == 'reparar') {
        if (onMarcarReparando != null) {
          onMarcarReparando!(it ?? data);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marcar en reparación')));
        }
      } else if (v == 'ver_ticket' || v == 'abonar' || v == 'borrar') {
        if (onShowActions != null) {
          onShowActions!({'action': v, 'item': it ?? data});
        } else {
          final label = v == 'ver_ticket' ? 'Ver ticket' : v == 'abonar' ? 'Abonar' : 'Borrar';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label seleccionado')));
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Acción no reconocida')));
      }
    }

    final mq = MediaQuery.of(context);
    final wide = mq.size.width >= 1000;

    return Scaffold(
      backgroundColor: kBackgroundLight,
      // eliminado drawer/ sidebar para quitar el panel negro de LOGIX
      body: SafeArea(
        child: Column(
          children: [
            // Top bar: back, título (marca + modelo) y home
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              color: kBackgroundLight,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _titleFromData(),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kTextDark),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.home),
                    onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                  ),
                ],
              ),
            ),

            // Contenedor principal: izquierda (acciones) - derecha (detalle)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ÁREA DE ACCIONES (reemplaza la lista de datos)
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Acciones', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kTextDark)),
                          const SizedBox(height: 12),

                          // Botones principales de acción
                          Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                                    icon: const Icon(Icons.check_circle_outline),
                                    label: const Text('Liquidar reparación'),
                                    onPressed: () async {
                                      final id = _findCode()?.toString();
                                      await _onMenuSelected('liquidar', id: id, it: data);
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[900], foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                                    icon: const Icon(Icons.construction),
                                    label: const Text('Marcar en reparación'),
                                    onPressed: () async => await _onMenuSelected('reparar', it: data),
                                  ),
                                  const SizedBox(height: 10),

                                  // "Más acciones" ahora es un menú con: Ver ticket, Abonar, Borrar
                                  PopupMenuButton<String>(
                                    onSelected: (v) async => await _onMenuSelected(v, it: data),
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.more_horiz),
                                      label: const Text('Más acciones'),
                                      onPressed: null,
                                    ),
                                    itemBuilder: (ctx) => [
                                      const PopupMenuItem(value: 'ver_ticket', child: Text('Ver ticket')),
                                      const PopupMenuItem(value: 'abonar', child: Text('Abonar')),
                                      const PopupMenuItem(value: 'borrar', child: Text('Borrar')),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 18),

                          const SizedBox(height: 18),

                          // Pequeña galería (si hay imágenes)
                          if (imageUrls.isNotEmpty) ...[
                            const Text('Imágenes relacionadas', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 92,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemBuilder: (ctx, idx) {
                                  final u = imageUrls[idx];
                                  final w = u.startsWith('file://')
                                      ? Image.file(File(u.replaceFirst('file://', '')), width: 140, height: 84, fit: BoxFit.cover)
                                      : Image.network(u, width: 140, height: 84, fit: BoxFit.cover);
                                  return GestureDetector(onTap: () => _openImageDialog(u), child: ClipRRect(borderRadius: BorderRadius.circular(8), child: w));
                                },
                                separatorBuilder: (_, __) => const SizedBox(width: 10),
                                itemCount: imageUrls.length,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(width: 20),

                    // PANEL DE DETALLE (30%) — conserva el diseño y ahora sólo muestra detalle
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kCardColorLight,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 6))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header del detalle
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(_titleFromData(), style: const TextStyle(color: kTextDark, fontSize: 18, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 6),
                                      Text(_subtitleFromData(), style: TextStyle(color: Colors.grey[700])),
                                    ],
                                  ),
                                ),

                                // eliminamos el icono de detalles completos
                                const SizedBox(width: 8),
                              ],
                            ),
                            const SizedBox(height: 12),

                            const Text('Información', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),

                            // Campos amigables — mostramos aquí la información resumida
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    ...visibleFields.map((e) => _listTileForField(e.key, e.value)),
                                    if (otherFields.isNotEmpty) const SizedBox(height: 8),
                                    if (otherFields.isNotEmpty) const Align(alignment: Alignment.centerLeft, child: Text('Más información', style: TextStyle(fontWeight: FontWeight.bold))),
                                    const SizedBox(height: 6),
                                    ...otherFields.map((e) => _listTileForField(e.key, _friendlyValue(e.value))),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
                                    icon: const Icon(Icons.edit),
                                    label: const Text('Editar'),
                                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Editar (implementar)'))),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Botón para regresar (misma acción que el top back)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.grey[200], foregroundColor: kTextDark),
                                  onPressed: () => Navigator.of(context).maybePop(),
                                  child: const Icon(Icons.arrow_back),
                                )
                              ],
                            )
                          ],
                        ),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Nota: dejamos el sidebar y helper widgets definidos por si los quieres volver a usar,
  // pero no se renderizan en la UI principal (el panel negro fue removido).
  Widget _buildSidebar(BuildContext context, {bool compact = true}) {
    return Container(
      color: kSidebarColor,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 18, vertical: 20),
      child: Column(
        children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: kPrimaryColor, borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.local_shipping, color: Colors.black, size: 22),
            ),
            const SizedBox(width: 12),
            if (!compact)
              const Text('LOGIX', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
          const SizedBox(height: 20),
          _sidebarItem(Icons.dashboard, 'Dashboard'),
          _sidebarItem(Icons.inbox, 'Paquetes'),
          _sidebarItem(Icons.people, 'Clientes'),
          _sidebarItem(Icons.map, 'Rutas'),
          _sidebarItem(Icons.settings, 'Configuración'),
          const Spacer(),
          InkWell(
            onTap: () {},
            child: Row(children: [
              CircleAvatar(backgroundColor: Colors.white24, child: const Icon(Icons.person, color: Colors.white)),
              const SizedBox(width: 10),
              if (!compact) const Expanded(child: Text('Kevin Q.', style: TextStyle(color: Colors.white))),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _sidebarItem(IconData icon, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ]),
    );
  }

  Widget _buildResourceCard(String title, String subtitle, IconData icon, {dynamic it}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: kCardColorLight, borderRadius: BorderRadius.circular(10), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 6))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.12), borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: kPrimaryColor)),
            const Spacer(),

            // Menú de acciones: Ver ticket, Abonar, Borrar
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'ver_ticket' || v == 'abonar' || v == 'borrar') {
                  if (onShowActions != null) {
                    onShowActions!({'action': v, 'item': it});
                  }
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(value: 'ver_ticket', child: Text('Ver ticket', style: TextStyle(color: kTextColor))),
                const PopupMenuItem(value: 'abonar', child: Text('Abonar', style: TextStyle(color: kTextColor))),
                const PopupMenuItem(value: 'borrar', child: Text('Borrar', style: TextStyle(color: kTextColor))),
              ],
            ),
          ]),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(subtitle, style: TextStyle(color: Colors.grey[700], fontSize: 12)),
        ],
      ),
    );
  }

  Widget _listTileForField(String title, String value) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 0,
      color: kCardColorLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        title: Text(_normalizeKey(title), style: const TextStyle(fontSize: 12, color: Colors.grey)),
        subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        trailing: IconButton(
          icon: const Icon(Icons.copy, color: kTextDark),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
          },
        ),
      ),
    );
  }

  // Ahora el título intenta concatenar marca + modelo si existen
  String _titleFromData() {
    final brandKeys = ['marca', 'brand'];
    final modelKeys = ['modelo', 'model'];

    String? brand;
    String? model;

    for (final k in brandKeys) {
      if (data.containsKey(k) && data[k] != null) {
        brand = data[k].toString();
        break;
      }
    }
    for (final k in modelKeys) {
      if (data.containsKey(k) && data[k] != null) {
        model = data[k].toString();
        break;
      }
    }

    if (brand != null && model != null) return '$brand $model';
    if (brand != null) return brand;
    if (model != null) return model;

    // Fallbacks previos
    final possible = ['nombre', 'title', 'codigo', 'id', 'ticket'];
    for (final k in possible) {
      if (data.containsKey(k) && data[k] != null) return data[k].toString();
    }
    return 'Elemento';
  }

  String _subtitleFromData() {
    final possible = ['estado', 'status', 'descripcion', 'detalle'];
    for (final k in possible) {
      if (data.containsKey(k) && data[k] != null) return data[k].toString();
    }
    return '';
  }

  static String _friendlyValue(dynamic v) {
    if (v == null) return '';
    if (v is String || v is num || v is bool) return v.toString();
    try {
      final encoded = json.encode(v);
      if (encoded.length > 200) return '${encoded.substring(0, 200)}...';
      return encoded;
    } catch (_) {
      return v.toString();
    }
  }

  // Normaliza claves tipo "foto_url" a un label legible: "Fotos" o convierte snake_case a Title Case
  String _normalizeKey(String key) {
    final keyLower = key.toLowerCase();
    if (keyLower == 'foto_url' || keyLower == 'fotourls' || keyLower == 'fotos' || keyLower == 'imagenes') return 'Fotos';
    // Si ya viene como etiqueta amigable (por ejemplo 'Nombre'), la devolvemos tal cual
    if (_friendlyLabels.containsValue(key)) return key;
    // Reemplaza guiones y _ por espacios y capitaliza cada palabra
    final cleaned = key.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    final parts = cleaned.split(RegExp(r'\s+'));
    final capitalized = parts.map((p) {
      if (p.isEmpty) return '';
      return p[0].toUpperCase() + (p.length > 1 ? p.substring(1) : '');
    }).join(' ');
    return capitalized;
  }

  dynamic _findCode() {
    final keys = data.keys.map((k) => k.toLowerCase()).toList();
    if (keys.contains('codigo') && data['codigo'] != null) return data['codigo'];
    if (keys.contains('codigo_qr') && data['codigo_qr'] != null) return data['codigo_qr'];
    if (keys.contains('id') && data['id'] != null) return data['id'];
    return null;
  }
}
