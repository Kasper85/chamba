import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chamba/core/config/app_config.dart';
import 'package:chamba/data/models/bid.dart';
import 'package:chamba/data/models/job_request.dart';
import 'package:chamba/data/models/user_account.dart';
import 'package:chamba/data/models/worker_profile.dart';
import 'package:chamba/data/services/api_client.dart';
import 'package:chamba/data/services/events_socket_service.dart';
import 'package:chamba/data/services/jobs_api_service.dart';
import 'package:chamba/data/services/local_cache_service.dart';
import 'package:chamba/data/services/location_api_service.dart';
import 'package:chamba/data/services/session_storage.dart';
import 'package:chamba/presentation/screens/settings_screen.dart';
import 'package:chamba/presentation/screens/worker_my_jobs_screen.dart';
import 'package:chamba/presentation/screens/worker_wallet_screen.dart';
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

class _FakeEventsSocket extends EventsSocketService {
  final bidAcceptedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final disputeResolvedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final newJobCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final counterOfferCtrl = StreamController<Map<String, dynamic>>.broadcast();

  _FakeEventsSocket({required super.apiClient});

  @override
  Stream<Map<String, dynamic>> get onBidAccepted => bidAcceptedCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onDisputeResolved => disputeResolvedCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onNewJobAvailable => newJobCtrl.stream;
  @override
  Stream<Map<String, dynamic>> get onCounterOfferReceived => counterOfferCtrl.stream;

  @override
  void connect(String token) {}
  @override
  void disconnect() {}

  @override
  void dispose() {
    bidAcceptedCtrl.close();
    disputeResolvedCtrl.close();
    newJobCtrl.close();
    counterOfferCtrl.close();
    super.dispose();
  }
}

class _FakeJobsApi extends JobsApiService {
  List<JobRequest> nextJobs = [];
  _FakeJobsApi({required super.apiClient});

  @override
  Future<List<JobRequest>> getJobs({
    String? role,
    JobStatus? status,
    String? token,
  }) async {
    return nextJobs;
  }
}

class _FailingJobsApi extends JobsApiService {
  _FailingJobsApi({required super.apiClient});

  @override
  Future<Map<String, dynamic>> cancelJob({
    required String jobId,
    required String reason,
    bool isWorkerDelay = false,
    String? token,
  }) async {
    throw const ApiException('Fallo de red cancelando', 500);
  }

  @override
  Future<Map<String, dynamic>> createRating({
    required String jobId,
    required int stars,
    String? comment,
    double? tipAmount,
    String? token,
  }) async {
    throw const ApiException('Fallo de red calificando', 500);
  }
}

class _SpyLocationApi extends LocationApiService {
  String? capturedToken;
  _SpyLocationApi({required super.apiClient});

  @override
  Future<List<WorkerProfile>> getNearbyWorkers({
    required double lat,
    required double lng,
    double radiusKm = 15.0,
    String? specialty,
    String? token,
  }) async {
    capturedToken = token;
    return const [];
  }
}

