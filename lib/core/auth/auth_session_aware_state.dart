import 'package:flutter/widgets.dart';

import 'auth_service.dart';

/// Standard lifecycle contract for widgets that hold account-scoped state.
///
/// The mixin subscribes to identity changes once, updates its snapshot before
/// notifying the feature, and unregisters automatically on dispose. Feature
/// widgets should clear private state and invalidate request generations in
/// [onAuthSessionChanged].
mixin AuthSessionAwareState<T extends StatefulWidget> on State<T> {
  late AuthSessionSnapshot _authSessionSnapshot;
  VoidCallback? _removeAuthSessionListener;

  AuthSessionSnapshot get authSessionSnapshot => _authSessionSnapshot;

  bool isCurrentAuthSession(AuthSessionSnapshot snapshot) =>
      AuthService.instance.isCurrentSession(snapshot);

  @override
  void initState() {
    super.initState();
    _authSessionSnapshot = AuthService.instance.sessionSnapshot;
    _removeAuthSessionListener =
        AuthService.instance.addSessionListener(_handleAuthSessionChanged);
  }

  void _handleAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    _authSessionSnapshot = AuthService.instance.sessionSnapshot;
    onAuthSessionChanged(change);
  }

  /// Override to synchronously clear account-owned state and invalidate
  /// pending requests. Do not start network work from this callback.
  void onAuthSessionChanged(AuthSessionChange change) {}

  @override
  void dispose() {
    _removeAuthSessionListener?.call();
    _removeAuthSessionListener = null;
    super.dispose();
  }
}
