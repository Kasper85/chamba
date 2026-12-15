import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Servicio de notificaciones locales en la barra del sistema Android.
class LocalNotificationService {
  LocalNotificationService._();
  static final LocalNotificationService instance = LocalNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _nextId = 100;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'chamba_alerts',
    'Alertas CHAMBA',
    description: 'Notificaciones de ofertas, mensajes y estado de servicios',
    importance: Importance.max,
  );

  Future<void> init() async {
    if (_initialized) return;
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(settings: initSettings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(_channel);
      await androidPlugin?.requestNotificationsPermission();
      _initialized = true;
    } catch (_) {
      // Ignorado en tests unitarios o plataformas sin soporte
    }
  }

  Future<void> show({
    required String title,
    required String body,
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      if (!_initialized) return;

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      );
      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {
      // Sin crash en pruebas headless
    }
  }
}
