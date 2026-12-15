import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../data/mock/mock_data.dart';
import '../../data/models/ai_diagnostic_result.dart';
import '../../data/models/app_notification.dart';
import '../../data/models/bid.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/job_request.dart';
import '../../data/models/job_state_machine.dart';
import '../../data/models/worker_profile.dart';
import '../../data/services/ai_api_service.dart';
import '../../data/services/api_client.dart';
import '../../data/services/disputes_api_service.dart';
import '../../data/services/events_socket_service.dart';
import '../../data/services/jobs_api_service.dart';
import '../../data/services/local_cache_service.dart';
import '../../data/services/storage_api_service.dart';

/// Estado de solicitudes (chambas), ofertas, negociación en vivo, fases y disputas.
class JobsState extends ChangeNotifier {
  final JobsApiService _jobsApi;
  final StorageApiService _storageApi;
  final AiApiService _aiApi;
  final DisputesApiService _disputesApi;
  final EventsSocketService _eventsSocket;
  final LocalCacheService _localCache;
  final bool _useMockData;

  late final List<JobRequest> _jobs;
  String? _activeJobId;
  bool _isLoadingJobs = false;
  String? _jobsError;

  JobsState({
    required this._jobsApi,
    required this._storageApi,
    required this._aiApi,
    required this._disputesApi,
    required this._eventsSocket,
    required this._localCache,
    bool? useMockData,
  }) : _useMockData = useMockData ?? AppConfig.useMockData {
    _jobs = _useMockData ? List.from(MockData.initialJobs) : [];
    _activeJobId = _jobs.isNotEmpty ? _jobs.first.id : null;
  }

  List<JobRequest> get rawJobs => _jobs;
  List<JobRequest> get jobs => List.unmodifiable(_jobs);
  bool get isLoadingJobs => _isLoadingJobs;
  String? get jobsError => _jobsError;
  JobsApiService get jobsApi => _jobsApi;
  StorageApiService get storageApi => _storageApi;
  AiApiService get aiApi => _aiApi;
  DisputesApiService get disputesApi => _disputesApi;

  JobRequest? get activeJob {
    if (_activeJobId == null || _jobs.isEmpty) return null;
    return _jobs.firstWhere(
      (j) => j.id == _activeJobId,
      orElse: () => _jobs.first,
    );
  }

  set activeJob(JobRequest? job) {
    if (job != null) {
      final idx = _jobs.indexWhere((j) => j.id == job.id);
      if (idx >= 0) {
        _jobs[idx] = job;
      } else {
        _jobs.insert(0, job);
      }
      _activeJobId = job.id;
    } else {
      _activeJobId = null;
    }
    notifyListeners();
  }

  void setActiveJob(String jobId) {
    _activeJobId = jobId;
    notifyListeners();
  }

  void addJob(JobRequest job) {
    final idx = _jobs.indexWhere((j) => j.id == job.id);
    if (idx >= 0) {
      _jobs[idx] = job;
    } else {
      _jobs.insert(0, job);
    }
    notifyListeners();
  }

  List<JobRequest> clientJobsFor(String clientId) => _jobs
      .where((j) => j.clientId == clientId || j.clientId == 'client-1')
      .toList();

  List<JobRequest> get availableWorkerJobs => _jobs
      .where((j) =>
          j.status == JobStatus.searching || j.status == JobStatus.negotiating)
      .toList();

  List<JobRequest> workerActiveJobsFor(String workerId) => _jobs
      .where((j) =>
          j.workerId == workerId || j.bids.any((b) => b.workerId == workerId))
      .toList();

  Future<void> fetchJobs({
    required bool isClient,
    required String? token,
    bool silent = false,
  }) async {
    if (!silent) {
      _isLoadingJobs = true;
      _jobsError = null;
      notifyListeners();
    }

    try {
      final role = isClient ? 'client' : 'worker';
      final remoteJobs = await _jobsApi.getJobs(role: role, token: token);
      if (!_useMockData) {
        _jobs
          ..clear()
          ..addAll(remoteJobs);
        if (_activeJobId != null && !_jobs.any((j) => j.id == _activeJobId)) {
          _activeJobId = _jobs.isNotEmpty ? _jobs.first.id : null;
        }
      } else if (remoteJobs.isNotEmpty) {
        for (final rj in remoteJobs) {
          final idx = _jobs.indexWhere((j) => j.id == rj.id);
          if (idx >= 0) {
            _jobs[idx] = rj;
          } else {
            _jobs.insert(0, rj);
          }
        }
      }
      _jobsError = null;
    } catch (e) {
      _jobsError = e.toString();
    } finally {
      if (!silent) {
        _isLoadingJobs = false;
      }
      notifyListeners();
    }
  }

  Future<JobRequest?> fetchJobById(
    String jobId, {
    required String? token,
  }) async {
    try {
      final remoteJob = await _jobsApi.getJobById(jobId, token: token);
      final idx = _jobs.indexWhere((j) => j.id == remoteJob.id);
      if (idx >= 0) {
        _jobs[idx] = remoteJob;
      } else {
        _jobs.insert(0, remoteJob);
      }
      notifyListeners();
      return remoteJob;
    } catch (_) {
      return null;
    }
  }

