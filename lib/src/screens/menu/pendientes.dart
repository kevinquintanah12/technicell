import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'documento_viewer_page.dart';

// ---------------------------
// Colores base (suministrados)
// ---------------------------
const Color kPrimaryColor = Color(0xFFFFC107); // ámbar
const Color kBackgroundColor = Color(0xFF121212); // fondo oscuro principal
const Color kTextColor = Color(0xFFE0E0E0); // texto principal claro
const Color kSecondaryTextColor = Color(0xFFB0B0B0); // subtítulos / textos secundarios
const Color kFieldBg = Color(0xFF2C2C2C); // fondo de campos
const Color kFieldText = Color(0xFFEEEEEE); // texto de campos (ajustado a claro)
const Color kHintColor = Color(0xFFAAAAAA); // hint en campos

class PendientesPage extends StatefulWidget {
  const PendientesPage({Key? key}) : super(key: key);

  @override
  State<PendientesPage> createState() => _PendientesPageState();
}

class _PendientesPageState extends State<PendientesPage> with SingleTickerProviderStateMixin {
  final String host = 'technicell-api-1.onrender.com';
  bool _loading = false;
  List<Map<String, dynamic>> items = [];
  String _selectedCategory = 'PENDIENTES';
  String _filter = '';

  late TabController _tabController;

  // Solo estas 3 opciones en el menú
  final List<String> categories = [
    'PENDIENTES',
    'REPARANDO',
    'LISTOS',
  ];

  final TextEditingController _searchCtrl = TextEditingController();

