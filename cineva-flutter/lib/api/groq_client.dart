import 'api_client.dart';

/// Single message turn exchanged with Cineva AI.
class ChatMessageData {
  final String role;
  final String text;

  const ChatMessageData({required this.role, required this.text});

  Map<String, dynamic> toJson() => {'role': role, 'text': text};

  factory ChatMessageData.fromJson(Map<String, dynamic> json) =>
      ChatMessageData(
        role: json['role'] as String? ?? 'model',
        text: json['text'] as String? ?? '',
      );
}

/// Client proxy ke backend `/ai/*` sehingga kunci Groq tetap aman di server.
class GroqClient {
  GroqClient._();

  static ApiClient? testClient;

  static Future<String> sendChatMessage(
    List<ChatMessageData> messages, {
    String? userName,
    ApiClient? client,
  }) async {
    final api = client ?? testClient ?? ApiClient();
    final data = await api.postJson(
      '/ai/chat',
      body: {
        'messages': messages.map((m) => m.toJson()).toList(),
        if (userName != null && userName.trim().isNotEmpty)
          'userName': userName.trim(),
      },
      timeout: const Duration(seconds: 45),
    );

    if (data is! Map<String, dynamic>) {
      throw const ApiException('Respons Cineva AI tidak valid.');
    }
    final reply = (data['reply'] as String?)?.trim() ?? '';
    if (reply.isEmpty) {
      throw const ApiException('Cineva AI mengembalikan respons kosong.');
    }
    return sanitizeReply(reply);
  }

  static String sanitizeReply(String text) {
    final noEmoji = text.replaceAll(
      RegExp(
        r'[\u{1F1E6}-\u{1F1FF}\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\uFE0E\uFE0F\u200D\u20E3]',
        unicode: true,
      ),
      '',
    );
    return noEmoji
        .split('\n')
        .map(
          (line) => line
              .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
              .replaceAll(RegExp(r' +([,.!?])'), r'$1')
              .trimRight(),
        )
        .join('\n')
        .trim();
  }

  static Future<List<String>> getRecommendedMovieTitles(
    String context, {
    ApiClient? client,
  }) async {
    final api = client ?? testClient ?? ApiClient();
    final data = await api.postJson(
      '/ai/recommendations',
      body: {'context': context},
      timeout: const Duration(seconds: 35),
    );

    if (data is! Map<String, dynamic>) {
      throw const ApiException('Respons rekomendasi AI tidak valid.');
    }
    final raw = data['titles'];
    if (raw is! List) return const [];
    return raw
        .whereType<String>()
        .map((t) => t.trim())
        .where((t) => t.length > 1)
        .take(8)
        .toList();
  }
}

typedef AiClient = GroqClient;
