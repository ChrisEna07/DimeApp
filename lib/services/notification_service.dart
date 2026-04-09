import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class NotificationService {
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    // Inicializar notificaciones locales
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings();

    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(settings);

    // Solicitar permiso para notificaciones
    await FirebaseMessaging.instance.requestPermission();

    // Obtener token FCM
    final token = await FirebaseMessaging.instance.getToken();
    print('FCM Token: $token');

    // Manejar mensajes en primer plano
    FirebaseMessaging.onMessage.listen(_showNotification);

    // Manejar cuando se abre la app desde notificación
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      print('Notificación abierta: ${message.notification?.title}');
    });
  }

  Future<void> _showNotification(RemoteMessage message) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'chat_channel',
      'Canal de Chat',
      channelDescription: 'Notificaciones de nuevos mensajes',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      playSound: true,
    );

    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      message.notification?.title ?? 'Nuevo mensaje',
      message.notification?.body ?? 'Tienes un nuevo mensaje',
      details,
    );
  }

  Future<void> sendTestNotification() async {
    await _localNotifications.show(
      0,
      'DimeApp',
      'Notificación de prueba',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'test_channel',
          'Canal de prueba',
          importance: Importance.high,
        ),
      ),
    );
  }
}
