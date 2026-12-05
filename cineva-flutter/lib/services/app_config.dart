import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan konfigurasi alamat server API (termasuk override untuk HP fisik)
/// serta domain upstream streaming yang diambil secara dinamis dari `/config`.
class AppConfig extends ChangeNotifier {
  AppConfig._();

  static final AppConfig instance = AppConfig._();

  static const _apiUrlPrefKey = '@cineva_api_base_url';
  static const _remoteConfigPrefKey = '@cineva_remote_config';

  static const _envApiUrl = String.fromEnvironment('API_URL');

  static const defaultLk21Url = 'https://tv13.lk21official.cc';
  static const defaultNdUrl = 'https://tv1.nontondrama.vip';
  static const defaultStreamReferer = 'https://tv13.lk21official.cc/';
  static const defaultNdReferer = 'https://tv1.nontondrama.vip/';
  static const List<String> defaultPlayerHosts = [
    'lk21official.cc',
    'lk21.de',
    'videonode.de',
    'nontondrama.vip',
    'nontondrama.my',
    'nontondrama.click',
    'lk21online.de',
  ];

  String? _customApiUrl;
  String _lk21Url = defaultLk21Url;
  String _ndUrl = defaultNdUrl;
  String _streamReferer = defaultStreamReferer;
  String _ndReferer = defaultNdReferer;
  List<String> _playerHostPatterns = defaultPlayerHosts;
  bool _loaded = false;

  bool get loaded => _loaded;
  String? get customApiUrl => _customApiUrl;

  String get lk21Url => _lk21Url;
  String get ndUrl => _ndUrl;
  String get streamReferer => _streamReferer;
  String get ndReferer => _ndReferer;
  List<String> get playerHostPatterns => List.unmodifiable(_playerHostPatterns);

  static String get defaultApiUrl {
    if (_envApiUrl.trim().isNotEmpty) {
      return _normalizeBaseUrl(_envApiUrl);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  String get resolvedApiUrl {
    final custom = _customApiUrl?.trim();
    if (custom != null && custom.isNotEmpty) {
      return _normalizeBaseUrl(custom);
    }
    return defaultApiUrl;
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_apiUrlPrefKey);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        _customApiUrl = _normalizeBaseUrl(savedUrl);
      } else {
        _customApiUrl = null;
      }

      final rawRemote = prefs.getString(_remoteConfigPrefKey);
      if (rawRemote != null && rawRemote.isNotEmpty) {
        final decoded = jsonDecode(rawRemote);
        if (decoded is Map<String, dynamic>) {
          _applyRemoteMap(decoded);
        }
      }
    } catch (_) {}
    _loaded = true;
    notifyListeners();
  }

  Future<void> setCustomApiUrl(String? rawUrl) async {
    final normalized =
        rawUrl == null || rawUrl.trim().isEmpty ? null : _normalizeBaseUrl(rawUrl);
    _customApiUrl = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (normalized == null) {
        await prefs.remove(_apiUrlPrefKey);
      } else {
        await prefs.setString(_apiUrlPrefKey, normalized);
      }
    } catch (_) {}
  }

  Future<void> applyRemoteConfig(Map<String, dynamic> data) async {
    _applyRemoteMap(data);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _remoteConfigPrefKey,
        jsonEncode({
          'lk21Url': _lk21Url,
          'ndUrl': _ndUrl,
          'streamReferer': _streamReferer,
          'ndReferer': _ndReferer,
          'playerHostPatterns': _playerHostPatterns,
        }),
      );
    } catch (_) {}
  }

  void _applyRemoteMap(Map<String, dynamic> data) {
    final lk21 = (data['lk21Url'] as String?)?.trim() ?? '';
    if (lk21.isNotEmpty) _lk21Url = _normalizeBaseUrl(lk21);

    final nd = (data['ndUrl'] as String?)?.trim() ?? '';
    if (nd.isNotEmpty) _ndUrl = _normalizeBaseUrl(nd);

    final ref = (data['streamReferer'] as String?)?.trim() ?? '';
    if (ref.isNotEmpty) {
      _streamReferer = ref.endsWith('/') ? ref : '$ref/';
    } else if (lk21.isNotEmpty) {
      _streamReferer = '$_lk21Url/';
    }

    final ndRef = (data['ndReferer'] as String?)?.trim() ?? '';
    if (ndRef.isNotEmpty) {
      _ndReferer = ndRef.endsWith('/') ? ndRef : '$ndRef/';
    } else if (nd.isNotEmpty) {
      _ndReferer = '$_ndUrl/';
    }

    final hosts = data['playerHostPatterns'];
    if (hosts is List) {
      final parsed = hosts
          .whereType<String>()
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) {
        _playerHostPatterns = parsed;
      }
    }
  }

  String pageUrlFor(String id, {required bool isSeries}) {
    final cleanId = id.replaceAll(RegExp(r'^/+'), '');
    final base = isSeries ? _ndUrl : _lk21Url;
    return '$base/$cleanId';
  }

  String refererForUrl(String url) {
    final lower = url.toLowerCase();
    final ndHost = Uri.tryParse(_ndUrl)?.host.toLowerCase() ?? '';
    if ((ndHost.isNotEmpty && lower.contains(ndHost)) ||
        lower.contains('nontondrama.') ||
        lower.contains('lk21online.')) {
      return _ndReferer;
    }
    return _streamReferer;
  }

  bool isAllowedPlayerUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.startsWith('data:') || lower.startsWith('blob:')) return true;
    final uri = Uri.tryParse(lower);
    final host = uri?.host ?? '';
    for (final pattern in _playerHostPatterns) {
      if (host.contains(pattern) || lower.contains(pattern)) {
        return true;
      }
    }
    for (final hostUrl in [_lk21Url, _ndUrl]) {
      final h = Uri.tryParse(hostUrl)?.host.toLowerCase() ?? '';
      if (h.isNotEmpty && host.contains(h)) return true;
    }
    return lower.endsWith('.js') || lower.endsWith('.css');
  }
}
