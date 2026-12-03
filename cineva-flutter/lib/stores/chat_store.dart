import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/groq_client.dart';
import '../services/user_store_helper.dart';

class ChatConversation {
  final String id;
  String title;
  final List<ChatMessageData> messages;
  final int createdAt;
  int updatedAt;

  ChatConversation({
    required this.id,
    required this.title,
    required this.messages,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'messages': messages.map((e) => e.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };

  factory ChatConversation.fromJson(Map<String, dynamic> json) =>
      ChatConversation(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Obrolan Baru',
        messages: (json['messages'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ChatMessageData.fromJson)
            .toList(),
        createdAt: json['createdAt'] as int? ?? 0,
        updatedAt: json['updatedAt'] as int? ?? 0,
      );

  factory ChatConversation.fromRow(Map<String, dynamic> row) =>
      ChatConversation(
        id: row['id'] as String? ?? '',
        title: row['title'] as String? ?? 'Obrolan Baru',
        messages: (row['messages'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ChatMessageData.fromJson)
            .toList(),
        createdAt: (row['created_at'] as num?)?.toInt() ?? 0,
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
      );
}

class ChatStore extends ChangeNotifier {
  ChatStore._();

  static final ChatStore instance = ChatStore._();

  static const _key = '@cineva_chat_history';
  static const _syncedKey = '@cineva_chat_history_synced';

  List<ChatConversation> _conversations = [];
  String? _currentConversationId;
  bool _loaded = false;
  String? _loadedUserId;

  List<ChatConversation> get conversations => List.unmodifiable(_conversations);

  String? get currentConversationId => _currentConversationId;

  ChatConversation? get currentConversation {
    if (_currentConversationId == null) return null;
    for (final c in _conversations) {
      if (c.id == _currentConversationId) return c;
    }
    return null;
  }

  bool get loaded => _loaded;

  void reset() {
    _conversations = [];
    _currentConversationId = null;
    _loaded = false;
    _loadedUserId = null;
    notifyListeners();
  }

  Future<void> load() async {
    final uid = UserStoreHelper.currentUserId;
    if (_loaded && _loadedUserId == uid) return;

    if (_loadedUserId != uid) {
      _conversations = [];
      _currentConversationId = null;
      _loaded = false;
      _loadedUserId = uid;
      notifyListeners();
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(UserStoreHelper.scopedKey(_key, uid));
      if (raw != null) {
        final list = jsonDecode(raw) as List;
        _conversations = list
            .whereType<Map<String, dynamic>>()
            .map(ChatConversation.fromJson)
            .toList();
      }
    } catch (_) {}

    _loaded = true;
    notifyListeners();

    await _syncFromRemote(uid);
  }

  Future<void> _syncFromRemote(String? uid) async {
    final synced = await UserStoreHelper.syncRemoteList<ChatConversation>(
      label: 'chat_conversations.load',
      userId: uid,
      syncedKey: _syncedKey,
      localItems: _conversations,
      fetchRows: (client, userId) => client
          .from('chat_conversations')
          .select()
          .eq('user_id', userId)
          .order('updated_at', ascending: false),
      fromRow: ChatConversation.fromRow,
      pushLocal: (client, userId, items) =>
          client.from('chat_conversations').upsert(
                items.map((c) => _rowPayload(userId, c)).toList(),
                onConflict: 'user_id,id',
              ),
    );
    if (synced != null && UserStoreHelper.currentUserId == uid) {
      _conversations = synced;
      if (_currentConversationId != null &&
          !_conversations.any((c) => c.id == _currentConversationId)) {
        _currentConversationId = null;
      }
      await _persist(uid);
      notifyListeners();
    }
  }

  Map<String, dynamic> _rowPayload(String userId, ChatConversation conv) => {
    'user_id': userId,
    'id': conv.id,
    'title': conv.title,
    'messages': conv.messages.map((e) => e.toJson()).toList(),
    'created_at': conv.createdAt,
    'updated_at': conv.updatedAt,
  };

  Future<void> _persist([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserStoreHelper.scopedKey(_key, userId ?? _loadedUserId),
      jsonEncode(_conversations.map((e) => e.toJson()).toList()),
    );
  }

  String createConversation() {
    final id = _generateId();
    final now = DateTime.now().millisecondsSinceEpoch;
    final conv = ChatConversation(
      id: id,
      title: 'Obrolan Baru',
      messages: [],
      createdAt: now,
      updatedAt: now,
    );
    _conversations.insert(0, conv);
    _currentConversationId = id;
    notifyListeners();
    _persist();

    UserStoreHelper.runRemote('chat_conversations.create', (
      client,
      userId,
    ) async {
      await client
          .from('chat_conversations')
          .upsert(_rowPayload(userId, conv), onConflict: 'user_id,id');
    });

    return id;
  }

  void setCurrentConversation(String? id) {
    _currentConversationId = id;
    notifyListeners();
  }

  Future<void> addMessage(
    String conversationId,
    ChatMessageData message,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    ChatConversation? updatedConv;
    _conversations = _conversations.map((conv) {
      if (conv.id != conversationId) return conv;
      final messages = [...conv.messages, message];
      var title = conv.title;
      if (conv.messages.isEmpty && message.role == 'user') {
        title = message.text.length > 50
            ? '${message.text.substring(0, 50)}...'
            : message.text;
      }
      updatedConv = ChatConversation(
        id: conv.id,
        title: title,
        messages: messages,
        createdAt: conv.createdAt,
        updatedAt: now,
      );
      return updatedConv!;
    }).toList();
    notifyListeners();
    await _persist();

    final convToSync = updatedConv;
    if (convToSync != null) {
      await UserStoreHelper.runRemote('chat_conversations.upsert', (
        client,
        userId,
      ) async {
        await client
            .from('chat_conversations')
            .upsert(_rowPayload(userId, convToSync), onConflict: 'user_id,id');
      });
    }
  }

  Future<void> deleteConversation(String id) async {
    _conversations = _conversations.where((c) => c.id != id).toList();
    if (_currentConversationId == id) {
      _currentConversationId = null;
    }
    notifyListeners();
    await _persist();

    await UserStoreHelper.runRemote('chat_conversations.delete', (
      client,
      userId,
    ) async {
      await client
          .from('chat_conversations')
          .delete()
          .eq('user_id', userId)
          .eq('id', id);
    });
  }

  static String _generateId() {
    final now = DateTime.now().millisecondsSinceEpoch.toString();
    final rand = DateTime.now().microsecondsSinceEpoch.toString();
    return '${now}_$rand';
  }
}
