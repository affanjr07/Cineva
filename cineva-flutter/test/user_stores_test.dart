import 'package:cineva_flutter/api/groq_client.dart';
import 'package:cineva_flutter/services/app_config.dart';
import 'package:cineva_flutter/services/user_store_helper.dart';
import 'package:cineva_flutter/stores/bookmark_store.dart';
import 'package:cineva_flutter/stores/chat_store.dart';
import 'package:cineva_flutter/stores/search_history_store.dart';
import 'package:cineva_flutter/stores/watch_history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    BookmarkStore.instance.reset();
    WatchHistoryStore.instance.reset();
    ChatStore.instance.reset();
    SearchHistoryStore.instance.reset();
    await AppConfig.instance.setCustomApiUrl(null);
  });

  test('UserStoreHelper scopes keys per userId cleanly', () {
    expect(
      UserStoreHelper.scopedKey('@cineva_my_list', 'user-a'),
      '@cineva_my_list_user-a',
    );
    expect(
      UserStoreHelper.scopedKey('@cineva_my_list', 'user-b'),
      '@cineva_my_list_user-b',
    );
    expect(
      UserStoreHelper.scopedKey('@cineva_my_list'),
      '@cineva_my_list_guest',
    );
  });

  test(
    'BookmarkStore persists locally and clears in-memory state on reset',
    () async {
      await BookmarkStore.instance.load();
      await BookmarkStore.instance.add(
        const BookmarkItem(
          id: 'test-1',
          title: 'Test Movie',
          posterImg: 'https://example.com/p.jpg',
          type: 'movie',
        ),
      );
      expect(BookmarkStore.instance.items, hasLength(1));

      BookmarkStore.instance.reset();
      expect(BookmarkStore.instance.items, isEmpty);

      await BookmarkStore.instance.load();
      expect(BookmarkStore.instance.items, hasLength(1));
      expect(BookmarkStore.instance.items.first.id, 'test-1');
    },
  );

  test(
    'WatchHistoryStore tracks positionSeconds, watchedEpisodes, and resets cleanly on new episode',
    () async {
      await WatchHistoryStore.instance.load();
      await WatchHistoryStore.instance.addItem(
        const WatchHistoryItem(
          id: 'series-1',
          title: 'Test Series',
          posterImg: '',
          type: 'series',
          season: 1,
          episode: 1,
        ),
      );
      await WatchHistoryStore.instance.updateProgress(
        id: 'series-1',
        positionSeconds: 125,
        durationSeconds: 600,
      );

      final first = WatchHistoryStore.instance.itemFor('series-1')!;
      expect(first.positionSeconds, 125);
      expect(first.durationSeconds, 600);
      expect(first.formattedPosition, '2:05');
      expect(first.formattedDuration, '10:00');
      expect(first.hasWatchedEpisode(1, 1), isTrue);
      expect(first.hasWatchedEpisode(1, 2), isFalse);

      // Resuming the same episode preserves saved positionSeconds.
      await WatchHistoryStore.instance.addItem(
        const WatchHistoryItem(
          id: 'series-1',
          title: 'Test Series',
          posterImg: '',
          type: 'series',
          season: 1,
          episode: 1,
        ),
      );
      expect(
        WatchHistoryStore.instance.itemFor('series-1')!.positionSeconds,
        125,
      );

      // Switching to episode 2 resets playback position while keeping watchedEpisodes.
      await WatchHistoryStore.instance.addItem(
        const WatchHistoryItem(
          id: 'series-1',
          title: 'Test Series',
          posterImg: '',
          type: 'series',
          season: 1,
          episode: 2,
        ),
      );
      final second = WatchHistoryStore.instance.itemFor('series-1')!;
      expect(second.positionSeconds, 0);
      expect(second.hasWatchedEpisode(1, 1), isTrue);
      expect(second.hasWatchedEpisode(1, 2), isTrue);

      // Backward compatibility when legacy row lacks new progress columns.
      final legacy = WatchHistoryItem.fromRow({
        'item_id': 'movie-1',
        'title': 'Legacy Film',
        'poster_img': '',
        'type': 'movie',
        'season': 0,
        'episode': 0,
        'watched_at': 123456,
      });
      expect(legacy.positionSeconds, 0);
      expect(legacy.durationSeconds, 0);
      expect(legacy.watchedEpisodes, isEmpty);
    },
  );

  test(
    'WatchHistoryStore, ChatStore, and SearchHistoryStore clear state on reset',
    () async {
      await WatchHistoryStore.instance.load();
      await WatchHistoryStore.instance.addItem(
        const WatchHistoryItem(
          id: 'series-1',
          title: 'Test Series',
          posterImg: '',
          type: 'series',
          season: 1,
          episode: 2,
        ),
      );
      expect(WatchHistoryStore.instance.items, hasLength(1));

      await ChatStore.instance.load();
      final convId = ChatStore.instance.createConversation();
      await ChatStore.instance.addMessage(
        convId,
        const ChatMessageData(role: 'user', text: 'Rekomendasi action'),
      );
      expect(ChatStore.instance.conversations, hasLength(1));

      await SearchHistoryStore.instance.load();
      await SearchHistoryStore.instance.add('Avengers');
      expect(SearchHistoryStore.instance.items, ['Avengers']);

      WatchHistoryStore.instance.reset();
      ChatStore.instance.reset();
      SearchHistoryStore.instance.reset();

      expect(WatchHistoryStore.instance.items, isEmpty);
      expect(ChatStore.instance.conversations, isEmpty);
      expect(ChatStore.instance.currentConversationId, isNull);
      expect(SearchHistoryStore.instance.items, isEmpty);
    },
  );

  test('AppConfig persists custom API URL and applies remote mirror config', () async {
    await AppConfig.instance.load();
    await AppConfig.instance.setCustomApiUrl('http://192.168.1.50:8080/');
    expect(AppConfig.instance.resolvedApiUrl, 'http://192.168.1.50:8080');

    await AppConfig.instance.applyRemoteConfig({
      'lk21Url': 'https://mirror-lk21.example.com/',
      'ndUrl': 'https://mirror-nd.example.com/',
      'streamReferer': 'https://mirror-lk21.example.com',
      'playerHostPatterns': ['mirror-lk21.example.com', 'videonode.de'],
    });
    expect(
      AppConfig.instance.pageUrlFor('batman-2022', isSeries: false),
      'https://mirror-lk21.example.com/batman-2022',
    );
    expect(
      AppConfig.instance.pageUrlFor('loki-2021', isSeries: true),
      'https://mirror-nd.example.com/loki-2021',
    );
    expect(
      AppConfig.instance.refererForUrl('https://mirror-nd.example.com/loki'),
      'https://mirror-nd.example.com/',
    );
    expect(
      AppConfig.instance.isAllowedPlayerUrl('https://mirror-lk21.example.com/play'),
      isTrue,
    );
  });
}
