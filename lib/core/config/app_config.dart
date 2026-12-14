import 'package:flutter/foundation.dart';

/// Configuración centralizada de entorno para CHAMBA Perú.
class AppConfig {
  AppConfig._();

  /// Bandera de datos simulados, solo para pruebas automatizadas.
  ///
  /// Producción y cualquier APK compilado sin parámetros usan el backend real.
  /// En modo release se fuerza `false` para que ningún dato de `MockData`
  /// pueda llegar a un binario publicado.
  static const bool useMockData =
      !kReleaseMode && bool.fromEnvironment('USE_MOCKS', defaultValue: false);

  /// URL base definida en tiempo de compilación (`--dart-define=API_URL=...` o `API_BASE_URL=...`).
  static const String _envApiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: '',
  );
  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get apiBaseUrl {
    if (_envApiUrl.isNotEmpty) return _envApiUrl;
    if (_envApiBaseUrl.isNotEmpty) return _envApiBaseUrl;
    return 'https://chamba-api-qq09.onrender.com';
  }
}
