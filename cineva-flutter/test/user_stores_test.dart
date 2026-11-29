import 'package:cineva_flutter/api/groq_client.dart';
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
  });

  test('UserStoreHelper scopes keys per userId cleanly', () {
    expect(UserStoreHelper.scopedKey('@cineva_my_list', 'user-a'), '@cineva_my_list_user-a');
    expect(UserStoreHelper.scopedKey('@cineva_my_list', 'user-b'), '@cineva_my_list_user-b');
    expect(UserStoreHelper.scopedKey('@cineva_my_list'), '@cineva_my_list_guest');
  });

  test('BookmarkStore persists locally and clears in-memory state on reset', () async {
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
  });

  test('WatchHistoryStore, ChatStore, and SearchHistoryStore clear state on reset', () async {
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
  });
}
