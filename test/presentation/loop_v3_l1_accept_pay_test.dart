import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/data/models/bid.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/received_bids_screen.dart';
import 'package:chamba/presentation/screens/worker_job_tracking_view.dart';
import 'package:chamba/presentation/state/app_state.dart';

class _MemoryKeyValueStorage implements KeyValueStorage {
  final Map<String, String> _data = {};
  @override
  Future<void> delete(String key) async => _data.remove(key);
  @override
  Future<String?> read(String key) async => _data[key];
  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _FakeEventsSocketService extends EventsSocketService {
  _FakeEventsSocketService() : super(apiClient: ApiClient());

  @override
  void connect(String token) {}

  @override
  void disconnect() {}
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

class _FakeAcceptApiService extends JobsApiService {
  final List<JobRequest> jobsList;
  final Future<JobRequest> Function(String jobId, String bidId, String? paymentMethod)? onAccept;

  _FakeAcceptApiService({required this.jobsList, this.onAccept}) : super(apiClient: ApiClient());

  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async {
    return jobsList;
  }

  @override
  Future<JobRequest> acceptBid({
    required String jobId,
    required String bidId,
    String? paymentMethod,
    String? token,
  }) async {
    if (onAccept != null) {
      return onAccept!(jobId, bidId, paymentMethod);
    }
    throw const ApiException('No implementado');
  }
}

void main() {
  JobRequest makeJob({JobStatus status = JobStatus.negotiating}) {
    return JobRequest(
      id: 'job-l1-1',
      title: 'Arreglo de fuga',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Fuga bajo lavadero',
      budget: 70.0,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
      distanceKm: 1.0,
      urgency: 'Hoy',
      status: status,
      createdAt: DateTime.now(),
      clientId: 'client-1',
      clientName: 'Ana',
      confirmationCode: '1234',
      workerId: 'wp-1',
      workerName: 'Carlos',
      bids: [
        Bid(
          id: 'bid-1',
          jobId: 'job-l1-1',
          workerId: 'wp-1',
          workerName: 'Carlos Técnico',
          workerAvatar: 'CT',
          workerRating: 4.8,
          workerCompletedJobs: 15,
          isWorkerVerified: true,
          amount: 70.0,
          etaMinutes: 20,
          message: 'Voy en 20 min',
          status: BidStatus.pending,
          createdAt: DateTime.now(),
        ),
      ],
    );
  }

  testWidgets('L1: WorkerJobTrackingView muestra Pago asegurado antes de salir', (tester) async {
    final appState = AppState(useMockData: true);
    final job = makeJob(status: JobStatus.accepted);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkerJobTrackingView(appState: appState, job: job),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Pago asegurado: S/ 70 retenido'), findsOneWidget);
    expect(find.text('Estoy en camino'), findsOneWidget);
  });

  testWidgets('L1: Saldo insuficiente muestra opciones Yape/Plin (DEMO), Tarjeta (DEMO) y Cancelar', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final job = makeJob();
    String? lastPaymentMethod;
    final fakeApi = _FakeAcceptApiService(
      jobsList: [job],
      onAccept: (jobId, bidId, paymentMethod) async {
        lastPaymentMethod = paymentMethod;
        if (paymentMethod == null) {
          throw const ApiException(
            'Saldo insuficiente',
            400,
            {
              'code': 'SALDO_INSUFICIENTE',
              'totalRequired': 72.0,
              'available': 0.0,
              'missing': 72.0,
            },
          );
        }
        return job.copyWith(status: JobStatus.accepted);
      },
    );

    final appState = AppState(
      jobsApi: fakeApi,
      sessionStorage: _FakeSessionStorage(),
      eventsSocket: _FakeEventsSocketService(),
      localCache: LocalCacheService(storage: _MemoryKeyValueStorage()),
      useMockData: false,
    );
    await appState.setSession(
      UserAccount(id: 'client-1', fullName: 'Ana', email: 'ana@chamba.pe', role: 'CLIENT'),
      'jwt-token',
    );
    await appState.fetchJobs();

    await tester.pumpWidget(
      MaterialApp(
        home: ReceivedBidsScreen(appState: appState, job: job),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Aceptar S/. 70'));
    await tester.tap(find.text('Aceptar S/. 70'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Confirmar y Retener S/ 72.00'));
    await tester.tap(find.text('Confirmar y Retener S/ 72.00'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('No tienes saldo suficiente'), findsOneWidget);
    expect(find.text('Yape / Plin (DEMO)'), findsOneWidget);
    expect(find.text('Tarjeta (DEMO)'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);

    await tester.tap(find.text('Yape / Plin (DEMO)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(lastPaymentMethod, 'YAPE_PLIN_DEMO');
  });

  testWidgets('L1: Error de red NO muestra diálogo de saldo insuficiente', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final job = makeJob();
    final fakeApi = _FakeAcceptApiService(
      jobsList: [job],
      onAccept: (_, _, _) async => throw const ApiException('Sin conexión a internet'),
    );

    final appState = AppState(
      jobsApi: fakeApi,
      sessionStorage: _FakeSessionStorage(),
      eventsSocket: _FakeEventsSocketService(),
      localCache: LocalCacheService(storage: _MemoryKeyValueStorage()),
      useMockData: false,
    );
    await appState.setSession(
      UserAccount(id: 'client-1', fullName: 'Ana', email: 'ana@chamba.pe', role: 'CLIENT'),
      'jwt-token',
    );
    await appState.fetchJobs();

    await tester.pumpWidget(
      MaterialApp(
        home: ReceivedBidsScreen(appState: appState, job: job),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Aceptar S/. 70'));
    await tester.tap(find.text('Aceptar S/. 70'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Confirmar y Retener S/ 72.00'));
    await tester.tap(find.text('Confirmar y Retener S/ 72.00'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('No tienes saldo suficiente'), findsNothing);
    expect(find.text('Sin conexión a internet'), findsOneWidget);
  });
}