  Future<String> uploadVoiceNote({
    required Uint8List audioBytes,
    required String filename,
    required String? token,
  }) async {
    final mimeType = StorageApiService.inferMimeType(filename);
    final presigned = await _storageApi.getPresignedUploadUrl(
      filename: filename,
      contentType: mimeType,
      folder: 'voice-notes',
      token: token,
    );
    final ok = await _storageApi.uploadFileToPresignedUrl(
      uploadUrl: presigned.uploadUrl,
      bytes: audioBytes,
      contentType: presigned.contentType.isNotEmpty ? presigned.contentType : mimeType,
    );
    if (!ok) {
      throw const ApiException('No se pudo subir la nota de voz al servidor.');
    }
    return presigned.publicUrl;
  }

  Future<AiDiagnosticResult> runAiDiagnosticFlow({
    required Uint8List imageBytes,
    required String filename,
    required String? token,
    String? prompt,
  }) async {
    final mimeType = StorageApiService.inferMimeType(filename);
    PresignedUploadData presigned;
    try {
      presigned = await _storageApi.getPresignedUploadUrl(
        filename: filename,
        contentType: mimeType,
        folder: 'diagnostics',
        token: token,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('No se pudo obtener autorización del servidor para subir la foto.');
    }

    final uploadSuccess = await _storageApi.uploadFileToPresignedUrl(
      uploadUrl: presigned.uploadUrl,
      bytes: imageBytes,
      contentType: presigned.contentType.isNotEmpty ? presigned.contentType : mimeType,
    );

    if (!uploadSuccess) {
      throw const ApiException(
        'No se pudo subir la foto al almacenamiento en la nube. Puedes seguir llenando tu solicitud.',
      );
    }

    return _aiApi.diagnose(
      imageUrl: presigned.publicUrl,
      prompt: prompt,
      token: token,
    );
  }

  Future<DisputeDetailData?> openDispute({
    required String jobId,
    required String reason,
    required String statement,
    required String? token,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    DisputeDetailData? result;
    if (!_useMockData && token != null) {
      result = await _disputesApi.openDispute(
        jobId: jobId,
        reason: reason,
        statement: statement,
        token: token,
      );
    }
    if (jobIndex != -1) {
      _jobs[jobIndex] = _jobs[jobIndex].copyWith(status: JobStatus.inDispute);
      notifyListeners();
    }
    return result;
  }

  Future<DisputeDetailData?> getDisputeForJob({
    required String jobId,
    required String? token,
  }) {
    return _disputesApi.getDisputeByJobId(jobId: jobId, token: token);
  }

  Future<void> appealDispute({
    required String disputeId,
    required String appealReason,
    required String newEvidence,
    required String? token,
  }) async {
    if (_useMockData || token == null) return;
    if (disputeId.isEmpty) {
      throw const ApiException('No se pudo identificar la disputa. Vuelve a abrir la pantalla.');
    }
    await _disputesApi.appealDispute(
      disputeId: disputeId,
      appealReason: appealReason,
      newEvidence: newEvidence,
      token: token,
    );
  }

  Future<DisputeDetailData?> resolveDispute({
    required String disputeId,
    required String verdict,
    required bool isClient,
    required String? token,
    int? workerSplitPercent,
    String? notes,
  }) async {
    final res = await _disputesApi.resolveDispute(
      disputeId: disputeId,
      verdict: verdict,
      workerSplitPercent: workerSplitPercent,
      notes: notes,
      token: token,
    );
    if (res != null) {
      await fetchJobs(isClient: isClient, token: token, silent: true);
      notifyListeners();
    }
    return res;
  }

  JobRequest createJobRequest({
    required String title,
    required String categoryId,
    required String categoryName,
    required String description,
    required double budget,
    required String district,
    required String address,
    required String urgency,
    required String clientId,
    required String clientName,
    required String? token,
    required void Function(AppNotification) onNotification,
    double latitude = -6.7760,
    double longitude = -79.8436,
    String reference = '',
    bool isSos = false,
    double urgencyMultiplier = 1.0,
  }) {
    final generatedPin = '${1000 + (DateTime.now().millisecond * 9) % 9000}';
    final newJob = JobRequest(
      id: 'job-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      categoryId: categoryId,
      categoryName: categoryName,
      description: description,
      budget: budget,
      district: district,
      address: address,
      latitude: latitude,
      longitude: longitude,
      reference: reference,
      distanceKm: 1.5,
      urgency: urgency,
      status: JobStatus.searching,
      createdAt: DateTime.now(),
      clientId: clientId,
      clientName: clientName,
      confirmationCode: generatedPin,
      securityPin: generatedPin,
      isPinVerified: false,
      isSos: isSos,
      urgencyMultiplier: urgencyMultiplier,
      sosExpiresAt:
          isSos ? DateTime.now().add(const Duration(minutes: 30)) : null,
      escrowStatus: EscrowStatus.heldInEscrow,
      bids: [],
    );

    _jobs.insert(0, newJob);
    _activeJobId = newJob.id;
    _localCache.clearJobDraft();

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: isSos
            ? '🚨 ¡Alerta SOS Activada (< 30 min)!'
            : '¡Solicitud publicada con éxito!',
        body: isSos
            ? 'Tu urgencia de "$title" fue enviada con máxima prioridad a especialistas en Chiclayo con llegada en < 30 min.'
            : 'Tu solicitud de "$title" está activa. Los especialistas cercanos están revisando tu presupuesto.',
        timestamp: DateTime.now(),
        relatedJobId: newJob.id,
        icon: isSos ? Icons.emergency_rounded : Icons.campaign_rounded,
      ),
    );

    notifyListeners();

    if (token != null) {
      _syncNewJobToBackend(newJob, token: token);
    }

    return newJob;
  }

