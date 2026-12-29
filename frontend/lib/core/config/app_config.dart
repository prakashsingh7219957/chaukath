/// Runtime configuration read via `--dart-define`.
/// Clearly separates Phase 1 mock mode from live FastAPI backend mode.
abstract final class AppConfig {
  static const String appName = 'Chaukath';
  static const String tagline = 'From Inspiration to Reality.';

  /// Set `--dart-define=USE_MOCK_DATA=false` once connected to the live backend.
  static const bool useMockData = bool.fromEnvironment(
    'USE_MOCK_DATA',
    defaultValue: true,
  );

  /// FastAPI base URL (`--dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1` for Android emulator).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000/api/v1',
  );

  /// Staff-only flag to show B2B partner/seller onboarding inside the app.
  /// Hidden (`false`) in consumer builds to keep the buyer journey clutter-free.
  static const bool enablePartnerOnboarding = bool.fromEnvironment(
    'ENABLE_PARTNER_ONBOARDING',
    defaultValue: false,
  );
}
