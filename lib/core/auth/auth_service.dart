import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class AuthService extends ChangeNotifier {
  AuthService._() {
    if (AppConfig.supabaseConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
        (_) => notifyListeners(),
      );
    }
  }

  static final AuthService instance = AuthService._();

  StreamSubscription<AuthState>? _authSubscription;

  bool get isConfigured => AppConfig.supabaseConfigured;

  User? get currentUser =>
      isConfigured ? Supabase.instance.client.auth.currentUser : null;

  bool get isSignedIn => currentUser != null;

  Future<void> signInWithPassword(String email, String password) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  Future<AuthResponse> signUp(String email, String password) async {
    _requireConfiguration();
    return Supabase.instance.client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: AppConfig.authCallback,
    );
  }

  Future<void> signOut() async {
    _requireConfiguration();
    await Supabase.instance.client.auth.signOut();
  }

  void _requireConfiguration() {
    if (!isConfigured) {
      throw StateError('Supabase has not been configured.');
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