  Future<void> _syncNewJobToBackend(
    JobRequest localJob, {
    required String token,
  }) async {
    try {
      final remoteJob = await _jobsApi.createJob(
        title: localJob.title,
        description: localJob.description,
        category: localJob.categoryId,
        budget: localJob.budget,
        district: localJob.district,
        address: localJob.address,
        reference: localJob.reference,
        latitude: localJob.latitude,
        longitude: localJob.longitude,
        isSos: localJob.isSos,
        urgency: localJob.urgency,
        token: token,
      );

      final idx = _jobs.indexWhere((j) => j.id == localJob.id);
      if (idx >= 0) {
        _jobs[idx] = remoteJob;
        if (_activeJobId == localJob.id) {
          _activeJobId = remoteJob.id;
        }
      }
      _eventsSocket.joinJobRoom(remoteJob.id);
      notifyListeners();
    } catch (e) {
      if (!_useMockData) {
        _jobsError = e.toString();
        notifyListeners();
      }
    }
  }

  Future<JobRequest> publishJob({
    required String title,
    required String categoryId,
    required String categoryName,
    required String description,
    required double budget,
    required String district,
    required String address,
    required String urgency,
    required String clientId,
    required String clientName,
    required String? token,
    required void Function(AppNotification) onNotification,
    double latitude = -6.7760,
    double longitude = -79.8436,
    String reference = '',
    bool isSos = false,
    double urgencyMultiplier = 1.0,
  }) async {
    if (token != null) {
      try {
        final persisted = await _jobsApi.createJob(
          title: title,
          description: description,
          category: categoryId,
          budget: budget,
          district: district,
          address: address,
          reference: reference,
          latitude: latitude,
          longitude: longitude,
          isSos: isSos,
          urgency: urgency,
          token: token,
        );
        _jobs.insert(0, persisted);
        _activeJobId = persisted.id;
        await _localCache.clearJobDraft();
        _eventsSocket.joinJobRoom(persisted.id);
        notifyListeners();
        return persisted;
      } catch (e) {
        if (!_useMockData) {
          _jobsError = e.toString();
          notifyListeners();
          rethrow;
        }
      }
    }
    if (!_useMockData) {
      throw const ApiException('Debes iniciar sesión para publicar una solicitud.');
    }
    return createJobRequest(
      title: title,
      categoryId: categoryId,
      categoryName: categoryName,
      description: description,
      budget: budget,
      district: district,
      address: address,
      urgency: urgency,
      clientId: clientId,
      clientName: clientName,
      token: token,
      onNotification: onNotification,
      latitude: latitude,
      longitude: longitude,
      reference: reference,
      isSos: isSos,
      urgencyMultiplier: urgencyMultiplier,
    );
  }

  bool verifySecurityPin(
    String jobId,
    String enteredPin, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;

    final job = _jobs[jobIndex];
    if (job.securityPin.trim() == enteredPin.trim() ||
        job.confirmationCode.trim() == enteredPin.trim()) {
      _jobs[jobIndex] = job.copyWith(
        isPinVerified: true,
        status: JobStatus.inProgress,
      );

      onNotification(
        AppNotification(
          id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
          title: '🛡️ ¡PIN de Seguridad Validado!',
          body:
              'Identidad presencial confirmada con éxito. El servicio ha iniciado de manera segura.',
          timestamp: DateTime.now(),
          relatedJobId: jobId,
          icon: Icons.verified_user_rounded,
        ),
      );

      notifyListeners();
      return true;
    }
    return false;
  }

