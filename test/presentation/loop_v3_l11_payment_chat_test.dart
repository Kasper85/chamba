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
  test('L11: preferredPaymentMethod persists in LocalCacheService and restores on startup', () async {
    final mem = _MemStorage();
    final cache = LocalCacheService(storage: mem);
    final appState = AppState(
      apiClient: ApiClient(),
      sessionStorage: _FakeSessionStorage(),
      localCache: cache,
      eventsSocket: _FakeSocket(),
      useMockData: true,
    );

    expect(appState.preferredPaymentMethod, 'YAPE_PLIN_DEMO');
    await appState.setPreferredPaymentMethod('TARJETA_DEMO');
    expect(appState.preferredPaymentMethod, 'TARJETA_DEMO');
    appState.dispose();

    final restored = AppState(
      apiClient: ApiClient(),
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: mem),
      eventsSocket: _FakeSocket(),
      useMockData: true,
    );
    await restored.restoreSession();
    expect(restored.preferredPaymentMethod, 'TARJETA_DEMO');
    restored.dispose();
  });

  testWidgets('L11: UserProfileScreen hides Efectivo and 4242, and ChatScreen shows Proximamente', (tester) async {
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

    await tester.ensureVisible(find.text('Métodos de Pago Preferidos'));
    await tester.tap(find.text('Métodos de Pago Preferidos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Efectivo contra entrega'), findsNothing);
    expect(find.textContaining('4242'), findsNothing);
    expect(find.text('Yape / Plin (DEMO)'), findsNWidgets(2));
    expect(find.text('Tarjeta Débito / Crédito (DEMO)'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(appState: appState, job: appState.jobs.first),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Próximamente'), findsOneWidget);
    expect(find.text('Escribe un mensaje...'), findsNothing);

    appState.dispose();
  });
}
