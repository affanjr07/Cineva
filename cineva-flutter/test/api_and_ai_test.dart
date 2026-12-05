import 'dart:convert';
import 'dart:io';

import 'package:cineva_flutter/api/api_client.dart';
import 'package:cineva_flutter/api/groq_client.dart';
import 'package:cineva_flutter/services/app_config.dart';
import 'package:cineva_flutter/widgets/chat_message_bubble.dart';
import 'package:cineva_flutter/widgets/player_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppConfig.instance.load();
    await AppConfig.instance.setCustomApiUrl(null);
  });

  test('ApiClient parses catalog responses and throws ApiException on errors', () async {
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/popular/movies') {
        return http.Response(
          jsonEncode([
            {
              '_id': 'dune-part-two-2024',
              'title': 'Dune: Part Two',
              'type': 'movie',
              'posterImg': '',
              'rating': '8.8',
              'url': 'http://test/movies/dune-part-two-2024',
              'qualityResolution': 'HD',
              'genres': ['sci-fi', 'adventure'],
            },
          ]),
          200,
        );
      }
      if (request.url.path == '/movies/missing-film') {
        return http.Response(jsonEncode({'error': 'Film gagal dimuat'}), 500);
      }
      return http.Response('null', 404);
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    final moviesApi = MoviesApi(client);

    final list = await moviesApi.getPopularMovies();
    expect(list, hasLength(1));
    expect(list.first.id, 'dune-part-two-2024');

    await expectLater(
      moviesApi.getMovieDetails('missing-film'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 500)
            .having((e) => e.message, 'message', 'Film gagal dimuat'),
      ),
    );
  });

  test('ApiClient turns SocketException into clear Indonesian ApiException', () async {
    final mockHttp = MockClient((_) async {
      throw const SocketException('Connection refused');
    });
    final client = ApiClient(baseUrl: 'http://192.168.1.99:8080', httpClient: mockHttp);

    await expectLater(
      SearchApi(client).search('Batman'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('Tidak dapat terhubung ke server'),
        ),
      ),
    );
  });

  test('ConfigApi updates AppConfig dynamically from /config endpoint', () async {
    final mockHttp = MockClient((request) async {
      expect(request.url.path, '/config');
      return http.Response(
        jsonEncode({
          'lk21Url': 'https://lk21-baru.example.org',
          'ndUrl': 'https://nd-baru.example.org',
          'streamReferer': 'https://lk21-baru.example.org/',
          'playerHostPatterns': ['lk21-baru.example.org'],
        }),
        200,
      );
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    await ConfigApi(client).syncRemoteConfig();

    expect(AppConfig.instance.lk21Url, 'https://lk21-baru.example.org');
    expect(AppConfig.instance.ndUrl, 'https://nd-baru.example.org');
    expect(AppConfig.instance.playerHostPatterns, contains('lk21-baru.example.org'));
  });

  test('GroqClient routes chat and recommendations via backend /ai endpoints', () async {
    final mockHttp = MockClient((request) async {
      final decoded = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.path == '/ai/chat') {
        expect(decoded['userName'], 'Rendy');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'reply':
                  'Halo Rendy! 👋 Coba tonton [[Interstellar]] dan [[Arrival]] malam ini! 🎬🍿',
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path == '/ai/recommendations') {
        return http.Response(
          jsonEncode({
            'titles': ['Interstellar', 'The Martian', 'Arrival'],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'error': 'GROQ_API_KEY belum ada'}), 503);
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);

    final reply = await GroqClient.sendChatMessage(
      const [ChatMessageData(role: 'user', text: 'Rekomendasi sci-fi')],
      userName: 'Rendy',
      client: client,
    );
    expect(reply, contains('[[Interstellar]]'));
    expect(reply, 'Halo Rendy! Coba tonton [[Interstellar]] dan [[Arrival]] malam ini!');

    final recs = await GroqClient.getRecommendedMovieTitles(
      'Pernah ditonton: Gravity',
      client: client,
    );
    expect(recs, ['Interstellar', 'The Martian', 'Arrival']);
  });

  test('ChatMessageBubble extracts unique titles and PlayerScreen detects streams', () {
    const raw =
        'Rekomendasi buat kamu: [[Spider-Man 2]] seru banget, dan coba [[Spider-Man 2]] atau [[The Dark Knight]]!';
    expect(
      ChatMessageBubble.extractTitles(raw),
      ['Spider-Man 2', 'The Dark Knight'],
    );
    expect(
      ChatMessageBubble.displayText(raw),
      'Rekomendasi buat kamu: Spider-Man 2 seru banget, dan coba Spider-Man 2 atau The Dark Knight!',
    );

    expect(
      PlayerScreen.isDirectVideoStream('https://cdn.example.com/master.m3u8?token=abc'),
      isTrue,
    );
    expect(
      PlayerScreen.isDirectVideoStream('https://cdn.example.com/video.mp4'),
      isTrue,
    );
    expect(
      PlayerScreen.isDirectVideoStream('https://videonode.de/iframe3/turbovip/xyz'),
      isFalse,
    );
    expect(
      PlayerScreen.isDirectVideoStream('blob:https://videonode.de/1234'),
      isFalse,
    );
  });
}
