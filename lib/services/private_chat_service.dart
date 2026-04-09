import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/chat_service.dart';
import '../services/typing_service.dart';
import '../services/notification_service.dart';
import '../widgets/simple_emoji_picker.dart';
import '../widgets/typing_indicator.dart';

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
  final TextEditingController _messageController = TextEditingController();
  final ChatService _chatService = ChatService();
  final TypingService _typingService = TypingService();
  final NotificationService _notificationService = NotificationService();
  final ImagePicker _imagePicker = ImagePicker();
  final ScrollController _scrollController = ScrollController();

  bool _showEmojiPicker = false;
  bool _isUploadingImage = false;
  bool _isOtherUserOnline = false;
  List<Map<String, dynamic>> _typingUsers = [];

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    _listenToTyping();
    _checkUserOnlineStatus();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _typingService.stopTypingInPrivateChat(widget.chatId);
    super.dispose();
  }

  void _initializeNotifications() {
    _notificationService.initialize();
  }

  void _listenToTyping() {
    _typingService.getTypingUsersInPrivateChat(widget.chatId).listen((users) {
      if (mounted) {
        setState(() {
          _typingUsers = users;
        });
      }
    });
  }

  void _checkUserOnlineStatus() {
    FirebaseFirestore.instance
        .collection('users')
        .doc(widget.otherUserId)
        .snapshots()
        .listen((snapshot) {
      if (mounted) {
        setState(() {
          _isOtherUserOnline = snapshot.data()?['isOnline'] ?? false;
        });
      }
    });
  }

  void _onTextChanged(String text) {
    if (text.isNotEmpty) {
      _typingService.startTypingInPrivateChat(widget.chatId);
    } else {
      _typingService.stopTypingInPrivateChat(widget.chatId);
    }
  }

  Future<void> _sendMessage() async {
    if (_messageController.text.trim().isEmpty) return;

    final messageText = _messageController.text.trim();
    _messageController.clear();
    _typingService.stopTypingInPrivateChat(widget.chatId);

    await _chatService.sendPrivateMessage(widget.chatId, messageText);
    _scrollToBottom();
  }

  Future<void> _pickAndSendImage() async {
    final XFile? image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image == null) return;

    setState(() => _isUploadingImage = true);

    try {
      final user = FirebaseAuth.instance.currentUser!;
      final fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${user.uid}.jpg';
      final ref = FirebaseStorage.instance
          .ref()
          .child('private_chat_images/${widget.chatId}/$fileName');

      await ref.putFile(File(image.path));
      final imageUrl = await ref.getDownloadURL();

      await _chatService.sendPrivateMessage(widget.chatId, '',
          imageUrl: imageUrl);
      _scrollToBottom();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Imagen enviada correctamente')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al enviar imagen: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.otherUsername),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _isOtherUserOnline ? Colors.green : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _isOtherUserOnline ? 'En línea' : 'Desconectado',
                  style: const TextStyle(
                      fontSize: 10, fontWeight: FontWeight.normal),
                ),
              ],
            ),
          ],
        ),
        centerTitle: true,
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showUserInfo(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Indicador de escritura
          if (_typingUsers.isNotEmpty)
            TypingIndicator(typingUsers: _typingUsers),

          // Lista de mensajes
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _chatService.getPrivateMessages(widget.chatId),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline,
                            size: 64, color: Colors.red),
                        const SizedBox(height: 16),
                        Text('Error: ${snapshot.error}'),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => setState(() {}),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data!.docs;

                if (messages.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.chat_bubble_outline,
                            size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text('No hay mensajes aún. ¡Envía el primero!'),
                        const SizedBox(height: 16),
                        if (!_isOtherUserOnline)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'El usuario no está conectado',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final isMe = message['senderId'] == currentUser?.uid;
                    final hasImage = message['imageUrl'] != null &&
                        message['imageUrl'].toString().isNotEmpty;
                    final hasText = message['text'] != null &&
                        message['text'].toString().isNotEmpty;

                    return _buildMessageBubble(
                        message, isMe, hasImage, hasText);
                  },
                );
              },
            ),
          ),

          // Indicador de carga de imagen
          if (_isUploadingImage)
            Container(
              padding: const EdgeInsets.all(8),
              color: Colors.black.withOpacity(0.7),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(strokeWidth: 2),
                  SizedBox(width: 8),
                  Text('Subiendo imagen...',
                      style: TextStyle(color: Colors.white)),
                ],
              ),
            ),

          // Input de mensaje
          if (_showEmojiPicker)
            SimpleEmojiPicker(
              onEmojiSelected: (emoji) {
                _messageController.text += emoji;
                setState(() {});
                _onTextChanged(_messageController.text);
              },
            ),

          _buildMessageInput(),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
      DocumentSnapshot message, bool isMe, bool hasImage, bool hasText) {
    final showName = !isMe && message['senderName'] != null;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showName)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 4),
                child: Text(
                  message['senderName'],
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
              ),
            Container(
              padding: EdgeInsets.only(
                left: 12,
                right: 12,
                top: hasImage ? 8 : 12,
                bottom: hasText ? 8 : 4,
              ),
              decoration: BoxDecoration(
                color: isMe ? Colors.blue.shade100 : Colors.grey.shade200,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(12),
                  topRight: const Radius.circular(12),
                  bottomLeft: isMe ? const Radius.circular(12) : Radius.zero,
                  bottomRight: isMe ? Radius.zero : const Radius.circular(12),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasImage)
                    GestureDetector(
                      onTap: () => _showFullImage(message['imageUrl']),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: message['imageUrl'],
                          width: 200,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => const SizedBox(
                            height: 150,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                          errorWidget: (context, url, error) => Container(
                            height: 150,
                            width: 200,
                            color: Colors.grey.shade300,
                            child: const Icon(Icons.broken_image, size: 40),
                          ),
                        ),
                      ),
                    ),
                  if (hasImage && hasText) const SizedBox(height: 8),
                  if (hasText)
                    Text(
                      message['text'],
                      style: const TextStyle(fontSize: 14),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(message['timestamp']),
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            offset: const Offset(0, -2),
            blurRadius: 4,
            color: Colors.black.withOpacity(0.05),
          ),
        ],
      ),
      child: Row(
        children: [
          // Botón de emojis
          IconButton(
            icon: Icon(
              _showEmojiPicker ? Icons.keyboard : Icons.emoji_emotions,
              color: Colors.orange,
            ),
            onPressed: () {
              setState(() {
                _showEmojiPicker = !_showEmojiPicker;
              });
            },
          ),

          // Botón de imagen
          IconButton(
            icon: const Icon(Icons.image, color: Colors.green),
            onPressed: _pickAndSendImage,
          ),

          const SizedBox(width: 4),

          // Campo de texto
          Expanded(
            child: TextField(
              controller: _messageController,
              decoration: InputDecoration(
                hintText: 'Mensaje privado...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              onChanged: _onTextChanged,
              onTap: () {
                if (_showEmojiPicker) {
                  setState(() => _showEmojiPicker = false);
                }
              },
              onSubmitted: (_) => _sendMessage(),
            ),
          ),

          const SizedBox(width: 8),

          // Botón de enviar
          CircleAvatar(
            backgroundColor: _messageController.text.trim().isNotEmpty
                ? Colors.blue
                : Colors.grey,
            child: IconButton(
              icon: const Icon(Icons.send, color: Colors.white, size: 20),
              onPressed: _messageController.text.trim().isNotEmpty
                  ? _sendMessage
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  void _showUserInfo() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(
              child: Text(
                'Información del usuario',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Nombre'),
              subtitle: Text(widget.otherUsername),
            ),
            ListTile(
              leading: Icon(
                _isOtherUserOnline ? Icons.circle : Icons.circle_outlined,
                color: _isOtherUserOnline ? Colors.green : Colors.grey,
              ),
              title: const Text('Estado'),
              subtitle: Text(_isOtherUserOnline ? 'En línea' : 'Desconectado'),
            ),
            ListTile(
              leading: const Icon(Icons.fingerprint),
              title: const Text('ID de usuario'),
              subtitle: Text(
                widget.otherUserId,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showFullImage(String imageUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('Imagen'),
          ),
          body: Center(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
                placeholder: (context, url) =>
                    const CircularProgressIndicator(),
                errorWidget: (context, url, error) =>
                    const Icon(Icons.error, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(date.year, date.month, date.day);

    if (messageDate == today) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } else if (messageDate == today.subtract(const Duration(days: 1))) {
      return 'Ayer ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } else {
      return '${date.day}/${date.month} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
  }
}
