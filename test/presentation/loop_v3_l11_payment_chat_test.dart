import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/chat_screen.dart';
import 'package:chamba/presentation/screens/user_profile_screen.dart';
import 'package:chamba/presentation/state/app_state.dart';

class _MemStorage implements KeyValueStorage {
  final Map<String, String> _m = {};
  @override
  Future<void> delete(String key) async => _m.remove(key);
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

class _FakeSessionStorage extends SessionStorage {
  @override
  Future<void> saveToken(String token) async {}
  @override
  Future<String?> getToken() async => null;
  @override
  Future<void> saveUser(UserAccount user) async {}
  @override
  Future<UserAccount?> getUser() async => null;
  @override
  Future<void> clearSession() async {}
}

class _FakeSocket extends EventsSocketService {
  _FakeSocket() : super(apiClient: ApiClient());
  @override
  void connect(String token) {}
  @override
  void disconnect() {}
}

void main() {
  testWidgets('V2: UserProfileScreen shows Saldo CHAMBA and Cargar saldo without DEMO payment methods', (tester) async {
    final appState = AppState(
      apiClient: ApiClient(),
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeSocket(),
      useMockData: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UserProfileScreen(appState: appState),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Efectivo'), findsNothing);
    expect(find.textContaining('YAPE_PLIN_DEMO'), findsNothing);
    expect(find.textContaining('TARJETA_DEMO'), findsNothing);
    expect(find.text('Saldo CHAMBA'), findsOneWidget);
    expect(find.text('Cargar saldo'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(appState: appState, job: appState.jobs.first),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Próximamente'), findsNothing);
    expect(find.text('Escribe un mensaje...'), findsOneWidget);

    appState.dispose();
  });
}
