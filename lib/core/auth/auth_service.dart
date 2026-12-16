import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  bool get isConfigured => AppConfig.supabaseConfigured;
  User? get currentUser =>
      isConfigured ? Supabase.instance.client.auth.currentUser : null;
  bool get isSignedIn => currentUser != null;

  Stream<User?> get userChanges => isConfigured
      ? Supabase.instance.client.auth.onAuthStateChange
          .map((event) => event.session?.user)
          .distinct()
      : const Stream<User?>.empty();

  Future<void> signInWithPassword(String email, String password) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signUp(String email, String password) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.signUp(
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
}
