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
          title: const Text('DimeApp'),
          actions: [
            IconButton(
                icon: const Icon(Icons.search),
                onPressed: _showSearchUserDialog),
            IconButton(
                icon: const Icon(Icons.admin_panel_settings,
                    color: Colors.orange),
                onPressed: _checkAdminPassword),
            IconButton(
                icon: const Icon(Icons.person),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const ProfileScreen()))),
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
      stream: _firestore
          .collection('rooms')
          .where('members', arrayContains: user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final rooms = snapshot.data!.docs;
        return ListView.builder(
          itemCount: rooms.length,
          itemBuilder: (context, index) {
            final room = rooms[index];
            return ListTile(
              leading: CircleAvatar(child: Text(room['name'][0])),
              title: Text(room['name']),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) =>
                          ChatScreen(roomId: room.id, roomName: room['name']))),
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
          stream: _firestore
              .collection('chat_requests')
              .where('toId', isEqualTo: user.uid)
              .where('status', isEqualTo: 'pending')
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty)
              return const SizedBox.shrink();
            final requests = snapshot.data!.docs;
            return Container(
              color: Colors.blue.shade50,
              child: ExpansionTile(
                title: Text('Solicitudes de chat (${requests.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                children: requests
                    .map((req) => ListTile(
                          title: Text(req['fromName']),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  icon: const Icon(Icons.check,
                                      color: Colors.green),
                                  onPressed: () => _chatService
                                      .respondToChatRequest(req.id, true)),
                              IconButton(
                                  icon: const Icon(Icons.close,
                                      color: Colors.red),
                                  onPressed: () => _chatService
                                      .respondToChatRequest(req.id, false)),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            );
          },
        ),
        // Chats Activos
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _firestore
                .collection('private_chats')
                .where('members', arrayContains: user.uid)
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final chats = snapshot.data!.docs;
              return ListView.builder(
                itemCount: chats.length,
                itemBuilder: (context, index) {
                  final chat = chats[index];
                  final otherId = (chat['members'] as List)
                      .firstWhere((id) => id != user.uid);
                  return FutureBuilder<DocumentSnapshot>(
                    future: _firestore.collection('users').doc(otherId).get(),
                    builder: (context, userSnap) {
                      final name = userSnap.data?['username'] ?? 'Cargando...';
                      return ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(name),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => PrivateChatScreen(
                                    chatId: chat.id,
                                    otherUsername: name,
                                    otherUserId: otherId))),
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

  void _showSearchUserDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buscar por ID de usuario'),
        content: TextField(
            controller: controller,
            decoration:
                const InputDecoration(hintText: 'Ingresa el ID del usuario')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () async {
                final userDoc = await _firestore
                    .collection('users')
                    .doc(controller.text.trim())
                    .get();
                if (userDoc.exists) {
                  await _chatService.sendChatRequest(controller.text.trim());
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Solicitud enviada')));
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Usuario no encontrado')));
                }
              },
              child: const Text('Enviar Solicitud')),
        ],
      ),
    );
  }

  void _checkAdminPassword() {
    final TextEditingController passwordController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Panel de Control'),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Contraseña Admin'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              if (passwordController.text == 'ChrizDev073008') {
                Navigator.pop(context);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const AdminScreen()));
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Clave incorrecta')));
              }
            },
            child: const Text('Entrar'),
          ),
        ],
      ),
    );
  }
}
