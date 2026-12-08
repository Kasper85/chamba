import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/core/config/app_config.dart';
import 'package:chamba/data/services/local_cache_service.dart';

class _InMemoryKeyValueStorage implements KeyValueStorage {
  final Map<String, String> _store = {};

  @override
  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> delete(String key) async {
    _store.remove(key);
  }
}

void main() {
  group('AppConfig y LocalCacheService', () {
    test('AppConfig.useMockData tiene valor por defecto booleano', () {
      expect(AppConfig.useMockData, isA<bool>());
    });

    test('LocalCacheService guarda, lee y limpia borradores de solicitudes',
        () async {
      final cache = LocalCacheService(storage: _InMemoryKeyValueStorage());

      await cache.saveJobDraft({
        'title': 'Fuga en caño de cocina',
        'budget': 75.0,
        'district': 'Chiclayo',
      });

      final loaded = await cache.loadJobDraft();
      expect(loaded, isNotNull);
      expect(loaded!['title'], 'Fuga en caño de cocina');
      expect(loaded['budget'], 75.0);
      expect(loaded['updatedAt'], isNotNull);

      await cache.clearJobDraft();
      expect(await cache.loadJobDraft(), isNull);
    });

    test('LocalCacheService guarda y limpia caché de usuario y chambas',
        () async {
      final cache = LocalCacheService(storage: _InMemoryKeyValueStorage());

      await cache.saveCachedUser({'id': 'u-1', 'fullName': 'José Torres'});
      await cache.saveCachedJobs([
        {'id': 'j-1', 'title': 'Gasfitería'},
      ]);

      final user = await cache.loadCachedUser();
      final jobs = await cache.loadCachedJobs();

      expect(user?['fullName'], 'José Torres');
      expect(jobs.length, 1);
      expect(jobs.first['id'], 'j-1');

      await cache.clearAll();
      expect(await cache.loadCachedUser(), isNull);
      expect(await cache.loadCachedJobs(), isEmpty);
    });
  });
}
