import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/worker_job_tracking_view.dart';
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

class _FakePinJobsApi extends JobsApiService {
  final List<JobRequest> jobs;
  final Future<bool> Function(String jobId, String pin)? onVerifyPin;

  _FakePinJobsApi({required this.jobs, this.onVerifyPin}) : super(apiClient: ApiClient());

  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async => jobs;

  @override
  Future<bool> verifyPin({required String jobId, required String pin, String? token}) async {
    if (onVerifyPin != null) return onVerifyPin!(jobId, pin);
    return true;
  }
}

void main() {
  test('L2: JobRequest.fromJson no inventa 4829 ni CH-1234 cuando el servidor oculta el PIN', () {
    final job = JobRequest.fromJson({
      'id': 'job-1',
      'title': 'Pintura',
      'budget': 80,
      'status': 'EN_SITIO',
      'securityPin': null,
    });

    expect(job.securityPin, isEmpty);
    expect(job.confirmationCode, isEmpty);
  });

  testWidgets('L2: WorkerJobTrackingView valida PIN contra servidor y muestra error si es incorrecto', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final job = JobRequest(
      id: 'job-pin-ui',
      title: 'Gasfitería',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Cambio de caño',
      budget: 70.0,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
      distanceKm: 1.0,
      urgency: 'Hoy',
      status: JobStatus.onSite,
      createdAt: DateTime.now(),
      clientId: 'client-1',
      clientName: 'Ana',
      confirmationCode: '',
      securityPin: '',
      workerId: 'wp-1',
    );

    final fakeApi = _FakePinJobsApi(
      jobs: [job],
      onVerifyPin: (jobId, pin) async {
        if (pin == '7391') return true;
        throw const ApiException('PIN de seguridad incorrecto. Te quedan 4 intento(s).', 400);
      },
    );

    final appState = AppState(
      jobsApi: fakeApi,
      sessionStorage: _FakeSessionStorage(),
      eventsSocket: _FakeSocket(),
      localCache: LocalCacheService(storage: _MemStorage()),
      useMockData: false,
    );
    await appState.setSession(
      UserAccount(id: 'worker-1', fullName: 'Carlos', email: 'carlos@chamba.pe', role: 'WORKER'),
      'jwt-token',
    );
    await appState.fetchJobs();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerJobTrackingView(appState: appState, job: job),
        ),
      ),
    );
    await tester.pump();

    // Ingresar PIN incorrecto 1111
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(find.text('1'));
      await tester.tap(find.text('1'));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('PIN de seguridad incorrecto'), findsOneWidget);

    // Ingresar PIN correcto 7391
    for (final d in ['7', '3', '9', '1']) {
      await tester.ensureVisible(find.text(d));
      await tester.tap(find.text(d));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('PIN Validado con éxito'), findsOneWidget);
  });
}
