import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/user_store_helper.dart';

class WatchHistoryItem {
  final String id;
  final String title;
  final String posterImg;
  final String type;
  final int season;
  final int episode;
  final int watchedAt;
  final int positionSeconds;
  final int durationSeconds;
  final List<String> watchedEpisodes;

  const WatchHistoryItem({
    required this.id,
    required this.title,
    required this.posterImg,
    required this.type,
    this.season = 0,
    this.episode = 0,
    this.watchedAt = 0,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    this.watchedEpisodes = const [],
  });

  static String episodeKey(int season, int episode) => 'S${season}E$episode';

  bool hasWatchedEpisode(int s, int e) =>
      watchedEpisodes.contains(episodeKey(s, e));

  double get progressFraction {
    if (durationSeconds <= 0 || positionSeconds <= 0) return 0;
    return (positionSeconds / durationSeconds).clamp(0.0, 1.0);
  }

  String get formattedPosition => formatDuration(positionSeconds);
  String get formattedDuration => formatDuration(durationSeconds);

  static String formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '0:00';
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  WatchHistoryItem copyWith({
    String? id,
    String? title,
    String? posterImg,
    String? type,
    int? season,
    int? episode,
    int? watchedAt,
    int? positionSeconds,
    int? durationSeconds,
    List<String>? watchedEpisodes,
  }) {
    return WatchHistoryItem(
      id: id ?? this.id,
      title: title ?? this.title,
      posterImg: posterImg ?? this.posterImg,
      type: type ?? this.type,
      season: season ?? this.season,
      episode: episode ?? this.episode,
      watchedAt: watchedAt ?? this.watchedAt,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'posterImg': posterImg,
    'type': type,
    'season': season,
    'episode': episode,
    'watchedAt': watchedAt,
    'positionSeconds': positionSeconds,
    'durationSeconds': durationSeconds,
    'watchedEpisodes': watchedEpisodes,
  };

  static WatchHistoryItem fromJson(Map<String, dynamic> json) =>
      WatchHistoryItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        posterImg: json['posterImg'] as String? ?? '',
        type: json['type'] as String? ?? 'movie',
        season: (json['season'] as num?)?.toInt() ?? 0,
        episode: (json['episode'] as num?)?.toInt() ?? 0,
        watchedAt: (json['watchedAt'] as num?)?.toInt() ?? 0,
        positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
        watchedEpisodes: _stringList(json['watchedEpisodes']),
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
        positionSeconds: (row['position_seconds'] as num?)?.toInt() ?? 0,
        durationSeconds: (row['duration_seconds'] as num?)?.toInt() ?? 0,
        watchedEpisodes: _stringList(row['watched_episodes']),
      );

  static List<String> _stringList(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}

class WatchHistoryStore extends ChangeNotifier {
  WatchHistoryStore._();

  static final WatchHistoryStore instance = WatchHistoryStore._();

  static const _key = '@cineva_watch_history';
  static const _syncedKey = '@cineva_watch_history_synced';

  List<WatchHistoryItem> _items = [];
  bool _loaded = false;
  String? _loadedUserId;
  bool _remoteSupportsProgress = true;

  List<WatchHistoryItem> get items => List.unmodifiable(_items);

  WatchHistoryItem? itemFor(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void reset() {
    _items = [];
    _loaded = false;
    _loadedUserId = null;
    _remoteSupportsProgress = true;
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
    final previousById = {for (final item in _items) item.id: item};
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
      fromRow: (row) {
        final remote = WatchHistoryItem.fromRow(row);
        final local = previousById[remote.id];
        if (local == null) return remote;
        final sameEpisode =
            remote.type != 'series' ||
            (remote.season == local.season && remote.episode == local.episode);
        final mergedEpisodes = <String>{
          ...remote.watchedEpisodes,
          ...local.watchedEpisodes,
        }.toList();
        return remote.copyWith(
          positionSeconds: remote.positionSeconds > 0
              ? remote.positionSeconds
              : (sameEpisode ? local.positionSeconds : 0),
          durationSeconds: remote.durationSeconds > 0
              ? remote.durationSeconds
              : (sameEpisode ? local.durationSeconds : 0),
          watchedEpisodes: mergedEpisodes,
        );
      },
      pushLocal: (client, userId, items) => _upsertRows(client, userId, items),
    );
    if (synced != null && UserStoreHelper.currentUserId == uid) {
      _items = synced;
      await _persist(uid);
      notifyListeners();
    }
  }

