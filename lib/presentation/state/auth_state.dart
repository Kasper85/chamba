import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../data/mock/mock_data.dart';
import '../../data/models/job_request.dart';
import '../../data/models/user_account.dart';
import '../../data/models/worker_profile.dart';
import '../../data/services/api_client.dart';
import '../../data/services/auth_api_service.dart';
import '../../data/services/events_socket_service.dart';
import '../../data/services/local_cache_service.dart';
import '../../data/services/location_api_service.dart';
import '../../data/services/session_storage.dart';

enum UserRole {
  client,
  worker,
}

/// Estado de autenticación, sesión, rol activo, perfil y geolocalización.
class AuthState extends ChangeNotifier {
  final SessionStorage _sessionStorage;
  final LocalCacheService _localCache;
  final ApiClient _apiClient;
  final AuthApiService _authApi;
  final LocationApiService _locationApi;
  final EventsSocketService _eventsSocket;
  final bool _useMockData;

  UserRole _currentRole = UserRole.client;
  UserAccount? _currentUser;
  String? _authToken;
  late final List<WorkerProfile> _workers;

  // Nearby Workers State (PostGIS)
  List<WorkerProfile> _nearbyWorkers = [];
  bool _isLoadingNearbyWorkers = false;
  String? _nearbyWorkersError;
  double _userLatitude = -6.7824;
  double _userLongitude = -79.8415;
  double _nearbyRadiusKm = 15.0;
  String? _selectedNearbySpecialty;
  bool _hasFetchedNearbyWorkers = false;
  bool _isWorkerAvailable = true;

  AuthState({
    required this._sessionStorage,
    required this._localCache,
    required this._apiClient,
    required this._authApi,
    required this._locationApi,
    required this._eventsSocket,
    bool? useMockData,
  }) : _useMockData = useMockData ?? AppConfig.useMockData {
    _workers = _useMockData ? List.from(MockData.mockWorkers) : [];
  }

