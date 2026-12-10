import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:chamba/data/models/ai_diagnostic_result.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/ai_api_service.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/data/services/storage_api_service.dart';
import 'package:chamba/presentation/screens/post_job_screen.dart';
import 'package:chamba/presentation/screens/welcome_screen.dart';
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

class _SpyStorageApi extends StorageApiService {
  int uploadCalls = 0;
  _SpyStorageApi() : super(apiClient: ApiClient());

  @override
  Future<PresignedUploadData> getPresignedUploadUrl({
    String filename = 'diagnostico.jpg',
    String contentType = 'image/jpeg',
    String folder = 'diagnostics',
    String? token,
  }) async {
    return PresignedUploadData(
      uploadUrl: 'https://r2.example.com/upload/$filename',
      fileKey: '$folder/$filename',
      publicUrl: 'https://cdn.example.com/$folder/$filename',
      expiresIn: 900,
      contentType: contentType,
    );
  }

  @override
  Future<bool> uploadFileToPresignedUrl({
    required String uploadUrl,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
  }) async {
    uploadCalls++;
    return true;
  }
}

class _SpyAiApi extends AiApiService {
  int analyzeCalls = 0;
  _SpyAiApi() : super(apiClient: ApiClient());

  @override
  Future<AiDiagnosticResult> diagnose({
    required String imageUrl,
    String? prompt,
    String? token,
  }) async {
    analyzeCalls++;
    return const AiDiagnosticResult(
      category: 'Gasfitería',
      technicalDescription: 'Tubería rota bajo lavadero',
      minPrice: 60,
      maxPrice: 90,
      currency: 'PEN',
      formattedPrice: 'S/. 60 - S/. 90',
      materialsNeeded: ['Tubo PVC', 'Pegamento'],
      source: 'gemini-2.0-flash',
      confidence: 0.92,
    );
  }
}

void main() {
  testWidgets('L8: WelcomeScreen recovers SOS draft and camera photo via retrieveLostData and runs AI', (tester) async {
    final mem = _MemStorage();
    final cache = LocalCacheService(storage: mem);
    await cache.saveJobDraft({
      'title': '🚨 Fuga grave en baño',
      'description': 'Sale mucha agua del tubo principal',
      'budget': 95.0,
      'district': 'Victoria, Chiclayo',
      'isSos': true,
      'pendingCameraRecovery': true,
    });

    final spyStorage = _SpyStorageApi();
    final spyAi = _SpyAiApi();
    final appState = AppState(
      apiClient: ApiClient(),
      sessionStorage: _FakeSessionStorage(),
      localCache: cache,
      eventsSocket: _FakeSocket(),
      jobsApi: JobsApiService(apiClient: ApiClient()),
      storageApi: spyStorage,
      aiApi: spyAi,
      useMockData: false,
    );
    await appState.authState.setSession(
      const UserAccount(id: 'u1', fullName: 'Ana', email: 'ana@test.pe', phone: '999', district: 'Chiclayo'),
      'jwt-123',
    );

    final lostXFile = XFile.fromData(
      Uint8List.fromList([1, 2, 3, 4, 5]),
      name: 'sos_foto.jpg',
      mimeType: 'image/jpeg',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: WelcomeScreen(
          appState: appState,
          retrieveLostDataFn: () async => LostDataResponse(
            file: lostXFile,
            type: RetrieveType.image,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(PostJobScreen), findsOneWidget);
    expect(find.text('Victoria, Chiclayo'), findsOneWidget);
    expect(find.text('Tubería rota bajo lavadero'), findsOneWidget);
    expect(spyStorage.uploadCalls, 1);
    expect(spyAi.analyzeCalls, 1);

    appState.dispose();
  });
}
