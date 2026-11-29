import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/user_store_helper.dart';

class BookmarkItem {
  final String id;
  final String title;
  final String posterImg;
  final String type;

  const BookmarkItem({
    required this.id,
    required this.title,
    required this.posterImg,
    required this.type,
  });

  Map<String, String> toJson() => {
    'id': id,
    'title': title,
    'posterImg': posterImg,
    'type': type,
  };

  static BookmarkItem fromJson(Map<String, dynamic> json) => BookmarkItem(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    posterImg: json['posterImg'] as String? ?? '',
    type: json['type'] as String? ?? 'movie',
  );

  static BookmarkItem fromRow(Map<String, dynamic> row) => BookmarkItem(
    id: row['item_id'] as String? ?? '',
    title: row['title'] as String? ?? '',
    posterImg: row['poster_img'] as String? ?? '',
    type: row['type'] as String? ?? 'movie',
  );
}

class BookmarkStore extends ChangeNotifier {
  BookmarkStore._();

  static final BookmarkStore instance = BookmarkStore._();

  static const _key = '@cineva_my_list';
  static const _syncedKey = '@cineva_my_list_synced';

  List<BookmarkItem> _items = [];
  bool _loaded = false;
  String? _loadedUserId;

  List<BookmarkItem> get items => List.unmodifiable(_items);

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
            .map(BookmarkItem.fromJson)
            .toList();
      }
    } catch (_) {}

    _loaded = true;
    notifyListeners();

    await _syncFromRemote(uid);
  }

  Future<void> _syncFromRemote(String? uid) async {
    final synced = await UserStoreHelper.syncRemoteList<BookmarkItem>(
      label: 'bookmarks.load',
      userId: uid,
      syncedKey: _syncedKey,
      localItems: _items,
      fetchRows: (client, userId) => client
          .from('bookmarks')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false),
      fromRow: BookmarkItem.fromRow,
      pushLocal: (client, userId, items) => client.from('bookmarks').upsert(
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

  Map<String, dynamic> _rowPayload(String userId, BookmarkItem item) => {
    'user_id': userId,
    'item_id': item.id,
    'title': item.title,
    'poster_img': item.posterImg,
    'type': item.type,
  };

  Future<void> _persist([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserStoreHelper.scopedKey(_key, userId ?? _loadedUserId),
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> add(BookmarkItem item) async {
    _items.removeWhere((e) => e.id == item.id);
    _items.insert(0, item);
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('bookmarks.upsert', (client, userId) async {
      await client
          .from('bookmarks')
          .upsert(_rowPayload(userId, item), onConflict: 'user_id,item_id');
    });
  }

  Future<void> remove(String id) async {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('bookmarks.delete', (client, userId) async {
      await client
          .from('bookmarks')
          .delete()
          .eq('user_id', userId)
          .eq('item_id', id);
    });
  }

  bool isInList(String id) => _items.any((e) => e.id == id);

  Future<void> toggle(BookmarkItem item) async {
    if (isInList(item.id)) {
      await remove(item.id);
    } else {
      await add(item);
    }
  }
}
