import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/avatar_helper.dart';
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

  static const _avatarCachePrefix = '@cineva_avatar_';

  AuthStatus _status = AuthStatus.unconfigured;
  SupabaseClient? _client;
  String? _configurationIssue;
  String? _profileFullName;
  String? _profileAvatarUrl;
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
    return 'Pengguna Cineva';
  }

  String? get avatarUrl {
    final userId = currentUser?.id;
    if (userId != null && _profileUserId == userId) {
      final profileAvatar = _profileAvatarUrl?.trim() ?? '';
      if (profileAvatar.isNotEmpty) return profileAvatar;
    }
    final metadataAvatar = currentUser?.userMetadata?['avatar_url'];
    final fallback = metadataAvatar?.toString().trim() ?? '';
    return fallback.isNotEmpty ? fallback : null;
  }

  void clearCachedProfile() {
    _profileFullName = null;
    _profileAvatarUrl = null;
    _profileUserId = null;
    notifyListeners();
  }

  Future<void> _persistAvatarCache(String userId, String? url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = '$_avatarCachePrefix$userId';
      if (url == null || url.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, url.trim());
      }
    } catch (_) {}
  }

  Future<void> _loadLocalAvatarCache(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('$_avatarCachePrefix$userId')?.trim();
      if (currentUser?.id != userId) return;
      if (cached != null && cached.isNotEmpty && (_profileAvatarUrl ?? '').isEmpty) {
        _profileUserId = userId;
        _profileAvatarUrl = cached;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> initialize() async {
    if (_client != null) return;

    if (!SupabaseConfig.isConfigured) {
      _status = AuthStatus.unconfigured;
      _configurationIssue =
          'Supabase belum dikonfigurasi. Tambahkan SUPABASE_URL dan '
          'SUPABASE_PUBLISHABLE_KEY ke .env, lalu jalankan ulang aplikasi.';
      return;
    }

    final cleanUrl = SupabaseConfig.cleanUrl;
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      _status = AuthStatus.failed;
      _configurationIssue =
          'SUPABASE_URL tidak valid. Gunakan Project URL dari Supabase.';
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
      _configurationIssue = 'Gagal menginisialisasi Supabase: $error';
    }
  }

  Future<void> refreshProfile() async {
    final client = _client;
    final user = currentUser;
    if (client == null || user == null) {
      clearCachedProfile();
      return;
    }
    await _loadLocalAvatarCache(user.id);
    try {
      final row = await client
          .from('profiles')
          .select('full_name, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (currentUser?.id != user.id) return;
      _profileUserId = user.id;
      _profileFullName = row?['full_name'] as String?;
      final remoteAvatar = (row?['avatar_url'] as String?)?.trim();
      _profileAvatarUrl =
          (remoteAvatar != null && remoteAvatar.isNotEmpty) ? remoteAvatar : null;
      await _persistAvatarCache(user.id, _profileAvatarUrl);
      notifyListeners();
    } catch (_) {
      // Keep local/metadata fallback if profiles table query fails or is offline.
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
      throw StateError('Tidak ada pengguna yang sedang masuk.');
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

  Future<void> updateAvatarBytes(Uint8List jpegBytes) async {
    final dataUri = AvatarHelper.encodeJpegDataUri(jpegBytes);
    await updateAvatarUrl(dataUri);
  }

  Future<void> updateAvatarUrl(String? url) async {
    final client = _requireClient();
    final user = currentUser;
    if (user == null) {
      throw StateError('Tidak ada pengguna yang sedang masuk.');
    }
    final trimmed = url?.trim();
    final nextValue = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    final nameToKeep =
        _profileFullName?.trim().isNotEmpty == true ? _profileFullName!.trim() : displayName;

    await client.from('profiles').upsert({
      'id': user.id,
      'full_name': nameToKeep,
      'avatar_url': nextValue,
    });
    _profileUserId = user.id;
    _profileFullName = nameToKeep;
    _profileAvatarUrl = nextValue;
    await _persistAvatarCache(user.id, nextValue);
    notifyListeners();
  }

  Future<void> removeAvatar() => updateAvatarUrl(null);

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
      throw StateError('Supabase Auth belum diinisialisasi.');
    }
    return client;
  }

  String friendlyError(Object error) {
    if (error is AuthException) {
      switch (error.code) {
        case 'invalid_credentials':
          return 'Email atau kata sandi salah.';
        case 'email_not_confirmed':
          return 'Silakan konfirmasi email kamu sebelum masuk.';
        case 'user_already_exists':
        case 'email_exists':
          return 'Akun dengan email ini sudah terdaftar.';
        case 'weak_password':
          return 'Kata sandi terlalu lemah. Gunakan minimal 8 karakter.';
        case 'email_address_invalid':
          return 'Masukkan alamat email yang valid.';
        case 'over_email_send_rate_limit':
          return 'Terlalu banyak email dikirim. Coba lagi nanti.';
        case 'same_password':
          return 'Kata sandi baru harus berbeda dari kata sandi saat ini.';
      }

      if (error.message.toLowerCase().contains('invalid login credentials')) {
        return 'Email atau kata sandi salah.';
      }
      if (error is AuthRetryableFetchException) {
        return 'Tidak dapat terhubung ke Supabase. Periksa koneksi internet kamu.';
      }
      if (error.message.trim().isNotEmpty) return error.message;
    }

    return 'Terjadi kesalahan. Silakan coba lagi.';
  }
}
