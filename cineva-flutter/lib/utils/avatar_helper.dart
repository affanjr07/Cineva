import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Helper untuk memilih foto profil dari galeri Android secara native
/// serta mendekode data URI `data:image/...;base64,...`.
class AvatarHelper {
  AvatarHelper._();

  static const _channel = MethodChannel('com.cineva.app/media');
  static final Map<String, Uint8List> _decodedCache = {};

  static bool get supportsGalleryPicker =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Membuka pemilih gambar galeri native dan mengembalikan bytes JPEG
  /// berukuran terkompresi, atau `null` jika pengguna membatalkan.
  static Future<Uint8List?> pickFromGallery() async {
    if (!supportsGalleryPicker) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('pickProfilePhoto');
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Gagal membuka galeri.');
    }
  }

  static String encodeJpegDataUri(Uint8List bytes) =>
      'data:image/jpeg;base64,${base64Encode(bytes)}';

  static Uint8List? decodeDataUri(String? rawUrl) {
    final trimmed = rawUrl?.trim() ?? '';
    if (!trimmed.startsWith('data:image/')) return null;

    final cached = _decodedCache[trimmed];
    if (cached != null) return cached;

    final commaIndex = trimmed.indexOf(',');
    if (commaIndex == -1 || commaIndex >= trimmed.length - 1) return null;
    try {
      final bytes = base64Decode(trimmed.substring(commaIndex + 1));
      if (bytes.isEmpty) return null;
      if (_decodedCache.length >= 16) {
        _decodedCache.remove(_decodedCache.keys.first);
      }
      _decodedCache[trimmed] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }
}
