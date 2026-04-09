import 'package:flutter/material.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/chat_service.dart';
import '../services/typing_service.dart';
import '../services/notification_service.dart';
import '../services/sound_service.dart';
import '../widgets/simple_emoji_picker.dart';
import '../widgets/typing_indicator.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';

class ChatScreen extends StatefulWidget {
  final String roomId;
  final String roomName;

  const ChatScreen({super.key, required this.roomId, required this.roomName});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ChatService _chatService = ChatService();
  final TypingService _typingService = TypingService();
  final NotificationService _notificationService = NotificationService();
  final SoundService _soundService = SoundService();
  final ImagePicker _imagePicker = ImagePicker();
  final ScrollController _scrollController = ScrollController();

  bool _showEmojiPicker = false;
  bool _isUploadingImage = false;
  List<Map<String, dynamic>> _typingUsers = [];
  String? _lastMessageId;

  // Audio recording
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    _listenToTyping();
    _listenToNewMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _typingService.stopTypingInRoom(widget.roomId);
    _audioRecorder.dispose();
    super.dispose();
  }

  void _initializeNotifications() {
    _notificationService.initialize();
  }

  void _listenToTyping() {
    _typingService.getTypingUsersInRoom(widget.roomId).listen((users) {
      if (mounted) {
        setState(() {
          _typingUsers = users;
        });
      }
    });
  }

  void _listenToNewMessages() {
    _chatService.getMessages(widget.roomId).listen((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        final lastMessage = snapshot.docs.first;
        final currentUserId = FirebaseAuth.instance.currentUser?.uid;
        
        final data = lastMessage.data() as Map<String, dynamic>;
        if (_lastMessageId != null && 
            _lastMessageId != lastMessage.id && 
            data['userId'] != currentUserId) {
          _soundService.playMessageReceived();
        }
        _lastMessageId = lastMessage.id;
      }
    });
  }

  void _onTextChanged(String text) {
    if (text.isNotEmpty) {
      _typingService.startTypingInRoom(widget.roomId);
    } else {
      _typingService.stopTypingInRoom(widget.roomId);
    }
  }

  Future<void> _sendMessage() async {
    if (_messageController.text.trim().isEmpty) return;

    final messageText = _messageController.text.trim();
    _messageController.clear();
    _typingService.stopTypingInRoom(widget.roomId);

    await _chatService.sendMessage(widget.roomId, messageText);
    _soundService.playMessageSent();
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
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_${user.uid}.jpg';
      final ref = FirebaseStorage.instance.ref().child('chat_images/${widget.roomId}/$fileName');

      await ref.putFile(File(image.path));
      final imageUrl = await ref.getDownloadURL();

      await _chatService.sendMessage(widget.roomId, '', imageUrl: imageUrl);
      _soundService.playMessageSent();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al enviar imagen: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        final directory = await getTemporaryDirectory();
        final path = '${directory.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        
        const config = RecordConfig();
        await _audioRecorder.start(config, path: path);
        setState(() => _isRecording = true);
      }
    } catch (e) {
      print('Error starting recording: $e');
    }
  }

  Future<void> _stopAndSendAudio() async {
    try {
      final path = await _audioRecorder.stop();
      setState(() => _isRecording = false);

      if (path != null) {
        _sendAudioMessage(path);
      }
    } catch (e) {
      print('Error stopping recording: $e');
    }
  }

  Future<void> _sendAudioMessage(String path) async {
    setState(() => _isUploadingImage = true);

    try {
      final user = FirebaseAuth.instance.currentUser!;
      final fileName = 'audio_${DateTime.now().millisecondsSinceEpoch}_${user.uid}.m4a';
      final ref = FirebaseStorage.instance.ref().child('chat_audios/${widget.roomId}/$fileName');

      await ref.putFile(File(path));
      final audioUrl = await ref.getDownloadURL();

      await _chatService.sendMessage(widget.roomId, '', audioUrl: audioUrl);
      _soundService.playMessageSent();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al enviar audio: $e')));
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
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.roomName, style: const TextStyle(fontSize: 18)),
            if (_typingUsers.isNotEmpty)
              Text(
                _typingUsers.length == 1
                    ? '${_typingUsers.first['username']} está escribiendo...'
                    : 'Varios están escribiendo...',
                style: TextStyle(fontSize: 10, color: colorScheme.primary),
              ),
          ],
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showRoomInfo(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_typingUsers.isNotEmpty)
            TypingIndicator(typingUsers: _typingUsers),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _chatService.getMessages(widget.roomId),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                
                final messages = snapshot.data!.docs;
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final doc = messages[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final isMe = data['userId'] == currentUser?.uid;
                    final hasImage = data.containsKey('imageUrl') && data['imageUrl'] != null;
                    final hasAudio = data.containsKey('audioUrl') && data['audioUrl'] != null;
                    final hasText = data.containsKey('text') && data['text'] != null && data['text'].toString().isNotEmpty;

                    return _buildMessageBubble(doc, isMe, hasImage, hasText, hasAudio);
                  },
                );
              },
            ),
          ),
          if (_isUploadingImage)
            Container(
              padding: const EdgeInsets.all(8),
              color: colorScheme.primary.withOpacity(0.9),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  SizedBox(width: 12),
                  Text('Procesando...', style: TextStyle(color: Colors.white)),
                ],
              ),
            ),
          if (_showEmojiPicker)
            SimpleEmojiPicker(
              onEmojiSelected: (emoji) {
                _messageController.text += emoji;
                _onTextChanged(_messageController.text);
                setState(() {});
              },
            ),
          _buildMessageInput(),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(DocumentSnapshot message, bool isMe, bool hasImage, bool hasText, bool hasAudio) {
    final colorScheme = Theme.of(context).colorScheme;
    final data = message.data() as Map<String, dynamic>;
    
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Text(data['username'] ?? 'Anónimo', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: hasImage ? 6 : 14, vertical: hasImage ? 6 : 10),
              decoration: BoxDecoration(
                color: isMe ? colorScheme.primary : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
                  bottomRight: isMe ? Radius.zero : const Radius.circular(16),
                ),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 5)],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasImage)
                    GestureDetector(
                      onTap: () => _showFullImage(data['imageUrl']),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: CachedNetworkImage(imageUrl: data['imageUrl'], width: 240, fit: BoxFit.cover),
                      ),
                    ),
                  if (hasAudio)
                    _AudioPlayerWidget(audioUrl: data['audioUrl'], isMe: isMe),
                  if (hasImage && hasText) const SizedBox(height: 8),
                  if (hasText)
                    Text(data['text'] ?? '', style: TextStyle(fontSize: 15, color: isMe ? Colors.white : Colors.black87)),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(data['timestamp'] as Timestamp?),
                    style: TextStyle(fontSize: 10, color: isMe ? Colors.white70 : Colors.grey.shade500),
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
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.only(left: 12, right: 12, top: 10, bottom: MediaQuery.of(context).padding.bottom + 10),
      decoration: const BoxDecoration(color: Colors.white),
      child: Row(
        children: [
          IconButton(
            icon: Icon(_showEmojiPicker ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined),
            onPressed: () => setState(() => _showEmojiPicker = !_showEmojiPicker),
          ),
          IconButton(icon: const Icon(Icons.add_photo_alternate_rounded), onPressed: _pickAndSendImage),
          Expanded(
            child: TextField(
              controller: _messageController,
              decoration: const InputDecoration(hintText: 'Escribe un mensaje...', border: InputBorder.none),
              onChanged: _onTextChanged,
            ),
          ),
          GestureDetector(
            onLongPress: _messageController.text.trim().isEmpty ? _startRecording : null,
            onLongPressUp: _messageController.text.trim().isEmpty ? _stopAndSendAudio : null,
            onTap: _messageController.text.trim().isNotEmpty ? _sendMessage : null,
            child: CircleAvatar(
              backgroundColor: _isRecording ? Colors.red : (_messageController.text.trim().isNotEmpty ? colorScheme.primary : colorScheme.secondary),
              child: Icon(_isRecording ? Icons.mic : (_messageController.text.trim().isNotEmpty ? Icons.send_rounded : Icons.mic_none_rounded), color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _showRoomInfo() {
    // Info logic here
  }

  void _showFullImage(String imageUrl) {
    // Image view logic
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    return '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}

class _AudioPlayerWidget extends StatefulWidget {
  final String audioUrl;
  final bool isMe;
  const _AudioPlayerWidget({required this.audioUrl, required this.isMe});
  @override
  State<_AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<_AudioPlayerWidget> {
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player.onPlayerStateChanged.listen((s) => setState(() => _isPlaying = s == PlayerState.playing));
    _player.onDurationChanged.listen((d) => setState(() => _duration = d));
    _player.onPositionChanged.listen((p) => setState(() => _position = p));
  }

  @override
  void dispose() { _player.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow, color: widget.isMe ? Colors.white : Colors.black),
          onPressed: () => _isPlaying ? _player.pause() : _player.play(UrlSource(widget.audioUrl)),
        ),
        Text(
          '${_position.inSeconds}s / ${_duration.inSeconds}s',
          style: TextStyle(fontSize: 10, color: widget.isMe ? Colors.white70 : Colors.black54),
        ),
      ],
    );
  }
}
