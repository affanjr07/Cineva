import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../services/app_config.dart';
import '../stores/bookmark_store.dart';
import '../stores/watch_history_store.dart';
import '../theme/app_theme.dart';
import '../utils/share_helper.dart';
import '../widgets/cinema_ui.dart';
import '../widgets/genre_chip.dart';
import '../widgets/media_sources.dart';
import '../widgets/movie_row.dart';
import '../widgets/player_screen.dart';
import '../widgets/rating_badge.dart';
import '../widgets/states.dart';
import '../widgets/trailer_player.dart';

class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({
    super.key,
    required this.id,
    this.poster,
    this.client,
  });

  final String id;
  final String? poster;
  final ApiClient? client;

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  late final ApiClient _client = widget.client ?? ApiClient();
  late final MoviesApi _movies = MoviesApi(_client);
  late final CatalogApi _catalog = CatalogApi(_client);

  MovieDetails? _movie;
  List<StreamSource> _streams = [];
  List<Movie> _similar = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      setState(() => _error = null);
      final results = await Future.wait([
        _movies.getMovieDetails(widget.id),
        _movies.getMovieStreams(widget.id).catchError((_) => <StreamSource>[]),
      ]);
      if (!mounted) return;
      final movie = results[0] as MovieDetails;
      setState(() {
        _movie = movie;
        _streams = results[1] as List<StreamSource>;
      });
      unawaited(_fetchSimilar(movie.genres));
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is ApiException
            ? e.message
            : 'Gagal memuat detail film.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchSimilar(List<String> genres) async {
    final items = await _catalog.getSimilarByGenres(
      genres,
      excludeId: widget.id,
    );
    if (mounted && items.isNotEmpty) {
      setState(() => _similar = items);
    }
  }

  String get _heroPoster => widget.poster ?? _movie?.posterImg ?? '';

  Future<void> _watch() async {
    final movie = _movie;
    if (movie == null) return;
    WatchHistoryStore.instance.addItem(
      WatchHistoryItem(
        id: movie.id,
        title: movie.title,
        posterImg: _heroPoster,
        type: 'movie',
      ),
    );
    var urls = _streams;
    if (urls.isEmpty) {
      try {
        urls = await _movies.getMovieStreams(movie.id);
        if (mounted) setState(() => _streams = urls);
      } catch (_) {
        urls = [];
      }
    }
    _openPlayer(urls, movie.id, isSeries: false);
  }

  void _openPlayer(
    List<StreamSource> urls,
    String id, {
    required bool isSeries,
  }) {
    final movie = _movie;
    final p2p = urls
        .where((s) => s.provider.toLowerCase().contains('p2p'))
        .toList();
    final target = p2p.isNotEmpty
        ? p2p.first
        : (urls.isNotEmpty ? urls.first : null);
    final pageUrl = AppConfig.instance.pageUrlFor(id, isSeries: isSeries);
    final savedPos = WatchHistoryStore.instance.itemFor(id)?.positionSeconds ?? 0;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          url: target?.url ?? pageUrl,
          page: target != null ? pageUrl : null,
          mediaId: id,
          title: movie?.title,
          type: isSeries ? 'series' : 'movie',
          initialPositionSeconds: savedPos,
        ),
      ),
    );
  }

  void _selectStream(StreamSource stream) {
    final movie = _movie;
    if (movie == null) return;
    final savedPos =
        WatchHistoryStore.instance.itemFor(movie.id)?.positionSeconds ?? 0;
    WatchHistoryStore.instance.addItem(
      WatchHistoryItem(
        id: movie.id,
        title: movie.title,
        posterImg: _heroPoster,
        type: 'movie',
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          url: stream.url,
          page: AppConfig.instance.pageUrlFor(movie.id, isSeries: false),
          mediaId: movie.id,
          title: movie.title,
          type: 'movie',
          initialPositionSeconds: savedPos,
        ),
      ),
    );
  }

  void _openDownloads() {
    final movie = _movie;
    if (movie == null) return;
    showDownloadsSheet(
      context: context,
      title: movie.title,
      loader: () => _movies.getMovieDownloads(movie.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: const LoadingState(label: 'Memuat detail film'),
      );
    }
    if (_error != null || _movie == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: ErrorState(
          message: _error ?? 'Film tidak ditemukan.',
          onRetry: _fetch,
        ),
      );
    }

    final movie = _movie!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final heroHeight = math.min(screenWidth * 1.06, 460.0);
    final inList = BookmarkStore.instance.isInList(movie.id);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                SizedBox(
                  width: screenWidth,
                  height: heroHeight,
                  child: Hero(
                    tag: 'poster-${movie.id}',
                    child: CachedNetworkImage(
                      imageUrl: _heroPoster,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => const PosterFallback(iconSize: 44),
                      errorWidget: (_, _, _) =>
                          const PosterFallback(iconSize: 44),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x99000000),
                          Color(0x00000000),
                          Color(0xB3050B14),
                          AppColors.background,
                        ],
                        stops: [0, 0.34, 0.78, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + AppSpacing.sm,
                  left: AppSpacing.lg,
                  child: CinemaIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + AppSpacing.sm,
                  right: AppSpacing.lg,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CinemaIconButton(
                        icon: Icons.share_outlined,
                        tooltip: 'Bagikan',
                        onPressed: () => shareTitleInfo(
                          context,
                          title: movie.title,
                          type: movie.type,
                          extra: movie.genres.take(3).join(' · '),
                          url: AppConfig.instance.pageUrlFor(
                            movie.id,
                            isSeries: movie.type == 'series',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _SaveButton(
                        active: inList,
                        onTap: () async {
                          await BookmarkStore.instance.toggle(
                            BookmarkItem(
                              id: movie.id,
                              title: movie.title,
                              posterImg: _heroPoster,
                              type: movie.type,
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  bottom: AppSpacing.xxl,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          TypeBadge(
                            label: movie.type == 'series' ? 'Serial' : 'Film',
                          ),
                          if (movie.quality.isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.sm),
                            TypeBadge(
                              label: movie.quality,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        movie.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.h1.copyWith(
                          fontSize: 34,
                          letterSpacing: -1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.huge,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metaRow(movie),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    children: [
                      Expanded(
                        child: ListenableBuilder(
                          listenable: WatchHistoryStore.instance,
                          builder: (context, _) {
                            final saved =
                                WatchHistoryStore.instance.itemFor(movie.id);
                            final hasResume =
                                saved != null && saved.positionSeconds > 5;
                            return FilledButton.icon(
                              onPressed: _watch,
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 23,
                              ),
                              label: Text(
                                hasResume
                                    ? 'Lanjutkan (${saved.formattedPosition})'
                                    : 'Putar sekarang',
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(48, 56),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.lg,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      DownloadActionButton(onTap: _openDownloads),
                      const SizedBox(width: AppSpacing.sm),
                      _SaveAction(
                        active: inList,
                        onTap: () async {
                          await BookmarkStore.instance.toggle(
                            BookmarkItem(
                              id: movie.id,
                              title: movie.title,
                              posterImg: _heroPoster,
                              type: movie.type,
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                  if (_streams.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Pilih server', eyebrow: 'STREAMING'),
                    ..._streams.map(
                      (stream) => StreamSourceTile(
                        stream: stream,
                        onTap: () => _selectStream(stream),
                      ),
                    ),
                  ],
                  if (movie.trailerUrl.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Trailer resmi', eyebrow: 'TONTON'),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: TrailerPlayer(url: movie.trailerUrl),
                    ),
                  ],
                  if (movie.genres.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Genre'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: movie.genres
                          .map((g) => GenreChip(label: g))
                          .toList(),
                    ),
                  ],
                  if (movie.synopsis.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Sinopsis'),
                    Text(movie.synopsis, style: _detailStyle()),
                  ],
                  if (movie.directors.isNotEmpty ||
                      movie.casts.isNotEmpty ||
                      movie.countries.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Detail'),
                    _InfoPanel(
                      rows: [
                        if (movie.directors.isNotEmpty)
                          ('Sutradara', movie.directors.join(', ')),
                        if (movie.casts.isNotEmpty)
                          ('Pemeran', movie.casts.join(', ')),
                        if (movie.countries.isNotEmpty)
                          ('Negara', movie.countries.join(', ')),
                      ],
                    ),
                  ],
                  if (_similar.isNotEmpty)
                    MovieRow(
                      title: 'Tontonan serupa',
                      eyebrow: 'REKOMENDASI',
                      data: _similar,
                      topGap: AppSpacing.xxxl,
                      horizontalPadding: 0,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaRow(MovieDetails movie) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (movie.rating.isNotEmpty)
          RatingBadge(rating: movie.rating, medium: true),
        if (movie.releaseDate.isNotEmpty) _MetaPill(label: movie.releaseDate),
        if (movie.duration.isNotEmpty) _MetaPill(label: movie.duration),
      ],
    );
  }

  TextStyle _detailStyle() =>
      AppType.body.copyWith(color: AppColors.textSecondary, height: 1.62);

  Widget _section(String title, {String? eyebrow}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SectionTitle(title: title, eyebrow: eyebrow),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        label,
        style: AppType.bodySmall.copyWith(
          color: AppColors.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) ...[const Divider(height: AppSpacing.xxl)],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  child: Text(
                    rows[i].$1.toUpperCase(),
                    style: AppType.caption.copyWith(
                      fontSize: 9,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    rows[i].$2,
                    style: AppType.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: active ? 'Hapus dari Daftar Saya' : 'Tambah ke Daftar Saya',
      child: Tooltip(
        message: active ? 'Hapus dari Daftar Saya' : 'Tambah ke Daftar Saya',
        child: Material(
          color: active ? AppColors.primary : const Color(0x66050B14),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: active
                      ? AppColors.primarySoft.withValues(alpha: 0.3)
                      : Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Icon(
                active ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                color: AppColors.text,
                size: 21,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SaveAction extends StatelessWidget {
  const _SaveAction({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: active ? 'Hapus dari Daftar Saya' : 'Tambah ke Daftar Saya',
      child: Material(
        color: active
            ? AppColors.primary.withValues(alpha: 0.14)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: active
                    ? AppColors.primary.withValues(alpha: 0.52)
                    : AppColors.border,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              active ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: active ? AppColors.primarySoft : AppColors.textSecondary,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}
