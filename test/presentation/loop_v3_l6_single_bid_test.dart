import 'dart:async';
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
import 'package:chamba/presentation/screens/send_bid_screen.dart';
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

class _SpySocketService extends EventsSocketService {
  int emitSendBidCalls = 0;
  _SpySocketService({required super.apiClient});
  @override
  void connect(String token) {}
  @override
  void disconnect() {}
  @override
  void emitSendBid({
    required String jobRequestId,
    required double amount,
    String? message,
    String? estimatedArrival,
    bool? includesMaterials,
    List<String>? inclusionTags,
    bool? hasVoiceNote,
    int? voiceDurationSeconds,
    String? voiceTranscriptPreview,
  }) {
    emitSendBidCalls++;
  }
}

class _FakeJobsApi extends JobsApiService {
  final List<JobRequest> seededJobs;
  int createBidCalls = 0;
  int withdrawBidCalls = 0;
  Completer<Bid>? pendingCreateCompleter;

  _FakeJobsApi(this.seededJobs) : super(apiClient: ApiClient());

  @override
  Future<List<JobRequest>> getJobs({String? role, JobStatus? status, String? token}) async =>
      seededJobs;

  @override
  Future<Bid> createBid({
    required String jobId,
    required double amount,
    String? message,
    int? etaMinutes,
    String? voiceNoteUrl,
    String? token,
  }) async {
    createBidCalls++;
    if (pendingCreateCompleter != null) {
      return pendingCreateCompleter!.future;
    }
    return Bid(
      id: 'bid-rest-1',
      jobId: jobId,
      workerId: 'w-1',
      workerName: 'Carlos',
      workerAvatar: 'C',
      workerRating: 4.3,
      workerCompletedJobs: 7,
      isWorkerVerified: true,
      amount: amount,
      etaMinutes: etaMinutes ?? 20,
      message: message ?? '',
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<Bid> withdrawBid({
    required String jobId,
    required String bidId,
    String? token,
  }) async {
    withdrawBidCalls++;
    return Bid(
      id: bidId,
      jobId: jobId,
      workerId: 'w-1',
      workerName: 'Carlos',
      workerAvatar: 'C',
      workerRating: 4.3,
      workerCompletedJobs: 7,
      isWorkerVerified: true,
      amount: 80,
      status: BidStatus.withdrawn,
      etaMinutes: 20,
      message: '',
      createdAt: DateTime.now(),
    );
  }
}

void main() {
  test('L6: submitBid sends REST only in real mode and handleIncomingBid uses real worker stats', () async {
    final apiClient = ApiClient();
    final spySocket = _SpySocketService(apiClient: apiClient);
    final job = JobRequest(
      id: 'job-l6',
      title: 'Arreglar fuga',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Fuga en caño',
      budget: 80,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
      distanceKm: 1.5,
      urgency: 'MEDIA',
      status: JobStatus.searching,
      createdAt: DateTime.now(),
      clientId: 'c1',
      clientName: 'Ana',
      confirmationCode: '1234',
    );
    final fakeJobsApi = _FakeJobsApi([job]);

    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: spySocket,
      jobsApi: fakeJobsApi,
      useMockData: false,
    );
    await appState.authState.setSession(
      const UserAccount(id: 'w-user', fullName: 'Carlos', email: 'c@test.pe', phone: '999', district: 'Chiclayo'),
      'jwt-token',
    );
    await appState.jobsState.fetchJobs(isClient: false, token: 'jwt-token', silent: true);

    await appState.submitBid(
      jobId: 'job-l6',
      amount: 75,
      etaMinutes: 20,
      message: 'Voy ahora',
    );

    expect(fakeJobsApi.createBidCalls, 1);
    expect(spySocket.emitSendBidCalls, 0);

    // Incoming bid uses real workerRating, workerCompletedJobs, isWorkerVerified
    appState.jobsState.handleIncomingBid(
      {
        'id': 'bid-live-2',
        'jobRequestId': 'job-l6',
        'workerId': 'w-2',
        'workerName': 'Luis',
        'workerRating': 3.8,
        'workerCompletedJobs': 5,
        'isWorkerVerified': false,
        'amount': 70,
      },
      onNotification: (_) {},
    );
    final liveBid = appState.jobs.first.bids.firstWhere((b) => b.id == 'bid-live-2');
    expect(liveBid.workerRating, 3.8);
    expect(liveBid.workerCompletedJobs, 5);
    expect(liveBid.isWorkerVerified, isFalse);

    // Withdraw bid marks status as withdrawn
    await appState.withdrawBid(jobId: 'job-l6', bidId: 'bid-rest-1');
    expect(fakeJobsApi.withdrawBidCalls, 1);
    final withdrawn = appState.jobs.first.bids.firstWhere((b) => b.id == 'bid-rest-1');
    expect(withdrawn.status, BidStatus.withdrawn);

    appState.dispose();
  });

  testWidgets('L6: SendBidScreen locks button while submitting and ReceivedBidsScreen hides withdrawn bids', (tester) async {
    final apiClient = ApiClient();
    final spySocket = _SpySocketService(apiClient: apiClient);
    final completer = Completer<Bid>();
    final job = JobRequest(
      id: 'job-l6-ui',
      title: 'Cambio de llave',
      categoryId: 'gasfiteria',
      categoryName: 'Gasfitería',
      description: 'Llave rota',
      budget: 80,
      district: 'Chiclayo',
      address: 'Av. Balta 100',
      distanceKm: 1.5,
      urgency: 'MEDIA',
      status: JobStatus.negotiating,
      createdAt: DateTime.now(),
      clientId: 'c1',
      clientName: 'Ana',
      confirmationCode: '1234',
      bids: [
        Bid(
          id: 'bid-retirada',
          jobId: 'job-l6-ui',
          workerId: 'w-ret',
          workerName: 'Retirado Perez',
          workerAvatar: 'R',
          workerRating: 4.5,
          workerCompletedJobs: 3,
          isWorkerVerified: true,
          amount: 65,
          status: BidStatus.withdrawn,
          etaMinutes: 15,
          message: 'No voy',
          createdAt: DateTime.now(),
        ),
      ],
    );
    final fakeJobsApi = _FakeJobsApi([job])..pendingCreateCompleter = completer;

    final appState = AppState(
      apiClient: apiClient,
      sessionStorage: _FakeSessionStorage(),
      localCache: LocalCacheService(storage: _MemStorage()),
      eventsSocket: spySocket,
      jobsApi: fakeJobsApi,
      useMockData: false,
    );
    await appState.authState.setSession(
      const UserAccount(id: 'w-user', fullName: 'Carlos', email: 'c@test.pe', phone: '999', district: 'Chiclayo'),
      'jwt-token',
    );
    await appState.jobsState.fetchJobs(isClient: false, token: 'jwt-token', silent: true);

    // 1. ReceivedBidsScreen hides withdrawn bids
    await tester.pumpWidget(
      MaterialApp(
        home: ReceivedBidsScreen(appState: appState, job: appState.jobs.first),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Retirado Perez'), findsNothing);

    // 2. SendBidScreen locks button while pending
    await tester.pumpWidget(
      MaterialApp(
        home: SendBidScreen(appState: appState, job: appState.jobs.first),
      ),
    );
    await tester.pump();
    final submitFinder = find.textContaining('Enviar Propuesta');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Complete future with error so screen stays mounted and unlocks cleanly
    completer.completeError(Exception('409 ya tienes oferta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Enviar Propuesta'), findsOneWidget);

    appState.dispose();
  });
}
