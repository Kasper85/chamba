import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/ai_diagnostic_result.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/storage_api_service.dart';

class _CapturingApiClient extends ApiClient {
  String? lastGetEndpoint;
  _CapturingApiClient() : super(baseUrl: 'http://localhost:3000');

  @override
  Future<ApiResponse> get(
    String endpoint, {
    String? token,
    Map<String, String>? headers,
    Map<String, dynamic>? queryParams,
    Duration? timeout,
  }) async {
    lastGetEndpoint = endpoint;
    return const ApiResponse(
      statusCode: 503,
      headers: {},
      data: {
        'message':
            'El almacenamiento de archivos (Cloudflare R2) no está configurado en el servidor.',
      },
    );
  }
}

void main() {
  test('L9: StorageApiService encodes filename/contentType and infers real MIME type', () async {
    expect(StorageApiService.inferMimeType('foto.png'), 'image/png');
    expect(StorageApiService.inferMimeType('foto.WEBP'), 'image/webp');
    expect(StorageApiService.inferMimeType('nota.m4a'), 'audio/mp4');
    expect(StorageApiService.inferMimeType('foto.jpg'), 'image/jpeg');

    final client = _CapturingApiClient();
    final storage = StorageApiService(apiClient: client);

    await expectLater(
      storage.getPresignedUploadUrl(
        filename: 'mi foto & fuga.png',
        contentType: StorageApiService.inferMimeType('mi foto & fuga.png'),
        folder: 'diagnostics',
        token: 'jwt-123',
      ),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('Cloudflare R2'),
        ),
      ),
    );

    expect(client.lastGetEndpoint, contains('mi+foto+%26+fuga.png'));
    expect(client.lastGetEndpoint, contains('contentType=image%2Fpng'));
  });

  test('L9: AiDiagnosticResult marks fallback-local as non-AI generated', () {
    final fallback = AiDiagnosticResult.fromJson({
      'category': 'Gasfitería',
      'technicalDescription': 'Descripción genérica',
      'estimatedPriceRange': {'min': 50, 'max': 80, 'currency': 'PEN', 'formatted': 'S/ 50 - S/ 80'},
      'materialsNeeded': [],
      'source': 'fallback-local',
      'confidence': 0.5,
    });
    expect(fallback.isAiGenerated, isFalse);
    expect(fallback.badgeLabel, contains('sin IA'));
  });
}
