import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Immutable identity/version pair captured when an account-scoped operation
/// starts. A result may update UI or local state only while this snapshot is
/// still current.
@immutable
class AuthSessionSnapshot {
  const AuthSessionSnapshot({
    required this.userId,
    required this.revision,
  });

  final String? userId;
  final int revision;

  bool matchesIdentity({
    required String? currentUserId,
    required int currentRevision,
  }) =>
      userId == currentUserId && revision == currentRevision;

  bool matches({
    required String? currentUserId,
    required int currentRevision,
  }) =>
      userId != null && matchesIdentity(
        currentUserId: currentUserId,
        currentRevision: currentRevision,
      );
}

/// Emitted only when the authenticated user identity changes. Token refreshes
/// for the same user do not invalidate account-scoped work.
@immutable
class AuthSessionChange {
  const AuthSessionChange({
    required this.previousUserId,
    required this.currentUserId,
    required this.revision,
  });

  final String? previousUserId;
  final String? currentUserId;
  final int revision;

  bool get signedOut => currentUserId == null;
  bool get signedIn => currentUserId != null;
}

typedef AuthSessionListener = void Function(AuthSessionChange change);

/// Pure identity transition tracker used by AuthService.
/// Token refreshes for the same user do not advance the revision. Every
/// identity transition does, including A → guest → A, invalidating stale work.
class AuthSessionIdentityTracker {
  AuthSessionIdentityTracker({String? initialUserId})
      : _currentUserId = initialUserId;

  String? _currentUserId;
  int _revision = 0;

  String? get currentUserId => _currentUserId;
  int get revision => _revision;

  AuthSessionChange? update(String? nextUserId) {
    if (nextUserId == _currentUserId) return null;
    final previousUserId = _currentUserId;
    _currentUserId = nextUserId;
    _revision++;
    return AuthSessionChange(
      previousUserId: previousUserId,
      currentUserId: nextUserId,
      revision: _revision,
    );
  }
}

class AuthService extends ChangeNotifier {
  AuthService._() {
    _identityTracker = AuthSessionIdentityTracker(initialUserId: currentUser?.id);
    if (AppConfig.supabaseConfigured) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
        (state) {
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _passwordRecoveryPending = true;
          } else if (state.event == AuthChangeEvent.signedOut) {
            _passwordRecoveryPending = false;
          }
          _syncSessionIdentity();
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
  late final AuthSessionIdentityTracker _identityTracker;
  int _nextSessionListenerId = 0;
  final Map<int, AuthSessionListener> _sessionListeners = {};

  bool get isPasswordRecoveryPending => _passwordRecoveryPending;

  bool get isConfigured => AppConfig.supabaseConfigured;

  User? get currentUser =>
      isConfigured ? Supabase.instance.client.auth.currentUser : null;

  bool get isSignedIn => currentUser != null;

  /// Monotonically increases whenever the signed-in user ID changes.
  int get sessionRevision => _identityTracker.revision;

  /// Captures the current identity and revision for safe async work.
  AuthSessionSnapshot get sessionSnapshot => AuthSessionSnapshot(
        userId: currentUser?.id,
        revision: _identityTracker.revision,
      );

  bool isCurrentSession(AuthSessionSnapshot snapshot) =>
      snapshot.matches(
        currentUserId: currentUser?.id,
        currentRevision: _identityTracker.revision,
      );

  /// Checks identity/revision for both signed-in and guest public reads.
  /// Use [isCurrentSession] for private account-owned operations.
  bool isCurrentIdentity(AuthSessionSnapshot snapshot) =>
      snapshot.matchesIdentity(
        currentUserId: currentUser?.id,
        currentRevision: _identityTracker.revision,
      );

  /// Registers a single global account-lifecycle listener.
  ///
  /// The returned callback unregisters it. Listeners are invoked synchronously
  /// on identity changes so feature state can be invalidated before a new
  /// account's UI is rendered. Keep listeners lightweight and do not perform
  /// network requests inside them.
  VoidCallback addSessionListener(AuthSessionListener listener) {
    final id = _nextSessionListenerId++;
    _sessionListeners[id] = listener;
    return () => _sessionListeners.remove(id);
  }

  void _syncSessionIdentity() {
    final change = _identityTracker.update(currentUser?.id);
    if (change == null) return;
    // Iterate over a copy so listeners may safely unregister themselves.
    for (final listener in List<AuthSessionListener>.of(_sessionListeners.values)) {
      try {
        listener(change);
      } catch (error, stackTrace) {
        debugPrint('Auth session listener failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }

  Future<void> signInWithPassword(String email, String password) async {
    _requireConfiguration();
    await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    _syncSessionIdentity();
  }

  Future<AuthResponse> signUp(String email, String password) async {
    _requireConfiguration();
    final response = await Supabase.instance.client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: AppConfig.authCallback,
    );
    // When email confirmation is disabled, signUp can return an active
    // session immediately. Synchronize identity before the caller continues,
    // rather than relying solely on the auth stream's delivery timing.
    _syncSessionIdentity();
    return response;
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
    // Do not depend on stream scheduling for local state invalidation.
    _syncSessionIdentity();
  }

  void _requireConfiguration() {
    if (!isConfigured) {
      throw StateError('Supabase has not been configured.');
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _sessionListeners.clear();
    super.dispose();
  }
}
