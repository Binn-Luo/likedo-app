import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Immutable identity token used to reject asynchronous work from an old
/// authentication session, including rapid A → B → A account switches.
@immutable
class AuthSessionSnapshot {
  const AuthSessionSnapshot({
    required this.userId,
    required this.revision,
  });

  final String userId;
  final int revision;
}

class AuthService extends ChangeNotifier {
  AuthService._() {
    if (AppConfig.supabaseConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.signedIn ||
              state.event == AuthChangeEvent.signedOut) {
            _sessionRevision++;
          }
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _passwordRecoveryPending = true;
          } else if (state.event == AuthChangeEvent.signedOut) {
            _passwordRecoveryPending = false;
          }
          notifyListeners();
        },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Supabase auth state stream error: $error');
        },
      );
    }
  }

  static final AuthService instance = AuthService._();

  StreamSubscription<AuthState>? _authSubscription;
  bool _passwordRecoveryPending = false;
  int _sessionRevision = 0;

  bool get isPasswordRecoveryPending => _passwordRecoveryPending;

  bool get isConfigured => AppConfig.supabaseConfigured;

  User? get currentUser =>
      isConfigured ? Supabase.instance.client.auth.currentUser : null;

  bool get isSignedIn => currentUser != null;

  /// Captures the current authenticated identity and its auth-event revision.
  /// A later auth event invalidates this snapshot even if the user ID returns
  /// to the same value (for example, A → B → A).
  AuthSessionSnapshot get sessionSnapshot {
    final userId = currentUser?.id;
    if (userId == null) {
      throw StateError('An authenticated session is required.');
    }
    return AuthSessionSnapshot(userId: userId, revision: _sessionRevision);
  }

  bool isCurrentSession(AuthSessionSnapshot snapshot) {
    return snapshot.revision == _sessionRevision &&
        currentUser?.id == snapshot.userId;
  }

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

  Future<void> requestPasswordReset(String email) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.resetPasswordForEmail(
      email,
      redirectTo: AppConfig.authCallback,
    );
  }

  Future<void> updatePassword(String password) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(password: password),
    );
  }

  void completePasswordRecovery() {
    if (!_passwordRecoveryPending) return;
    _passwordRecoveryPending = false;
    notifyListeners();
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