  Map<String, dynamic> _baseRowPayload(String userId, WatchHistoryItem item) =>
      {
        'user_id': userId,
        'item_id': item.id,
        'title': item.title,
        'poster_img': item.posterImg,
        'type': item.type,
        'season': item.season,
        'episode': item.episode,
        'watched_at': item.watchedAt,
      };

  Map<String, dynamic> _rowPayload(String userId, WatchHistoryItem item) => {
    ..._baseRowPayload(userId, item),
    'position_seconds': item.positionSeconds,
    'duration_seconds': item.durationSeconds,
    'watched_episodes': item.watchedEpisodes,
  };

  Future<void> _upsertRows(
    SupabaseClient client,
    String userId,
    List<WatchHistoryItem> items,
  ) async {
    if (_remoteSupportsProgress) {
      try {
        await client
            .from('watch_history')
            .upsert(
              items.map((item) => _rowPayload(userId, item)).toList(),
              onConflict: 'user_id,item_id',
            );
        return;
      } on PostgrestException catch (e) {
        final msg = '${e.code ?? ''} ${e.message}'.toLowerCase();
        if (msg.contains('position_seconds') ||
            msg.contains('duration_seconds') ||
            msg.contains('watched_episodes') ||
            msg.contains('pgrst204') ||
            msg.contains('42703')) {
          _remoteSupportsProgress = false;
        } else {
          rethrow;
        }
      }
    }

    await client
        .from('watch_history')
        .upsert(
          items.map((item) => _baseRowPayload(userId, item)).toList(),
          onConflict: 'user_id,item_id',
        );
  }

  Future<void> _persist([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserStoreHelper.scopedKey(_key, userId ?? _loadedUserId),
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> addItem(WatchHistoryItem item) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = itemFor(item.id);
    final mergedEpisodes = <String>{
      ...?existing?.watchedEpisodes,
      ...item.watchedEpisodes,
      if (item.type == 'series' && item.season > 0 && item.episode > 0)
        WatchHistoryItem.episodeKey(item.season, item.episode),
    }.toList();

    final sameEpisode =
        existing != null &&
        (item.type != 'series' ||
            (existing.season == item.season &&
                existing.episode == item.episode));

    final entry = WatchHistoryItem(
      id: item.id,
      title: item.title,
      posterImg: item.posterImg,
      type: item.type,
      season: item.season,
      episode: item.episode,
      watchedAt: now,
      positionSeconds: item.positionSeconds > 0
          ? item.positionSeconds
          : (sameEpisode ? existing.positionSeconds : 0),
      durationSeconds: item.durationSeconds > 0
          ? item.durationSeconds
          : (sameEpisode ? existing.durationSeconds : 0),
      watchedEpisodes: mergedEpisodes,
    );
    _items.removeWhere((e) => e.id == item.id);
    _items.insert(0, entry);
    if (_items.length > 50) {
      _items = _items.take(50).toList();
    }
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('watch_history.upsert', (
      client,
      userId,
    ) async {
      await _upsertRows(client, userId, [entry]);
    });
  }

  Future<void> updateProgress({
    required String id,
    required int positionSeconds,
    required int durationSeconds,
    int? season,
    int? episode,
    bool syncRemote = false,
  }) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    final existing = _items[index];
    final nextSeason = season ?? existing.season;
    final nextEpisode = episode ?? existing.episode;
    final nextEpisodes = <String>{
      ...existing.watchedEpisodes,
      if (existing.type == 'series' && nextSeason > 0 && nextEpisode > 0)
        WatchHistoryItem.episodeKey(nextSeason, nextEpisode),
    }.toList();

    final clampedPosition = positionSeconds < 0 ? 0 : positionSeconds;
    final clampedDuration = durationSeconds < 0 ? 0 : durationSeconds;

    final updated = existing.copyWith(
      season: nextSeason,
      episode: nextEpisode,
      positionSeconds: clampedPosition,
      durationSeconds: clampedDuration > 0
          ? clampedDuration
          : existing.durationSeconds,
      watchedAt: DateTime.now().millisecondsSinceEpoch,
      watchedEpisodes: nextEpisodes,
    );

    _items[index] = updated;
    notifyListeners();
    await _persist();

    if (syncRemote) {
      await UserStoreHelper.runRemote('watch_history.progress', (
        client,
        userId,
      ) async {
        await _upsertRows(client, userId, [updated]);
      });
    }
  }

  Future<void> removeItem(String id) async {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('watch_history.delete', (
      client,
      userId,
    ) async {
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

    await UserStoreHelper.runRemote('watch_history.clear', (
      client,
      userId,
    ) async {
      await client.from('watch_history').delete().eq('user_id', userId);
    });
  }
}
