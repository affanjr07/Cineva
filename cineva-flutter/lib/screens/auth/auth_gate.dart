import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_service.dart';
import '../../stores/bookmark_store.dart';
import '../../stores/chat_store.dart';
import '../../stores/search_history_store.dart';
import '../../stores/watch_history_store.dart';
import '../../widgets/movie_recommendations.dart';
import 'auth_unavailable_screen.dart';
import 'login_screen.dart';
import 'reset_password_screen.dart';

/// Keeps the authenticated app and the auth flow in sync with the Supabase
/// session. Persisted sessions are restored before `runApp` is called.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.authenticated});

  final Widget authenticated;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  Session? _session;
  bool _recoveringPassword = false;
  StreamSubscription<AuthState>? _subscription;

  @override
  void initState() {
    super.initState();
    _session = AuthService.instance.currentSession;
    if (_session != null) {
      AuthService.instance.refreshProfile();
    }
    _subscription = AuthService.instance.authStateChanges?.listen(
      (state) {
        if (!mounted) return;
        final prevUserId = _session?.user.id;
        final nextUserId = state.session?.user.id;
        if (prevUserId != nextUserId) {
          _clearUserStores();
        }
        setState(() {
          _session = state.session;
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _recoveringPassword = true;
          } else if (state.session == null) {
            _recoveringPassword = false;
          }
        });
        if (state.session != null) {
          AuthService.instance.refreshProfile();
        }
      },
      onError: (Object _) {
        // Keep the last known session if the auth stream reports a transient
        // network error. A later event will update it again.
      },
    );
  }

  void _clearUserStores() {
    AuthService.instance.clearCachedProfile();
    BookmarkStore.instance.reset();
    WatchHistoryStore.instance.reset();
    ChatStore.instance.reset();
    SearchHistoryStore.instance.reset();
    MovieRecommendations.clearCache();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.instance.isReady) {
      return AuthUnavailableScreen(
        message: AuthService.instance.configurationIssue,
      );
    }

    final session = _session;
    final Widget child;
    if (_recoveringPassword && session != null) {
      child = ResetPasswordScreen(
        key: const ValueKey('auth-recovery'),
        isRecovery: true,
        onCompleted: () {
          if (mounted) setState(() => _recoveringPassword = false);
        },
      );
    } else if (session == null) {
      child = const LoginScreen(key: ValueKey('auth-login'));
    } else {
      child = KeyedSubtree(
        key: ValueKey('auth-app-${session.user.id}'),
        child: widget.authenticated,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: child,
    );
  }
}
