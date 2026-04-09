import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/chat_service.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ChatService _chatService = ChatService();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Panel de Control Admin'),
          backgroundColor: Colors.redAccent,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Usuarios', icon: Icon(Icons.people)),
              Tab(text: 'Salas', icon: Icon(Icons.meeting_room)),
              Tab(text: 'Reportes', icon: Icon(Icons.report)),
            ],
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
          ),
        ),
        body: TabBarView(
          children: [
            _buildUsersList(),
            _buildRoomsList(),
            _buildReportsList(),
          ],
        ),
      ),
    );
  }

  Widget _buildUsersList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final users = snapshot.data!.docs;
        return ListView.builder(
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            final data = user.data() as Map<String, dynamic>;
            return ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(data['username'] ?? 'Sin nombre'),
              subtitle: Text(user.id, style: const TextStyle(fontSize: 10)),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => _confirmAction('Eliminar Usuario', '¿Confirmas eliminar a ${data['username']}?', () => _firestore.collection('users').doc(user.id).delete()),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRoomsList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('rooms').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final rooms = snapshot.data!.docs;
        return ListView.builder(
          itemCount: rooms.length,
          itemBuilder: (context, index) {
            final room = rooms[index];
            final data = room.data() as Map<String, dynamic>;
            return ListTile(
              leading: const Icon(Icons.chat),
              title: Text(data['name'] ?? 'Sala sin nombre'),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => _confirmAction('Eliminar Sala', '¿Confirmas eliminar esta sala?', () => _chatService.deleteRoom(room.id)),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReportsList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('reports').orderBy('timestamp', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final reports = snapshot.data!.docs;
        return ListView.builder(
          itemCount: reports.length,
          itemBuilder: (context, index) {
            final report = reports[index];
            final data = report.data() as Map<String, dynamic>;
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ListTile(
                title: Text('Reportado: ${data['reportedUserId']}'),
                subtitle: Text('Motivo: ${data['reason']}'),
                trailing: Text(data['status'], style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                onTap: () => _showReportDetails(report.id, data),
              ),
            );
          },
        );
      },
    );
  }

  void _confirmAction(String title, String message, VoidCallback onConfirm) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(onPressed: () { onConfirm(); Navigator.pop(context); }, child: const Text('Confirmar')),
        ],
      ),
    );
  }

  void _showReportDetails(String reportId, Map<String, dynamic> data) {
     showModalBottomSheet(
       context: context,
       builder: (context) => Container(
         padding: const EdgeInsets.all(24),
         child: Column(
           mainAxisSize: MainAxisSize.min,
           children: [
             const Text('Detalles del Reporte', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
             const SizedBox(height: 16),
             Text('Denunciante: ${data['reporterId']}'),
             Text('Sala: ${data['roomId']}'),
             const SizedBox(height: 16),
             ElevatedButton(onPressed: () async {
               await _firestore.collection('reports').doc(reportId).update({'status': 'resolved'});
               Navigator.pop(context);
             }, child: const Text('Marcar como Resuelto')),
           ],
         ),
       ),
     );
  }
}
