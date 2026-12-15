import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:chamba/data/models/app_notification.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/notifications_sheet.dart';
import 'package:chamba/presentation/state/app_state.dart';

class _InMemorySessionStorage extends SessionStorage {
  String? _token;
  UserAccount? _user;

  @override
  Future<void> saveToken(String token) async => _token = token;

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<void> saveUser(UserAccount user) async => _user = user;

  @override
  Future<UserAccount?> getUser() async => _user;

  @override
  Future<void> clearSession() async {
    _token = null;
    _user = null;
  }
}

void main() {
  group('C1 Notificaciones reales', () {
    testWidgets('deduplica por id y redibuja al pulsar Marcar leídas', (tester) async {
      final appState = AppState(useMockData: true);
      final notif = AppNotification(
        id: 'notif-srv-1',
        type: 'NEW_BID',
        title: 'Nueva oferta recibida',
        body: 'S/ 50 en Fuga de agua',
        timestamp: DateTime(2026, 12, 15, 17, 0),
        icon: Icons.local_offer_outlined,
      );

      appState.chatState.addNotification(notif);
      appState.chatState.addNotification(notif);

      expect(appState.notifications.length, 1);
      expect(appState.unreadNotificationsCount, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationsSheet(appState: appState),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nueva oferta recibida'), findsOneWidget);
      expect(find.text('Marcar leídas'), findsOneWidget);

      await tester.tap(find.text('Marcar leídas'));
      await tester.pumpAndSettle();

      expect(appState.unreadNotificationsCount, 0);
      expect(find.text('Marcar leídas'), findsNothing);
    });

    test('una notificación leída sigue leída tras recargar la lista', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      var serverIsRead = false;
      final mockClient = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/notifications') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': 'srv-n-1',
                  'type': 'NEW_BID',
                  'title': 'Nueva oferta',
                  'body': 'S/ 60',
                  'isRead': serverIsRead,
                  'createdAt': '2026-12-15T17:00:00.000Z',
                },
              ],
              'unreadCount': serverIsRead ? 0 : 1,
            }),
            200,
          );
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/notifications/srv-n-1/read') {
          serverIsRead = true;
          return http.Response(jsonEncode({'id': 'srv-n-1', 'isRead': true}), 200);
        }
        return http.Response('{}', 200);
      });

      final appState = AppState(
        apiClient: ApiClient(
          baseUrl: 'http://127.0.0.1:1',
          httpClient: mockClient,
        ),
        sessionStorage: _InMemorySessionStorage(),
        useMockData: false,
      );

      const user = UserAccount(
        id: 'u-1',
        fullName: 'Ana Pérez',
        email: 'ana@example.com',
        phone: '999888777',
        role: 'CLIENT',
      );

      await appState.setSession(user, 'token-123');
      expect(appState.notifications.length, 1);
      expect(appState.unreadNotificationsCount, 1);

      await appState.markNotificationAsRead('srv-n-1');
      expect(serverIsRead, isTrue);
      expect(appState.unreadNotificationsCount, 0);

      // Simular recarga de la lista desde el servidor
      await appState.fetchNotifications();
      expect(appState.notifications.length, 1);
      expect(appState.notifications.first.isRead, isTrue);
      expect(appState.unreadNotificationsCount, 0);
    });
  });
}
