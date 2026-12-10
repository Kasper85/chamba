import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/job_confirmation_screen.dart';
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

class _SpyPhaseApi extends JobsApiService {
  final List<JobRequest> jobs;
  int updatePhaseCalls = 0;

  _SpyPhaseApi(this.jobs) : super(apiClient: ApiClient());

  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async => jobs;

  @override
  Future<JobRequest> updatePhase({
    required String jobId,
    required JobStatus phase,
    String? pin,
    String? photoBefore,
    String? photoAfter,
    String? token,
  }) async {
    updatePhaseCalls++;
    return jobs.first.copyWith(status: phase);
  }
}

void main() {
  testWidgets('L3: Antes de liberar pago muestra diálogo "¿Seguro? No se podrá deshacer."', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final job = JobRequest(
      id: 'job-l3-1',
      title: 'Pintura de sala',
      categoryId: 'pintura',
      categoryName: 'Pintura',
      description: 'Pintado completo',
      budget: 100.0,
      district: 'Chiclayo',
      address: 'Av. Grau 200',
      distanceKm: 1.0,
      urgency: 'Hoy',
      status: JobStatus.forConfirmation,
      createdAt: DateTime.now(),
      clientId: 'client-1',
      clientName: 'Ana',
      confirmationCode: '1234',
      workerId: 'wp-1',
      workerName: 'Carlos',
    );

    final spyApi = _SpyPhaseApi([job]);
    final appState = AppState(
      jobsApi: spyApi,
      sessionStorage: _FakeSessionStorage(),
      eventsSocket: _FakeSocket(),
      localCache: LocalCacheService(storage: _MemStorage()),
      useMockData: false,
    );
    await appState.setSession(
      UserAccount(id: 'client-1', fullName: 'Ana', email: 'ana@chamba.pe', role: 'CLIENT'),
      'jwt-token',
    );
    await appState.fetchJobs();

    await tester.pumpWidget(
      MaterialApp(
        home: JobConfirmationScreen(appState: appState, job: job),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Todo bien, liberar pago'));
    await tester.tap(find.text('Todo bien, liberar pago'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('¿Seguro? No se podrá deshacer.'), findsOneWidget);
    expect(spyApi.updatePhaseCalls, 0);

    // Cancelar no libera ni llama al backend
    await tester.tap(find.text('Cancelar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(spyApi.updatePhaseCalls, 0);
  });
}
