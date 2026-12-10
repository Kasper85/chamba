import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/bid.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/data/services/storage_api_service.dart';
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

class _FakeStorageApi extends StorageApiService {
  bool shouldFailPut = false;
  String? lastFolder;
  String? lastContentType;

  _FakeStorageApi() : super(apiClient: ApiClient());

  @override
  Future<PresignedUploadData> getPresignedUploadUrl({
    String filename = 'diagnostico.jpg',
    String contentType = 'image/jpeg',
    String folder = 'diagnostics',
    String? token,
  }) async {
    lastFolder = folder;
    lastContentType = contentType;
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
    return !shouldFailPut;
  }
}

void main() {
  test('L10: Bid.fromJson parses voiceNoteUrl and uploadVoiceNote uploads to voice-notes folder', () async {
    final bidWithAudio = Bid.fromJson({
      'id': 'b-1',
      'jobRequestId': 'j-1',
      'workerId': 'w-1',
      'amount': 75,
      'voiceNoteUrl': 'https://cdn.example.com/voice-notes/audio.m4a',
    });
    expect(bidWithAudio.hasVoiceNote, isTrue);
    expect(bidWithAudio.voiceNoteUrl, 'https://cdn.example.com/voice-notes/audio.m4a');
    expect(bidWithAudio.voiceTranscriptPreview, isNull);

    final fakeStorage = _FakeStorageApi();
    final appState = AppState(
      apiClient: ApiClient(),
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeSocket(),
      storageApi: fakeStorage,
    );

    final url = await appState.uploadVoiceNote(
      audioBytes: Uint8List.fromList([1, 2, 3]),
      filename: 'nota.m4a',
    );
    expect(fakeStorage.lastFolder, 'voice-notes');
    expect(fakeStorage.lastContentType, 'audio/mp4');
    expect(url, 'https://cdn.example.com/voice-notes/nota.m4a');

    fakeStorage.shouldFailPut = true;
    await expectLater(
      appState.uploadVoiceNote(
        audioBytes: Uint8List.fromList([1, 2, 3]),
        filename: 'nota.m4a',
      ),
      throwsA(isA<ApiException>()),
    );

    appState.dispose();
  });
}