  Future<bool> advanceJobPhase({
    required String jobId,
    required JobStatus nextPhase,
    required String? token,
    String? pin,
    String? photoBefore,
    String? photoAfter,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;
    final currentJob = _jobs[jobIndex];

    if (!JobStateMachine.canTransition(currentJob.status, nextPhase)) {
      return false;
    }

    if (!_useMockData && token != null) {
      final updated = await _jobsApi.updatePhase(
        jobId: jobId,
        phase: nextPhase,
        pin: pin,
        photoBefore: photoBefore,
        photoAfter: photoAfter,
        token: token,
      );
      _jobs[jobIndex] = updated;
      notifyListeners();
      return true;
    }

    var updated = currentJob.copyWith(status: nextPhase);
    if (nextPhase == JobStatus.inProgress) {
      if (updated.isPinVerified ||
          (pin != null &&
              (pin.trim() == currentJob.securityPin.trim() ||
                  pin.trim() == currentJob.confirmationCode.trim()))) {
        updated = updated.copyWith(
          isPinVerified: true,
          beforePhotoTag: photoBefore ?? currentJob.beforePhotoTag,
          escrowStatus: EscrowStatus.beforePhotoUploaded,
        );
      } else {
        return false;
      }
    } else if (nextPhase == JobStatus.forConfirmation) {
      updated = updated.copyWith(
        afterPhotoTag: photoAfter ?? currentJob.afterPhotoTag,
        escrowStatus: EscrowStatus.afterPhotoUploaded,
      );
    } else if (nextPhase == JobStatus.completed) {
      updated = updated.copyWith(
        escrowStatus: EscrowStatus.released,
        isPaid: true,
      );
    }
    _jobs[jobIndex] = updated;
    notifyListeners();
    return true;
  }

  void depositEscrow({
    required String jobId,
    required String paymentMethod,
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    _jobs[jobIndex] = job.copyWith(
      escrowStatus: EscrowStatus.heldInEscrow,
      paymentMethod: paymentMethod,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🔒 Pago en Garantía Protegido',
        body:
            'S/. ${job.budget.toStringAsFixed(0)} depositados en custodia Chamba vía $paymentMethod. Los fondos solo se liberarán cuando apruebes el trabajo.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.shield_rounded,
      ),
    );

    notifyListeners();
  }

  void uploadBeforeEvidence({
    required String jobId,
    required String tag,
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    _jobs[jobIndex] = job.copyWith(
      beforePhotoTag: tag,
      escrowStatus: EscrowStatus.beforePhotoUploaded,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '📸 Evidencia del "Antes" Registrada',
        body:
            'El estado inicial del desperfecto fue capturado y archivado en tu expediente de garantía.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.camera_alt_rounded,
      ),
    );

    notifyListeners();
  }

  void uploadAfterEvidence({
    required String jobId,
    required String tag,
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    _jobs[jobIndex] = job.copyWith(
      afterPhotoTag: tag,
      escrowStatus: EscrowStatus.afterPhotoUploaded,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '✨ Trabajo Concluido - Evidencia "Después"',
        body:
            'El técnico finalizó la intervención. Revisa las fotos y confirma la conformidad para liberar el pago.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.check_circle_rounded,
      ),
    );

    notifyListeners();
  }

  void releaseEscrow(
    String jobId, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    _jobs[jobIndex] = job.copyWith(
      escrowStatus: EscrowStatus.released,
      status: JobStatus.completed,
      isPaid: true,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🎉 ¡Pago Liberado al Especialista!',
        body:
            'Se transfirieron S/. ${job.budget.toStringAsFixed(0)} a ${job.workerName ?? "el especialista"}. ¡Tu garantía Chamba de 7 días está activa!',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.monetization_on_rounded,
      ),
    );

    notifyListeners();
  }

  Future<bool> cancelJob(
    String jobId, {
    required String? token,
    required void Function(AppNotification) onNotification,
    String? reason,
    bool isWorkerDelay = false,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return false;

    final job = _jobs[jobIndex];

    if (job.status == JobStatus.inProgress ||
        job.status == JobStatus.forConfirmation ||
        job.status == JobStatus.completed) {
      return false;
    }

    if (!_useMockData) {
      if (token == null) {
        throw const ApiException('Sesión expirada. Inicia sesión nuevamente.');
      }
      await _jobsApi.cancelJob(
        jobId: jobId,
        reason: reason ?? 'Cancelado por el usuario',
        isWorkerDelay: isWorkerDelay,
        token: token,
      );
    }

    final hasDeposit = job.escrowStatus == EscrowStatus.heldInEscrow ||
        job.escrowStatus == EscrowStatus.beforePhotoUploaded ||
        job.escrowStatus == EscrowStatus.afterPhotoUploaded;

    double refundAmount = 0.0;
    double compensation = 0.0;

    if (hasDeposit) {
      final agreedPrice = job.budget;
      if (job.status == JobStatus.onTheWay && !isWorkerDelay) {
        final rawComp = agreedPrice * 0.10;
        compensation = rawComp.clamp(5.0, 20.0);
        refundAmount = (agreedPrice + 2.0) - compensation;
      } else {
        refundAmount = agreedPrice + 2.0;
      }
    }

    _jobs[jobIndex] = job.copyWith(
      status: JobStatus.cancelled,
      escrowStatus: EscrowStatus.refunded,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Solicitud cancelada',
        body: compensation > 0
            ? 'Cancelación procesada. Reembolso: S/ ${refundAmount.toStringAsFixed(2)}. Compensación al técnico: S/ ${compensation.toStringAsFixed(2)}.'
            : 'Has cancelado la solicitud "${job.title}". Reembolso total: S/ ${refundAmount.toStringAsFixed(2)}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.cancel_outlined,
      ),
    );

    notifyListeners();
    return true;
  }

