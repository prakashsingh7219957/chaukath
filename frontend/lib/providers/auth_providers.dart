import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/config/app_config.dart';
import '../core/constants/app_assets.dart';
import '../core/network/dio_client.dart';
import '../data/mock/mock_seed_data.dart';
import '../shared/models/domain_models.dart';

const _kAccessKey = 'chaukath_access_token';
const _kRefreshKey = 'chaukath_refresh_token';

class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.isRestoring = false,
    this.errorMessage,
  });

  final UserProfile? user;
  final bool isLoading;
  final bool isRestoring;
  final String? errorMessage;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserProfile? user,
    bool? isLoading,
    bool? isRestoring,
    String? errorMessage,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      isRestoring: isRestoring ?? this.isRestoring,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  AuthState build() {
    if (AppConfig.useMockData) {
      return const AuthState(user: MockSeedData.currentUser);
    }
    return const AuthState(isRestoring: true);
  }

  UserProfile _userFromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? 'Homeowner',
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      city: json['city']?.toString() ?? 'India',
      avatarAsset: AppAssets.avatarUserM,
    );
  }

  Future<void> _persistTokens(String access, String refresh) async {
    ref.read(authTokensProvider.notifier).state = AuthTokens(
      accessToken: access,
      refreshToken: refresh,
    );
    try {
      await _storage.write(key: _kAccessKey, value: access);
      await _storage.write(key: _kRefreshKey, value: refresh);
    } catch (_) {
      // Ignore storage errors on restricted web/test environments
    }
  }

  /// Restores a previously saved JWT session automatically on app launch.
  Future<void> restoreSession() async {
    if (AppConfig.useMockData) return;
    state = state.copyWith(isRestoring: true, clearError: true);
    try {
      final access = await _storage.read(key: _kAccessKey);
      final refresh = await _storage.read(key: _kRefreshKey);
      if (access == null || access.isEmpty || refresh == null || refresh.isEmpty) {
        state = const AuthState(isRestoring: false);
        return;
      }
      ref.read(authTokensProvider.notifier).state = AuthTokens(
        accessToken: access,
        refreshToken: refresh,
      );
      final user = await _fetchMe();
      // Sync refreshed token if Dio interceptor rotated it
      final latest = ref.read(authTokensProvider);
      if (latest != null) {
        await _persistTokens(latest.accessToken, latest.refreshToken);
      }
      state = AuthState(user: user, isRestoring: false);
    } catch (_) {
      await _clearTokens();
      state = const AuthState(isRestoring: false);
    }
  }

  Future<void> _clearTokens() async {
    ref.read(authTokensProvider.notifier).state = null;
    try {
      await _storage.delete(key: _kAccessKey);
      await _storage.delete(key: _kRefreshKey);
    } catch (_) {}
  }

  String _extractError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['detail'] is String) {
        return data['detail'] as String;
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach backend at ${AppConfig.apiBaseUrl}.';
      }
    }
    return 'Authentication failed. Please check your details and try again.';
  }

  /// Sends a 6-digit OTP to the user's mobile number (returns devOtp only when OTP_MODE=dev).
  Future<Map<String, dynamic>?> sendOtp(String phone) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/otp/send',
        data: {'phone': phone.trim()},
      );
      state = state.copyWith(isLoading: false, clearError: true);
      return res.data ?? {};
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _extractError(e));
      return null;
    }
  }

  /// Verifies the 6-digit OTP, creates or logs into the account, and persists JWT tokens.
  Future<bool> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/otp/verify',
        data: {
          'phone': phone.trim(),
          'otp': otp.trim(),
        },
      );
      final data = res.data ?? {};
      await _persistTokens(
        data['access_token'] as String,
        data['refresh_token'] as String,
      );
      final userJson = data['user'] as Map<String, dynamic>?;
      final user = userJson != null ? _userFromJson(userJson) : await _fetchMe();
      state = AuthState(user: user);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _extractError(e));
      return false;
    }
  }

  Future<bool> register({
    required String fullName,
    required String email,
    required String password,
    String? city,
    String? phone,
    String? inviteCode,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'full_name': fullName.trim(),
          'email': email.trim(),
          'password': password,
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (inviteCode != null && inviteCode.trim().isNotEmpty)
            'invite_code': inviteCode.trim(),
        },
      );
      final data = res.data ?? {};
      await _persistTokens(
        data['access_token'] as String,
        data['refresh_token'] as String,
      );
      final userJson = data['user'] as Map<String, dynamic>?;
      final user = userJson != null ? _userFromJson(userJson) : await _fetchMe();
      state = AuthState(user: user);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _extractError(e));
      return false;
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email.trim(), 'password': password},
      );
      final data = res.data ?? {};
      await _persistTokens(
        data['access_token'] as String,
        data['refresh_token'] as String,
      );
      final userJson = data['user'] as Map<String, dynamic>?;
      final user = userJson != null ? _userFromJson(userJson) : await _fetchMe();
      state = AuthState(user: user);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _extractError(e));
      return false;
    }
  }

  Future<bool> updateProfile({
    String? fullName,
    String? city,
    String? phone,
  }) async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.patch<Map<String, dynamic>>(
        '/auth/me',
        data: {
          if (fullName != null) 'full_name': fullName.trim(),
          if (city != null) 'city': city.trim(),
          if (phone != null) 'phone': phone.trim(),
        },
      );
      if (res.data != null) {
        state = state.copyWith(user: _userFromJson(res.data!));
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<UserProfile> _fetchMe() async {
    final dio = ref.read(dioProvider);
    final res = await dio.get<Map<String, dynamic>>('/auth/me');
    return _userFromJson(res.data ?? {});
  }

  Future<void> logout() async {
    await _clearTokens();
    state = const AuthState();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
