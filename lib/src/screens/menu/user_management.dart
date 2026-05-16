// user_management_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// ---------------------- PALETA DE COLORES ----------------------
const Color kPrimaryColor = Color(0xFFFFC107);
const Color kBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSecondaryTextColor = Color(0xFFB0B0B0);
const Color kCardColor = Color(0xFF1E1E1E);

const String apiBaseUrl = ''; // <- cambia por tu URL (emulador/servidor)

class UserModel {
  final int id;
  final String username;
  final String email;
  final String role;
  final bool isActive;

  UserModel({
    required this.id,
    required this.username,
    required this.email,
    required this.role,
    required this.isActive,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] ?? 0,
      username: json['username'] ?? json['name'] ?? '',
      email: json['email'] ?? '',
      role: json['role'] ?? (json['role'] is Map ? json['role']['value'] ?? '' : ''),
      isActive: json['is_active'] ?? json['isActive'] ?? true,
    );
  }
}

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({Key? key}) : super(key: key);

  @override
  _UserManagementScreenState createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  String _selectedRole = 'user';
  bool _isLoading = false;
  List<UserModel> _users = [];

  final List<String> _availableRoles = ['user', 'admin', 'manager']; // ajusta según tu backend

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    setState(() => _isLoading = true);
    try {
      final resp = await http.get(Uri.parse('$apiBaseUrl/users/get'));
      if (resp.statusCode == 200) {
        final List<dynamic> data = json.decode(resp.body);
        setState(() {
          _users = data.map((e) => UserModel.fromJson(e as Map<String, dynamic>)).toList();
        });
      } else {
        _showSnack('Error al obtener usuarios: ${resp.statusCode}', background: Colors.redAccent);
      }
    } catch (e) {
      _showSnack('Error de conexión: $e', background: Colors.redAccent);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _createUser() async {
    if (!_formKey.currentState!.validate()) return;

    final payload = {
      'username': _usernameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'password': _passwordCtrl.text.trim(),
      'role': _selectedRole,
    };

    setState(() => _isLoading = true);
    try {
      final resp = await http.post(
        Uri.parse('$apiBaseUrl/users/'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final Map<String, dynamic> created = json.decode(resp.body);
        final newUser = UserModel.fromJson(created);
        setState(() {
          _users.insert(0, newUser);
          _clearForm();
        });
        _showSnack('Usuario creado: ${newUser.username}');
      } else {
        String detail = resp.body;
        try {
          final parsed = json.decode(resp.body);
          if (parsed is Map && parsed['detail'] != null) detail = parsed['detail'].toString();
        } catch (_) {}
        _showSnack('Error al crear usuario: ${resp.statusCode} — $detail', background: Colors.redAccent);
      }
    } catch (e) {
      _showSnack('Error de conexión: $e', background: Colors.redAccent);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _clearForm() {
    _usernameCtrl.clear();
    _emailCtrl.clear();
    _passwordCtrl.clear();
    setState(() => _selectedRole = _availableRoles.first);
  }

  void _showSnack(String msg, {Color background = Colors.green}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: background),
    );
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  InputDecoration _fieldDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: kSecondaryTextColor),
      filled: true,
      fillColor: kCardColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: kCardColor),
        borderRadius: BorderRadius.circular(8),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: kPrimaryColor),
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  Widget _buildForm() {
    return Card(
      color: kCardColor,
      margin: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Form(
          key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _usernameCtrl,
              style: const TextStyle(color: kTextColor),
              decoration: _fieldDecoration('Nombre de usuario'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _emailCtrl,
              style: const TextStyle(color: kTextColor),
              decoration: _fieldDecoration('Email'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Requerido';
                final re = RegExp(r'^[^@]+@[^@]+\.[^@]+');
                return re.hasMatch(v) ? null : 'Email inválido';
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _passwordCtrl,
              style: const TextStyle(color: kTextColor),
              decoration: _fieldDecoration('Password'),
              obscureText: true,
              validator: (v) => (v == null || v.length < 6) ? 'Min 6 caracteres' : null,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedRole,
              dropdownColor: kCardColor,
              decoration: _fieldDecoration('Rol'),
              style: const TextStyle(color: kTextColor),
              items: _availableRoles
                  .map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: const TextStyle(color: kTextColor))))
                  .toList(),
              onChanged: (v) => setState(() => _selectedRole = v ?? _selectedRole),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _createUser,
                    icon: const Icon(Icons.add, color: Colors.black),
                    label: const Text('Crear usuario', style: TextStyle(color: Colors.black)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Refrescar lista',
                  onPressed: _isLoading ? null : _fetchUsers,
                  icon: const Icon(Icons.refresh, color: kPrimaryColor),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildUserTile(UserModel u) {
    return Card(
      color: kCardColor,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: kPrimaryColor,
          child: Text(u.username.isNotEmpty ? u.username[0].toUpperCase() : '?', style: const TextStyle(color: Colors.black)),
        ),
        title: Text(u.username, style: const TextStyle(color: kTextColor, fontWeight: FontWeight.w600)),
        subtitle: Text(u.email, style: const TextStyle(color: kSecondaryTextColor)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: kPrimaryColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kPrimaryColor.withOpacity(0.3)),
              ),
              child: Text(u.role.toUpperCase(), style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
            const SizedBox(height: 6),
            Text(u.isActive ? 'Activo' : 'Inactivo', style: TextStyle(color: u.isActive ? Colors.greenAccent : Colors.redAccent, fontSize: 12)),
          ],
        ),
        onTap: () {
          showDialog(
            context: context,
            builder: (_) => AlertDialog(
              backgroundColor: kCardColor,
              title: Text(u.username, style: const TextStyle(color: kPrimaryColor)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Email: ${u.email}', style: const TextStyle(color: kTextColor)),
                  const SizedBox(height: 6),
                  Text('Rol: ${u.role}', style: const TextStyle(color: kTextColor)),
                  const SizedBox(height: 6),
                  Text('Activo: ${u.isActive ? "Sí" : "No"}', style: const TextStyle(color: kTextColor)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar', style: TextStyle(color: kPrimaryColor)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kCardColor,
        title: const Text('Gestión de usuarios', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
        centerTitle: true,
        iconTheme: const IconThemeData(color: kPrimaryColor),
        elevation: 2,
        actions: [
          IconButton(
            icon: const Icon(Icons.download, color: kPrimaryColor),
            tooltip: 'Cargar usuarios',
            onPressed: _isLoading ? null : _fetchUsers,
          )
        ],
      ),
      body: Column(
        children: [
          _buildForm(),
          Expanded(
            child: _isLoading && _users.isEmpty
                ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation(kPrimaryColor)))
                : RefreshIndicator(
                    color: kPrimaryColor,
                    onRefresh: _fetchUsers,
                    child: _users.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 60),
                              Center(child: Text('No hay usuarios', style: TextStyle(color: kSecondaryTextColor)))
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _users.length,
                            itemBuilder: (_, i) => _buildUserTile(_users[i]),
                          ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: kPrimaryColor,
        child: const Icon(Icons.person_add, color: Colors.black),
        onPressed: () {
          // Acceso rápido para enfocar el primer campo o abrir modal de creación (aquí navegamos al form ya visible)
          // Scroll o lógica extra podría añadirse según tu layout.
        },
      ),
    );
  }
}
