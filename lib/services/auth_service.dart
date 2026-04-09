import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<bool> isUsernameAvailable(String username) async {
    final result = await _firestore
        .collection('users')
        .where('username', isEqualTo: username)
        .get();
    return result.docs.isEmpty;
  }

  Stream<User?> get userStream => _auth.authStateChanges();

  Future<void> signInAnonymously() async {
    try {
      await _auth.signInAnonymously();
    } catch (e) {
      print('Error en signInAnonymously: $e');
      rethrow;
    }
  }

  Future<void> updateProfile({String? username, String? status, String? photoUrl}) async {
    final user = _auth.currentUser;
    if (user != null) {
      final updates = <String, dynamic>{
        'lastSeen': FieldValue.serverTimestamp(),
        'isOnline': true,
      };
      if (username != null) updates['username'] = username;
      if (status != null) updates['status'] = status;
      if (photoUrl != null) updates['photoUrl'] = photoUrl;

      await _firestore.collection('users').doc(user.uid).set(updates, SetOptions(merge: true));
    }
  }

  Future<void> setNickname(String targetUserId, String nickname) async {
    final user = _auth.currentUser;
    if (user != null) {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('nicknames')
          .doc(targetUserId)
          .set({'nickname': nickname});
    }
  }

  Future<String?> getNickname(String targetUserId) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final doc = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('nicknames')
        .doc(targetUserId)
        .get();
    return doc.exists ? doc['nickname'] : null;
  }

  Future<String?> getUsername(String userId) async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      return doc.exists ? doc['username'] : 'Anónimo';
    } catch (e) {
      return 'Anónimo';
    }
  }

  Future<void> signOut() async {
    final user = _auth.currentUser;
    if (user != null) {
      await _firestore.collection('users').doc(user.uid).update({
        'isOnline': false,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    }
    await _auth.signOut();
  }

  // Actualizar estado online
  Future<void> updateOnlineStatus(bool isOnline) async {
    final user = _auth.currentUser;
    if (user != null) {
      await _firestore.collection('users').doc(user.uid).update({
        'isOnline': isOnline,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    }
  }

  // Obtener usuarios conectados
  Stream<List<Map<String, dynamic>>> getOnlineUsers() {
    return _firestore
        .collection('users')
        .where('isOnline', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return {
          'uid': doc.id,
          'username': doc['username'],
          'lastSeen': doc['lastSeen'],
          'isOnline': doc['isOnline'],
        };
      }).toList();
    });
  }

  // Obtener todos los usuarios
  Stream<List<Map<String, dynamic>>> getAllUsers() {
    final currentUser = _auth.currentUser;
    return _firestore.collection('users').snapshots().map((snapshot) {
      return snapshot.docs
          .where((doc) => doc.id != currentUser?.uid)
          .map((doc) {
        return {
          'uid': doc.id,
          'username': doc['username'],
          'lastSeen': doc['lastSeen'],
          'isOnline': doc['isOnline'] ?? false,
        };
      }).toList();
    });
  }
}