  // Table paging
  int _rowsPerPage = PaginatedDataTable.defaultRowsPerPage;
  int _initialFirstRowIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: categories.length, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      final c = categories[_tabController.index];
      _loadCategory(c);
    });
    // Cargar la categoría por defecto
    _loadCategory(_selectedCategory);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // Mapea categoría -> endpoint (ARREGLADO para usar tu router)
  String _endpointForCategory(String category) {
    switch (category) {
      case 'PENDIENTES':
        return 'equipos/equipos/pendientes';
      case 'REPARANDO':
        return 'equipos/equipos/reparacion';
      case 'LISTOS':
        // no devolvemos path aquí porque usamos query param en _loadCategory
        return 'equipos/equipos';
      default:
        return 'equipos/equipos/pendientes';
    }
  }

  // -------------------------
  // CARGA DE CATEGORÍA (completa)
  // -------------------------
  Future<void> _loadCategory(String category) async {
    setState(() {
      _selectedCategory = category;
      _loading = true;
      items = [];
    });

    Uri uri;
    try {
      if (category == 'LISTOS') {
        // Usar endpoint que devuelve listos incluyendo archivados.
        // Si tu backend no usa 'equipos/equipos/reparados' cambia aquí por 'equipos/reparados'
        uri = Uri.https(host, 'equipos/equipos/reparados');
      } else {
        final endpoint = _endpointForCategory(category);
        uri = Uri.https(host, endpoint);
      }

      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        if (decoded is List) {
          items = decoded.map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e)).toList();
        } else if (decoded is Map && decoded['data'] is List) {
          items = (decoded['data'] as List)
              .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
              .toList();
        } else if (decoded is Map && decoded.containsKey('equipos') && decoded['equipos'] is List) {
          items = (decoded['equipos'] as List).map((e) => Map<String, dynamic>.from(e)).toList();
        } else {
          // si es un map con un solo objeto, intentar extraer
          if (decoded is Map && decoded.isNotEmpty && decoded.values.first is List) {
            items = (decoded.values.first as List).map((e) => Map<String, dynamic>.from(e)).toList();
          } else {
            items = [];
          }
        }

        // Si la pestaña LISTOS queda vacía, avisamos posible comportamiento del backend
        if (category == 'LISTOS' && items.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('No se encontraron equipos "LISTOS". Si tu backend archiva los equipos cuando se marcan como LISTO, debes exponer un endpoint para listarlos.')));
          }
        }
      } else {
        items = [];
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error ${res.statusCode} al cargar $category')),
          );
        }
      }
    } on TimeoutException catch (_) {
      items = [];
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La petición tardó demasiado')));
    } catch (e) {
      items = [];
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async => _loadCategory(_selectedCategory);

  String _idOf(Map<String, dynamic> item) {
    if (item.containsKey('id')) return item['id'].toString();
    if (item.containsKey('_id')) return item['_id'].toString();
    if (item.containsKey('equipo_id')) return item['equipo_id'].toString();
    if (item.containsKey('equipoId')) return item['equipoId'].toString();
    return item.values.isNotEmpty ? item.values.first.toString() : '0';
  }

  // ----------------
  // Backend actions
  // ----------------

  Future<void> _showLoadingDialog(String message) async {
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: kBackgroundColor,
        content: Row(
          children: [
            const SizedBox(width: 6),
            const CircularProgressIndicator(),
            const SizedBox(width: 18),
            Expanded(child: Text(message, style: const TextStyle(color: kTextColor))),
          ],
        ),
      ),
    );
  }

  Future<void> _hideLoadingDialog() async {
    if (!mounted) return;
    try {
      Navigator.of(context, rootNavigator: true).pop();
    } catch (_) {
      // ignorar si ya fue cerrado
    }
  }

  // === PATCH .../reparando ===
  Future<void> _marcarComoReparando(String id) async {
    final uri = Uri.https(host, 'equipos/equipos/$id/reparando');
    try {
      await _showLoadingDialog('Marcando equipo como "EN REPARACIÓN"...');
      final res = await http.patch(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode({'status': 'REPARANDO'})).timeout(const Duration(seconds: 12));
      await _hideLoadingDialog();

      if (res.statusCode == 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Equipo marcado como en reparación')));
        await _refresh();
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error marcando: ${res.statusCode}')));
      }
    } catch (e) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // === MARCAR COMO LISTO (PATCH /listo) ===
  Future<void> _marcarComoListo(String id) async {
    final uri = Uri.https(host, 'equipos/equipos/$id/listo');
    try {
      await _showLoadingDialog('Marcando equipo como LISTO...');
      final res = await http.patch(uri, headers: {'Content-Type': 'application/json'}).timeout(const Duration(seconds: 12));
      await _hideLoadingDialog();

      if (res.statusCode == 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Equipo marcado como LISTO')));
        await _refresh();
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error marcando listo: ${res.statusCode}')));
      }
    } catch (e) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // === ELIMINAR EQUIPO (DELETE) ===
  Future<void> _eliminarEquipo(String id) async {
    final uri = Uri.https(host, 'equipos/equipos/$id');
    try {
      await _showLoadingDialog('Eliminando equipo...');
      final res = await http.delete(uri).timeout(const Duration(seconds: 12));
      await _hideLoadingDialog();

      if (res.statusCode == 204 || res.statusCode == 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Equipo eliminado (archivado)')));
        await _refresh();
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error eliminando: ${res.statusCode}')));
      }
    } catch (e) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // === ENTREGAR EQUIPO: ahora llama PATCH /{id}/entregar y si OK muestra diálogo
  Future<void> _entregarEquipo(String id) async {
    final uri = Uri.https(host, 'equipos/equipos/$id/entregar');
    try {
      await _showLoadingDialog('Marcando equipo como ENTREGADO...');
      final res = await http.patch(uri, headers: {'Content-Type': 'application/json'}).timeout(const Duration(seconds: 12));
      await _hideLoadingDialog();

      if (res.statusCode == 200) {
        // Mostrar diálogo bonito solo si la petición fue exitosa
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (c) => WillPopScope(
            onWillPop: () async => false,
            child: Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Container(
                decoration: BoxDecoration(color: const Color(0xFF0F0F0F), borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 96, color: Colors.greenAccent),
                    const SizedBox(height: 18),
                    Text('EQUIPO ENTREGADO', style: TextStyle(color: kTextColor, fontSize: 26, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Gracias por su preferencia', style: TextStyle(color: kSecondaryTextColor, fontSize: 16)),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
                      onPressed: () {
                        Navigator.of(c).pop();
                      },
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // refrescar lista tras cerrar diálogo
        await _refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Equipo entregado y archivado.')));
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error entregando: ${res.statusCode}')));
      }
    } on TimeoutException catch (_) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La petición tardó demasiado')));
    } catch (e) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // === CANCELAR REPARACIÓN (PATCH /{id}/cancelar) ===
  Future<bool> _cancelar(String ingresoId, {String? motivo}) async {
    final uri = Uri.https(host, 'equipos/equipos/$ingresoId/cancelar');
    try {
      await _showLoadingDialog('Cancelando reparación...');
      final res = await http.patch(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'motivo': motivo ?? 'Cancelado desde app'}),
      ).timeout(const Duration(seconds: 12));
      await _hideLoadingDialog();

      if (res.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Reparación cancelada')));
        }
        await _refresh();
        return true;
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cancelar: ${res.statusCode}')));
        }
        return false;
      }
    } catch (e) {
      await _hideLoadingDialog();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cancelar: $e')));
      return false;
    }
  }

  // ===== CORRECCIÓN: bottom sheet con scroller y acciones según categoría =====
  Future<void> _showActionsForItem(Map<String, dynamic> item) async {
    final id = _idOf(item);
    final idInt = int.tryParse(id);
    final cat = _selectedCategory;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: kBackgroundColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.70;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Acciones • ID: $id', style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ListTile(
                      leading: const Icon(Icons.receipt_long, color: Colors.purple),
                      title: const Text('Ver ticket', style: TextStyle(color: kTextColor)),
                      onTap: () {
                        Navigator.pop(ctx);
                        final idSafe = idInt ?? int.tryParse(id) ?? 0;
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => DocumentoViewerPage(titulo: 'Ticket #$id', equipoId: idSafe)),
                        );
                      },
                    ),

                    // PENDIENTES: Marcar en reparación + Eliminar
                    if (cat == 'PENDIENTES') ...[
                      ListTile(
                        leading: const Icon(Icons.build, color: Colors.orangeAccent),
                        title: const Text('Marcar como en reparación', style: TextStyle(color: kTextColor)),
                        onTap: () {
                          Navigator.pop(ctx);
                          _marcarComoReparando(id);
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.delete_forever, color: Colors.red),
                        title: const Text('Eliminar (archivar)', style: TextStyle(color: kTextColor)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          final ok = await _confirmDialog('Eliminar equipo', '¿Seguro que deseas eliminar (archivar) este equipo?');
                          if (ok == true) await _eliminarEquipo(id);
                        },
                      ),
                    ],

                    // REPARANDO: Marcar como LISTO
                    if (cat == 'REPARANDO') ...[
                      ListTile(
                        leading: const Icon(Icons.done_all, color: Colors.green),
                        title: const Text('Marcar como LISTO', style: TextStyle(color: kTextColor)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          final ok = await _confirmDialog('Confirmar', '¿Deseas marcar este equipo como LISTO?');
                          if (ok == true) await _marcarComoListo(id);
                        },
                      ),
                    ],

                    // LISTOS: Entregar
                    if (cat == 'LISTOS') ...[
                      ListTile(
                        leading: const Icon(Icons.outbox_rounded, color: Colors.blueAccent),
                        title: const Text('Entregar', style: TextStyle(color: kTextColor)),
                        onTap: () {
                          Navigator.pop(ctx);
                          _entregarEquipo(id);
                        },
                      ),
                    ],

                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cerrar', style: TextStyle(color: kSecondaryTextColor)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showCancelarDialog(String ingresoId) async {
    final motivoCtrl = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: kBackgroundColor,
        title: const Text('Cancelar reparación', style: TextStyle(color: kPrimaryColor)),
        content: TextField(
          controller: motivoCtrl,
          style: const TextStyle(color: kTextColor),
          decoration: const InputDecoration(hintText: 'Motivo (opcional)', hintStyle: TextStyle(color: kHintColor)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dctx, true),
            child: const Text('Confirmar cancelación'),
          ),
        ],
      ),
    );

    if (result == true) {
      await _cancelar(ingresoId, motivo: motivoCtrl.text.trim().isEmpty ? null : motivoCtrl.text.trim());
    }
  }

  Future<bool?> _confirmDialog(String title, String body) {
    return showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: kBackgroundColor,
        title: Text(title, style: const TextStyle(color: kPrimaryColor)),
        content: Text(body, style: const TextStyle(color: kTextColor)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sí')),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredItems {
    if (_filter.trim().isEmpty) return items;
    final q = _filter.toLowerCase();
    return items.where((it) {
      final nombre = (it['cliente_nombre'] ?? it['clienteNombre'] ?? it['cliente'] ?? '').toString().toLowerCase();
      final modelo = (it['modelo'] ?? it['equipo_modelo'] ?? '').toString().toLowerCase();
      final id = _idOf(it).toLowerCase();
      return nombre.contains(q) || modelo.contains(q) || id.contains(q);
    }).toList();
  }

  // ---------------------------
  // DataTableSource para la tabla
  // ---------------------------
  DataTableSource _buildDataSource(double width) {
    final filtered = _filteredItems;
    return _ItemsDataSource(
      context: context,
      items: filtered,
      idOf: _idOf,
      category: _selectedCategory,
      onShowActions: _showActionsForItem,
      onMarcarReparando: (it) async => _marcarComoReparando(_idOf(it)),
      onMarcarListo: (id) async {
        final ok = await _confirmDialog('Confirmar', '¿Deseas marcar este equipo como LISTO?');
        if (ok == true) await _marcarComoListo(id);
      },
      onEliminar: (id) async {
        final ok = await _confirmDialog('Eliminar equipo', '¿Seguro que deseas eliminar (archivar) este equipo?');
        if (ok == true) await _eliminarEquipo(id);
      },
      onEntregar: (id) async => _entregarEquipo(id),
      onVerTicket: (id) {
        final idSafe = int.tryParse(id) ?? 0;
        Navigator.push(context, MaterialPageRoute(builder: (_) => DocumentoViewerPage(titulo: 'Ticket #$id', equipoId: idSafe)));
      },
      width: width,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final scale = (width / 1200).clamp(0.8, 1.4);
    final smallScreen = width < 900;

    final titleStyle = TextStyle(color: kTextColor, fontSize: 18 * scale, fontWeight: FontWeight.bold);
    final subtitleStyle = TextStyle(color: kSecondaryTextColor, fontSize: 13 * scale);

    final dataSource = _buildDataSource(width);

    final selectedIdx = categories.indexOf(_selectedCategory);
    final safeIndex = selectedIdx >= 0 ? selectedIdx : 0;

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text('Technicell — Panel', style: titleStyle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
            color: kTextColor,
            tooltip: 'Actualizar',
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: TextField(
                      controller: _searchCtrl,
                      style: TextStyle(color: kFieldText, fontSize: 14 * scale),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: kFieldBg,
                        hintText: 'Buscar por cliente, modelo o id...',
                        hintStyle: TextStyle(color: kHintColor),
                        prefixIcon: const Icon(Icons.search, color: kHintColor),
                        suffixIcon: _filter.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _filter = '');
                                },
                              )
                            : null,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      onChanged: (v) => setState(() => _filter = v),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 16)),
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text('Actualizar', style: TextStyle(fontSize: 14 * scale)),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
      body: Row(
        children: [
          // Lateral fijo estilo desktop
          NavigationRail(
            backgroundColor: const Color(0xFF0F0F0F),
            selectedIndex: safeIndex,
            onDestinationSelected: (idx) {
              final c = categories[idx];
              setState(() {
                _selectedCategory = c;
              });
              _tabController.animateTo(idx);
              _loadCategory(c);
            },
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: CircleAvatar(radius: 22, backgroundColor: kPrimaryColor, child: const Icon(Icons.settings, color: Colors.black)),
            ),
            destinations: categories
                .map((c) => NavigationRailDestination(
                      icon: const Icon(Icons.folder_open),
                      selectedIcon: const Icon(Icons.folder_open),
                      label: Text(c, style: const TextStyle(color: kTextColor)),
                    ))
                .toList(),
          ),

          // Contenido principal
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_selectedCategory, style: titleStyle),
                      Text('${_filteredItems.length} registros', style: subtitleStyle),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : smallScreen
                            ? RefreshIndicator(
                                color: kPrimaryColor,
                                onRefresh: _refresh,
                                child: _filteredItems.isEmpty
                                    ? ListView(
                                        physics: const AlwaysScrollableScrollPhysics(),
                                        children: [
                                          const SizedBox(height: 80),
                                          Center(child: Text('No hay registros', style: TextStyle(color: kSecondaryTextColor))),
                                        ],
                                      )
                                    : ListView.builder(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        itemCount: _filteredItems.length,
                                        itemBuilder: (context, index) {
                                          final it = _filteredItems[index];
                                          final id = _idOf(it);
                                          final cliente = it['cliente_nombre'] ?? it['cliente'] ?? 'Sin nombre';
                                          final modelo = it['modelo'] ?? it['equipo_modelo'] ?? it['modelo_equipo'] ?? '-';
                                          final estado = (it['estado'] ?? it['status'] ?? '-').toString();

                                          Color statusColor = kSecondaryTextColor;
                                          if (estado.toLowerCase().contains('listo')) statusColor = Colors.greenAccent;
                                          if (estado.toLowerCase().contains('repar')) statusColor = Colors.orangeAccent;

                                          // acciones según categoría
                                          List<Widget> actions = [];
                                          if (_selectedCategory == 'PENDIENTES') {
                                            actions.add(IconButton(
                                              tooltip: 'Marcar en reparación',
                                              icon: const Icon(Icons.build, size: 20),
                                              color: kPrimaryColor,
                                              constraints: const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              onPressed: () => _marcarComoReparando(id),
                                            ));
                                            actions.add(IconButton(
                                              tooltip: 'Eliminar',
                                              icon: const Icon(Icons.delete_forever, size: 20),
                                              color: Colors.red,
                                              constraints: const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              onPressed: () async {
                                                final ok = await _confirmDialog('Eliminar equipo', '¿Seguro que deseas eliminar (archivar) este equipo?');
                                                if (ok == true) await _eliminarEquipo(id);
                                              },
                                            ));
                                          } else if (_selectedCategory == 'REPARANDO') {
                                            actions.add(IconButton(
                                              tooltip: 'Marcar como LISTO',
                                              icon: const Icon(Icons.done_all, size: 20),
                                              color: Colors.greenAccent,
                                              constraints: const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              onPressed: () async {
                                                final ok = await _confirmDialog('Confirmar', '¿Deseas marcar este equipo como LISTO?');
                                                if (ok == true) await _marcarComoListo(id);
                                              },
                                            ));
                                          } else if (_selectedCategory == 'LISTOS') {
                                            actions.add(IconButton(
                                              tooltip: 'Entregar',
                                              icon: const Icon(Icons.outbox_rounded, size: 20),
                                              color: Colors.blueAccent,
                                              constraints: const BoxConstraints(),
                                              padding: const EdgeInsets.all(6),
                                              onPressed: () => _entregarEquipo(id),
                                            ));
                                          }

                                          // Ver ticket siempre disponible
                                          actions.insert(
                                              0,
                                              IconButton(
                                                tooltip: 'Ver ticket',
                                                icon: const Icon(Icons.receipt_long, size: 20),
                                                color: Colors.purple,
                                                constraints: const BoxConstraints(),
                                                padding: const EdgeInsets.all(6),
                                                onPressed: () {
                                                  final idSafe = int.tryParse(id) ?? 0;
                                                  Navigator.push(context, MaterialPageRoute(builder: (_) => DocumentoViewerPage(titulo: 'Ticket #$id', equipoId: idSafe)));
                                                },
                                              ));

                                          return Card(
                                            color: const Color(0xFF1A1A1A),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            margin: const EdgeInsets.symmetric(vertical: 6),
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(12),
                                              onTap: () => _showActionsForItem(it),
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                child: Row(
                                                  children: [
                                                    CircleAvatar(
                                                      radius: 26,
                                                      backgroundColor: kPrimaryColor,
                                                      child: Text(
                                                        cliente.toString().isNotEmpty ? cliente.toString()[0].toUpperCase() : '?',
                                                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Expanded(child: Text(cliente.toString(), style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold))),
                                                              Container(
                                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                                decoration: BoxDecoration(color: statusColor.withOpacity(0.18), borderRadius: BorderRadius.circular(12)),
                                                                child: Text(estado, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.w600)),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(height: 6),
                                                          Text('Modelo: $modelo', style: const TextStyle(color: kSecondaryTextColor)),
                                                          const SizedBox(height: 4),
                                                          Row(
                                                            children: [
                                                              Text('ID: $id', style: const TextStyle(color: kSecondaryTextColor, fontSize: 12)),
                                                            ],
                                                          )
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    // acciones
                                                    Column(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: actions,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                              )
                            : Theme(
                                data: Theme.of(context).copyWith(
                                  dataTableTheme: DataTableThemeData(
                                    headingRowColor: MaterialStateProperty.all(kFieldBg),
                                    dataRowColor: MaterialStateProperty.all(const Color(0xFF161616)),
                                    headingTextStyle: const TextStyle(color: kTextColor, fontWeight: FontWeight.w700),
                                    dataTextStyle: const TextStyle(color: kTextColor),
                                  ),
                                  scrollbarTheme: ScrollbarThemeData(
                                    thumbColor: MaterialStateProperty.all(kPrimaryColor),
                                    trackColor: MaterialStateProperty.all(Colors.transparent),
                                    radius: const Radius.circular(6),
                                    thickness: MaterialStateProperty.all(8),
                                  ),
                                ),
                                child: Scrollbar(
                                  thumbVisibility: true,
                                  child: SingleChildScrollView(
                                    physics: const AlwaysScrollableScrollPhysics(),
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: PaginatedDataTable(
                                        showCheckboxColumn: false,
                                        rowsPerPage: _rowsPerPage,
                                        initialFirstRowIndex: _initialFirstRowIndex,
                                        availableRowsPerPage: const [5, 10, 20, 50],
                                        onRowsPerPageChanged: (v) {
                                          if (v != null) setState(() => _rowsPerPage = v);
                                        },
                                        columns: [
                                          DataColumn(label: Text('Cliente', style: TextStyle(color: kTextColor, fontSize: 14 * scale))),
                                          DataColumn(label: Text('Modelo', style: TextStyle(color: kTextColor, fontSize: 14 * scale))),
                                          DataColumn(label: Text('Estado', style: TextStyle(color: kTextColor, fontSize: 14 * scale))),
                                          DataColumn(label: Text('ID', style: TextStyle(color: kTextColor, fontSize: 14 * scale))),
                                          DataColumn(label: Text('Acciones', style: TextStyle(color: kTextColor, fontSize: 14 * scale))),
                                        ],
                                        source: dataSource,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                  ),
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}

/// DataTableSource personalizado para mostrar filas y acciones en la tabla desktop
class _ItemsDataSource extends DataTableSource {
  final BuildContext context;
  final List<Map<String, dynamic>> items;
  final String Function(Map<String, dynamic>) idOf;
  final String category;
  final Future<void> Function(Map<String, dynamic>) onShowActions;
  final Future<void> Function(Map<String, dynamic>) onMarcarReparando;
  final Future<void> Function(String) onMarcarListo;
  final Future<void> Function(String) onEliminar;
  final Future<void> Function(String) onEntregar;
  final void Function(String) onVerTicket;
  final double width;

  _ItemsDataSource({
    required this.context,
    required this.items,
    required this.idOf,
    required this.category,
    required this.onShowActions,
    required this.onMarcarReparando,
    required this.onMarcarListo,
    required this.onEliminar,
    required this.onEntregar,
    required this.onVerTicket,
    required this.width,
  });

  @override
  DataRow getRow(int index) {
    if (index >= items.length) return const DataRow(cells: []);
    final it = items[index];
    final id = idOf(it);
    final cliente = (it['cliente_nombre'] ?? it['clienteNombre'] ?? it['cliente'] ?? 'Sin nombre').toString();
    final modelo = (it['modelo'] ?? it['equipo_modelo'] ?? it['modelo_equipo'] ?? '-').toString();
    final estado = (it['estado'] ?? it['status'] ?? '-').toString();

    Color statusColor = kSecondaryTextColor;
    if (estado.toLowerCase().contains('listo')) statusColor = Colors.greenAccent;
    if (estado.toLowerCase().contains('repar')) statusColor = Colors.orangeAccent;

    // Build action widgets depending on category
    List<Widget> actions = [];

    // Ver ticket always
    actions.add(IconButton(
      tooltip: 'Ver ticket',
      icon: const Icon(Icons.receipt_long),
      color: Colors.purple,
      onPressed: () => onVerTicket(id),
    ));

    if (category == 'PENDIENTES') {
      actions.add(IconButton(
        tooltip: 'Marcar en reparación',
        icon: const Icon(Icons.build),
        color: kPrimaryColor,
        onPressed: () => onMarcarReparando(it),
      ));
      actions.add(IconButton(
        tooltip: 'Eliminar',
        icon: const Icon(Icons.delete_forever),
        color: Colors.red,
        onPressed: () => onEliminar(id),
      ));
    } else if (category == 'REPARANDO') {
      actions.add(IconButton(
        tooltip: 'Marcar como LISTO',
        icon: const Icon(Icons.done_all),
        color: Colors.greenAccent,
        onPressed: () => onMarcarListo(id),
      ));
    } else if (category == 'LISTOS') {
      actions.add(IconButton(
        tooltip: 'Entregar',
        icon: const Icon(Icons.outbox_rounded),
        color: Colors.blueAccent,
        onPressed: () => onEntregar(id),
      ));
    }

    return DataRow.byIndex(
      index: index,
      onSelectChanged: (_) async {
        await onShowActions(it);
      },
      cells: [
        DataCell(Row(
          children: [
            CircleAvatar(radius: 16, backgroundColor: kPrimaryColor, child: Text(cliente.isNotEmpty ? cliente[0].toUpperCase() : '?', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold))),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * 0.22),
              child: Text(cliente, style: const TextStyle(color: kTextColor)),
            )
          ],
        )),
        DataCell(Text(modelo, style: const TextStyle(color: kSecondaryTextColor))),
        DataCell(Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: statusColor.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
          child: Text(estado, style: TextStyle(color: statusColor, fontWeight: FontWeight.w600)),
        )),
        DataCell(Text(id, style: const TextStyle(color: kSecondaryTextColor))),
        DataCell(Row(children: actions)),
      ],
    );
  }

  @override
  bool get isRowCountApproximate => false;

  @override
  int get rowCount => items.length;

  @override
  int get selectedRowCount => 0;
}
