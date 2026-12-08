import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/chat_api_service.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/profile_api_service.dart';

void main() {
  group('ChatApiService, ProfileApiService y Socket URL', () {
    test('EventsSocketService.resolveSocketUrl convierte http/https a ws/wss', () {
      expect(
        EventsSocketService.resolveSocketUrl('https://chamba-api-qq09.onrender.com'),
        'wss://chamba-api-qq09.onrender.com',
      );
      expect(
        EventsSocketService.resolveSocketUrl('http://10.0.2.2:3000'),
        'ws://10.0.2.2:3000',
      );
    });

    test('ChatApiService envía y deserializa mensajes persistentes', () async {
      final mockClient = MockClient((req) async {
        expect(req.url.path, '/api/v1/jobs/job-1/messages');
        return http.Response(
          jsonEncode({
            'id': 'msg-10',
            'jobRequestId': 'job-1',
            'senderId': 'user-1',
            'senderName': 'José Torres',
            'isFromWorker': false,
            'text': 'Ya estoy en casa',
            'isCounterOffer': false,
            'createdAt': '2026-12-08T17:00:00.000Z',
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final api = ChatApiService(apiClient: ApiClient(httpClient: mockClient));
      final msg = await api.sendMessage(
        jobId: 'job-1',
        text: 'Ya estoy en casa',
        token: 'jwt-123',
      );

      expect(msg.id, 'msg-10');
      expect(msg.text, 'Ya estoy en casa');
      expect(msg.isFromWorker, isFalse);
    });

    test('ProfileApiService lista direcciones y registra token FCM', () async {
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/v1/users/me/addresses') {
          return http.Response(
            jsonEncode([
              {'id': 'addr-1', 'label': 'Casa', 'district': 'Chiclayo'}
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/v1/notifications/device-token') {
          return http.Response(
            jsonEncode({'id': 'dt-1'}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      });

      final profileApi =
          ProfileApiService(apiClient: ApiClient(httpClient: mockClient));
      final addrs = await profileApi.listAddresses(token: 'jwt-123');
      expect(addrs.length, 1);
      expect(addrs.first['label'], 'Casa');

      await profileApi.registerDeviceToken(
        token: 'jwt-123',
        fcmToken: 'fcm-abc',
      );
    });
  });
}
