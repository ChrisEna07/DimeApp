import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'chat_screen.dart';
import 'private_chat_screen.dart';
import 'profile_screen.dart';
import 'admin_screen.dart';
import '../services/chat_service.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ChatService _chatService = ChatService();
  
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('DimeApp', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          actions: [
            IconButton(
              icon: const Icon(Icons.admin_panel_settings, color: Colors.orange, size: 28), 
              onPressed: _showAdminLoginDialog,
              tooltip: 'Panel de Administración',
            ),
            IconButton(
              icon: const Icon(Icons.person), 
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen())),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Salas', icon: Icon(Icons.groups)),
              Tab(text: 'Privados', icon: Icon(Icons.person_outline)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildRoomsTab(),
            _buildPrivateTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomsTab() {
    final user = _auth.currentUser!;
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore.collection('rooms').where('members', arrayContains: user.uid).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final rooms = snapshot.data!.docs;
        
        if (rooms.isEmpty) {
          return const Center(child: Text('No estás unido a ninguna sala.'));
        }

        return ListView.builder(
          itemCount: rooms.length,
          itemBuilder: (context, index) {
            final room = rooms[index];
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(context).primaryColor.withOpacity(0.1),
                  child: Text(room['name'][0].toUpperCase()),
                ),
                title: Text(room['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Toca para entrar a la sala'),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ChatScreen(roomId: room.id, roomName: room['name']))),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPrivateTab() {
    final user = _auth.currentUser!;
    return Column(
      children: [
        // Solicitudes Pendientes
        StreamBuilder<QuerySnapshot>(
          stream: _firestore.collection('chat_requests').where('toId', isEqualTo: user.uid).where('status', isEqualTo: 'pending').snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const SizedBox.shrink();
            final requests = snapshot.data!.docs;
            return Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: ExpansionTile(
                title: Text('Nuevas solicitudes de chat (${requests.length})', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                leading: const Icon(Icons.person_add, color: Colors.orange),
                children: requests.map((req) => ListTile(
                  title: Text(req['fromName'], style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Quiere iniciar un chat contigo'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(Icons.check_circle, color: Colors.green), onPressed: () => _chatService.respondToChatRequest(req.id, true)),
                      IconButton(icon: const Icon(Icons.cancel, color: Colors.red), onPressed: () => _chatService.respondToChatRequest(req.id, false)),
                    ],
                  ),
                )).toList(),
              ),
            );
          },
        ),
        // Chats Activos
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _firestore.collection('private_chats').where('members', arrayContains: user.uid).snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final chats = snapshot.data!.docs;

              if (chats.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_bubble_outline, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No tienes chats privados todavía.\n¡Ve a contactos para iniciar uno!', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: chats.length,
                itemBuilder: (context, index) {
                  final chat = chats[index];
                  final otherId = (chat['members'] as List).firstWhere((id) => id != user.uid);
                  return FutureBuilder<DocumentSnapshot>(
                    future: _firestore.collection('users').doc(otherId).get(),
                    builder: (context, userSnap) {
                      final name = userSnap.data?['username'] ?? 'Usuario...';
                      final photoUrl = userSnap.data?['photoUrl'];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
                          child: photoUrl == null ? const Icon(Icons.person) : null,
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(userSnap.data?['status'] ?? 'Sin estado'),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => PrivateChatScreen(chatId: chat.id, otherUsername: name, otherUserId: otherId))),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _showAdminLoginDialog() {
    final TextEditingController passwordController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.lock, color: Colors.orange),
            SizedBox(width: 10),
            Text('Acceso Admin'),
          ],
        ),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Contraseña del sistema',
            hintText: 'Ingresa ChrizDev073008',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
            onPressed: () {
              if (passwordController.text == 'ChrizDev073008') {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (context) => const AdminScreen()));
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Contraseña incorrecta'), backgroundColor: Colors.red),
                );
              }
            }, 
            child: const Text('Entrar'),
          ),
        ],
      ),
    );
  }
}
