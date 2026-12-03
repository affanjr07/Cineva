import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

enum AuthStatus { unconfigured, ready, failed }

/// Small singleton wrapper around Supabase Auth and `public.profiles`.
///
/// Passwords are handled entirely by Supabase Auth. The app never stores or
/// reads password hashes itself.
class AuthService extends ChangeNotifier {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const resetRedirectUrl = 'cineva://reset-callback';

  AuthStatus _status = AuthStatus.unconfigured;
  SupabaseClient? _client;
  String? _configurationIssue;
  String? _profileFullName;
  String? _profileUserId;

  bool get isReady => _status == AuthStatus.ready;
  String? get configurationIssue => _configurationIssue;
  SupabaseClient? get client => _status == AuthStatus.ready ? _client : null;

  Session? get currentSession => _client?.auth.currentSession;
  User? get currentUser => currentSession?.user;
  Stream<AuthState>? get authStateChanges => _client?.auth.onAuthStateChange;

  String get displayName {
    final profileName = _profileUserId == currentUser?.id
        ? (_profileFullName?.trim() ?? '')
        : '';
    if (profileName.isNotEmpty) return profileName;

    final metadataName = currentUser?.userMetadata?['full_name'];
    final name = metadataName?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;

    final email = currentUser?.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    return 'Cineva user';
  }

  void clearCachedProfile() {
    _profileFullName = null;
    _profileUserId = null;
    notifyListeners();
  }

  Future<void> initialize() async {
    if (_client != null) return;

    if (!SupabaseConfig.isConfigured) {
      _status = AuthStatus.unconfigured;
      _configurationIssue =
          'Supabase is not configured yet. Add SUPABASE_URL and '
          'SUPABASE_PUBLISHABLE_KEY to .env, then restart the app.';
      return;
    }

    final cleanUrl = SupabaseConfig.cleanUrl;
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      _status = AuthStatus.failed;
      _configurationIssue =
          'SUPABASE_URL is invalid. Use the Project URL from Supabase.';
      return;
    }

    try {
      await Supabase.initialize(
        url: cleanUrl,
        publishableKey: SupabaseConfig.clientKey,
      );
      _client = Supabase.instance.client;
      _status = AuthStatus.ready;
      _configurationIssue = null;
    } catch (error) {
      _status = AuthStatus.failed;
      _configurationIssue = 'Supabase could not be initialized: $error';
    }
  }

  Future<void> refreshProfile() async {
    final client = _client;
    final user = currentUser;
    if (client == null || user == null) {
      clearCachedProfile();
      return;
    }
    try {
      final row = await client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      if (currentUser?.id != user.id) return;
      _profileUserId = user.id;
      _profileFullName = row?['full_name'] as String?;
      notifyListeners();
    } catch (_) {
      // Keep metadata fallback if profiles table query fails or is offline.
    }
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _requireClient().auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<AuthResponse> register({
    required String fullName,
    required String email,
    required String password,
  }) {
    return _requireClient().auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  Future<void> resetPassword({required String email}) {
    return _requireClient().auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: resetRedirectUrl,
    );
  }

  Future<void> updateProfile({required String fullName}) async {
    final client = _requireClient();
    final user = currentUser;
    if (user == null) {
      throw StateError('No signed-in user.');
    }
    final trimmed = fullName.trim();
    await client.auth.updateUser(
      UserAttributes(data: {'full_name': trimmed}),
    );
    await client.from('profiles').upsert({
      'id': user.id,
      'full_name': trimmed,
    });
    _profileUserId = user.id;
    _profileFullName = trimmed;
    notifyListeners();
  }

  Future<void> updatePassword({required String newPassword}) async {
    await _requireClient().auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  Future<void> signOut() async {
    clearCachedProfile();
    await _requireClient().auth.signOut();
  }

  SupabaseClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase Auth is not initialized.');
    }
    return client;
  }

  String friendlyError(Object error) {
    if (error is AuthException) {
      switch (error.code) {
        case 'invalid_credentials':
          return 'Email or password is incorrect.';
        case 'email_not_confirmed':
          return 'Please confirm your email before signing in.';
        case 'user_already_exists':
        case 'email_exists':
          return 'An account with this email already exists.';
        case 'weak_password':
          return 'That password is too weak. Use at least 8 characters.';
        case 'email_address_invalid':
          return 'Enter a valid email address.';
        case 'over_email_send_rate_limit':
          return 'Too many emails were sent. Please try again later.';
        case 'same_password':
          return 'New password must be different from your current password.';
      }

      if (error.message.toLowerCase().contains('invalid login credentials')) {
        return 'Email or password is incorrect.';
      }
      if (error is AuthRetryableFetchException) {
        return 'Cannot reach Supabase. Check your internet connection.';
      }
      if (error.message.trim().isNotEmpty) return error.message;
    }

    return 'Something went wrong. Please try again.';
  }
}
