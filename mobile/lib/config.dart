/// Build-time settings, passed with:  flutter run --dart-define-from-file=env.json
/// (copy env.example.json to env.json and fill it in).
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The *publishable* key (safe in the app; row-level security protects the data).
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static const backendUrl = String.fromEnvironment('BACKEND_URL', defaultValue: 'http://10.0.2.2:5000');

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
