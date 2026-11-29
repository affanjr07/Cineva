import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

/// Shared helpers for per-user local cache keys and optional Supabase cloud sync.
class UserStoreHelper {
  UserStoreHelper._();

  static String? get currentUserId => AuthService.instance.currentUser?.id;

  static SupabaseClient? get client {
    if (!AuthService.instance.isReady || currentUserId == null) return null;
    return AuthService.instance.client;
  }

  static String scopedKey(String baseKey, [String? userId]) {
    final id = userId ?? currentUserId ?? 'guest';
    return '${baseKey}_$id';
  }

  static Future<void> runRemote(
    String label,
    Future<void> Function(SupabaseClient client, String userId) action,
  ) async {
    final c = client;
    final uid = currentUserId;
    if (c == null || uid == null) return;
    try {
      await action(c, uid);
    } catch (error) {
      debugPrint('Supabase sync ($label) skipped: $error');
    }
  }

  /// Fetches remote rows for [userId]. If this is the first sync and remote is
  /// empty while [localItems] exist, pushes [localItems] to Supabase and
  /// returns null (local stays current). Otherwise returns remote items.
  static Future<List<T>?> syncRemoteList<T>({
    required String label,
    required String? userId,
    required String syncedKey,
    required List<T> localItems,
    required Future<List<dynamic>> Function(
      SupabaseClient client,
      String userId,
    )
    fetchRows,
    required T? Function(Map<String, dynamic> row) fromRow,
    required Future<void> Function(
      SupabaseClient client,
      String userId,
      List<T> items,
    )
    pushLocal,
  }) async {
    if (userId == null) return null;
    List<T>? replacement;

    await runRemote(label, (c, uid) async {
      if (uid != userId) return;
      final rows = await fetchRows(c, uid);
      if (currentUserId != uid) return;

      final prefs = await SharedPreferences.getInstance();
      final syncedFlag = scopedKey(syncedKey, uid);
      final hasSyncedBefore = prefs.getBool(syncedFlag) ?? false;
      final remoteItems = rows
          .whereType<Map<String, dynamic>>()
          .map(fromRow)
          .whereType<T>()
          .toList();

      if (remoteItems.isEmpty && localItems.isNotEmpty && !hasSyncedBefore) {
        await pushLocal(c, uid, localItems);
      } else {
        replacement = remoteItems;
      }

      await prefs.setBool(syncedFlag, true);
    });

    return replacement;
  }
}