  // Profile getters & setters
  String get clientName => _currentUser?.fullName ?? '';
  set clientName(String val) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(fullName: val);
    }
    notifyListeners();
  }

  String get clientPhone => _currentUser?.phone ?? '';
  set clientPhone(String val) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(phone: val);
    }
    notifyListeners();
  }

  String get clientEmail => _currentUser?.email ?? '';
  set clientEmail(String val) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(email: val);
    }
    notifyListeners();
  }

  String get clientDistrict => _currentUser?.district ?? '';
  set clientDistrict(String val) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(district: val);
    }
    notifyListeners();
  }

  String get clientAddress => _currentUser?.address ?? '';
  set clientAddress(String val) {
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(address: val);
    }
    notifyListeners();
  }

  String get userInitials => _currentUser?.avatarInitials ?? 'CH';
  UserAccount? get currentUser => _currentUser;
  set currentUser(UserAccount? val) {
    _currentUser = val;
    notifyListeners();
  }

  String? get authToken => _authToken;
  bool get isAuthenticated => _currentUser != null && _authToken != null;
  bool get isSupportUser => _currentUser?.isSupport ?? false;
  bool get useMockData => _useMockData;

  // Role & theme tokens
  UserRole get currentRole => _currentRole;
  set currentRole(UserRole role) => switchRole(role);
  bool get isClient => _currentRole == UserRole.client;
  bool get isWorker => _currentRole == UserRole.worker;

  Color get roleAccentColor =>
      isClient ? AppColors.secondary : AppColors.workerAccent;
  Color get rolePrimaryColor =>
      isClient ? AppColors.primary : AppColors.workerPrimary;
  Color get roleSurfaceColor =>
      isClient ? AppColors.surfaceContainer : AppColors.workerSurfaceContainer;
  String get roleDisplayName =>
      isClient ? 'Modo Cliente' : 'Modo Chamba (Técnico)';

  void switchRole(UserRole role) {
    if (_currentRole != role) {
      _currentRole = role;
      notifyListeners();
    }
  }

  void toggleUserRole() {
    _currentRole =
        _currentRole == UserRole.client ? UserRole.worker : UserRole.client;
    notifyListeners();
  }

  // Workers & Nearby Location
  List<WorkerProfile> get workers => List.unmodifiable(_workers);
  List<WorkerProfile> get nearbyWorkers => _nearbyWorkers;
  bool get isLoadingNearbyWorkers => _isLoadingNearbyWorkers;
  String? get nearbyWorkersError => _nearbyWorkersError;
  double get userLatitude => _userLatitude;
  double get userLongitude => _userLongitude;
  double get nearbyRadiusKm => _nearbyRadiusKm;
  String? get selectedNearbySpecialty => _selectedNearbySpecialty;
  bool get hasFetchedNearbyWorkers => _hasFetchedNearbyWorkers;
  bool get isWorkerAvailable => _isWorkerAvailable;

  WorkerProfile buildCurrentWorkerProfile(List<JobRequest> jobs) {
    final user = _currentUser;
    if (user != null) {
      final wp = user.workerProfile;
      final workerId = wp?.id ?? 'worker-${user.id}';
      final completedCount = (wp?.completedJobs ?? 0) +
          jobs
              .where((j) =>
                  (j.workerId == workerId || j.workerId == user.id) &&
                  j.status == JobStatus.completed)
              .length;

      return WorkerProfile(
        id: workerId,
        name: user.fullName,
        avatarInitials: user.avatarInitials,
        rating: wp?.rating ?? 0.0,
        completedJobs: completedCount,
        isVerified: (wp?.dni?.isNotEmpty ?? false),
        isIdVerified: false,
        hasCleanRecord: false,
        offersWarranty: true,
        skills: wp?.specialty != null && wp!.specialty!.trim().isNotEmpty
            ? wp.specialty!
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
            : ['Servicios Generales'],
        bio: wp?.bio ?? 'Técnico especialista registrado en CHAMBA Perú.',
        baseRate: 40.0,
        serviceRadiusKm: 15,
        district: user.district ?? 'Chiclayo',
        phone: user.phone ?? '',
        dni: wp?.dni ?? '',
        experienceYears: 5,
        portfolioCases: _workers.isNotEmpty ? _workers.first.portfolioCases : const [],
        reviews: _workers.isNotEmpty ? _workers.first.reviews : const [],
        isAvailable: _isWorkerAvailable,
      );
    }
    if (_workers.isNotEmpty) return _workers.first;
    return const WorkerProfile(
      id: 'worker-guest',
      name: 'Especialista Chamba',
      avatarInitials: 'EC',
      rating: 0.0,
      completedJobs: 0,
      isVerified: false,
      skills: ['Servicios Generales'],
      bio: 'Técnico especialista en CHAMBA Perú.',
      baseRate: 40.0,
      serviceRadiusKm: 15,
      district: 'Chiclayo',
      phone: '',
      dni: '',
      experienceYears: 1,
      reviews: [],
    );
  }

  Future<void> fetchNearbyWorkers({
    double? latitude,
    double? longitude,
    double? radiusKm,
    String? specialty,
  }) async {
    _isLoadingNearbyWorkers = true;
    _nearbyWorkersError = null;
    if (latitude != null) _userLatitude = latitude;
    if (longitude != null) _userLongitude = longitude;
    if (radiusKm != null) _nearbyRadiusKm = radiusKm;
    _selectedNearbySpecialty = specialty;
    notifyListeners();

    try {
      final workers = await _locationApi.getNearbyWorkers(
        lat: _userLatitude,
        lng: _userLongitude,
        radiusKm: _nearbyRadiusKm,
        specialty: _selectedNearbySpecialty,
        token: _authToken,
      );
      _nearbyWorkers = workers;
      _hasFetchedNearbyWorkers = true;
    } catch (e) {
      _nearbyWorkersError = e.toString();
    } finally {
      _isLoadingNearbyWorkers = false;
      notifyListeners();
    }
  }

  void setUserCoordinates(double lat, double lng) {
    _userLatitude = lat;
    _userLongitude = lng;
    notifyListeners();
  }

  Future<bool> updateWorkerGpsLocation({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final res = await _locationApi.updateWorkerLocation(
        latitude: latitude,
        longitude: longitude,
        token: _authToken,
      );
      return res['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> syncWorkerLocation({
    double? latitude,
    double? longitude,
    bool tryGps = false,
  }) async {
    double lat = latitude ?? _userLatitude;
    double lng = longitude ?? _userLongitude;

    if (tryGps) {
      try {
        LocationPermission permission = await Geolocator.checkPermission()
            .timeout(const Duration(milliseconds: 600));
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission()
              .timeout(const Duration(milliseconds: 600));
        }
        if (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 3),
            ),
          );
          lat = pos.latitude;
          lng = pos.longitude;
        }
      } catch (_) {
        // Fallback a coordenadas actuales
      }
    }

    _userLatitude = lat;
    _userLongitude = lng;
    notifyListeners();

    return updateWorkerGpsLocation(latitude: lat, longitude: lng);
  }

  Future<void> setWorkerAvailability(bool available) async {
    _isWorkerAvailable = available;
    notifyListeners();

    if (!_useMockData && _authToken != null) {
      try {
        await _apiClient.put(
          '/api/v1/worker-profile/me/availability',
          body: {'isAvailable': available},
          token: _authToken,
        );
      } catch (e) {
        debugPrint('Error actualizando disponibilidad del técnico en backend: $e');
      }
    }

    if (available) {
      syncWorkerLocation();
    }
  }

  // Session lifecycle
  Future<void> setSession(UserAccount user, String token) async {
    _currentUser = user;
    _authToken = token;
    await _sessionStorage.saveToken(token);
    await _sessionStorage.saveUser(user);
    await _localCache.saveCachedUser(user.toJson());
    _eventsSocket.connect(token);
    notifyListeners();
  }

  Future<void> updateUser(UserAccount user) async {
    _currentUser = user;
    await _sessionStorage.saveUser(user);
    await _localCache.saveCachedUser(user.toJson());
    notifyListeners();
  }

  Future<void> logout() async {
    _currentUser = null;
    _authToken = null;
    await _sessionStorage.clearSession();
    await _localCache.clearAll();
    _eventsSocket.disconnect();
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    if (!_useMockData && _authToken != null) {
      await _authApi.deleteAccount(_authToken!);
    }
    await logout();
  }

  Future<void> updateProfileData({
    required String fullName,
    required String phone,
    required String district,
    required String address,
  }) async {
    if (!_useMockData && _authToken != null) {
      final updated = await _authApi.updateMe(
        _authToken!,
        fullName: fullName,
        phone: phone,
        district: district,
        address: address,
      );
      await updateUser(updated);
      return;
    }

    if (_currentUser != null) {
      await updateUser(
        _currentUser!.copyWith(
          fullName: fullName.trim(),
          phone: phone.trim(),
          district: district.trim(),
          address: address.trim(),
        ),
      );
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!_useMockData && _authToken != null) {
      await _authApi.changePassword(
        token: _authToken!,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    }
  }

  Future<bool> restoreSession() async {
    final token = await _sessionStorage.getToken();
    if (token == null || token.isEmpty) return false;

    final cachedUser = await _sessionStorage.getUser();
    if (cachedUser != null) {
      _currentUser = cachedUser;
      _authToken = token;
      _eventsSocket.connect(token);
      notifyListeners();
    }

    try {
      final freshUser = await _authApi.getMe(token);
      _currentUser = freshUser;
      _authToken = token;
      await _sessionStorage.saveUser(freshUser);
      await _localCache.saveCachedUser(freshUser.toJson());
      _eventsSocket.connect(token);
      notifyListeners();
      return true;
    } catch (_) {
      if (cachedUser == null) {
        await _sessionStorage.clearSession();
        _currentUser = null;
        _authToken = null;
        notifyListeners();
        return false;
      }
      return true;
    }
  }

  Future<void> refreshUserProfile() async {
    if (_authToken == null) return;
    try {
      final freshUser = await _authApi.getMe(_authToken!);
      _currentUser = freshUser;
      await _sessionStorage.saveUser(freshUser);
      await _localCache.saveCachedUser(freshUser.toJson());
      notifyListeners();
    } catch (_) {}
  }

  void updateWorkerProfile(WorkerProfile profile) {
    if (_currentUser != null) {
      final currentWp = _currentUser!.workerProfile;
      final updatedWp = WorkerProfileData(
        id: currentWp?.id ?? 'worker-${_currentUser!.id}',
        bio: profile.bio,
        district: profile.district,
        specialty:
            profile.skills.isNotEmpty ? profile.skills.first : 'Servicios Generales',
        isAvailable: profile.isVerified,
        rating: currentWp?.rating ?? profile.rating,
        completedJobs: currentWp?.completedJobs ?? profile.completedJobs,
      );
      _currentUser = _currentUser!.copyWith(
        fullName: profile.name,
        phone: profile.phone,
        district: profile.district,
        workerProfile: updatedWp,
      );
      _sessionStorage.saveUser(_currentUser!);
    }
    final index = _workers.indexWhere((w) => w.id == profile.id);
    if (index != -1) {
      _workers[index] = profile;
    } else {
      _workers.add(profile);
    }
    notifyListeners();
  }
}
