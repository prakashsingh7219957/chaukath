import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';

/// In-memory JWT token holder (never hardcoded or logged).
/// Swap backing store to `flutter_secure_storage` on Android/iOS builds.
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

final authTokensProvider = StateProvider<AuthTokens?>((ref) => null);

/// Shared Dio HTTP client with automatic Bearer JWT header injection
/// and transparent 401 -> `/auth/refresh` -> retry handling.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
      headers: {
        'Accept': 'application/json',
        // Prevents ngrok free-tier HTML interstitial if user switches tunnels later
        'ngrok-skip-browser-warning': 'true',
      },
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final tokens = ref.read(authTokensProvider);
        if (tokens != null &&
            tokens.accessToken.isNotEmpty &&
            !options.path.contains('/auth/login') &&
            !options.path.contains('/auth/register') &&
            !options.path.contains('/auth/refresh')) {
          options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
        }
        return handler.next(options);
      },
      onError: (error, handler) async {
        final statusCode = error.response?.statusCode;
        final request = error.requestOptions;
        final isAuthRoute = request.path.contains('/auth/');
        final alreadyRetried = request.extra['_retried'] == true;

        if (statusCode == 401 && !isAuthRoute && !alreadyRetried) {
          final tokens = ref.read(authTokensProvider);
          if (tokens != null && tokens.refreshToken.isNotEmpty) {
            try {
              final refreshDio = Dio(
                BaseOptions(baseUrl: AppConfig.apiBaseUrl),
              );
              final res = await refreshDio.post<Map<String, dynamic>>(
                '/auth/refresh',
                data: {'refresh_token': tokens.refreshToken},
              );
              final data = res.data;
              if (data != null &&
                  data['access_token'] is String &&
                  data['refresh_token'] is String) {
                final newTokens = AuthTokens(
                  accessToken: data['access_token'] as String,
                  refreshToken: data['refresh_token'] as String,
                );
                ref.read(authTokensProvider.notifier).state = newTokens;
                request.headers['Authorization'] =
                    'Bearer ${newTokens.accessToken}';
                request.extra['_retried'] = true;
                final retryResponse = await dio.fetch<dynamic>(request);
                return handler.resolve(retryResponse);
              }
            } catch (_) {
              ref.read(authTokensProvider.notifier).state = null;
            }
          }
        }
        return handler.next(error);
      },
    ),
  );

  return dio;
});
