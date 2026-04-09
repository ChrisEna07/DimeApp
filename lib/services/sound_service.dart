import 'package:audioplayers/audioplayers.dart';

class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;
  SoundService._internal();

  final AudioPlayer _player = AudioPlayer();

  Future<void> playMessageSent() async {
    try {
      await _player.play(AssetSource('sounds/send.wav'));
    } catch (e) {
      print('Error playing sound: $e');
    }
  }

  Future<void> playMessageReceived() async {
    try {
      await _player.play(AssetSource('sounds/receive.wav'));
    } catch (e) {
      print('Error playing sound: $e');
    }
  }

  Future<void> playTyping() async {
    try {
      await _player.play(AssetSource('sounds/typing.mp3'), volume: 0.2);
    } catch (e) {
      print('Error playing sound: $e');
    }
  }
}
