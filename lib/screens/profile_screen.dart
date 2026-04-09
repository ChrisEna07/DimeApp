import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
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
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          final data = userDoc.data();
          setState(() {
            _currentUsername = data?['username'] ?? 'Anónimo';
            _currentStatus = data?['status'] ?? '¡Hola! Estoy usando DimeApp';
            _photoUrl = data?['photoUrl'];
            _usernameController.text = _currentUsername;
            _statusController.text = _currentStatus;
          });
        }
      }
    } catch (e) {
      print('Error loading user data: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePhoto() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
    if (image == null) return;
    setState(() => _isUploadingImage = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final ref = FirebaseStorage.instance.ref().child('profile_photos/${user.uid}.jpg');
      
      if (kIsWeb) {
        final bytes = await image.readAsBytes();
        await ref.putData(bytes);
      } else {
        await ref.putFile(File(image.path));
      }
      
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
      if (newUsername.toLowerCase() != _currentUsername.toLowerCase()) {
        final available = await _authService.isUsernameAvailable(newUsername);
        if (!available) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nombre no disponible'), backgroundColor: Colors.orange));
          setState(() => _isSaving = false);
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
      appBar: AppBar(
        title: const Text('Mi Perfil'), 
        actions: [
          _isSaving 
            ? const Center(child: Padding(padding: EdgeInsets.all(16.0), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
            : IconButton(icon: const Icon(Icons.check, color: Colors.green), onPressed: _saveProfile),
        ]
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            GestureDetector(
              onTap: _updatePhoto,
              child: Stack(
                children: [
                   CircleAvatar(
                     radius: 65,
                     backgroundColor: Colors.grey.shade200,
                     backgroundImage: _photoUrl != null ? NetworkImage(_photoUrl!) : null,
                     child: _photoUrl == null ? const Icon(Icons.person, size: 65, color: Colors.grey) : null,
                   ),
                   if (_isUploadingImage) const Positioned.fill(child: CircularProgressIndicator()),
                   Positioned(
                     bottom: 4, 
                     right: 4, 
                     child: CircleAvatar(backgroundColor: Colors.indigo, radius: 18, child: Icon(Icons.camera_alt, size: 18, color: Colors.white))
                   ),
                ],
              ),
            ),
            const SizedBox(height: 40),
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: 'Tu Nombre', 
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _statusController,
              decoration: const InputDecoration(
                labelText: 'Estado', 
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.edit_note),
              ),
              maxLength: 100,
            ),
            const SizedBox(height: 40),
            const Divider(),
            const SizedBox(height: 20),
            const Text('DimeApp - Conectando personas con seguridad', style: TextStyle(color: Colors.grey, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
