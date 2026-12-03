import 'dart:convert';

import 'package:http/http.dart' as http;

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

/// Groq-only AI client used for Cineva AI chat and recommendations.
class GroqClient {
  GroqClient._();

  static const _groqApiKey = String.fromEnvironment('GROQ_API_KEY');
  static const _groqModel = String.fromEnvironment('GROQ_MODEL');

  static const _endpoint = 'https://api.groq.com/openai/v1/chat/completions';
  static const _defaultModel = 'openai/gpt-oss-120b';

  static bool get isConfigured => _groqApiKey.trim().isNotEmpty;

  static const _systemPrompt =
      'Kamu adalah Cineva AI, asisten film cerdas dan interaktif di aplikasi Cineva — aplikasi katalog film dan series Indonesia.\n'
      '\n'
      'TUGASMU:\n'
      '1. Merekomendasikan film/series sesuai mood, genre, topik (termasuk kata singkat seperti "superhero", "sedih", "mind blowing"), aktor, atau preferensi pengguna.\n'
      '2. Membantu pengguna menebak film/series yang mereka lupa judulnya lewat tanya-jawab interaktif.\n'
      '3. Menjawab pertanyaan seputar sinopsis, pemeran, urutan nonton, atau fakta film/series secara natural dengan mengingat konteks percakapan sebelumnya.\n'
      '\n'
      'ATURAN:\n'
      '- Jawab dalam Bahasa Indonesia yang santai, ramah, dan interaktif (boleh balas sapaan atau tanya balik jika permintaan masih umum).\n'
      '- Jika pengguna bertanya hal yang benar-benar di luar dunia film, series, drama, atau hiburan (misalnya coding, matematika, resep), tolak dengan ramah dan arahkan kembali ke topik tontonan.\n'
      '- JANGAN gunakan simbol bintang (**bold**) atau tanda pagar (#). Tuliskan judul film hanya dengan huruf kapital di awal kata.\n'
      '- Gunakan emoji singkat (🎬 ⭐ 🍿) secukupnya untuk membuat respons menarik.\n'
      '- Jangan mengarang — jika tidak yakin, sarankan film serupa yang kamu tahu.\n'
      '- Max 5 rekomendasi per respons. Setiap rekomendasi: judul + alasan singkat dalam 1 baris.\n'
      '- Jawab ringkas dan cepat (max 150 kata).';

  static String _buildSystemPrompt({String? userName}) {
    final trimmedName = userName?.trim() ?? '';
    final userContext =
        trimmedName.isNotEmpty &&
            trimmedName != 'Cineva user' &&
            trimmedName != 'Pengguna Cineva'
        ? '\nPENGGUNA:\n- Nama pengguna saat ini adalah "$trimmedName". Sapa atau sebut namanya secara natural saat cocok (misalnya saat menyapa balik atau membuka rekomendasi, seperti "Halo $trimmedName!" atau "Buat kamu $trimmedName..."), jangan berlebihan di setiap kalimat.\n'
        : '';
    return '$_systemPrompt$userContext';
  }

  static Future<String> sendChatMessage(
    List<ChatMessageData> messages, {
    String? userName,
  }) async {
    final apiKey = _groqApiKey.trim();
    if (apiKey.isEmpty) {
      throw Exception('Groq AI API key not configured. Add GROQ_API_KEY to .env');
    }

    final model = _groqModel.trim().isNotEmpty ? _groqModel.trim() : _defaultModel;

    final groqMessages = <Map<String, String>>[
      {'role': 'system', 'content': _buildSystemPrompt(userName: userName)},
      ...messages.map(
        (m) => {
          'role': m.role == 'user' ? 'user' : 'assistant',
          'content': m.text,
        },
      ),
    ];

    final res = await http
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'model': model,
            'messages': groqMessages,
            'temperature': 0.7,
            'max_tokens': 2048,
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (res.statusCode != 200) {
      throw Exception('Groq AI request failed (${res.statusCode}): ${res.body}');
    }

    final data = jsonDecode(utf8.decode(res.bodyBytes));
    final choices = data['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Groq returned empty response.');
    }

    final content = choices[0]?['message']?['content'] as String? ?? '';
    if (content.trim().isEmpty) {
      throw Exception('Groq returned empty response.');
    }

    return _stripMarkdown(content);
  }

  static String _stripMarkdown(String text) {
    return text
        .replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'$1')
        .replaceAll(RegExp(r'\*(.+?)\*'), r'$1')
        .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^>\s?', multiLine: true), '')
        .replaceAll(RegExp(r'`([^`]+)`'), r'$1')
        .trim();
  }

  static Future<List<String>> getRecommendedMovieTitles(String context) async {
    const prompt =
        'Pengguna pernah menonton / menyimpan ini di daftar mereka: "{{CONTEXT}}".\n'
        '\n'
        'Buat 8 rekomendasi yang SANGAT berkaitan dengan film yang sudah ditonton, urutan prioritas:\n'
        '1. Sekuel/prequel/bagian lanjutan dari film yang sama.\n'
        '2. Film dalam universe/alur yang sama.\n'
        '3. Film dengan genre & nuansa serupa.\n'
        '\n'
        'Jangan menyarankan film yang SUDAH ADA di daftar tontonan pengguna. '
        'Pastikan semua judul adalah film/series mainstream yang populer dan mudah ditemukan.\n'
        '\n'
        'PENTING: Balas HANYA dengan judul-judul, satu judul per baris, tanpa nomor, tanpa bintang, '
        'tanpa deskripsi, tanpa teks lain. Contoh:\n'
        'Spider-Man 2\n'
        'Spider-Man 3\n'
        'The Avengers\n'
        'Iron Man\n'
        'Captain America: The Winter Soldier';
    final message = ChatMessageData(
      role: 'user',
      text: prompt.replaceAll('{{CONTEXT}}', context),
    );
    final reply = await sendChatMessage([message]);
    return reply
        .split('\n')
        .map((l) => l.trim().replaceAll(RegExp(r'^[\d.\-•\s]+'), ''))
        .where((l) => l.length > 1)
        .take(8)
        .toList();
  }
}

typedef AiClient = GroqClient;
