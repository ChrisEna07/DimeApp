import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Panel Administrativo'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Usuarios', icon: Icon(Icons.people)),
              Tab(text: 'Salas', icon: Icon(Icons.groups)),
              Tab(text: 'Reportes', icon: Icon(Icons.report)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildUsersTab(),
            _buildRoomsTab(),
            _buildReportsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final users = snapshot.data!.docs;
        return ListView.builder(
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            return ListTile(
              title: Text(user['username'] ?? 'Sin nombre'),
              subtitle: Text(user.id),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => _deleteUser(user.id),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRoomsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateRoomDialog,
        backgroundColor: Colors.orange,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore.collection('rooms').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final rooms = snapshot.data!.docs;
          return ListView.builder(
            itemCount: rooms.length,
            itemBuilder: (context, index) {
              final room = rooms[index];
              return ListTile(
                title: Text(room['name']),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _deleteRoom(room.id),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildReportsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('reports').orderBy('timestamp', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final reports = snapshot.data!.docs;
        return ListView.builder(
          itemCount: reports.length,
          itemBuilder: (context, index) {
            final report = reports[index];
            return Card(
              margin: const EdgeInsets.all(8),
              child: ListTile(
                title: Text('Reporte contra: ${report['reportedUsername']}'),
                subtitle: Text('Motivo: ${report['reason']}\nPor: ${report['reporterName']}'),
                isThreeLine: true,
              ),
            );
          },
        );
      },
    );
  }

  void _showCreateRoomDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Crear Nueva Sala'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Nombre de la sala'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              if (controller.text.trim().isEmpty) return;
              await _firestore.collection('rooms').add({
                'name': controller.text.trim(),
                'members': [], // Sala pública inicial sin miembros fijos
                'createdAt': FieldValue.serverTimestamp(),
              });
              Navigator.pop(context);
            }, 
            child: const Text('Crear'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteUser(String userId) async {
    await _firestore.collection('users').doc(userId).delete();
  }

  Future<void> _deleteRoom(String roomId) async {
    await _firestore.collection('rooms').doc(roomId).delete();
  }
}
