abstract final class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const appScheme = 'com.example.likedo';
  static const authCallback = 'com.example.likedo://login-callback';
  static const airwallexCheckoutEnabled =
      bool.fromEnvironment('AIRWALLEX_CHECKOUT_ENABLED', defaultValue: false);
  static bool get supabaseConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
