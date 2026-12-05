import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cineva_flutter/api/api_client.dart';
import 'package:cineva_flutter/api/groq_client.dart';
import 'package:cineva_flutter/screens/ai_screen.dart';
import 'package:cineva_flutter/screens/home_screen.dart';
import 'package:cineva_flutter/screens/movie_detail_screen.dart';
import 'package:cineva_flutter/screens/my_list_screen.dart';
import 'package:cineva_flutter/screens/search_screen.dart';
import 'package:cineva_flutter/screens/series_detail_screen.dart';
import 'package:cineva_flutter/stores/bookmark_store.dart';
import 'package:cineva_flutter/stores/chat_store.dart';
import 'package:cineva_flutter/stores/search_history_store.dart';
import 'package:cineva_flutter/stores/watch_history_store.dart';
import 'package:cineva_flutter/theme/app_theme.dart';
import 'package:cineva_flutter/utils/avatar_helper.dart';
import 'package:cineva_flutter/widgets/continue_watching_row.dart';
import 'package:cineva_flutter/widgets/movie_recommendations.dart';
import 'package:cineva_flutter/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapApp(Widget home) {
  return MaterialApp(theme: buildAppTheme(), home: home);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    BookmarkStore.instance.reset();
    WatchHistoryStore.instance.reset();
    ChatStore.instance.reset();
    SearchHistoryStore.instance.reset();
    MovieRecommendations.clearCache();
    GroqClient.testClient = null;
    await BookmarkStore.instance.load();
    await WatchHistoryStore.instance.load();
    await ChatStore.instance.load();
    await SearchHistoryStore.instance.load();
  });

  tearDown(() {
    GroqClient.testClient = null;
    MovieRecommendations.clearCache();
  });

  testWidgets('HomeScreen renders sections, recommendations, and error retry state', (
    tester,
  ) async {
    var shouldFail = true;
    final mockHttp = MockClient((request) async {
      if (shouldFail) {
        throw const SocketException('Offline');
      }
      if (request.url.path == '/ai/recommendations') {
        return http.Response(jsonEncode({'titles': ['Interstellar']}), 200);
      }
      if (request.url.path.startsWith('/search/')) {
        return http.Response(
          jsonEncode([
            {
              '_id': 'interstellar-2014',
              'title': 'Interstellar',
              'type': 'movie',
              'posterImg': '',
              'url': '',
              'genres': ['sci-fi'],
              'directors': [],
              'casts': [],
            },
          ]),
          200,
        );
      }
      if (request.url.path == '/popular/series') {
        return http.Response(
          jsonEncode([
            {
              '_id': 'loki-2021',
              'title': 'Loki',
              'type': 'series',
              'posterImg': '',
              'rating': '8.5',
              'url': '',
              'qualityResolution': '',
              'genres': ['sci-fi'],
            },
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode([
          {
            '_id': 'inception-2010',
            'title': 'Inception',
            'type': 'movie',
            'posterImg': '',
            'rating': '8.8',
            'url': '',
            'qualityResolution': 'HD',
            'genres': ['action'],
          },
        ]),
        200,
      );
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    GroqClient.testClient = client;

    await tester.pumpWidget(_wrapApp(HomeScreen(client: client)));
    await tester.pumpAndSettle();

    expect(find.text('Coba lagi'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Laut Bercerita'), findsWidgets);
    expect(find.text('Cari di katalog'), findsOneWidget);
    expect(find.text('Sedang tren'), findsOneWidget);
    expect(find.text('Film populer'), findsOneWidget);
    expect(find.text('Rating tertinggi'), findsOneWidget);
    expect(find.text('Serial populer'), findsOneWidget);
    expect(find.text('Inception'), findsWidgets);
  });

  testWidgets('SearchScreen filters mixed results by Film and Serial', (
    tester,
  ) async {
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/search/avengers') {
        return http.Response(
          jsonEncode([
            {
              '_id': 'avengers-2012',
              'title': 'The Avengers',
              'type': 'movie',
              'posterImg': '',
              'url': '',
              'genres': ['action'],
              'directors': [],
              'casts': [],
            },
            {
              '_id': 'avengers-animated-2013',
              'title': 'Avengers Assemble',
              'type': 'series',
              'posterImg': '',
              'url': '',
              'genres': ['animation'],
              'directors': [],
              'casts': [],
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    await tester.pumpWidget(
      _wrapApp(SearchScreen(initialQuery: 'avengers', client: client)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Semua (2)'), findsOneWidget);
    expect(find.text('Film (1)'), findsOneWidget);
    expect(find.text('Serial (1)'), findsOneWidget);
    expect(find.text('The Avengers'), findsOneWidget);
    expect(find.text('Avengers Assemble'), findsOneWidget);

    await tester.tap(find.text('Serial (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Avengers Assemble'), findsOneWidget);
    expect(find.text('The Avengers'), findsNothing);
  });

  testWidgets('AiScreen renders clickable title chips for recommended titles', (
    tester,
  ) async {
    final convId = ChatStore.instance.createConversation();
    await ChatStore.instance.addMessage(
      convId,
      const ChatMessageData(role: 'user', text: 'Rekomendasi sci-fi'),
    );
    await ChatStore.instance.addMessage(
      convId,
      const ChatMessageData(
        role: 'model',
        text: 'Tonton [[Interstellar]] — epik dan menyentuh!',
      ),
    );

    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_wrapApp(const AiScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Interstellar'), findsOneWidget);
    expect(find.bySemanticsLabel('Buka Interstellar di katalog'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('MovieDetailScreen shows Share button, resume label, and Tontonan serupa', (
    tester,
  ) async {
    await WatchHistoryStore.instance.addItem(
      const WatchHistoryItem(
        id: 'dune-2024',
        title: 'Dune: Part Two',
        posterImg: '',
        type: 'movie',
        positionSeconds: 125,
        durationSeconds: 3600,
      ),
    );

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/movies/dune-2024') {
        return http.Response(
          jsonEncode({
            '_id': 'dune-2024',
            'title': 'Dune: Part Two',
            'type': 'movie',
            'posterImg': '',
            'rating': '8.8',
            'quality': 'HD',
            'releaseDate': '2024',
            'synopsis': 'Kisah lanjutan Paul Atreides.',
            'duration': '2h 46m',
            'trailerUrl': '',
            'directors': ['Denis Villeneuve'],
            'countries': ['USA'],
            'casts': ['Timothee Chalamet'],
            'genres': ['sci-fi'],
          }),
          200,
        );
      }
      if (request.url.path == '/genres/sci-fi') {
        return http.Response(
          jsonEncode([
            {
              '_id': 'arrival-2016',
              'title': 'Arrival',
              'type': 'movie',
              'posterImg': '',
              'rating': '8.0',
              'url': '',
              'qualityResolution': 'HD',
              'genres': ['sci-fi'],
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });

    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    await tester.pumpWidget(
      _wrapApp(MovieDetailScreen(id: 'dune-2024', client: client)),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Bagikan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lanjutkan (2:05)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lanjutkan (2:05)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Tontonan serupa'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tontonan serupa'), findsOneWidget);
    expect(find.text('Arrival'), findsOneWidget);
  });

  testWidgets('SeriesDetailScreen restores watched episodes and ContinueWatchingRow shows progress', (
    tester,
  ) async {
    await WatchHistoryStore.instance.addItem(
      const WatchHistoryItem(
        id: 'dark-2017',
        title: 'Dark',
        posterImg: '',
        type: 'series',
        season: 1,
        episode: 2,
        positionSeconds: 90,
        durationSeconds: 3000,
        watchedEpisodes: ['S1E1', 'S1E2'],
      ),
    );

    final mockHttp = MockClient((request) async {
      if (request.url.path == '/series/dark-2017') {
        return http.Response(
          jsonEncode({
            '_id': 'dark-2017',
            'title': 'Dark',
            'type': 'series',
            'posterImg': '',
            'rating': '8.7',
            'status': 'Complete',
            'releaseDate': '2017',
            'synopsis': 'Misteri perjalanan waktu.',
            'duration': '60m',
            'trailerUrl': '',
            'directors': [],
            'countries': ['Germany'],
            'casts': [],
            'genres': ['sci-fi'],
            'seasons': [
              {'season': 1, 'totalEpisodes': 3},
            ],
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    });

    final semantics = tester.ensureSemantics();
    final client = ApiClient(baseUrl: 'http://example.test', httpClient: mockHttp);
    await tester.pumpWidget(
      _wrapApp(SeriesDetailScreen(id: 'dark-2017', client: client)),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Lanjutkan S1 E2 (1:30)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Lanjutkan S1 E2 (1:30)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Episode'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.bySemanticsLabel('Episode 1 (sudah ditonton)'), findsOneWidget);
    semantics.dispose();

    await tester.pumpWidget(
      _wrapApp(const Scaffold(body: ContinueWatchingRow())),
    );
    await tester.pumpAndSettle();
    expect(find.text('1:30 / 50:00'), findsOneWidget);
  });

  testWidgets('MyListScreen opens right-sliding account drawer without Supabase/Server API cards', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_wrapApp(const MyListScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Buka menu akun'));
    await tester.pumpAndSettle();

    expect(find.text('Profil Saya'), findsOneWidget);
    expect(find.text('Ubah nama'), findsOneWidget);
    expect(find.text('Kata sandi'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.text('Masuk dengan aman melalui Supabase'), findsNothing);
    expect(find.text('Server API'), findsNothing);

    await tester.tap(find.text('Ubah nama'));
    await tester.pumpAndSettle();

    expect(find.text('Ubah nama tampilan'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Rendy Baru');
    await tester.pump();
    await tester.tap(find.text('Batal'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Ubah nama tampilan'), findsNothing);
    semantics.dispose();
  });

  test('AvatarHelper encodes and decodes data URIs safely', () {
    final sample = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
    final encoded = AvatarHelper.encodeJpegDataUri(sample);
    expect(encoded, startsWith('data:image/jpeg;base64,'));
    expect(AvatarHelper.decodeDataUri(encoded), equals(sample));
    expect(AvatarHelper.decodeDataUri(null), isNull);
    expect(AvatarHelper.decodeDataUri('https://example.com/a.jpg'), isNull);
    expect(AvatarHelper.decodeDataUri('data:image/jpeg;base64,'), isNull);
    expect(AvatarHelper.decodeDataUri('data:image/jpeg;base64,%%%'), isNull);
  });

  testWidgets('UserAvatar renders decoded image or initial fallback', (
    tester,
  ) async {
    const oneByOnePng =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

    await tester.pumpWidget(
      _wrapApp(const Scaffold(body: Center(child: UserAvatar(initial: 'R')))),
    );
    expect(find.text('R'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.pumpWidget(
      _wrapApp(
        const Scaffold(
          body: Center(
            child: UserAvatar(initial: 'R', avatarUrl: oneByOnePng),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('MyListScreen avatar chooser opens and validates/cancels URL dialog', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapApp(const MyListScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Buka menu akun'));
    await tester.pumpAndSettle();

    expect(find.text('Foto profil'), findsOneWidget);
    await tester.tap(find.text('Foto profil'));
    await tester.pumpAndSettle();

    expect(find.text('Gunakan Tautan Foto'), findsOneWidget);
    await tester.tap(find.text('Gunakan Tautan Foto'));
    await tester.pumpAndSettle();

    expect(find.text('Tautan Foto Profil'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'ftp://invalid.test/a.jpg');
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(
      find.text('Gunakan URL diawali http:// atau https://'),
      findsOneWidget,
    );

    await tester.tap(find.text('Batal'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Tautan Foto Profil'), findsNothing);
  });
}
