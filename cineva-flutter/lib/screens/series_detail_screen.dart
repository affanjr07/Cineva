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

class SeriesDetailScreen extends StatefulWidget {
  const SeriesDetailScreen({
    super.key,
    required this.id,
    this.poster,
    this.initialSeason,
    this.initialEpisode,
    this.client,
  });

  final String id;
  final String? poster;
  final int? initialSeason;
  final int? initialEpisode;
  final ApiClient? client;

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  late final ApiClient _client = widget.client ?? ApiClient();
  late final SeriesApi _series = SeriesApi(_client);
  late final CatalogApi _catalog = CatalogApi(_client);

  SeriesDetails? _seriesData;
  bool _loading = true;
  String? _error;
  late int _selectedSeason;
  late int _selectedEpisode;
  bool _showStreams = false;
  List<StreamSource> _streams = [];
  List<Movie> _similar = [];

  @override
  void initState() {
    super.initState();
    final saved = WatchHistoryStore.instance.itemFor(widget.id);
    _selectedSeason =
        widget.initialSeason ??
        (saved != null && saved.season > 0 ? saved.season : 1);
    _selectedEpisode =
        widget.initialEpisode ??
        (saved != null && saved.episode > 0 ? saved.episode : 1);
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      setState(() => _error = null);
      final data = await _series.getSeriesDetails(widget.id);
      if (!mounted) return;
      setState(() => _seriesData = data);
      unawaited(_fetchSimilar(data.genres));
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is ApiException
            ? e.message
            : 'Gagal memuat detail serial.',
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

  (int season, int episode)? _nextEpisodeTarget() {
    final series = _seriesData;
    if (series == null || series.seasons.isEmpty) return null;
    final currentIdx = series.seasons.indexWhere(
      (s) => s.season == _selectedSeason,
    );
    if (currentIdx == -1) return null;
    final currentSeason = series.seasons[currentIdx];
    if (_selectedEpisode < currentSeason.totalEpisodes) {
      return (_selectedSeason, _selectedEpisode + 1);
    }
    if (currentIdx + 1 < series.seasons.length) {
      return (series.seasons[currentIdx + 1].season, 1);
    }
    return null;
  }

  Future<void> _playNextEpisode(int season, int episode) async {
    if (!mounted) return;
    setState(() {
      _selectedSeason = season;
      _selectedEpisode = episode;
      _showStreams = false;
      _streams = [];
    });
    await _watch();
  }

  String get _heroPoster => widget.poster ?? _seriesData?.posterImg ?? '';

  Future<void> _watch() async {
    final series = _seriesData;
    if (series == null) return;
    WatchHistoryStore.instance.addItem(
      WatchHistoryItem(
        id: series.id,
        title: series.title,
        posterImg: _heroPoster,
        type: 'series',
        season: _selectedSeason,
        episode: _selectedEpisode,
      ),
    );
    List<StreamSource> urls = [];
    try {
      urls = await _series.getSeriesStreams(
        series.id,
        season: _selectedSeason,
        episode: _selectedEpisode,
      );
      if (mounted) {
        setState(() {
          _streams = urls;
          _showStreams = true;
        });
      }
    } catch (_) {
      urls = [];
    }
    if (mounted) _openPlayer(urls);
  }

  void _openPlayer(List<StreamSource> urls) {
    final series = _seriesData;
    final p2p = urls
        .where((s) => s.provider.toLowerCase().contains('p2p'))
        .toList();
    final target = p2p.isNotEmpty
        ? p2p.first
        : (urls.isNotEmpty ? urls.first : null);
    final pageUrl = AppConfig.instance.pageUrlFor(widget.id, isSeries: true);
    final saved = WatchHistoryStore.instance.itemFor(widget.id);
    final resumePos =
        (saved != null &&
            saved.season == _selectedSeason &&
            saved.episode == _selectedEpisode)
        ? saved.positionSeconds
        : 0;
    final next = _nextEpisodeTarget();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          url: target?.url ?? pageUrl,
          page: target != null ? pageUrl : null,
          mediaId: widget.id,
          title: series?.title,
          type: 'series',
          season: _selectedSeason,
          episode: _selectedEpisode,
          initialPositionSeconds: resumePos,
          hasNextEpisode: next != null,
          onNextEpisode: next != null
              ? () => _playNextEpisode(next.$1, next.$2)
              : null,
        ),
      ),
    );
  }

  void _selectStream(StreamSource stream) {
    final series = _seriesData;
    if (series != null) {
      WatchHistoryStore.instance.addItem(
        WatchHistoryItem(
          id: series.id,
          title: series.title,
          posterImg: _heroPoster,
          type: 'series',
          season: _selectedSeason,
          episode: _selectedEpisode,
        ),
      );
    }
    final saved = WatchHistoryStore.instance.itemFor(widget.id);
    final resumePos =
        (saved != null &&
            saved.season == _selectedSeason &&
            saved.episode == _selectedEpisode)
        ? saved.positionSeconds
        : 0;
    final next = _nextEpisodeTarget();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          url: stream.url,
          page: AppConfig.instance.pageUrlFor(widget.id, isSeries: true),
          mediaId: widget.id,
          title: series?.title,
          type: 'series',
          season: _selectedSeason,
          episode: _selectedEpisode,
          initialPositionSeconds: resumePos,
          hasNextEpisode: next != null,
          onNextEpisode: next != null
              ? () => _playNextEpisode(next.$1, next.$2)
              : null,
        ),
      ),
    );
  }

  void _openDownloads() {
    final series = _seriesData;
    if (series == null) return;
    showDownloadsSheet(
      context: context,
      title: '${series.title} (S$_selectedSeason E$_selectedEpisode)',
      loader: () => _series.getSeriesDownloads(
        series.id,
        season: _selectedSeason,
        episode: _selectedEpisode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: const LoadingState(label: 'Memuat detail serial'),
      );
    }
    if (_error != null || _seriesData == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(),
        body: ErrorState(
          message: _error ?? 'Serial tidak ditemukan.',
          onRetry: _fetch,
        ),
      );
    }

    final series = _seriesData!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final heroHeight = math.min(screenWidth * 1.06, 460.0);
    final inList = BookmarkStore.instance.isInList(series.id);
    final currentSeason = series.seasons
        .where((s) => s.season == _selectedSeason)
        .toList();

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
                    tag: 'poster-${series.id}',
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
                          title: series.title,
                          type: series.type,
                          extra: series.genres.take(3).join(' · '),
                          url: AppConfig.instance.pageUrlFor(
                            series.id,
                            isSeries: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _SaveButton(
                        active: inList,
                        onTap: () async {
                          await BookmarkStore.instance.toggle(
                            BookmarkItem(
                              id: series.id,
                              title: series.title,
                              posterImg: _heroPoster,
                              type: series.type,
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
                            label: series.type == 'series' ? 'Serial' : 'Film',
                            color: AppColors.secondarySoft,
                          ),
                          if (series.status.isNotEmpty) ...[
                            const SizedBox(width: AppSpacing.sm),
                            TypeBadge(
                              label: series.status,
                              color: AppColors.success,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        series.title,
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
                  _metaRow(series),
                  const SizedBox(height: AppSpacing.xl),
                  Row(
                    children: [
                      Expanded(
                        child: ListenableBuilder(
                          listenable: WatchHistoryStore.instance,
                          builder: (context, _) {
                            final saved =
                                WatchHistoryStore.instance.itemFor(series.id);
                            final hasResume =
                                saved != null &&
                                saved.season == _selectedSeason &&
                                saved.episode == _selectedEpisode &&
                                saved.positionSeconds > 5;
                            return FilledButton.icon(
                              onPressed: _watch,
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 23,
                              ),
                              label: Text(
                                hasResume
                                    ? 'Lanjutkan S$_selectedSeason E$_selectedEpisode (${saved.formattedPosition})'
                                    : 'Tonton S$_selectedSeason E$_selectedEpisode',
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
                              id: series.id,
                              title: series.title,
                              posterImg: _heroPoster,
                              type: series.type,
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                  if (series.trailerUrl.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Trailer resmi', eyebrow: 'TONTON'),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: TrailerPlayer(url: series.trailerUrl),
                    ),
                  ],
                  if (series.seasons.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Musim'),
                    SizedBox(
                      height: 48,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: series.seasons.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final s = series.seasons[index];
                          final active = s.season == _selectedSeason;
                          return FilterPill(
                            label: 'Musim ${s.season}',
                            selected: active,
                            onTap: () {
                              setState(() {
                                _selectedSeason = s.season;
                                _selectedEpisode = 1;
                                _showStreams = false;
                              });
                            },
                          );
                        },
                      ),
                    ),
                  ],
                  if (currentSeason.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxl),
                    _section('Episode', eyebrow: 'MUSIM $_selectedSeason'),
                    ListenableBuilder(
                      listenable: WatchHistoryStore.instance,
                      builder: (context, _) {
                        final historyItem =
                            WatchHistoryStore.instance.itemFor(series.id);
                        return Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: List.generate(
                            currentSeason.first.totalEpisodes,
                            (i) {
                              final ep = i + 1;
                              final active = ep == _selectedEpisode;
                              final watched =
                                  historyItem?.hasWatchedEpisode(
                                    _selectedSeason,
                                    ep,
                                  ) ??
                                  false;
                              return Semantics(
                                button: true,
                                container: true,
                                excludeSemantics: true,
                                selected: active,
                                label: watched
                                    ? 'Episode $ep (sudah ditonton)'
                                    : 'Episode $ep',
                                child: Material(
                                  color: active
                                      ? AppColors.primary
                                      : (watched
                                            ? AppColors.primary.withValues(
                                                alpha: 0.14,
                                              )
                                            : AppColors.surfaceLight),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.md,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      setState(() {
                                        _selectedEpisode = ep;
                                        _showStreams = false;
                                      });
                                    },
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.md,
                                        ),
                                        border: Border.all(
                                          color: active
                                              ? AppColors.primarySoft.withValues(
                                                  alpha: 0.3,
                                                )
                                              : (watched
                                                    ? AppColors.primarySoft
                                                          .withValues(
                                                            alpha: 0.42,
                                                          )
                                                    : AppColors.border),
                                        ),
                                      ),
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Text(
                                            '$ep',
                                            style: AppType.body.copyWith(
                                              color: active
                                                  ? AppColors.text
                                                  : (watched
                                                        ? AppColors.primarySoft
                                                        : AppColors
                                                              .textSecondary),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (watched && !active)
                                            const Positioned(
                                              top: 4,
                                              right: 4,
                                              child: Icon(
                                                Icons.check_circle_rounded,
                                                size: 11,
                                                color: AppColors.primarySoft,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ],
                  if (_showStreams && _streams.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Pilih server', eyebrow: 'STREAMING'),
                    ..._streams.map(
                      (stream) => StreamSourceTile(
                        stream: stream,
                        onTap: () => _selectStream(stream),
                      ),
                    ),
                  ],
                  if (series.genres.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Genre'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: series.genres
                          .map((g) => GenreChip(label: g))
                          .toList(),
                    ),
                  ],
                  if (series.synopsis.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Sinopsis'),
                    Text(series.synopsis, style: _detailStyle()),
                  ],
                  if (series.directors.isNotEmpty ||
                      series.casts.isNotEmpty ||
                      series.countries.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxxl),
                    _section('Detail'),
                    _InfoPanel(
                      rows: [
                        if (series.directors.isNotEmpty)
                          ('Sutradara', series.directors.join(', ')),
                        if (series.casts.isNotEmpty)
                          ('Pemeran', series.casts.join(', ')),
                        if (series.countries.isNotEmpty)
                          ('Negara', series.countries.join(', ')),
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

  Widget _metaRow(SeriesDetails series) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (series.rating.isNotEmpty)
          RatingBadge(rating: series.rating, medium: true),
        if (series.releaseDate.isNotEmpty) _MetaPill(label: series.releaseDate),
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
            if (i > 0) const Divider(height: AppSpacing.xxl),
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
