import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/presentation/state/app_state.dart';

class _InMemoryKvStorage implements KeyValueStorage {
  final Map<String, String> store = {};

  @override
  Future<void> delete(String key) async => store.remove(key);

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async => store[key] = value;
}

void main() {
  group('V10 Settings persistence & 401 session handling', () {
    test('updateUserSettings persists switches and reloads them on new AppState', () async {
      final kv = _InMemoryKvStorage();
      final cache = LocalCacheService(storage: kv);
      final app1 = AppState(localCache: cache, useMockData: true);

      await app1.updateUserSettings(
        pushNotifications: false,
        bidSound: false,
        privacyRadius: false,
      );

      final app2 = AppState(localCache: cache, useMockData: true);
      await app2.loadUserSettings();

      expect(app2.pushNotificationsEnabled, isFalse);
      expect(app2.bidSoundEnabled, isFalse);
      expect(app2.privacyRadiusEnabled, isFalse);
    });

    test('handleUnauthorized clears authenticated session', () async {
      final kv = _InMemoryKvStorage();
      final app = AppState(
        localCache: LocalCacheService(storage: kv),
        useMockData: true,
      );
      expect(app.isAuthenticated, isFalse);
      await app.handleUnauthorized();
      expect(app.isAuthenticated, isFalse);
    });
  });
}
