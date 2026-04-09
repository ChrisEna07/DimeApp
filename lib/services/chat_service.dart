import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // ==================== MENSAJES ====================

  // Obtener mensajes de una sala
  Stream<QuerySnapshot> getMessages(String roomId) {
    return _firestore
        .collection('messages')
        .where('roomId', isEqualTo: roomId)
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  // Enviar mensaje de texto o imagen
  Future<void> sendMessage(String roomId, String text,
      {String? imageUrl, String? audioUrl}) async {
    final user = _auth.currentUser!;
    final username = await _getUsername(user.uid);

    final messageData = {
      'text': text,
      'userId': user.uid,
      'username': username,
      'timestamp': FieldValue.serverTimestamp(),
      'roomId': roomId,
    };

    if (imageUrl != null && imageUrl.isNotEmpty) {
      messageData['imageUrl'] = imageUrl;
    }
    if (audioUrl != null && audioUrl.isNotEmpty) {
      messageData['audioUrl'] = audioUrl;
    }

    await _firestore.collection('messages').add(messageData);

    // Actualizar último mensaje en la sala
    String lastMessage = '';
    if (imageUrl != null) {
      lastMessage = '📷 Imagen';
    } else if (audioUrl != null) {
      lastMessage = '🎤 Audio';
    } else {
      lastMessage = text.length > 50 ? '${text.substring(0, 50)}...' : text;
    }

    await _firestore.collection('rooms').doc(roomId).update({
      'lastMessage': lastMessage,
      'lastMessageTime': FieldValue.serverTimestamp(),
    });
  }

  // Eliminar mensaje (solo el propio usuario)
  Future<void> deleteMessage(String messageId, String userId) async {
    final currentUser = _auth.currentUser!;
    if (currentUser.uid != userId) {
      throw Exception('No puedes eliminar mensajes de otros usuarios');
    }

    await _firestore.collection('messages').doc(messageId).delete();
  }

  // Editar mensaje (solo el propio usuario)
  Future<void> editMessage(
      String messageId, String userId, String newText) async {
    final currentUser = _auth.currentUser!;
    if (currentUser.uid != userId) {
      throw Exception('No puedes editar mensajes de otros usuarios');
    }

    await _firestore.collection('messages').doc(messageId).update({
      'text': newText,
      'edited': true,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  // ==================== SALAS ====================

  // Obtener todas las salas del usuario
  Stream<QuerySnapshot> getRooms() {
    final user = _auth.currentUser!;
    return _firestore
        .collection('rooms')
        .where('members', arrayContains: user.uid)
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Crear una nueva sala
  Future<String> createRoom(String roomName) async {
    final user = _auth.currentUser!;
    final roomRef = await _firestore.collection('rooms').add({
      'name': roomName,
      'createdBy': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'members': [user.uid],
      'lastMessage': '',
      'lastMessageTime': FieldValue.serverTimestamp(),
    });
    return roomRef.id;
  }

  // Unirse a una sala
  Future<void> joinRoom(String roomId) async {
    final user = _auth.currentUser!;
    await _firestore.collection('rooms').doc(roomId).update({
      'members': FieldValue.arrayUnion([user.uid])
    });
  }

  // Salir de una sala
  Future<void> leaveRoom(String roomId) async {
    final user = _auth.currentUser!;
    await _firestore.collection('rooms').doc(roomId).update({
      'members': FieldValue.arrayRemove([user.uid])
    });
  }

  // Obtener información de una sala
  Future<Map<String, dynamic>?> getRoomInfo(String roomId) async {
    final doc = await _firestore.collection('rooms').doc(roomId).get();
    return doc.exists ? doc.data() : null;
  }

  // ==================== USUARIOS ====================

  // Obtener nombre de usuario
  Future<String> _getUsername(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    return doc.exists ? doc['username'] ?? 'Anónimo' : 'Anónimo';
  }

  // Obtener información de un usuario
  Future<Map<String, dynamic>?> getUserInfo(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    return doc.exists ? doc.data() : null;
  }

  // Obtener todos los usuarios (excepto el actual)
  Stream<QuerySnapshot> getAllUsers() {
    final currentUser = _auth.currentUser!;
    return _firestore
        .collection('users')
        .where('uid', isNotEqualTo: currentUser.uid)
        .snapshots();
  }

  // Obtener usuarios conectados
  Stream<QuerySnapshot> getOnlineUsers() {
    return _firestore
        .collection('users')
        .where('isOnline', isEqualTo: true)
        .snapshots();
  }

  // ==================== TYPING INDICATOR ====================

  // Iniciar indicador de escritura
  Future<void> startTyping(String roomId) async {
    final user = _auth.currentUser!;
    final username = await _getUsername(user.uid);

    await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .doc(user.uid)
        .set({
      'username': username,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // Detener indicador de escritura
  Future<void> stopTyping(String roomId) async {
    final user = _auth.currentUser!;
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .doc(user.uid)
        .delete();
  }

  // Obtener usuarios que están escribiendo
  Stream<QuerySnapshot> getTypingUsers(String roomId) {
    final currentUser = _auth.currentUser!;
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .where('userId', isNotEqualTo: currentUser.uid)
        .snapshots();
  }

  // Limpiar typing antiguos (más de 3 segundos)
  Future<void> cleanOldTyping(String roomId) async {
    final threeSecondsAgo = DateTime.now().subtract(const Duration(seconds: 3));
    final oldTyping = await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .where('timestamp', isLessThan: Timestamp.fromDate(threeSecondsAgo))
        .get();

    for (var doc in oldTyping.docs) {
      await doc.reference.delete();
    }
  }

  // ==================== CHATS PRIVADOS ====================

  // Obtener o crear chat privado
  Future<String> getOrCreatePrivateChat(String otherUserId) async {
    final currentUser = _auth.currentUser!;
    final chatId = _getPrivateChatId(currentUser.uid, otherUserId);

    final chatDoc =
        await _firestore.collection('private_chats').doc(chatId).get();

    if (!chatDoc.exists) {
      await _firestore.collection('private_chats').doc(chatId).set({
        'participants': [currentUser.uid, otherUserId],
        'createdAt': FieldValue.serverTimestamp(),
        'lastMessage': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
      });
    }

    return chatId;
  }

  // Obtener mensajes privados
  Stream<QuerySnapshot> getPrivateMessages(String chatId) {
    return _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  // Enviar mensaje privado
  Future<void> sendPrivateMessage(String chatId, String text,
      {String? imageUrl, String? audioUrl}) async {
    final user = _auth.currentUser!;
    final username = await _getUsername(user.uid);

    final messageData = {
      'text': text,
      'senderId': user.uid,
      'senderName': username,
      'timestamp': FieldValue.serverTimestamp(),
    };

    if (imageUrl != null && imageUrl.isNotEmpty) {
      messageData['imageUrl'] = imageUrl;
    }
    if (audioUrl != null && audioUrl.isNotEmpty) {
      messageData['audioUrl'] = audioUrl;
    }

    await _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('messages')
        .add(messageData);

    // Actualizar último mensaje
    String lastMessage = '';
    if (imageUrl != null) {
      lastMessage = '📷 Imagen';
    } else if (audioUrl != null) {
      lastMessage = '🎤 Audio';
    } else {
      lastMessage = text.length > 50 ? '${text.substring(0, 50)}...' : text;
    }

    await _firestore.collection('private_chats').doc(chatId).update({
      'lastMessage': lastMessage,
      'lastMessageTime': FieldValue.serverTimestamp(),
    });
  }

  // Obtener chats privados del usuario
  Stream<QuerySnapshot> getPrivateChats() {
    final currentUser = _auth.currentUser!;
    return _firestore
        .collection('private_chats')
        .where('participants', arrayContains: currentUser.uid)
        .orderBy('lastMessageTime', descending: true)
        .snapshots();
  }

  // Iniciar typing en chat privado
  Future<void> startPrivateTyping(String chatId) async {
    final user = _auth.currentUser!;
    final username = await _getUsername(user.uid);

    await _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .doc(user.uid)
        .set({
      'username': username,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // Detener typing en chat privado
  Future<void> stopPrivateTyping(String chatId) async {
    final user = _auth.currentUser!;
    await _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .doc(user.uid)
        .delete();
  }

  // Obtener usuarios que están escribiendo en chat privado
  Stream<QuerySnapshot> getPrivateTypingUsers(String chatId) {
    final currentUser = _auth.currentUser!;
    return _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .where('userId', isNotEqualTo: currentUser.uid)
        .snapshots();
  }

  // ==================== MÉTODOS AUXILIARES ====================

  String _getPrivateChatId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0]}_${ids[1]}';
  }

  // Marcar mensajes como leídos
  Future<void> markMessagesAsRead(String roomId) async {
    final user = _auth.currentUser!;
    final batch = _firestore.batch();

    final unreadMessages = await _firestore
        .collection('messages')
        .where('roomId', isEqualTo: roomId)
        .get();

    for (var doc in unreadMessages.docs) {
      final readBy = List<String>.from(doc.data()['readBy'] ?? []);
      if (!readBy.contains(user.uid) && doc.data()['userId'] != user.uid) {
        batch.update(doc.reference, {
          'readBy': FieldValue.arrayUnion([user.uid])
        });
      }
    }

    await batch.commit();
  }

  // Obtener cantidad de mensajes no leídos
  Future<int> getUnreadCount(String roomId) async {
    try {
      final user = _auth.currentUser!;
      final querySnapshot = await _firestore
          .collection('messages')
          .where('roomId', isEqualTo: roomId)
          .get();

      final unreadCount = querySnapshot.docs.where((doc) {
        // No contar mensajes propios
        if (doc['userId'] == user.uid) return false;
        final readBy = List<String>.from(doc['readBy'] ?? []);
        return !readBy.contains(user.uid);
      }).length;

      return unreadCount;
    } catch (e) {
      print('Error getting unread count: $e');
      return 0;
    }
  }

  // --- CHAT REQUESTS ---
  Future<void> sendChatRequest(String targetUserId) async {
    final currentUserId = _auth.currentUser!.uid;
    final currentUsername = await _firestore
        .collection('users')
        .doc(currentUserId)
        .get()
        .then((doc) => doc['username']);

    await _firestore
        .collection('chat_requests')
        .doc('${currentUserId}_$targetUserId')
        .set({
      'fromId': currentUserId,
      'fromName': currentUsername,
      'toId': targetUserId,
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> respondToChatRequest(String requestId, bool accept) async {
    final doc =
        await _firestore.collection('chat_requests').doc(requestId).get();
    if (!doc.exists) return;

    if (accept) {
      final fromId = doc['fromId'];
      final toId = doc['toId'];

      await getOrCreatePrivateChat(fromId);
      await _firestore
          .collection('chat_requests')
          .doc(requestId)
          .update({'status': 'accepted'});
    } else {
      await _firestore
          .collection('chat_requests')
          .doc(requestId)
          .update({'status': 'denied'});
    }
  }

  // --- SHAKE SIGNAL ---
  Future<void> sendShake(String chatId, bool isPrivate) async {
    final user = _auth.currentUser!;
    final username = await _firestore
        .collection('users')
        .doc(user.uid)
        .get()
        .then((doc) => doc['username']);

    final Path =
        isPrivate ? 'private_chats/$chatId/messages' : 'rooms/$chatId/messages';

    await _firestore.collection(Path).add({
      'type': 'shake',
      'senderId': user.uid,
      'userId': user.uid,
      'username': username,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // --- REPORTING ---
  Future<void> sendReport(
      String reportedUserId, String reason, String roomId) async {
    final user = _auth.currentUser!;
    await _firestore.collection('reports').add({
      'reportedUserId': reportedUserId,
      'reporterId': user.uid,
      'reason': reason,
      'roomId': roomId,
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'pending',
    });

    await _firestore.collection('admin_notifications').add({
      'title': 'Reporte de Abuso',
      'body': 'El usuario $reportedUserId ha sido reportado por: $reason',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteRoom(String roomId) async {
    await _firestore.collection('rooms').doc(roomId).delete();
  }
}
