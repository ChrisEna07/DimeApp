import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Verificar si un nombre ya está registrado por OTRO usuario
  Future<bool> isUsernameRegisteredByOther(String username) async {
    final user = _auth.currentUser;
    if (user == null) return false;

    final result = await _firestore
        .collection('users')
        .where('username', isEqualTo: username)
        .get();
    
    if (result.docs.isEmpty) return false;

    // Si el nombre existe, verificamos si el dueño es el usuario actual
    final ownerId = result.docs.first.id;
    return ownerId != user.uid;
  }

  Future<bool> isUsernameAvailable(String username) async {
    final result = await _firestore
        .collection('users')
        .where('username', isEqualTo: username)
        .get();
    return result.docs.isEmpty;
  }

  Stream<User?> get userStream => _auth.authStateChanges();

  Future<UserCredential> signInAnonymously() async {
    return await _auth.signInAnonymously();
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

  Stream<List<Map<String, dynamic>>> getOnlineUsers() {
    return _firestore
        .collection('users')
        .where('isOnline', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return {
          'uid': doc.id,
          'username': doc['username'] ?? 'Anónimo',
          'lastSeen': doc['lastSeen'],
          'isOnline': doc['isOnline'],
          'photoUrl': doc.data().containsKey('photoUrl') ? doc['photoUrl'] : null,
        };
      }).toList();
    });
  }
}
