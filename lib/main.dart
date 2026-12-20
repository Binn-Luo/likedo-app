import 'package:airwallex_payment_flutter/airwallex.dart';
import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/likedo_app.dart';
import 'core/auth/auth_service.dart';
import 'core/config/app_config.dart';
import 'core/l10n/app_locale_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await appLocaleController.load();

  // LikeDo's server-side PaymentIntent endpoint defaults to Airwallex sandbox.
  // Production environment is selected only by an explicit release build define.
  const airwallexEnvironment = String.fromEnvironment(
    'AIRWALLEX_ENVIRONMENT',
    defaultValue: 'demo',
  );
  Airwallex.initialize(
    environment: airwallexEnvironment == 'production'
        ? Environment.production
        : Environment.demo,
    enableLogging: false,
  );

  if (AppConfig.supabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  // Subscribe immediately after Supabase.initialize. The SDK exchanges a
  // cold-start auth callback just after initialization completes, so waiting
  // until the router is first built can miss the passwordRecovery event.
  AuthService.instance;

  runApp(const LikeDoApp());
}
