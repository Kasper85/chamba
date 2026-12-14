import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstracción mínima de almacenamiento clave-valor para facilitar pruebas unitarias.
abstract class KeyValueStorage {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);
}

/// Implementación por defecto respaldada por [FlutterSecureStorage] (ya incluido en pubspec.yaml).
class SecureKeyValueStorage implements KeyValueStorage {
  final FlutterSecureStorage _storage;

  const SecureKeyValueStorage([
    this._storage = const FlutterSecureStorage(),
  ]);

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

/// Servicio de persistencia local offline para borradores de solicitudes y caché de sesión.
class LocalCacheService {
  static const String _jobDraftKey = 'chamba_offline_job_draft';
  static const String _preferredPaymentMethodKey = 'chamba_preferred_payment_method';
  static const String _cachedUserKey = 'chamba_offline_cached_user';
  static const String _cachedJobsKey = 'chamba_offline_cached_jobs';
  static const String _userSettingsKey = 'chamba_user_settings';

  final KeyValueStorage _storage;

  const LocalCacheService({KeyValueStorage? storage})
      : _storage = storage ?? const SecureKeyValueStorage();

  /// Guarda un borrador de solicitud de chamba para recuperarlo sin conexión.
  Future<void> saveJobDraft(Map<String, dynamic> draft) async {
    final payload = {
      ...draft,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    await _storage.write(_jobDraftKey, jsonEncode(payload));
  }

  /// Recupera el último borrador de solicitud guardado localmente, o `null` si no existe.
  Future<Map<String, dynamic>?> loadJobDraft() async {
    final raw = await _storage.read(_jobDraftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Elimina el borrador de solicitud guardado.
  Future<void> clearJobDraft() => _storage.delete(_jobDraftKey);

  /// Guarda una copia en caché del usuario autenticado para arranque offline.
  Future<void> saveCachedUser(Map<String, dynamic> userJson) async {
    await _storage.write(_cachedUserKey, jsonEncode(userJson));
  }

  /// Recupera el perfil de usuario en caché local, o `null` si no existe.
  Future<Map<String, dynamic>?> loadCachedUser() async {
    final raw = await _storage.read(_cachedUserKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Guarda la lista de chambas recientes en caché local para consulta sin red.
  Future<void> saveCachedJobs(List<Map<String, dynamic>> jobsJson) async {
    await _storage.write(_cachedJobsKey, jsonEncode(jobsJson));
  }

  /// Recupera las chambas en caché local.
  Future<List<Map<String, dynamic>>> loadCachedJobs() async {
    final raw = await _storage.read(_cachedJobsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  /// Limpia toda la caché offline (al cerrar sesión).
  Future<void> clearAll() async {
    await _storage.delete(_jobDraftKey);
    await _storage.delete(_cachedUserKey);
    await _storage.delete(_cachedJobsKey);
  }

  /// Guarda el método de pago simulado preferido (L11).
  Future<void> savePreferredPaymentMethod(String method) async {
    await _storage.write(_preferredPaymentMethodKey, method);
  }

  /// Carga el método de pago simulado preferido (L11).
  Future<String?> loadPreferredPaymentMethod() =>
      _storage.read(_preferredPaymentMethodKey);

  /// Guarda las preferencias de configuración del usuario.
  Future<void> saveUserSettings(Map<String, dynamic> settings) async {
    await _storage.write(_userSettingsKey, jsonEncode(settings));
  }

  /// Carga las preferencias de configuración del usuario.
  Future<Map<String, dynamic>?> loadUserSettings() async {
    final raw = await _storage.read(_userSettingsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}