  Future<void> submitBid({
    required String jobId,
    required double amount,
    required int etaMinutes,
    required String message,
    required WorkerProfile workerProfile,
    required String? token,
    required void Function(AppNotification) onNotification,
    bool hasVoiceNote = false,
    int voiceDurationSeconds = 0,
    String? voiceTranscriptPreview,
    bool includesMaterials = false,
    String estimatedArrival = '25 min',
    List<String> inclusionTags = const [],
    String? voiceNoteUrl,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    if (!_useMockData && token != null) {
      final persistedBid = await _jobsApi.createBid(
        jobId: jobId,
        amount: amount,
        message: message,
        etaMinutes: etaMinutes,
        voiceNoteUrl: voiceNoteUrl,
        token: token,
      );
      final currentIndex = _jobs.indexWhere((j) => j.id == jobId);
      if (currentIndex != -1) {
        final job = _jobs[currentIndex];
        final updatedBids = List<Bid>.from(job.bids)
          ..removeWhere((b) => b.id == persistedBid.id)
          ..add(persistedBid);
        _jobs[currentIndex] = job.copyWith(
          bids: updatedBids,
          status: job.status == JobStatus.searching
              ? JobStatus.negotiating
              : job.status,
        );
      }
      onNotification(
        AppNotification(
          id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
          title: '¡Oferta enviada!',
          body:
              'Enviaste tu propuesta de S/. ${amount.toStringAsFixed(0)} para "${_jobs[jobIndex].title}".',
          timestamp: DateTime.now(),
          relatedJobId: jobId,
          icon: Icons.send_rounded,
        ),
      );
      notifyListeners();
      return;
    }

    final newBid = Bid(
      id: 'bid-${DateTime.now().millisecondsSinceEpoch}',
      jobId: jobId,
      workerId: workerProfile.id,
      workerName: workerProfile.name,
      workerAvatar: workerProfile.avatarInitials,
      workerRating: workerProfile.rating,
      workerCompletedJobs: workerProfile.completedJobs,
      isWorkerVerified: workerProfile.isVerified,
      amount: amount,
      etaMinutes: etaMinutes,
      message: message,
      status: BidStatus.pending,
      createdAt: DateTime.now(),
      hasVoiceNote: hasVoiceNote,
      voiceDurationSeconds: voiceDurationSeconds,
      voiceTranscriptPreview: voiceTranscriptPreview,
      includesMaterials: includesMaterials,
      estimatedArrival: estimatedArrival,
      inclusionTags: inclusionTags,
    );

    final job = _jobs[jobIndex];
    final updatedBids = List<Bid>.from(job.bids)..add(newBid);

    _jobs[jobIndex] = job.copyWith(
      bids: updatedBids,
      status: JobStatus.negotiating,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '¡Oferta enviada!',
        body:
            'Enviaste tu propuesta de S/. ${amount.toStringAsFixed(0)} para "${job.title}".',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.send_rounded,
      ),
    );

    notifyListeners();
  }

