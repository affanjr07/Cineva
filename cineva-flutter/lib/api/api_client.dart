import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import '../services/app_config.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Object? cause;

  const ApiException(this.message, {this.statusCode, this.cause});

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({String? baseUrl, this.httpClient})
    : _explicitBaseUrl = baseUrl;

  final String? _explicitBaseUrl;
  final http.Client? httpClient;

  static const _timeout = Duration(seconds: 15);

  String get baseUrl {
    final explicit = _explicitBaseUrl?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit.replaceAll(RegExp(r'/+$'), '');
    }
    return AppConfig.instance.resolvedApiUrl;
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, String>? queryParameters,
    Duration? timeout,
  }) async {
    final uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: queryParameters);
    final client = httpClient ?? http.Client();
    final ownsClient = httpClient == null;
    try {
      final res = await client
          .get(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'bypass-tunnel-reminder': 'true',
              'ngrok-skip-browser-warning': 'true',
            },
          )
          .timeout(timeout ?? _timeout);
      return _decodeResponse(path, res);
    } on ApiException {
      rethrow;
    } on TimeoutException catch (e) {
      debugPrint('API Timeout GET $path: $e');
      throw ApiException(
        'Koneksi ke server melebihi batas waktu. Coba lagi.',
        cause: e,
      );
    } on SocketException catch (e) {
      debugPrint('API Network GET $path: $e');
      throw ApiException(
        'Tidak dapat terhubung ke server ($baseUrl). Periksa koneksi atau alamat server.',
        cause: e,
      );
    } on http.ClientException catch (e) {
      debugPrint('API Client GET $path: $e');
      throw ApiException(
        'Gagal menghubungi server ($baseUrl). Periksa jaringan kamu.',
        cause: e,
      );
    } catch (e) {
      debugPrint('API Error GET $path: $e');
      throw ApiException('Terjadi kesalahan saat memuat data.', cause: e);
    } finally {
      if (ownsClient) client.close();
    }
  }

  Future<dynamic> postJson(
    String path, {
    Object? body,
    Duration? timeout,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final client = httpClient ?? http.Client();
    final ownsClient = httpClient == null;
    try {
      final res = await client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'bypass-tunnel-reminder': 'true',
              'ngrok-skip-browser-warning': 'true',
            },
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(timeout ?? const Duration(seconds: 45));
      return _decodeResponse(path, res);
    } on ApiException {
      rethrow;
    } on TimeoutException catch (e) {
      debugPrint('API Timeout POST $path: $e');
      throw ApiException(
        'Permintaan ke server melebihi batas waktu. Coba lagi.',
        cause: e,
      );
    } on SocketException catch (e) {
      debugPrint('API Network POST $path: $e');
      throw ApiException(
        'Tidak dapat terhubung ke server ($baseUrl).',
        cause: e,
      );
    } on http.ClientException catch (e) {
      debugPrint('API Client POST $path: $e');
      throw ApiException(
        'Gagal menghubungi server ($baseUrl).',
        cause: e,
      );
    } catch (e) {
      debugPrint('API Error POST $path: $e');
      throw ApiException('Terjadi kesalahan saat mengirim data.', cause: e);
    } finally {
      if (ownsClient) client.close();
    }
  }

  dynamic _decodeResponse(String path, http.Response res) {
    final raw = utf8.decode(res.bodyBytes).trim();
    dynamic decoded;
    if (raw.isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } catch (e) {
        if (res.statusCode >= 400) {
          throw ApiException(
            'Server mengembalikan error (${res.statusCode}).',
            statusCode: res.statusCode,
            cause: e,
          );
        }
        throw ApiException(
          'Respons server tidak valid untuk $path.',
          statusCode: res.statusCode,
          cause: e,
        );
      }
    }

    if (res.statusCode >= 400) {
      String? serverMsg;
      if (decoded is Map<String, dynamic>) {
        serverMsg = (decoded['error'] ?? decoded['message']) as String?;
      }
      throw ApiException(
        serverMsg?.trim().isNotEmpty == true
            ? serverMsg!.trim()
            : 'Server mengembalikan error (${res.statusCode}).',
        statusCode: res.statusCode,
      );
    }

    return decoded;
  }

  Future<dynamic> _get(
    String path, {
    Map<String, String>? queryParameters,
  }) => getJson(path, queryParameters: queryParameters);
}

class ConfigApi {
  ConfigApi(this._client);

  final ApiClient _client;

  Future<void> syncRemoteConfig() async {
    try {
      final data = await _client.getJson(
        '/config',
        timeout: const Duration(seconds: 6),
      );
      if (data is Map<String, dynamic>) {
        await AppConfig.instance.applyRemoteConfig(data);
      }
    } catch (_) {}
  }
}

