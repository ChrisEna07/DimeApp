import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:vibration/vibration.dart';
import '../services/chat_service.dart';
import '../services/sound_service.dart';

class PrivateChatScreen extends StatefulWidget {
  final String chatId;
  final String otherUsername;
  final String otherUserId;

  const PrivateChatScreen({
    super.key,
    required this.chatId,
    required this.otherUsername,
    required this.otherUserId,
  });

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  final ChatService _chatService = ChatService();
  final SoundService _soundService = SoundService();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isAccepted = false;
  bool _isLoading = true;
  String? _otherPhotoUrl;
  String? _otherStatus;

  @override
  void initState() {
    super.initState();
    _checkChatStatus();
    _listenForShake();
  }

  Future<void> _checkChatStatus() async {
    // Check if chat is accepted
    final doc = await FirebaseFirestore.instance
        .collection('private_chats')
        .doc(widget.chatId)
        .get();
    final otherDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.otherUserId)
        .get();

    setState(() {
      _isAccepted = doc.exists;
      _otherPhotoUrl = otherDoc.data()?['photoUrl'];
      _otherStatus = otherDoc.data()?['status'];
      _isLoading = false;
    });
  }

  void _listenForShake() {
    _chatService.getPrivateMessages(widget.chatId).listen((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        final lastMsg = snapshot.docs.first;
        final data = lastMsg.data() as Map<String, dynamic>;
        if (data['type'] == 'shake' &&
            data['senderId'] != FirebaseAuth.instance.currentUser?.uid) {
          _handleShake();
        }
      }
    });
  }

  void _handleShake() async {
    if (await Vibration.hasVibrator() ?? false) {
      Vibration.vibrate(duration: 10000); // 10 seconds
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('¡${widget.otherUsername} te envió un sacudón!'),
            behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _showReportDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reportar Usuario'),
        content: TextField(
            controller: controller,
            decoration:
                const InputDecoration(hintText: 'Motivo del reporte...')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () async {
                await _chatService.sendReport(
                    widget.otherUserId, controller.text, widget.chatId);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Reporte enviado al admin')));
              },
              child: const Text('Enviar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              backgroundImage:
                  _otherPhotoUrl != null ? NetworkImage(_otherPhotoUrl!) : null,
              child: _otherPhotoUrl == null ? const Icon(Icons.person) : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.otherUsername,
                      style: const TextStyle(fontSize: 14)),
                  Text(_otherStatus ?? 'Sin estado',
                      style:
                          const TextStyle(fontSize: 10, color: Colors.white70),
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
              icon: const Icon(Icons.vibration),
              onPressed: () => _chatService.sendShake(widget.chatId, true),
              tooltip: 'Sacudón'),
          IconButton(
              icon: const Icon(Icons.report_problem),
              onPressed: _showReportDialog,
              tooltip: 'Reportar'),
        ],
      ),
      body: !_isAccepted ? _buildRequestPending() : _buildChatBody(),
    );
  }

  Widget _buildRequestPending() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text('Chat Pendiente de Aceptación',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const Text('Debes ser aceptado para chatear.',
              style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          ElevatedButton(
              onPressed: () => _chatService.sendChatRequest(widget.otherUserId),
              child: const Text('Enviar Solicitud')),
        ],
      ),
    );
  }

  Widget _buildChatBody() {
    return Column(
      children: [
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _chatService.getPrivateMessages(widget.chatId),
            builder: (context, snapshot) {
              // ... (Similar message list as before)
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final messages = snapshot.data!.docs;
              return ListView.builder(
                reverse: true, // Messages are usually ordered by timestamp desc
                controller: _scrollController,
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final data = messages[index].data() as Map<String, dynamic>;
                  if (data['type'] == 'shake')
                    return Center(
                        child: Text('${data['username']} envió un sacudón',
                            style:
                                TextStyle(fontSize: 10, color: Colors.grey)));
                  // Regular message bubble here ...
                  return ListTile(title: Text(data['text'] ?? ''));
                },
              );
            },
          ),
        ),
        // Message Input here ...
      ],
    );
  }
}