void main() {
  test('JobRequest.fromJson parsea Decimal como String y extrae workerName anidado', () {
    final job = JobRequest.fromJson({
      'id': 'job-decimal-1',
      'title': 'Gasfitería cocina',
      'category': 'Gasfitería',
      'description': 'Fuga en caño',
      'budget': '60.00',
      'agreedPrice': '75.50',
      'latitude': '-6.776',
      'longitude': '-79.843',
      'status': 'ACEPTADA',
      'clientId': 'client-1',
      'workerId': 'wp-1',
      'worker': {
        'id': 'wp-1',
        'user': {'id': 'u-w1', 'fullName': 'Carlos Ramírez'},
      },
    });

    expect(job.budget, 75.50);
    expect(job.latitude, -6.776);
    expect(job.longitude, -79.843);
    expect(job.status, JobStatus.accepted);
    expect(job.workerName, 'Carlos Ramírez');
  });

  test('ApiClient.useMocks coincide con AppConfig.useMockData', () {
    expect(ApiClient.useMocks, equals(AppConfig.useMockData));
  });

  test('JobsState.fetchJobs reemplaza trabajos obsoletos en modo real y eventos Socket mantienen estado real', () async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final fakeSocket = _FakeEventsSocket(apiClient: apiClient);
    final fakeJobsApi = _FakeJobsApi(apiClient: apiClient);

    final job1 = JobRequest(
      id: 'job-1',
      title: 'Fuga',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Desc',
      budget: 70.0,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
      distanceKm: 1.0,
      urgency: 'MEDIA',
      status: JobStatus.negotiating,
      createdAt: DateTime.now(),
      clientId: 'c1',
      clientName: 'Ana',
      confirmationCode: '1234',
      bids: [
        Bid(
          id: 'bid-1',
          jobId: 'job-1',
          workerId: 'wp-1',
          workerName: 'Carlos',
          workerAvatar: 'C',
          workerRating: 4.9,
          workerCompletedJobs: 10,
          isWorkerVerified: true,
          amount: 70.0,
          etaMinutes: 20,
          message: 'Voy',
          createdAt: DateTime.now(),
        ),
        Bid(
          id: 'bid-2',
          jobId: 'job-1',
          workerId: 'wp-2',
          workerName: 'Pedro',
          workerAvatar: 'P',
          workerRating: 4.7,
          workerCompletedJobs: 5,
          isWorkerVerified: true,
          amount: 80.0,
          etaMinutes: 30,
          message: 'Puedo ir',
          createdAt: DateTime.now(),
        ),
      ],
    );
    fakeJobsApi.nextJobs = [job1];

    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: fakeSocket,
      jobsApi: fakeJobsApi,
      useMockData: false,
    );
    await appState.setSession(
      const UserAccount(id: 'c1', fullName: 'Ana', email: 'ana@chamba.pe'),
      'jwt-token',
    );
    await appState.fetchJobs();
    expect(appState.jobs.length, 1);

    // counterOfferReceived solo actualiza la oferta indicada por bidId
    fakeSocket.counterOfferCtrl.add({
      'jobRequestId': 'job-1',
      'bidId': 'bid-2',
      'counterAmount': 72.0,
      'senderName': 'Ana',
    });
    await Future<void>.delayed(Duration.zero);
    final bidsAfterCounter = appState.jobs.first.bids;
    expect(bidsAfterCounter.firstWhere((b) => b.id == 'bid-1').status, BidStatus.pending);
    expect(bidsAfterCounter.firstWhere((b) => b.id == 'bid-2').counterAmount, 72.0);
    expect(bidsAfterCounter.firstWhere((b) => b.id == 'bid-2').status, BidStatus.countered);

    // bidAccepted pasa a JobStatus.accepted (no onTheWay)
    fakeSocket.bidAcceptedCtrl.add({
      'jobRequestId': 'job-1',
      'bidId': 'bid-1',
      'agreedAmount': 70.0,
    });
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.first.status, JobStatus.accepted);

    // disputeResolved con REFUND_CLIENT pasa a JobStatus.cancelled
    fakeSocket.disputeResolvedCtrl.add({
      'jobRequestId': 'job-1',
      'verdict': 'REFUND_CLIENT',
    });
    await Future<void>.delayed(Duration.zero);
    expect(appState.jobs.first.status, JobStatus.cancelled);

    // newJobAvailable no inventa PIN 4829
    fakeSocket.newJobCtrl.add({
      'id': 'job-new-1',
      'title': 'Electricista urgente',
      'category': 'Electricidad',
      'budget': 90,
      'district': 'Chiclayo',
    });
    await Future<void>.delayed(Duration.zero);
    final incomingNew = appState.jobs.firstWhere((j) => j.id == 'job-new-1');
    expect(incomingNew.confirmationCode, isEmpty);

    // fetchJobs con lista vacía limpia trabajos antiguos en modo real
    fakeJobsApi.nextJobs = [];
    await appState.fetchJobs();
    expect(appState.jobs, isEmpty);

    appState.dispose();
  });

  testWidgets('SettingsScreen no falla cuando clientDistrict es de Lima u otro distrito', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeEventsSocket(apiClient: apiClient),
      useMockData: false,
    );
    await appState.authState.setSession(
      const UserAccount(
        id: 'u-lima',
        fullName: 'Ana Lima',
        email: 'ana@test.pe',
        phone: '999888777',
        district: 'Lima - Miraflores',
      ),
      'jwt-123',
    );
    appState.clientDistrict = 'Lima - Miraflores';

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(appState: appState),
      ),
    );
    await tester.pump();

    expect(find.text('Lima - Miraflores'), findsOneWidget);
    appState.dispose();
  });

  testWidgets('WorkerMyJobsScreen muestra trabajos en estado ACEPTADA en la pestaña Activas', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final fakeJobsApi = _FakeJobsApi(apiClient: apiClient);
    fakeJobsApi.nextJobs = [
      JobRequest(
        id: 'job-acc-1',
        title: 'Cambio de llave térmica',
        categoryId: 'electricidad',
        categoryName: 'Electricidad',
        description: 'Tablero principal',
        budget: 90.0,
        district: 'Chiclayo',
        address: 'Av. Grau 100',
        distanceKm: 1.2,
        urgency: 'MEDIA',
        status: JobStatus.accepted,
        createdAt: DateTime.now(),
        clientId: 'client-1',
        clientName: 'José',
        confirmationCode: '',
        workerId: 'wp-1',
      ),
    ];

    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeEventsSocket(apiClient: apiClient),
      jobsApi: fakeJobsApi,
      useMockData: false,
    );
    await appState.setSession(
      const UserAccount(
        id: 'u-worker-1',
        fullName: 'Ana García',
        email: 'ana@chamba.pe',
        workerProfile: WorkerProfileData(id: 'wp-1', specialty: 'Electricidad'),
      ),
      'jwt-token',
    );
    appState.switchRole(UserRole.worker);
    await appState.fetchJobs();

    await tester.pumpWidget(
      MaterialApp(
        home: WorkerMyJobsScreen(appState: appState),
      ),
    );
    await tester.pump();

    expect(find.text('Activas (1)'), findsOneWidget);
    expect(find.text('Cambio de llave térmica'), findsOneWidget);
    appState.dispose();
  });

  test('Bid.fromJson no marca isWorkerVerified true sin dato real del backend', () {
    final unverified = Bid.fromJson({
      'id': 'b-1',
      'jobRequestId': 'j-1',
      'workerId': 'wp-1',
      'amount': '50',
      'worker': {'rating': 4.8, 'completedJobs': 2, 'user': {'fullName': 'Luis', 'status': 'PENDING'}},
    });
    final verified = Bid.fromJson({
      'id': 'b-2',
      'jobRequestId': 'j-1',
      'workerId': 'wp-2',
      'amount': '55',
      'worker': {'rating': 4.9, 'completedJobs': 5, 'user': {'fullName': 'Mario', 'status': 'ACTIVE'}},
    });

    expect(unverified.isWorkerVerified, isFalse);
    expect(verified.isWorkerVerified, isTrue);
  });

  test('AuthState.fetchNearbyWorkers reenvía authToken a LocationApiService', () async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final spyLocation = _SpyLocationApi(apiClient: apiClient);
    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeEventsSocket(apiClient: apiClient),
      locationApi: spyLocation,
      useMockData: false,
    );
    await appState.setSession(
      const UserAccount(id: 'c1', fullName: 'Ana', email: 'ana@chamba.pe'),
      'jwt-nearby-secret',
    );
    await appState.fetchNearbyWorkers();

    expect(spyLocation.capturedToken, 'jwt-nearby-secret');
    appState.dispose();
  });

  test('JobsState.cancelJob y submitRating propagan error sin éxito falso cuando useMockData es false', () async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final fakeJobsApi = _FailingJobsApi(apiClient: apiClient);
    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeEventsSocket(apiClient: apiClient),
      jobsApi: fakeJobsApi,
      useMockData: false,
    );
    await appState.setSession(
      const UserAccount(id: 'c1', fullName: 'Ana', email: 'ana@chamba.pe'),
      'jwt-token',
    );
    appState.addJob(
      JobRequest(
        id: 'job-err-1',
        title: 'Prueba',
        categoryId: 'gasfiteria',
        categoryName: 'Gasfitería',
        description: 'Desc',
        budget: 60,
        district: 'Chiclayo',
        address: 'Av. Balta',
        distanceKm: 1.0,
        urgency: 'MEDIA',
        status: JobStatus.searching,
        createdAt: DateTime.now(),
        clientId: 'c1',
        clientName: 'Ana',
        confirmationCode: '1234',
      ),
    );

    await expectLater(
      () => appState.cancelJob('job-err-1'),
      throwsA(isA<ApiException>()),
    );
    expect(appState.jobs.first.status, JobStatus.searching);

    await expectLater(
      () => appState.submitRating(jobId: 'job-err-1', stars: 5, tipAmount: 5),
      throwsA(isA<ApiException>()),
    );
    expect(appState.jobs.first.rating, isNull);
    appState.dispose();
  });

  testWidgets('WorkerWalletScreen no muestra saldos DEMO si useMockData es false y walletSummary es null', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:3000/api/v1');
    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: _FakeEventsSocket(apiClient: apiClient),
      useMockData: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: WorkerWalletScreen(appState: appState),
      ),
    );
    await tester.pump();

    expect(find.text('S/. 480.00'), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
    appState.dispose();
  });
}
