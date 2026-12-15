import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../main.dart';
import '../screens/welcome_screen.dart';
import '../../data/models/ai_diagnostic_result.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/job_request.dart';
import '../../data/models/user_account.dart';
import '../../data/models/wallet_summary.dart';
import '../../data/models/worker_profile.dart';
import '../../data/services/ai_api_service.dart';
import '../../data/services/api_client.dart';
import '../../data/services/auth_api_service.dart';
import '../../data/services/chat_api_service.dart';
import '../../data/services/disputes_api_service.dart';
import '../../data/services/events_socket_service.dart';
import '../../data/services/finance_api_service.dart';
import '../../data/services/jobs_api_service.dart';
import '../../data/services/local_cache_service.dart';
import '../../data/services/location_api_service.dart';
import '../../data/services/notifications_api_service.dart';
import '../../data/services/profile_api_service.dart';
import '../../data/services/session_storage.dart';
import '../../data/services/storage_api_service.dart';
import 'auth_state.dart';
import 'chat_state.dart';
import 'jobs_state.dart';
import 'wallet_state.dart';

export 'auth_state.dart' show UserRole;

/// Coordinador central de estado de la app que delega en sub-estados por dominio:
/// [AuthState], [JobsState], [WalletState] y [ChatState].
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final ApiClient _apiClient;
  final LocationApiService _locationApi;
  final EventsSocketService _eventsSocket;
  final LocalCacheService _localCache;
  late final ChatApiService _chatApi;
  late final ProfileApiService _profileApi;
  late final NotificationsApiService _notificationsApi;
  final Map<String, Map<String, double>> _liveWorkerLocations = {};
  bool _hasConnectedSocketOnce = false;
  bool _lastKnownSocketConnected = false;

  late final AuthState authState;
  late final JobsState jobsState;
  late final WalletState walletState;
  late final ChatState chatState;

  AppState({
    ApiClient? apiClient,
    SessionStorage? sessionStorage,
    LocalCacheService? localCache,
    AuthApiService? authApi,
    LocationApiService? locationApi,
    FinanceApiService? financeApi,
    StorageApiService? storageApi,
    AiApiService? aiApi,
    JobsApiService? jobsApi,
    ChatApiService? chatApi,
    ProfileApiService? profileApi,
    EventsSocketService? eventsSocket,
    DisputesApiService? disputesApi,
    bool? useMockData,
  })  : _apiClient = apiClient ?? ApiClient(),
        _locationApi =
            locationApi ?? LocationApiService(apiClient: apiClient ?? ApiClient()),
        _eventsSocket =
            eventsSocket ?? EventsSocketService(apiClient: apiClient ?? ApiClient()),
        _localCache = localCache ?? const LocalCacheService() {
    final effectiveStorage = sessionStorage ?? SessionStorage();
    final effectiveAuthApi = authApi ?? AuthApiService(apiClient: _apiClient);
    final effectiveFinanceApi =
        financeApi ?? FinanceApiService(apiClient: _apiClient);
    final effectiveStorageApi =
        storageApi ?? StorageApiService(apiClient: _apiClient);
    final effectiveAiApi = aiApi ?? AiApiService(apiClient: _apiClient);
    final effectiveJobsApi = jobsApi ?? JobsApiService(apiClient: _apiClient);
    final effectiveDisputesApi =
        disputesApi ?? DisputesApiService(apiClient: _apiClient);
    _chatApi = chatApi ?? ChatApiService(apiClient: _apiClient);
    _profileApi = profileApi ?? ProfileApiService(apiClient: _apiClient);
    _notificationsApi = NotificationsApiService(apiClient: _apiClient);

    // Si se inyecta explícitamente un ApiClient o JobsApiService en tests sin flag,
    // respetamos AppConfig.useMockData salvo que se indique lo contrario.
    final resolvedMockFlag = useMockData;

    authState = AuthState(
      sessionStorage: effectiveStorage,
      localCache: _localCache,
      apiClient: _apiClient,
      authApi: effectiveAuthApi,
      locationApi: _locationApi,
      eventsSocket: _eventsSocket,
      useMockData: resolvedMockFlag,
    );
    jobsState = JobsState(
      jobsApi: effectiveJobsApi,
      storageApi: effectiveStorageApi,
      aiApi: effectiveAiApi,
      disputesApi: effectiveDisputesApi,
      eventsSocket: _eventsSocket,
      localCache: _localCache,
      useMockData: resolvedMockFlag,
    );
    walletState = WalletState(financeApi: effectiveFinanceApi);
    chatState = ChatState(chatApi: _chatApi, useMockData: resolvedMockFlag);
    _apiClient.onUnauthorized ??= handleUnauthorized;
    loadUserSettings();

    authState.addListener(notifyListeners);
    jobsState.addListener(notifyListeners);
    walletState.addListener(notifyListeners);
    chatState.addListener(notifyListeners);

    _eventsSocket.onNewBidReceived.listen(
      (data) => jobsState.handleIncomingBid(
        data,
        onNotification: _localNotificationSink,
      ),
    );
    _eventsSocket.onCounterOfferReceived.listen(
      (data) => jobsState.handleIncomingCounterOffer(
        data,
        onNotification: _localNotificationSink,
      ),
    );
    _eventsSocket.onBidAccepted.listen(
      (data) => jobsState.handleIncomingBidAccepted(
        data,
        onNotification: _localNotificationSink,
      ),
    );
    _eventsSocket.onNewJobAvailable.listen(
      (data) => jobsState.handleIncomingNewJob(
        data,
        onNotification: _localNotificationSink,
      ),
    );
    _eventsSocket.onChatMessageReceived.listen((data) {
      chatState.handleIncomingChatMessage(data);
      final senderId = data['senderId']?.toString() ?? '';
      final myId = authState.currentUser?.id ?? '';
      if (senderId.isNotEmpty && senderId != myId) {
        final senderName = data['senderName']?.toString() ?? 'Nuevo mensaje';
        final text = data['text']?.toString() ?? 'Tienes un nuevo mensaje en el chat';
        chatState.addNotification(
          AppNotification(
            id: 'notif-msg-${DateTime.now().millisecondsSinceEpoch}',
            title: 'Mensaje de $senderName',
            body: text,
            timestamp: DateTime.now(),
            relatedJobId: data['jobRequestId']?.toString(),
            icon: Icons.chat_bubble_outline,
          ),
        );
      }
    });
    _eventsSocket.onChatMessageUpdated.listen(chatState.handleIncomingChatMessage);
    _eventsSocket.onWorkerLocationUpdated.listen((data) {
      final jobId = data['jobRequestId']?.toString();
      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (jobId != null && lat != null && lng != null) {
        _liveWorkerLocations[jobId] = {
          'latitude': lat,
          'longitude': lng,
          'heading': (data['heading'] as num?)?.toDouble() ?? 0.0,
        };
        notifyListeners();
      }
    });
    _eventsSocket.onJobPhaseUpdated.listen(jobsState.handleIncomingJobPhaseUpdated);
    _eventsSocket.onJobCancelled.listen(jobsState.handleIncomingJobCancelled);
    _eventsSocket.onJobAutoReleased.listen(jobsState.handleIncomingJobAutoReleased);
    _eventsSocket.onDisputeOpened.listen(jobsState.handleIncomingDisputeOpened);
    _eventsSocket.onDisputeResolved.listen(jobsState.handleIncomingDisputeResolved);
    _eventsSocket.onBidWithdrawn.listen(jobsState.handleIncomingBidWithdrawn);
    _eventsSocket.onCounterOfferAccepted
        .listen(jobsState.handleIncomingCounterOfferAccepted);
    _eventsSocket.onNotificationCreated.listen((data) {
      final notif = AppNotification.fromJson(data);
      if (notif.id.isNotEmpty) {
        chatState.addNotification(notif);
      }
    });
    _eventsSocket.onConnectionChange.listen((connected) {
      if (connected && !_lastKnownSocketConnected && _hasConnectedSocketOnce) {
        refreshJobsOnResume();
      }
      if (connected) {
        _hasConnectedSocketOnce = true;
      }
      _lastKnownSocketConnected = connected;
      notifyListeners();
    });

    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // En tests unitarios sin binding de widgets
    }
  }

  Future<void> refreshJobsOnResume() async {
    if (authState.useMockData || authState.authToken == null) return;
    await jobsState.fetchJobs(
      isClient: authState.currentRole == UserRole.client,
      token: authState.authToken,
      silent: true,
    );
    await fetchNotifications();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshJobsOnResume();
    }
  }

  @override
  void dispose() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    authState.removeListener(notifyListeners);
    jobsState.removeListener(notifyListeners);
    walletState.removeListener(notifyListeners);
    chatState.removeListener(notifyListeners);
    authState.dispose();
    jobsState.dispose();
    walletState.dispose();
    chatState.dispose();
    super.dispose();
  }

  // --- Delegación de servicios ---
  ApiClient get apiClient => _apiClient;
  LocalCacheService get localCache => _localCache;
  ChatApiService get chatApi => _chatApi;
  ProfileApiService get profileApi => _profileApi;
  LocationApiService get locationApi => _locationApi;
  Map<String, double>? liveWorkerLocationFor(String jobId) =>
      _liveWorkerLocations[jobId];
  void emitLiveWorkerLocation({
    required String jobId,
    required double latitude,
    required double longitude,
    double heading = 0.0,
  }) =>
      _eventsSocket.emitUpdateJobLocation(
        jobRequestId: jobId,
        latitude: latitude,
        longitude: longitude,
        heading: heading,
      );
  Future<void> fetchChatMessages(String jobId) =>
      chatState.fetchMessages(jobId: jobId, token: authState.authToken);
  FinanceApiService get financeApi => walletState.financeApi;
  DisputesApiService get disputesApi => jobsState.disputesApi;
  StorageApiService get storageApi => jobsState.storageApi;
  AiApiService get aiApi => jobsState.aiApi;
  JobsApiService get jobsApi => jobsState.jobsApi;
  EventsSocketService get eventsSocket => _eventsSocket;
  bool get isSocketConnected => _eventsSocket.isConnected;
  void joinJobRoom(String jobId) => _eventsSocket.joinJobRoom(jobId);
  void leaveJobRoom(String jobId) => _eventsSocket.leaveJobRoom(jobId);

  // --- Delegación AuthState ---
  String get clientName => authState.clientName;
  set clientName(String val) => authState.clientName = val;
  String get clientPhone => authState.clientPhone;
  set clientPhone(String val) => authState.clientPhone = val;
  String get clientEmail => authState.clientEmail;
  set clientEmail(String val) => authState.clientEmail = val;
  String get clientDistrict => authState.clientDistrict;
  set clientDistrict(String val) => authState.clientDistrict = val;
  String get clientAddress => authState.clientAddress;
  set clientAddress(String val) => authState.clientAddress = val;
  String get userInitials => authState.userInitials;
  UserAccount? get currentUser => authState.currentUser;
  set currentUser(UserAccount? val) => authState.currentUser = val;
  String? get authToken => authState.authToken;
  bool get isAuthenticated => authState.isAuthenticated;
  bool get isSupportUser => authState.isSupportUser;
  UserRole get currentRole => authState.currentRole;
  set currentRole(UserRole role) => authState.currentRole = role;
  bool get isClient => authState.isClient;
  bool get isWorker => authState.isWorker;
  Color get roleAccentColor => authState.roleAccentColor;
  Color get rolePrimaryColor => authState.rolePrimaryColor;
  Color get roleSurfaceColor => authState.roleSurfaceColor;
  String get roleDisplayName => authState.roleDisplayName;
  List<WorkerProfile> get workers => authState.workers;
  List<WorkerProfile> get nearbyWorkers => authState.nearbyWorkers;
  bool get isLoadingNearbyWorkers => authState.isLoadingNearbyWorkers;
  String? get nearbyWorkersError => authState.nearbyWorkersError;
  double get userLatitude => authState.userLatitude;
  double get userLongitude => authState.userLongitude;
  double get nearbyRadiusKm => authState.nearbyRadiusKm;
  String? get selectedNearbySpecialty => authState.selectedNearbySpecialty;
  bool get hasFetchedNearbyWorkers => authState.hasFetchedNearbyWorkers;
  bool get isWorkerAvailable => authState.isWorkerAvailable;

  WorkerProfile get currentWorkerProfile =>
      authState.buildCurrentWorkerProfile(jobsState.rawJobs);

  Future<void> fetchNearbyWorkers({
    double? latitude,
    double? longitude,
    double? radiusKm,
    String? specialty,
  }) =>
      authState.fetchNearbyWorkers(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        specialty: specialty,
      );

  void setUserCoordinates(double lat, double lng) =>
      authState.setUserCoordinates(lat, lng);

  Future<bool> updateWorkerGpsLocation({
    required double latitude,
    required double longitude,
  }) =>
      authState.updateWorkerGpsLocation(
        latitude: latitude,
        longitude: longitude,
      );

  Future<bool> syncWorkerLocation({
    double? latitude,
    double? longitude,
    bool tryGps = false,
  }) =>
      authState.syncWorkerLocation(
        latitude: latitude,
        longitude: longitude,
        tryGps: tryGps,
      );

  Future<void> setWorkerAvailability(bool available) =>
      authState.setWorkerAvailability(available);

  bool _pushNotificationsEnabled = true;
  bool _bidSoundEnabled = true;
  bool _privacyRadiusEnabled = true;
  bool _isHandlingUnauthorized = false;

  bool get pushNotificationsEnabled => _pushNotificationsEnabled;
  bool get bidSoundEnabled => _bidSoundEnabled;
  bool get privacyRadiusEnabled => _privacyRadiusEnabled;

  Future<void> loadUserSettings() async {
    final settings = await _localCache.loadUserSettings();
    if (settings == null) return;
    _pushNotificationsEnabled = settings['pushNotifications'] as bool? ?? true;
    _bidSoundEnabled = settings['bidSound'] as bool? ?? true;
    _privacyRadiusEnabled = settings['privacyRadius'] as bool? ?? true;
    final savedDistrict = settings['district']?.toString();
    if (savedDistrict != null && savedDistrict.trim().isNotEmpty) {
      authState.clientDistrict = savedDistrict;
    }
    notifyListeners();
  }

  Future<void> updateUserSettings({
    bool? pushNotifications,
    bool? bidSound,
    bool? privacyRadius,
    String? district,
  }) async {
    if (pushNotifications != null) {
      _pushNotificationsEnabled = pushNotifications;
    }
    if (bidSound != null) {
      _bidSoundEnabled = bidSound;
    }
    if (privacyRadius != null) {
      _privacyRadiusEnabled = privacyRadius;
    }
    if (district != null && district.trim().isNotEmpty) {
      authState.clientDistrict = district.trim();
    }
    notifyListeners();
    await _localCache.saveUserSettings({
      'pushNotifications': _pushNotificationsEnabled,
      'bidSound': _bidSoundEnabled,
      'privacyRadius': _privacyRadiusEnabled,
      'district': authState.clientDistrict,
    });
  }

  Future<void> handleUnauthorized() async {
    if (_isHandlingUnauthorized || !authState.isAuthenticated) return;
    _isHandlingUnauthorized = true;
    try {
      await logout();
      ChambaApp.navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => WelcomeScreen(appState: this)),
        (route) => false,
      );
      ChambaApp.messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content: Text('Tu sesión venció, vuelve a iniciar sesión.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      _isHandlingUnauthorized = false;
    }
  }

  void Function(AppNotification) get _localNotificationSink =>
      authState.useMockData ? chatState.addNotification : (_) {};

  Future<void> fetchNotifications() async {
    final token = authState.authToken;
    if (authState.useMockData || token == null) return;
    try {
      final items = await _notificationsApi.getMyNotifications(token);
      chatState.setNotifications(items);
    } catch (_) {}
  }

  Future<void> setSession(UserAccount user, String token) async {
    await authState.setSession(user, token);
    await fetchNotifications();
  }

  Future<void> updateUser(UserAccount user) => authState.updateUser(user);

  Future<void> logout() async {
    chatState.clearNotifications();
    await authState.logout();
  }

  Future<void> deleteAccount() async {
    chatState.clearNotifications();
    await authState.deleteAccount();
  }
  Future<void> updateProfileData({
    required String fullName,
    required String phone,
    required String district,
    required String address,
  }) =>
      authState.updateProfileData(
        fullName: fullName,
        phone: phone,
        district: district,
        address: address,
      );
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      authState.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );

  Future<bool> restoreSession() async {
    final ok = await authState.restoreSession();
    if (ok) {
      await fetchNotifications();
    }
    return ok;
  }
  Future<void> refreshUserProfile() => authState.refreshUserProfile();
  void switchRole(UserRole role) => authState.switchRole(role);
  void toggleUserRole() => authState.toggleUserRole();
  void updateWorkerProfile(WorkerProfile profile) =>
      authState.updateWorkerProfile(profile);

  // --- Delegación WalletState ---
  WalletSummary? get walletSummary => walletState.walletSummary;
  set walletSummary(WalletSummary? value) => walletState.walletSummary = value;
  bool get isLoadingWallet => walletState.isLoadingWallet;
  String? get walletError => walletState.walletError;

  Future<void> fetchWallet() =>
      walletState.fetchWallet(token: authState.authToken);

  Future<double> topupWallet(double amount) =>
      walletState.topupWallet(token: authState.authToken, amount: amount);

  Future<double> withdrawWallet({
    required double amount,
    required String destination,
    required String idempotencyKey,
  }) =>
      walletState.withdrawWallet(
        token: authState.authToken,
        amount: amount,
        destination: destination,
        idempotencyKey: idempotencyKey,
      );

  // --- Delegación JobsState ---
  List<JobRequest> get jobs => jobsState.jobs;
  bool get isLoadingJobs => jobsState.isLoadingJobs;
  String? get jobsError => jobsState.jobsError;
  JobRequest? get activeJob => jobsState.activeJob;
  set activeJob(JobRequest? job) => jobsState.activeJob = job;

  List<JobRequest> get clientJobs =>
      jobsState.clientJobsFor(authState.currentUser?.id ?? 'client-1');

  int get clientJobsCount => clientJobs.length;
  int get clientCompletedJobsCount =>
      clientJobs.where((j) => j.status == JobStatus.completed).length;

  double get clientAverageRating {
    final ratedJobs =
        clientJobs.where((j) => j.rating != null && j.rating! > 0).toList();
    if (ratedJobs.isEmpty) return 0.0;
    final total = ratedJobs.map((j) => j.rating!).reduce((a, b) => a + b);
    return double.parse((total / ratedJobs.length).toStringAsFixed(1));
  }

  bool get hasJobPendingConfirmation =>
      clientJobs.any((j) => j.status == JobStatus.forConfirmation);

  JobRequest? get jobPendingConfirmation {
    final matches =
        clientJobs.where((j) => j.status == JobStatus.forConfirmation);
    return matches.isNotEmpty ? matches.first : null;
  }

  List<JobRequest> get availableWorkerJobs => jobsState.availableWorkerJobs;

  List<JobRequest> get workerActiveJobs =>
      jobsState.workerActiveJobsFor(currentWorkerProfile.id);

  void addJob(JobRequest job) => jobsState.addJob(job);
  void setActiveJob(String jobId) => jobsState.setActiveJob(jobId);

  Future<void> fetchJobs({bool silent = false}) => jobsState.fetchJobs(
        isClient: authState.isClient,
        token: authState.authToken,
        silent: silent,
      );

  Future<JobRequest?> fetchJobById(String jobId) => jobsState.fetchJobById(
        jobId,
        token: authState.authToken,
      );

  Future<String> uploadVoiceNote({
    required Uint8List audioBytes,
    required String filename,
  }) =>
      jobsState.uploadVoiceNote(
        audioBytes: audioBytes,
        filename: filename,
        token: authState.authToken,
      );

  Future<AiDiagnosticResult> runAiDiagnosticFlow({
    required Uint8List imageBytes,
    required String filename,
    String? prompt,
  }) =>
      jobsState.runAiDiagnosticFlow(
        imageBytes: imageBytes,
        filename: filename,
        token: authState.authToken,
        prompt: prompt,
      );

  Future<DisputeDetailData?> openDispute({
    required String jobId,
    required String reason,
    required String statement,
  }) =>
      jobsState.openDispute(
        jobId: jobId,
        reason: reason,
        statement: statement,
        token: authState.authToken,
      );

  Future<DisputeDetailData?> getDisputeForJob(String jobId) =>
      jobsState.getDisputeForJob(jobId: jobId, token: authState.authToken);

  Future<void> appealDispute({
    required String disputeId,
    required String appealReason,
    required String newEvidence,
  }) =>
      jobsState.appealDispute(
        disputeId: disputeId,
        appealReason: appealReason,
        newEvidence: newEvidence,
        token: authState.authToken,
      );

  Future<DisputeDetailData?> resolveDispute({
    required String disputeId,
    required String verdict,
    int? workerSplitPercent,
    String? notes,
  }) =>
      jobsState.resolveDispute(
        disputeId: disputeId,
        verdict: verdict,
        isClient: authState.isClient,
        token: authState.authToken,
        workerSplitPercent: workerSplitPercent,
        notes: notes,
      );

  JobRequest createJobRequest({
    required String title,
    required String categoryId,
    required String categoryName,
    required String description,
    required double budget,
    required String district,
    required String address,
    required String urgency,
    double latitude = -6.7760,
    double longitude = -79.8436,
    String reference = '',
    bool isSos = false,
    double urgencyMultiplier = 1.0,
  }) =>
      jobsState.createJobRequest(
        title: title,
        categoryId: categoryId,
        categoryName: categoryName,
        description: description,
        budget: budget,
        district: district,
        address: address,
        urgency: urgency,
        clientId: authState.currentUser?.id ?? 'client-1',
        clientName: authState.clientName,
        token: authState.authToken,
        onNotification: _localNotificationSink,
        latitude: latitude,
        longitude: longitude,
        reference: reference,
        isSos: isSos,
        urgencyMultiplier: urgencyMultiplier,
      );

  Future<JobRequest> publishJob({
    required String title,
    required String categoryId,
    required String categoryName,
    required String description,
    required double budget,
    required String district,
    required String address,
    required String urgency,
    double latitude = -6.7760,
    double longitude = -79.8436,
    String reference = '',
    bool isSos = false,
    double urgencyMultiplier = 1.0,
  }) =>
      jobsState.publishJob(
        title: title,
        categoryId: categoryId,
        categoryName: categoryName,
        description: description,
        budget: budget,
        district: district,
        address: address,
        urgency: urgency,
        clientId: authState.currentUser?.id ?? 'client-1',
        clientName: authState.clientName,
        token: authState.authToken,
        onNotification: _localNotificationSink,
        latitude: latitude,
        longitude: longitude,
        reference: reference,
        isSos: isSos,
        urgencyMultiplier: urgencyMultiplier,
      );

  bool verifySecurityPin(String jobId, String enteredPin) =>
      jobsState.verifySecurityPin(
        jobId,
        enteredPin,
        onNotification: _localNotificationSink,
      );

  Future<bool> advanceJobPhase({
    required String jobId,
    required JobStatus nextPhase,
    String? pin,
    String? photoBefore,
    String? photoAfter,
  }) =>
      jobsState.advanceJobPhase(
        jobId: jobId,
        nextPhase: nextPhase,
        token: authState.authToken,
        pin: pin,
        photoBefore: photoBefore,
        photoAfter: photoAfter,
      );

  void depositEscrow({
    required String jobId,
    required String paymentMethod,
  }) =>
      jobsState.depositEscrow(
        jobId: jobId,
        paymentMethod: paymentMethod,
        onNotification: _localNotificationSink,
      );

  void uploadBeforeEvidence({
    required String jobId,
    required String tag,
  }) =>
      jobsState.uploadBeforeEvidence(
        jobId: jobId,
        tag: tag,
        onNotification: _localNotificationSink,
      );

  void uploadAfterEvidence({
    required String jobId,
    required String tag,
  }) =>
      jobsState.uploadAfterEvidence(
        jobId: jobId,
        tag: tag,
        onNotification: _localNotificationSink,
      );

  void releaseEscrow(String jobId) => jobsState.releaseEscrow(
        jobId,
        onNotification: _localNotificationSink,
      );

  Future<bool> cancelJob(
    String jobId, {
    String? reason,
    bool isWorkerDelay = false,
  }) =>
      jobsState.cancelJob(
        jobId,
        token: authState.authToken,
        onNotification: _localNotificationSink,
        reason: reason,
        isWorkerDelay: isWorkerDelay,
      );

  Future<void> submitBid({
    required String jobId,
    required double amount,
    required int etaMinutes,
    required String message,
    bool hasVoiceNote = false,
    int voiceDurationSeconds = 0,
    String? voiceTranscriptPreview,
    bool includesMaterials = false,
    String estimatedArrival = '25 min',
    List<String> inclusionTags = const [],
    String? voiceNoteUrl,
  }) async {
    await jobsState.submitBid(
      jobId: jobId,
      amount: amount,
      etaMinutes: etaMinutes,
      message: message,
      workerProfile: currentWorkerProfile,
      token: authState.authToken,
      onNotification: chatState.addNotification,
      hasVoiceNote: hasVoiceNote,
      voiceDurationSeconds: voiceDurationSeconds,
      voiceTranscriptPreview: voiceTranscriptPreview,
      includesMaterials: includesMaterials,
      estimatedArrival: estimatedArrival,
      inclusionTags: inclusionTags,
      voiceNoteUrl: voiceNoteUrl,
    );
    // Sin workerProfile local, "Mis Trabajos" no reconoce las ofertas propias.
    if (authState.currentUser?.workerProfile == null) {
      await refreshUserProfile();
    }
  }

  Future<void> withdrawBid({
    required String jobId,
    required String bidId,
  }) =>
      jobsState.withdrawBid(
        jobId: jobId,
        bidId: bidId,
        token: authState.authToken,
      );

  Future<void> acceptCounterBid({
    required String jobId,
    required String bidId,
    required double counterAmount,
  }) =>
      jobsState.acceptCounterBid(
        jobId: jobId,
        bidId: bidId,
        counterAmount: counterAmount,
        token: authState.authToken,
      );

  Future<void> counterBid({
    required String jobId,
    required String bidId,
    required double counterAmount,
  }) =>
      jobsState.counterBid(
        jobId: jobId,
        bidId: bidId,
        counterAmount: counterAmount,
        token: authState.authToken,
        senderId: authState.currentUser?.id ?? 'client-1',
        senderName: authState.clientName,
        onChatMessage: chatState.addMessage,
        onNotification: _localNotificationSink,
      );

  void rejectBid({
    required String jobId,
    required String bidId,
  }) =>
      jobsState.rejectBid(jobId: jobId, bidId: bidId);

  Future<JobRequest?> acceptBid({
    required String jobId,
    required String bidId,
  }) async {
    final accepted = await jobsState.acceptBid(
      jobId: jobId,
      bidId: bidId,
      senderId: authState.currentUser?.id ?? 'client-1',
      senderName: authState.clientName,
      token: authState.authToken,
      onChatMessage: chatState.addMessage,
      onNotification: chatState.addNotification,
    );
    if (accepted != null && !authState.useMockData && authState.authToken != null) {
      await walletState.fetchWallet(token: authState.authToken);
    }
    return accepted;
  }

  Future<bool> verifyJobPin({
    required String jobId,
    required String pin,
  }) =>
      jobsState.verifyJobPin(
        jobId: jobId,
        pin: pin,
        token: authState.authToken,
      );

  void confirmArrival(String jobId) => jobsState.confirmArrival(
        jobId,
        onNotification: _localNotificationSink,
      );

  void completeJob(String jobId) => jobsState.completeJob(
        jobId,
        onNotification: _localNotificationSink,
      );

  void registerPayment({
    required String jobId,
    required String paymentMethod,
  }) =>
      jobsState.registerPayment(
        jobId: jobId,
        paymentMethod: paymentMethod,
        onNotification: _localNotificationSink,
      );

  void rateJob({
    required String jobId,
    required int rating,
    String? reviewComment,
  }) =>
      jobsState.rateJob(
        jobId: jobId,
        rating: rating,
        reviewComment: reviewComment,
      );

  Future<void> submitRating({
    required String jobId,
    required int stars,
    String? comment,
    double tipAmount = 0.0,
  }) async {
    await jobsState.submitRating(
      jobId: jobId,
      stars: stars,
      token: authState.authToken,
      onNotification: chatState.addNotification,
      comment: comment,
      tipAmount: tipAmount,
    );
    if (tipAmount > 0 && !authState.useMockData && authState.authToken != null) {
      await walletState.fetchWallet(token: authState.authToken);
    }
  }

  void updateJobStatus(String jobId, JobStatus newStatus) =>
      jobsState.updateJobStatus(jobId, newStatus);

  // --- Delegación ChatState ---
  List<AppNotification> get notifications => chatState.notifications;
  int get unreadNotificationsCount => chatState.unreadNotificationsCount;
  List<ChatMessage> messagesForJob(String jobId) =>
      chatState.messagesForJob(jobId);
  List<JobRequest> get conversationJobs =>
      chatState.conversationJobs(jobsState.rawJobs);

  void sendChatMessage({
    required String jobId,
    required String text,
    double? proposalAmount,
  }) {
    final isFromWorker = authState.isWorker;
    chatState.sendChatMessage(
      jobId: jobId,
      text: text,
      isFromWorker: isFromWorker,
      senderId: isFromWorker
          ? currentWorkerProfile.id
          : (authState.currentUser?.id ?? 'client-1'),
      senderName:
          isFromWorker ? currentWorkerProfile.name : authState.clientName,
      proposalAmount: proposalAmount,
      token: authState.authToken,
    );
  }

  void sendInChatCounterOffer({
    required String jobId,
    required double amount,
  }) {
    final isFromWorker = authState.isWorker;
    chatState.sendInChatCounterOffer(
      jobId: jobId,
      amount: amount,
      isFromWorker: isFromWorker,
      senderId: isFromWorker
          ? currentWorkerProfile.id
          : (authState.currentUser?.id ?? 'client-1'),
      senderName:
          isFromWorker ? currentWorkerProfile.name : authState.clientName,
      token: authState.authToken,
    );
  }

  void acceptInChatCounterOffer({
    required String messageId,
    required String jobId,
  }) =>
      chatState.acceptInChatCounterOffer(
        messageId: messageId,
        jobId: jobId,
        jobs: jobsState.rawJobs,
        token: authState.authToken,
      );

  void rejectInChatCounterOffer({
    required String messageId,
    required String jobId,
  }) {
    final isFromWorker = authState.isWorker;
    chatState.rejectInChatCounterOffer(
      messageId: messageId,
      jobId: jobId,
      isFromWorker: isFromWorker,
      senderId: isFromWorker
          ? currentWorkerProfile.id
          : (authState.currentUser?.id ?? 'client-1'),
      senderName:
          isFromWorker ? currentWorkerProfile.name : authState.clientName,
      token: authState.authToken,
    );
  }

  Future<void> markAllNotificationsAsRead() async {
    chatState.markAllNotificationsAsRead();
    final token = authState.authToken;
    if (!authState.useMockData && token != null) {
      try {
        await _notificationsApi.markAllAsRead(token);
      } catch (_) {}
    }
  }

  Future<void> markNotificationAsRead(String id) async {
    chatState.markNotificationAsRead(id);
    final token = authState.authToken;
    if (!authState.useMockData && token != null && !id.startsWith('notif-')) {
      try {
        await _notificationsApi.markAsRead(token, id);
      } catch (_) {}
    }
  }
}