class MoviesApi {
  MoviesApi(this._client);

  final ApiClient _client;

  Future<List<Movie>> getMovies({int page = 0}) async {
    final data = await _client._get(
      '/movies',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getPopularMovies({int page = 0}) async {
    final data = await _client._get(
      '/popular/movies',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getRecentReleaseMovies({int page = 0}) async {
    final data = await _client._get(
      '/recent-release/movies',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getTopRatedMovies({int page = 0}) async {
    final data = await _client._get(
      '/top-rated/movies',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<MovieDetails> getMovieDetails(String id) async {
    final data = await _client._get('/movies/$id');
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Detail film tidak tersedia.');
    }
    return MovieDetails.fromJson(data);
  }

  Future<List<StreamSource>> getMovieStreams(String id) async {
    final data = await _client._get('/movies/$id/streams');
    return _streamList(data);
  }

  Future<List<DownloadLink>> getMovieDownloads(String id) async {
    final data = await _client._get('/movies/$id/download');
    return _downloadList(data);
  }
}

class SeriesApi {
  SeriesApi(this._client);

  final ApiClient _client;

  Future<List<Movie>> getSeries({int page = 0}) async {
    final data = await _client._get(
      '/series',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getPopularSeries({int page = 0}) async {
    final data = await _client._get(
      '/popular/series',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getRecentReleaseSeries({int page = 0}) async {
    final data = await _client._get(
      '/recent-release/series',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getTopRatedSeries({int page = 0}) async {
    final data = await _client._get(
      '/top-rated/series',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<SeriesDetails> getSeriesDetails(String id) async {
    final data = await _client._get('/series/$id');
    if (data is! Map<String, dynamic>) {
      throw const ApiException('Detail serial tidak tersedia.');
    }
    return SeriesDetails.fromJson(data);
  }

  Future<List<StreamSource>> getSeriesStreams(
    String id, {
    int season = 1,
    int episode = 1,
  }) async {
    final data = await _client._get(
      '/series/$id/streams',
      queryParameters: {'season': '$season', 'episode': '$episode'},
    );
    return _streamList(data);
  }

  Future<List<DownloadLink>> getSeriesDownloads(
    String id, {
    int season = 1,
    int episode = 1,
  }) async {
    final data = await _client._get(
      '/series/$id/downloads',
      queryParameters: {'season': '$season', 'episode': '$episode'},
    );
    return _downloadList(data);
  }
}

class SearchApi {
  SearchApi(this._client);

  final ApiClient _client;

  Future<List<SearchResult>> search(String title) async {
    if (title.trim().isEmpty) return const [];
    final data = await _client._get(
      '/search/${Uri.encodeComponent(title.trim())}',
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(SearchResult.fromJson)
        .toList();
  }
}

class CatalogApi {
  CatalogApi(this._client);

  final ApiClient _client;

  Future<List<Genre>> getGenres() async {
    final data = await _client._get('/genres');
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Genre.fromJson).toList();
  }

  Future<List<Movie>> getMoviesByGenre(String genre, {int page = 0}) async {
    final data = await _client._get(
      '/genres/$genre',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Country>> getCountries() async {
    final data = await _client._get('/countries');
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Country.fromJson)
        .toList();
  }

  Future<List<Movie>> getMoviesByCountry(String country, {int page = 0}) async {
    final data = await _client._get(
      '/countries/$country',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Year>> getYears() async {
    final data = await _client._get('/years');
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Year.fromJson).toList();
  }

  Future<List<Movie>> getMoviesByYear(String year, {int page = 0}) async {
    final data = await _client._get(
      '/years/$year',
      queryParameters: {'page': '$page'},
    );
    return _movieList(data);
  }

  Future<List<Movie>> getSimilarByGenres(
    List<String> genres, {
    required String excludeId,
    int limit = 10,
  }) async {
    if (genres.isEmpty) return const [];
    final param = genres.first.trim().toLowerCase().replaceAll(' ', '-');
    if (param.isEmpty) return const [];
    try {
      final list = await getMoviesByGenre(param);
      return list
          .where((m) => m.id.isNotEmpty && m.id != excludeId)
          .take(limit)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

List<Movie> _movieList(dynamic data) {
  if (data is! List) return const [];
  return data.whereType<Map<String, dynamic>>().map(Movie.fromJson).toList();
}

List<StreamSource> _streamList(dynamic data) {
  if (data is! List) return const [];
  return data
      .whereType<Map<String, dynamic>>()
      .map(StreamSource.fromJson)
      .toList();
}

List<DownloadLink> _downloadList(dynamic data) {
  if (data is! List) return const [];
  return data
      .whereType<Map<String, dynamic>>()
      .map(DownloadLink.fromJson)
      .toList();
}
