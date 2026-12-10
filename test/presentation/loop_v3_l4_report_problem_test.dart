import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/disputes_api_service.dart';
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

class _FakeJobsApi extends JobsApiService {
  final List<JobRequest> jobs;
  _FakeJobsApi(this.jobs) : super(apiClient: ApiClient());
  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async => jobs;
}

class _FakeDisputesApi extends DisputesApiService {
  String? openedJobId;
  String? openedStatement;

  _FakeDisputesApi() : super(apiClient: ApiClient());

  @override
  Future<DisputeDetailData?> openDispute({
    required String jobId,
    required String reason,
    required String statement,
    String? token,
  }) async {
    openedJobId = jobId;
    openedStatement = statement;
    return DisputeDetailData(
      id: 'disp-l4-1',
      jobId: jobId,
      status: 'ABIERTA',
      reason: reason,
      clientStatement: statement,
    );
  }

  @override
  Future<DisputeDetailData?> getDisputeByJobId({required String jobId, String? token}) async {
    return DisputeDetailData(
      id: 'disp-l4-1',
      jobId: jobId,
      status: 'ABIERTA',
      reason: 'RECLAMO_CLIENTE',
      clientStatement: openedStatement ?? 'Fuga persiste',
    );
  }
}

void main() {
  testWidgets('L4: Reportar un problema exige motivo obligatorio y llama a POST /disputes/jobs/:id/open', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final job = JobRequest(
      id: 'job-l4-1',
      title: 'Reparación de caño',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Sigue goteando',
      budget: 80.0,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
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

    final fakeDisputes = _FakeDisputesApi();
    final appState = AppState(
      jobsApi: _FakeJobsApi([job]),
      disputesApi: fakeDisputes,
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

    await tester.ensureVisible(find.text('Reportar un problema'));
    await tester.tap(find.text('Reportar un problema'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Intentar enviar sin motivo -> muestra error obligatorio
    await tester.tap(find.text('Abrir Disputa'));
    await tester.pump();
    expect(find.text('El motivo es obligatorio'), findsOneWidget);
    expect(fakeDisputes.openedJobId, isNull);

    // Ingresar motivo y enviar
    await tester.enterText(find.byType(TextField), 'El tubo sigue goteando tras la reparación');
    await tester.tap(find.text('Abrir Disputa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fakeDisputes.openedJobId, 'job-l4-1');
    expect(fakeDisputes.openedStatement, 'El tubo sigue goteando tras la reparación');
  });
}
