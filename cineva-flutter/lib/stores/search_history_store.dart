import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/user_store_helper.dart';

class SearchHistoryStore extends ChangeNotifier {
  SearchHistoryStore._();

  static final SearchHistoryStore instance = SearchHistoryStore._();

  static const _key = '@cineva_search_history';
  static const _syncedKey = '@cineva_search_history_synced';
  static const _maxItems = 20;

  List<String> _items = [];
  bool _loaded = false;
  String? _loadedUserId;

  List<String> get items => List.unmodifiable(_items);

  void reset() {
    _items = [];
    _loaded = false;
    _loadedUserId = null;
    notifyListeners();
  }

  Future<void> load() async {
    final uid = UserStoreHelper.currentUserId;
    if (_loaded && _loadedUserId == uid) return;

    if (_loadedUserId != uid) {
      _items = [];
      _loaded = false;
      _loadedUserId = uid;
      notifyListeners();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserStoreHelper.scopedKey(_key, uid));
      if (raw != null) {
        _items = (jsonDecode(raw) as List).whereType<String>().toList();
      }
    } catch (_) {}

    _loaded = true;
    notifyListeners();

    await _syncFromRemote(uid);
  }

  Future<void> _syncFromRemote(String? uid) async {
    final synced = await UserStoreHelper.syncRemoteList<String>(
      label: 'search_history.load',
      userId: uid,
      syncedKey: _syncedKey,
      localItems: _items,
      fetchRows: (client, userId) => client
          .from('search_history')
          .select()
          .eq('user_id', userId)
          .order('searched_at', ascending: false)
          .limit(_maxItems),
      fromRow: (row) {
        final q = row['query'] as String? ?? '';
        return q.isEmpty ? null : q;
      },
      pushLocal: (client, userId, items) {
        final baseTime = DateTime.now().millisecondsSinceEpoch;
        return client.from('search_history').upsert(
              [
                for (var i = 0; i < items.length; i++)
                  {
                    'user_id': userId,
                    'query': items[i],
                    'searched_at': baseTime - i,
                  },
              ],
              onConflict: 'user_id,query',
            );
      },
    );
    if (synced != null && UserStoreHelper.currentUserId == uid) {
      _items = synced;
      await _persist(uid);
      notifyListeners();
    }
  }

  Future<void> _persist([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserStoreHelper.scopedKey(_key, userId ?? _loadedUserId),
      jsonEncode(_items),
    );
  }

  Future<void> add(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    _items.removeWhere((e) => e.toLowerCase() == trimmed.toLowerCase());
    _items.insert(0, trimmed);
    if (_items.length > _maxItems) {
      _items = _items.sublist(0, _maxItems);
    }
    notifyListeners();
    await _persist();

    final now = DateTime.now().millisecondsSinceEpoch;
    await UserStoreHelper.runRemote('search_history.upsert', (
      client,
      userId,
    ) async {
      await client
          .from('search_history')
          .upsert(
            {'user_id': userId, 'query': trimmed, 'searched_at': now},
            onConflict: 'user_id,query',
          );
    });
  }

  Future<void> remove(String query) async {
    _items.remove(query);
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('search_history.delete', (
      client,
      userId,
    ) async {
      await client
          .from('search_history')
          .delete()
          .eq('user_id', userId)
          .eq('query', query);
    });
  }

  Future<void> clear() async {
    _items = [];
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('search_history.clear', (
      client,
      userId,
    ) async {
      await client.from('search_history').delete().eq('user_id', userId);
    });
  }
}
