import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:io';
import '../services/auth_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _statusController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _currentUsername = '';
  String _currentStatus = 'Sin estado';
  String? _photoUrl;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingImage = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _statusController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        setState(() {
          _currentUsername = userDoc.data()?['username'] ?? 'Anónimo';
          _currentStatus = userDoc.data()?['status'] ?? '¡Hola! Estoy usando DimeApp';
          _photoUrl = userDoc.data()?['photoUrl'];
          _usernameController.text = _currentUsername;
          _statusController.text = _currentStatus;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updatePhoto() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
    if (image == null) return;
    setState(() => _isUploadingImage = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final ref = FirebaseStorage.instance.ref().child('profile_photos/${user.uid}.jpg');
      await ref.putFile(File(image.path));
      final url = await ref.getDownloadURL();
      await _authService.updateProfile(photoUrl: url);
      setState(() => _photoUrl = url);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _saveProfile() async {
    final newUsername = _usernameController.text.trim();
    final newStatus = _statusController.text.trim();
    if (newUsername.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      if (newUsername != _currentUsername) {
        final available = await _authService.isUsernameAvailable(newUsername);
        if (!available) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nombre no disponible')));
          return;
        }
      }
      await _authService.updateProfile(username: newUsername, status: newStatus);
      setState(() {
        _currentUsername = newUsername;
        _currentStatus = newStatus;
      });
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(title: const Text('Mi Perfil'), actions: [
        IconButton(icon: const Icon(Icons.check), onPressed: _saveProfile),
      ]),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            GestureDetector(
              onTap: _updatePhoto,
              child: Stack(
                children: [
                   CircleAvatar(
                     radius: 60,
                     backgroundImage: _photoUrl != null ? NetworkImage(_photoUrl!) : null,
                     child: _photoUrl == null ? const Icon(Icons.person, size: 60) : null,
                   ),
                   if (_isUploadingImage) const Positioned.fill(child: CircularProgressIndicator()),
                   Positioned(bottom: 0, right: 0, child: CircleAvatar(radius: 18, child: Icon(Icons.camera_alt, size: 20))),
                ],
              ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(labelText: 'Nombre de usuario', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _statusController,
              decoration: const InputDecoration(labelText: 'Estado / ¿Qué piensas?', border: OutlineInputBorder()),
              maxLength: 100,
            ),
            const SizedBox(height: 32),
            const Text('Tu ID de usuario es privado y se usa para que otros te encuentren.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
