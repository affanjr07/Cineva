import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/user_store_helper.dart';

class WatchHistoryItem {
  final String id;
  final String title;
  final String posterImg;
  final String type;
  final int season;
  final int episode;
  final int watchedAt;

  const WatchHistoryItem({
    required this.id,
    required this.title,
    required this.posterImg,
    required this.type,
    this.season = 0,
    this.episode = 0,
    this.watchedAt = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'posterImg': posterImg,
    'type': type,
    'season': season,
    'episode': episode,
    'watchedAt': watchedAt,
  };

  static WatchHistoryItem fromJson(Map<String, dynamic> json) =>
      WatchHistoryItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        posterImg: json['posterImg'] as String? ?? '',
        type: json['type'] as String? ?? 'movie',
        season: json['season'] as int? ?? 0,
        episode: json['episode'] as int? ?? 0,
        watchedAt: json['watchedAt'] as int? ?? 0,
      );

  static WatchHistoryItem fromRow(Map<String, dynamic> row) =>
      WatchHistoryItem(
        id: row['item_id'] as String? ?? '',
        title: row['title'] as String? ?? '',
        posterImg: row['poster_img'] as String? ?? '',
        type: row['type'] as String? ?? 'movie',
        season: (row['season'] as num?)?.toInt() ?? 0,
        episode: (row['episode'] as num?)?.toInt() ?? 0,
        watchedAt: (row['watched_at'] as num?)?.toInt() ?? 0,
      );
}

class WatchHistoryStore extends ChangeNotifier {
  WatchHistoryStore._();

  static final WatchHistoryStore instance = WatchHistoryStore._();

  static const _key = '@cineva_watch_history';
  static const _syncedKey = '@cineva_watch_history_synced';

  List<WatchHistoryItem> _items = [];
  bool _loaded = false;
  String? _loadedUserId;

  List<WatchHistoryItem> get items => List.unmodifiable(_items);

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
        final list = jsonDecode(raw) as List;
        _items = list
            .whereType<Map<String, dynamic>>()
            .map(WatchHistoryItem.fromJson)
            .toList();
      }
    } catch (_) {}

    _loaded = true;
    notifyListeners();

    await _syncFromRemote(uid);
  }

  Future<void> _syncFromRemote(String? uid) async {
    final synced = await UserStoreHelper.syncRemoteList<WatchHistoryItem>(
      label: 'watch_history.load',
      userId: uid,
      syncedKey: _syncedKey,
      localItems: _items,
      fetchRows: (client, userId) => client
          .from('watch_history')
          .select()
          .eq('user_id', userId)
          .order('watched_at', ascending: false)
          .limit(50),
      fromRow: WatchHistoryItem.fromRow,
      pushLocal: (client, userId, items) => client.from('watch_history').upsert(
            items.map((item) => _rowPayload(userId, item)).toList(),
            onConflict: 'user_id,item_id',
          ),
    );
    if (synced != null && UserStoreHelper.currentUserId == uid) {
      _items = synced;
      await _persist(uid);
      notifyListeners();
    }
  }

  Map<String, dynamic> _rowPayload(String userId, WatchHistoryItem item) => {
    'user_id': userId,
    'item_id': item.id,
    'title': item.title,
    'poster_img': item.posterImg,
    'type': item.type,
    'season': item.season,
    'episode': item.episode,
    'watched_at': item.watchedAt,
  };

  Future<void> _persist([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserStoreHelper.scopedKey(_key, userId ?? _loadedUserId),
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addItem(WatchHistoryItem item) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = WatchHistoryItem(
      id: item.id,
      title: item.title,
      posterImg: item.posterImg,
      type: item.type,
      season: item.season,
      episode: item.episode,
      watchedAt: now,
    );
    _items.removeWhere((e) => e.id == item.id);
    _items.insert(0, entry);
    if (_items.length > 50) {
      _items = _items.take(50).toList();
    }
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('watch_history.upsert', (client, userId) async {
      await client
          .from('watch_history')
          .upsert(_rowPayload(userId, entry), onConflict: 'user_id,item_id');
    });
  }

  Future<void> removeItem(String id) async {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('watch_history.delete', (client, userId) async {
      await client
          .from('watch_history')
          .delete()
          .eq('user_id', userId)
          .eq('item_id', id);
    });
  }

  Future<void> clearAll() async {
    _items.clear();
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('watch_history.clear', (client, userId) async {
      await client.from('watch_history').delete().eq('user_id', userId);
    });
  }
}
