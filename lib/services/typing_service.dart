import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TypingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Timer? _typingTimer;
  bool _isTyping = false;

  // Para salas grupales
  void startTypingInRoom(String roomId) {
    if (_isTyping) return;
    _isTyping = true;

    final user = _auth.currentUser;
    if (user == null) return;

    final typingRef = _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .doc(user.uid);

    typingRef.set({
      'username': _getUsernameSync(),
      'timestamp': FieldValue.serverTimestamp(),
    });

    _resetTimer(() => stopTypingInRoom(roomId));
  }

  void stopTypingInRoom(String roomId) {
    if (!_isTyping) return;
    _isTyping = false;

    final user = _auth.currentUser;
    if (user == null) return;

    _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .doc(user.uid)
        .delete();

    _typingTimer?.cancel();
  }

  Stream<List<Map<String, dynamic>>> getTypingUsersInRoom(String roomId) {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return Stream.value([]);

    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('typing')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.where((doc) => doc.id != currentUser.uid).map((doc) {
        return {
          'userId': doc.id,
          'username': doc['username'] ?? 'Alguien',
        };
      }).toList();
    });
  }

  // Para chats privados
  void startTypingInPrivateChat(String chatId) {
    if (_isTyping) return;
    _isTyping = true;

    final user = _auth.currentUser;
    if (user == null) return;

    final typingRef = _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .doc(user.uid);

    typingRef.set({
      'username': _getUsernameSync(),
      'timestamp': FieldValue.serverTimestamp(),
    });

    _resetTimer(() => stopTypingInPrivateChat(chatId));
  }

  void stopTypingInPrivateChat(String chatId) {
    if (!_isTyping) return;
    _isTyping = false;

    final user = _auth.currentUser;
    if (user == null) return;

    _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .doc(user.uid)
        .delete();

    _typingTimer?.cancel();
  }

  Stream<List<Map<String, dynamic>>> getTypingUsersInPrivateChat(
      String chatId) {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return Stream.value([]);

    return _firestore
        .collection('private_chats')
        .doc(chatId)
        .collection('typing')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.where((doc) => doc.id != currentUser.uid).map((doc) {
        return {
          'userId': doc.id,
          'username': doc['username'] ?? 'Alguien',
        };
      }).toList();
    });
  }

  void _resetTimer(void Function() onStop) {
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), onStop);
  }

  String _getUsernameSync() {
    final user = _auth.currentUser;
    if (user == null) return 'Usuario';

    // Intentar obtener el username de los datos del usuario
    final userData = _firestore.collection('users').doc(user.uid);
    // Nota: Esto es sincrónico, pero en realidad debería ser asincrónico
    // Para simplificar, retornamos un valor por defecto
    return user.displayName ?? user.email?.split('@').first ?? 'Usuario';
  }
}