  Future<void> withdrawBid({
    required String jobId,
    required String bidId,
    required String? token,
  }) async {
    if (!_useMockData && token != null) {
      await _jobsApi.withdrawBid(
        jobId: jobId,
        bidId: bidId,
        token: token,
      );
    }

    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex != -1) {
      final job = _jobs[jobIndex];
      final updatedBids = job.bids
          .map((b) => b.id == bidId ? b.copyWith(status: BidStatus.withdrawn) : b)
          .toList();
      _jobs[jobIndex] = job.copyWith(bids: updatedBids);
      notifyListeners();
    }
  }

  /// Ofertas contraofertadas desde este dispositivo: su eco por socket no se notifica.
  final Set<String> _ownCounterBidIds = <String>{};

  Future<void> counterBid({
    required String jobId,
    required String bidId,
    required double counterAmount,
    required String? token,
    required String senderId,
    required String senderName,
    required void Function(ChatMessage) onChatMessage,
    required void Function(AppNotification) onNotification,
  }) async {
    if (!_useMockData && token != null) {
      _ownCounterBidIds.add(bidId);
      try {
        await _jobsApi.counterBid(
          jobId: jobId,
          bidId: bidId,
          counterAmount: counterAmount,
          token: token,
        );
      } catch (_) {
        _ownCounterBidIds.remove(bidId);
        rethrow;
      }
    }

    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    final bidIndex = job.bids.indexWhere((b) => b.id == bidId);
    if (bidIndex == -1) return;

    final updatedBid = job.bids[bidIndex].copyWith(
      counterAmount: counterAmount,
      status: BidStatus.countered,
    );

    final updatedBids = List<Bid>.from(job.bids)..[bidIndex] = updatedBid;
    _jobs[jobIndex] = job.copyWith(bids: updatedBids);

    onChatMessage(
      ChatMessage(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        jobId: jobId,
        senderId: senderId,
        senderName: senderName,
        isFromWorker: false,
        text:
            'He enviado una contraoferta por S/. ${counterAmount.toStringAsFixed(0)}',
        proposalAmount: counterAmount,
        timestamp: DateTime.now(),
      ),
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Contraoferta enviada',
        body:
            'Propusiste S/. ${counterAmount.toStringAsFixed(0)} a ${job.bids[bidIndex].workerName}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.sync_alt_rounded,
      ),
    );

    notifyListeners();
  }

  Future<void> acceptCounterBid({
    required String jobId,
    required String bidId,
    required double counterAmount,
    required String? token,
  }) async {
    if (!_useMockData && token != null) {
      await _jobsApi.acceptCounterBid(
        jobId: jobId,
        bidId: bidId,
        counterAmount: counterAmount,
        token: token,
      );
    }
    _applyAcceptedCounter(jobId, bidId, counterAmount);
  }

  void handleIncomingCounterOfferAccepted(Map<String, dynamic> data) {
    final jobId = data['jobRequestId']?.toString();
    final bidId = data['bidId']?.toString();
    final amount = (data['amount'] as num?)?.toDouble();
    if (jobId == null || bidId == null || amount == null) return;
    _applyAcceptedCounter(jobId, bidId, amount);
  }

  void _applyAcceptedCounter(String jobId, String bidId, double amount) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;
    final job = _jobs[jobIndex];
    _jobs[jobIndex] = job.copyWith(
      bids: job.bids
          .map((b) => b.id == bidId
              ? b.copyWith(
                  amount: amount,
                  clearCounter: true,
                  status: BidStatus.pending,
                )
              : b)
          .toList(),
    );
    notifyListeners();
  }

  void rejectBid({
    required String jobId,
    required String bidId,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    final bidIndex = job.bids.indexWhere((b) => b.id == bidId);
    if (bidIndex == -1) return;

    final rejectedBid = job.bids[bidIndex].copyWith(status: BidStatus.rejected);
    final updatedBids = List<Bid>.from(job.bids)..[bidIndex] = rejectedBid;

    _jobs[jobIndex] = job.copyWith(bids: updatedBids);
    notifyListeners();
  }

  Future<JobRequest?> acceptBid({
    required String jobId,
    required String bidId,
    required String senderId,
    required String senderName,
    required String? token,
    required void Function(ChatMessage) onChatMessage,
    required void Function(AppNotification) onNotification,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return null;

    final job = _jobs[jobIndex];
    final bidIndex = job.bids.indexWhere((b) => b.id == bidId);
    if (bidIndex == -1) return null;

    final acceptedBid = job.bids[bidIndex];
    // Una contraoferta sin aceptar por el técnico no cambia el precio.
    final agreedPrice = acceptedBid.amount;

    JobRequest? serverJob;
    if (!_useMockData && token != null) {
      serverJob = await _jobsApi.acceptBid(
        jobId: jobId,
        bidId: bidId,
        token: token,
      );
    }

    final updatedBid = acceptedBid.copyWith(
      status: BidStatus.accepted,
      clearCounter: true,
    );
    final updatedBids = List<Bid>.from(job.bids)..[bidIndex] = updatedBid;

    final updatedJob = serverJob != null
        ? serverJob.copyWith(
            bids: updatedBids,
            workerName: acceptedBid.workerName,
          )
        : job.copyWith(
            status: JobStatus.onTheWay,
            acceptedBidId: bidId,
            workerId: acceptedBid.workerId,
            workerName: acceptedBid.workerName,
            budget: agreedPrice,
            bids: updatedBids,
          );

    _jobs[jobIndex] = updatedJob;
    _activeJobId = jobId;

    if (_useMockData || token == null) {
      _eventsSocket.emitAcceptBid(
        jobRequestId: jobId,
        bidId: bidId,
        agreedAmount: agreedPrice,
      );
    }

    onChatMessage(
      ChatMessage(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        jobId: jobId,
        senderId: senderId,
        senderName: senderName,
        isFromWorker: false,
        text:
            '¡Trato cerrado por S/. ${agreedPrice.toStringAsFixed(0)}! Código de seguridad generado.',
        proposalAmount: agreedPrice,
        timestamp: DateTime.now(),
      ),
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '¡Especialista contratado!',
        body:
            '${acceptedBid.workerName} aceptó el servicio por S/. ${agreedPrice.toStringAsFixed(0)} y va en camino.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.two_wheeler_rounded,
      ),
    );

    notifyListeners();
    return updatedJob;
  }

  Future<bool> verifyJobPin({
    required String jobId,
    required String pin,
    required String? token,
  }) async {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);

    if (!_useMockData && token != null) {
      await _jobsApi.verifyPin(jobId: jobId, pin: pin, token: token);
      if (jobIndex != -1) {
        _jobs[jobIndex] = _jobs[jobIndex].copyWith(isPinVerified: true);
        notifyListeners();
      }
      return true;
    }

    // Modo demo / mock
    if (jobIndex == -1) return false;
    final job = _jobs[jobIndex];
    final validPin = job.securityPin.trim().isNotEmpty
        ? job.securityPin.trim()
        : job.confirmationCode.trim();
    if (pin.trim() == validPin) {
      _jobs[jobIndex] = job.copyWith(isPinVerified: true);
      notifyListeners();
      return true;
    }
    throw const ApiException('PIN incorrecto. Pídele al cliente el código de su pantalla.', 400);
  }

  void confirmArrival(
    String jobId, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    _jobs[jobIndex] = _jobs[jobIndex].copyWith(status: JobStatus.inProgress);

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '¡Especialista en el domicilio!',
        body: 'El especialista ha llegado y el trabajo ha iniciado.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.handyman_rounded,
      ),
    );

    notifyListeners();
  }

  void completeJob(
    String jobId, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    _jobs[jobIndex] = _jobs[jobIndex].copyWith(status: JobStatus.completed);

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '¡Chamba Finalizada!',
        body:
            'El trabajo fue completado con éxito. Por favor confirma tu método de pago.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.check_circle_rounded,
      ),
    );

    notifyListeners();
  }

  void registerPayment({
    required String jobId,
    required String paymentMethod,
    required void Function(AppNotification) onNotification,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    _jobs[jobIndex] = _jobs[jobIndex].copyWith(
      paymentMethod: paymentMethod,
      isPaid: true,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Pago registrado',
        body:
            'Pago de S/. ${_jobs[jobIndex].budget.toStringAsFixed(0)} registrado mediante $paymentMethod.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.payments_outlined,
      ),
    );

    notifyListeners();
  }

  void rateJob({
    required String jobId,
    required int rating,
    String? reviewComment,
  }) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    _jobs[jobIndex] = _jobs[jobIndex].copyWith(
      rating: rating,
      reviewComment: reviewComment,
    );

    notifyListeners();
  }

  Future<void> submitRating({
    required String jobId,
    required int stars,
    required String? token,
    required void Function(AppNotification) onNotification,
    String? comment,
    double tipAmount = 0.0,
  }) async {
    if (!_useMockData) {
      if (token == null) {
        throw const ApiException('Sesión expirada. Inicia sesión nuevamente.');
      }
      await _jobsApi.createRating(
        jobId: jobId,
        stars: stars,
        comment: comment,
        tipAmount: tipAmount > 0 ? tipAmount : null,
        token: token,
      );
    }

    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex != -1) {
      _jobs[jobIndex] = _jobs[jobIndex].copyWith(
        rating: stars,
        reviewComment: comment,
      );
    }

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: 'Calificación registrada',
        body:
            'Has calificado con $stars estrellas${tipAmount > 0 ? " y propina de S/ ${tipAmount.toStringAsFixed(0)}" : ""}.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: Icons.star_rounded,
      ),
    );

    notifyListeners();
  }

  void updateJobStatus(String jobId, JobStatus newStatus) {
    final jobIndex = _jobs.indexWhere((j) => j.id == jobId);
    if (jobIndex == -1) return;

    _jobs[jobIndex] = _jobs[jobIndex].copyWith(status: newStatus);
    notifyListeners();
  }

  // Socket.IO handlers
  void handleIncomingBid(
    Map<String, dynamic> data, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;

    final jobIndex = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (jobIndex == -1) return;

    final bidId =
        data['id']?.toString() ?? 'bid-${DateTime.now().millisecondsSinceEpoch}';
    final workerId = data['workerId']?.toString() ?? 'worker-unknown';
    final workerName =
        data['workerName']?.toString() ?? 'Técnico Especialista';
    final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
    final message = data['message']?.toString() ?? '';
    final estimatedArrival = data['estimatedArrival']?.toString() ?? '20 min';
    final etaMinutes =
        int.tryParse(estimatedArrival.replaceAll(RegExp(r'[^0-9]'), '')) ?? 20;
    final includesMaterials = data['includesMaterials'] == true;
    final inclusionTags =
        (data['inclusionTags'] as List?)?.map((e) => e.toString()).toList() ??
            [];
    final voiceNoteUrl = data['voiceNoteUrl']?.toString();
    final hasVoiceNote =
        data['hasVoiceNote'] == true || (voiceNoteUrl != null && voiceNoteUrl.isNotEmpty);
    final voiceDurationSeconds =
        (data['voiceDurationSeconds'] as num?)?.toInt() ?? 0;
    final voiceTranscriptPreview = data['voiceTranscriptPreview']?.toString();

    final incomingBid = Bid(
      id: bidId,
      jobId: jobRequestId,
      workerId: workerId,
      workerName: workerName,
      workerAvatar:
          workerName.isNotEmpty ? workerName.substring(0, 1).toUpperCase() : 'T',
      workerRating: (data['workerRating'] as num?)?.toDouble() ?? 5.0,
      workerCompletedJobs: (data['workerCompletedJobs'] as num?)?.toInt() ?? 0,
      isWorkerVerified: data['isWorkerVerified'] == true,
      amount: amount,
      etaMinutes: etaMinutes,
      message: message,
      status: BidStatus.pending,
      createdAt: DateTime.now(),
      hasVoiceNote: hasVoiceNote,
      voiceNoteUrl: voiceNoteUrl,
      voiceDurationSeconds: voiceDurationSeconds,
      voiceTranscriptPreview: voiceTranscriptPreview,
      includesMaterials: includesMaterials,
      estimatedArrival: estimatedArrival,
      inclusionTags: inclusionTags,
    );

    final job = _jobs[jobIndex];
    final existingIndex = job.bids.indexWhere(
        (b) => b.id == bidId || (b.workerId == workerId && b.amount == amount));
    List<Bid> updatedBids;
    if (existingIndex >= 0) {
      updatedBids = List<Bid>.from(job.bids)..[existingIndex] = incomingBid;
    } else {
      updatedBids = List<Bid>.from(job.bids)..insert(0, incomingBid);
    }

    _jobs[jobIndex] = job.copyWith(
      bids: updatedBids,
      status:
          job.status == JobStatus.searching ? JobStatus.negotiating : job.status,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '⚡ ¡Oferta en vivo de $workerName!',
        body:
            'Propuesta de S/. ${amount.toStringAsFixed(0)} recibida en tiempo real para "${job.title}".',
        timestamp: DateTime.now(),
        relatedJobId: jobRequestId,
        icon: Icons.bolt_rounded,
      ),
    );

    notifyListeners();
  }

  void handleIncomingCounterOffer(
    Map<String, dynamic> data, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;

    final jobIndex = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (jobIndex == -1) return;

    final counterAmount = (data['counterAmount'] as num?)?.toDouble() ?? 0.0;
    final bidId = data['bidId']?.toString();
    if (bidId == null) return;
    final senderName = data['senderName']?.toString() ?? 'Cliente';

    final job = _jobs[jobIndex];
    if (job.bids.isNotEmpty) {
      final updatedBids = job.bids
          .map((b) => (b.id == bidId)
              ? b.copyWith(
                  counterAmount: counterAmount,
                  status: BidStatus.countered,
                )
              : b)
          .toList();
      _jobs[jobIndex] = job.copyWith(bids: updatedBids);
    }

    if (_ownCounterBidIds.remove(bidId)) {
      notifyListeners();
      return;
    }

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🔄 Contraoferta recibida',
        body: '$senderName propuso S/. ${counterAmount.toStringAsFixed(0)} en vivo.',
        timestamp: DateTime.now(),
        relatedJobId: jobRequestId,
        icon: Icons.sync_alt_rounded,
      ),
    );

    notifyListeners();
  }

  void handleIncomingBidAccepted(
    Map<String, dynamic> data, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobRequestId = data['jobRequestId']?.toString();
    final bidId = data['bidId']?.toString();
    final agreedAmount = (data['agreedAmount'] as num?)?.toDouble();

    if (jobRequestId == null) return;
    final jobIndex = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (jobIndex == -1) return;

    final job = _jobs[jobIndex];
    final updatedBids = job.bids.map((b) {
      if (b.id == bidId) {
        return b.copyWith(status: BidStatus.accepted);
      }
      return b;
    }).toList();

    final statusStr = data['status']?.toString();
    final nextStatus = statusStr != null
        ? JobStateMachine.fromBackendName(statusStr)
        : JobStatus.accepted;

    _jobs[jobIndex] = job.copyWith(
      status: nextStatus,
      acceptedBidId: bidId,
      budget: agreedAmount ?? job.budget,
      bids: updatedBids,
    );

    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: '🤝 ¡Trato Aceptado en Tiempo Real!',
        body:
            'El servicio fue confirmado por S/. ${(agreedAmount ?? job.budget).toStringAsFixed(0)}.',
        timestamp: DateTime.now(),
        relatedJobId: jobRequestId,
        icon: Icons.handshake_rounded,
      ),
    );

    notifyListeners();
  }

  void handleIncomingNewJob(
    Map<String, dynamic> data, {
    required void Function(AppNotification) onNotification,
  }) {
    final jobId = data['id']?.toString();
    if (jobId == null) return;
    if (_jobs.any((j) => j.id == jobId)) return;

    final title = data['title']?.toString() ?? 'Nueva chamba disponible';
    final category = data['category']?.toString() ?? 'general';
    final budget = (data['budget'] as num?)?.toDouble() ?? 50.0;
    final district = data['district']?.toString() ?? 'Chiclayo';
    final isSos = data['isSos'] == true;

    final newJob = JobRequest(
      id: jobId,
      title: title,
      categoryId: category,
      categoryName: category,
      description: 'Solicitud disponible en Chiclayo ($district)',
      budget: budget,
      district: district,
      address: district,
      distanceKm: 2.0,
      urgency: isSos ? 'ALTA' : 'MEDIA',
      status: JobStatus.searching,
      createdAt: DateTime.now(),
      clientId: 'client-remote',
      clientName: 'Cliente Chamba',
      confirmationCode: '',
      isSos: isSos,
      bids: const [],
    );

    _jobs.insert(0, newJob);
    onNotification(
      AppNotification(
        id: 'notif-${DateTime.now().millisecondsSinceEpoch}',
        title: isSos
            ? '🚨 ¡Nueva Emergencia SOS Disponible!'
            : '📢 ¡Nueva Chamba Publicada!',
        body: '$title (S/. ${budget.toStringAsFixed(0)}) en $district.',
        timestamp: DateTime.now(),
        relatedJobId: jobId,
        icon: isSos ? Icons.emergency_rounded : Icons.campaign_rounded,
      ),
    );
    notifyListeners();
  }

  void handleIncomingBidWithdrawn(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    final bidId = data['bidId']?.toString();
    if (jobRequestId == null || bidId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    final job = _jobs[idx];
    final updatedBids = job.bids
        .map((b) => b.id == bidId ? b.copyWith(status: BidStatus.withdrawn) : b)
        .toList();
    _jobs[idx] = job.copyWith(bids: updatedBids);
    notifyListeners();
  }

  void handleIncomingJobPhaseUpdated(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    final job = _jobs[idx];
    final nextStatus = data['status'] != null
        ? JobStateMachine.fromBackendName(data['status'].toString())
        : job.status;
    final isPinVerified = data['isPinVerified'] is bool
        ? data['isPinVerified'] as bool
        : job.isPinVerified;
    final beforePhotoTag = data['beforePhotoUrl']?.toString();
    final afterPhotoTag = data['afterPhotoUrl']?.toString();

    _jobs[idx] = job.copyWith(
      status: nextStatus,
      isPinVerified: isPinVerified,
      beforePhotoTag: beforePhotoTag ?? job.beforePhotoTag,
      afterPhotoTag: afterPhotoTag ?? job.afterPhotoTag,
    );
    notifyListeners();
  }

  void handleIncomingJobCancelled(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    _jobs[idx] = _jobs[idx].copyWith(status: JobStatus.cancelled);
    notifyListeners();
  }

  void handleIncomingJobAutoReleased(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    _jobs[idx] = _jobs[idx].copyWith(status: JobStatus.completed);
    notifyListeners();
  }

  void handleIncomingDisputeOpened(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    _jobs[idx] = _jobs[idx].copyWith(status: JobStatus.inDispute);
    notifyListeners();
  }

  void handleIncomingDisputeResolved(Map<String, dynamic> data) {
    final jobRequestId = data['jobRequestId']?.toString();
    if (jobRequestId == null) return;
    final idx = _jobs.indexWhere((j) => j.id == jobRequestId);
    if (idx == -1) return;

    final verdict = data['verdict']?.toString().toUpperCase();
    final nextStatus = verdict == 'REFUND_CLIENT'
        ? JobStatus.cancelled
        : JobStatus.completed;

    _jobs[idx] = _jobs[idx].copyWith(status: nextStatus);
    notifyListeners();
  }
}
