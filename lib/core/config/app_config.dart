/// Configuración centralizada de entorno para CHAMBA Perú.
class AppConfig {
  AppConfig._();

  /// Bandera global para alternar entre modo offline/demo y Backend real (NestJS).
  ///
  /// Por defecto `true` para demos offline; cámbialo a `false` o compila con
  /// `--dart-define=USE_MOCKS=false` para conectar estrictamente al backend real.
  static const bool useMockData = bool.fromEnvironment(
    'USE_MOCKS',
    defaultValue: true,
  );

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
    return 'http://10.0.2.2:3000';
  }
}
