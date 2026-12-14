import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/client_job_tracking_view.dart';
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

class _FakeEventsSocketService extends EventsSocketService {
  final connectionCtrl = StreamController<bool>.broadcast();
  final phaseCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final cancelledCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final autoReleasedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final disputeOpenedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final disputeResolvedCtrl = StreamController<Map<String, dynamic>>.broadcast();

  final List<String> joinedRooms = [];
  final List<String> leftRooms = [];

  _FakeEventsSocketService({required super.apiClient});

  @override
  Stream<bool> get onConnectionChange => connectionCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onJobPhaseUpdated => phaseCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onJobCancelled => cancelledCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onJobAutoReleased => autoReleasedCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onDisputeOpened => disputeOpenedCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onDisputeResolved => disputeResolvedCtrl.stream;

  @override
  void connect(String token) {}
  @override
  void disconnect() {}
  @override
  void joinJobRoom(String jobRequestId) => joinedRooms.add(jobRequestId);
  @override
  void leaveJobRoom(String jobRequestId) => leftRooms.add(jobRequestId);

  @override
  void dispose() {
    connectionCtrl.close();
    phaseCtrl.close();
    cancelledCtrl.close();
    autoReleasedCtrl.close();
    disputeOpenedCtrl.close();
    disputeResolvedCtrl.close();
  }
}

class _SpyJobsApiService extends JobsApiService {
  int fetchCalls = 0;
  _SpyJobsApiService({required super.apiClient});

  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async {
    fetchCalls++;
    return [];
  }
}

void main() {
  test('L5: live socket events update job state silently without extra notifications', () async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final fakeSocket = _FakeEventsSocketService(apiClient: apiClient);
    final spyJobsApi = _SpyJobsApiService(apiClient: apiClient);

    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: fakeSocket,
      jobsApi: spyJobsApi,
      useMockData: true,
    );

    final job = appState.jobs.first;
    final initialNotifCount = appState.notifications.length;

    fakeSocket.phaseCtrl.add({
      'jobRequestId': job.id,
      'status': 'EN_EJECUCION',
      'isPinVerified': true,
      'beforePhotoUrl': 'https://cdn.example.com/before.jpg',
    });
    await Future<void>.delayed(Duration.zero);

    final afterPhase = appState.jobs.firstWhere((j) => j.id == job.id);
    expect(afterPhase.status, JobStatus.inProgress);
    expect(afterPhase.isPinVerified, isTrue);
    expect(afterPhase.beforePhotoTag, 'https://cdn.example.com/before.jpg');
    expect(appState.notifications.length, initialNotifCount);

    fakeSocket.disputeOpenedCtrl.add({'jobRequestId': job.id});
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.firstWhere((j) => j.id == job.id).status, JobStatus.inDispute);

    fakeSocket.disputeResolvedCtrl.add({'jobRequestId': job.id});
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.firstWhere((j) => j.id == job.id).status, JobStatus.completed);

    fakeSocket.cancelledCtrl.add({'jobRequestId': job.id});
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.firstWhere((j) => j.id == job.id).status, JobStatus.cancelled);

    fakeSocket.autoReleasedCtrl.add({'jobRequestId': job.id});
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.firstWhere((j) => j.id == job.id).status, JobStatus.completed);
    expect(appState.notifications.length, initialNotifCount);

    // Reconnect and app resume trigger silent fetchJobs when authenticated
    appState.dispose();

    final fakeSocket2 = _FakeEventsSocketService(apiClient: apiClient);
    final realAppState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: fakeSocket2,
      jobsApi: spyJobsApi,
      useMockData: false,
    );
    await realAppState.authState.setSession(
      const UserAccount(id: 'u1', fullName: 'Ana', email: 'ana@test.pe', phone: '999888777', district: 'Chiclayo'),
      'jwt-123',
    );

    fakeSocket2.connectionCtrl.add(true); // initial connect
    await Future<void>.delayed(Duration.zero);
    fakeSocket2.connectionCtrl.add(false); // disconnect
    await Future<void>.delayed(Duration.zero);
    fakeSocket2.connectionCtrl.add(true); // reconnect -> triggers refresh
    await Future<void>.delayed(Duration.zero);
    expect(spyJobsApi.fetchCalls, 1);

    realAppState.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(spyJobsApi.fetchCalls, 2);

    realAppState.dispose();
  });

  testWidgets('L5: ClientJobTrackingView joins and leaves job room automatically', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final fakeSocket = _FakeEventsSocketService(apiClient: apiClient);
    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: fakeSocket,
      useMockData: true,
    );
    final job = appState.jobs.first.copyWith(status: JobStatus.onTheWay);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClientJobTrackingView(appState: appState, job: job),
        ),
      ),
    );
    await tester.pump();
    expect(fakeSocket.joinedRooms, contains(job.id));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(fakeSocket.leftRooms, contains(job.id));

    appState.dispose();
  });
}
