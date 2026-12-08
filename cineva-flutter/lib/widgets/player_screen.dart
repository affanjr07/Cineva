import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../services/app_config.dart';
import '../stores/watch_history_store.dart';
import '../theme/app_theme.dart';
import 'cinema_ui.dart';

const _verifySrc =
    'https://videonode.de/iframe3/turbovip/vILA3I5ZutC77TsDN9uYbA';
const _desktopUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

const _adBlockJs = r'''
(function () {
  var AD_SEL = '.ad,.ads,.advert,.ad-banner,.ad-container,.banner-ad,[id*="ad-"],[id*="-ad"],[class*="ad-"],[class*="-ads"],[class*="popup"],[id*="popup"],[class*="modal-ad"],[class*="overlay-ad"],[class*="adslot"],[id*="adslot"],ins.adsbygoogle,[data-ad-slot],[data-ad-client]';
  function blockAds() {
    try {
      var list = document.querySelectorAll(AD_SEL + ' , iframe[src*="doubleclick"], iframe[src*="adservice"], iframe[src*="popads"], iframe[src*="adsterra"]');
      for (var i = 0; i < list.length; i++) {
        var e = list[i];
        try { e.remove ? e.remove() : (e.style.display = 'none'); } catch (e2) {}
      }
    } catch (e) {}
    try {
      var links = document.querySelectorAll('a[target="_blank"], a[href*="pop"], a[href*="ad"], a[onclick*="window.open"]');
      for (var j = 0; j < links.length; j++) {
        var el = links[j];
        if (!el.dataset.adBlocked) {
          el.dataset.adBlocked = '1';
          try { el.setAttribute('href', 'javascript:void(0)'); el.addEventListener('click', function(ev){ ev.preventDefault(); ev.stopPropagation(); }, true); } catch (e3) {}
        }
      }
    } catch (e) {}
  }
  try {
    window.open = function () { return null; };
    window.alert = function () {};
    window.confirm = function () { return false; };
  } catch (e) {}
  try {
    document.addEventListener('click', function (ev) {
      var t = ev.target;
      if (!t || !t.closest) return;
      var c = t.closest('a, [onclick]');
      if (!c) return;
      var href = ((c.href) || (c.getAttribute && c.getAttribute('onclick')) || '').toLowerCase();
      if (/(doubleclick|googlesyndication|popads|adsterra|propellerads|adf\.ly|bit\.ly|shrink|redirect|target.?=_blank)/i.test(href)) {
        ev.preventDefault(); ev.stopPropagation();
      }
    }, true);
  } catch (e) {}
  blockAds();
  setInterval(blockAds, 1200);
})();
true;
''';

const _playerCss = r'''
(function () {
  var css = [
    'html,body{margin:0!important;padding:0!important;background:#000!important;overflow:hidden!important;height:100%!important}',
    'body > *{max-width:100%!important}',
    'header,footer,nav,aside,.header,.footer,.sidebar,.nav,.menu,.ads,.advert,[class*="banner"],[id*="banner"],[class*="ad-"],[id*="-ads"],[class*="promo"]{display:none!important}',
    'video{display:block!important;width:100vw!important;height:100vh!important;object-fit:contain!important;background:#000!important;position:fixed!important;inset:0!important;z-index:9999!important}',
    '#player,#embed,#video_player,.player,.video-player,[id*="player"]{width:100vw!important;height:100vh!important;max-width:100vw!important;max-height:100vh!important;position:fixed!important;inset:0!important;z-index:9998!important;margin:0!important}',
    '.jw-wrapper,.mejs-container{width:100vw!important;height:100vh!important;max-width:100vw!important;background:#000!important}',
    '[class*="cinema-toggl"],.btn-toggle-expand,.btn-toggle-collapse,.cinema-toggle-expand,.cinema-toggle-collapse,.scroll-btn,[class*="scroll-btn"],.btn-secondary.btn-small,[id*="expand"]{display:none!important}'
  ].join('');
  var st = document.createElement('style');
  st.textContent = css;
  (document.head || document.documentElement).appendChild(st);

  function postMsg(msg) {
    try {
      if (window.CinevaPlayer && window.CinevaPlayer.postMessage) {
        window.CinevaPlayer.postMessage(msg);
      }
    } catch (e) {}
  }
  function sendSrc(u) {
    if (!u || typeof u !== 'string') return;
    if (/^blob:/i.test(u)) return;
    postMsg('SRC::' + u);
  }
  try {
    var _origFetch = window.fetch;
    window.fetch = function (input) {
      try {
        var u = (typeof input === 'string') ? input : (input && input.url);
        if (u && /\.(m3u8|mp4)([?#].*)?$/i.test(u)) sendSrc(u);
      } catch (e) {}
      return _origFetch.apply(this, arguments);
    };
    var _origOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (method, url) {
      try { if (url && /\.(m3u8|mp4)([?#].*)?$/i.test(url)) sendSrc(url); } catch (e) {}
      return _origOpen.apply(this, arguments);
    };
  } catch (e) {}
  setInterval(function () {
    try {
      var v = document.querySelector('video');
      if (v) {
        var cs = v.currentSrc || v.src || '';
        if (cs && /\.(m3u8|mp4)([?#].*)?$/i.test(cs)) sendSrc(cs);
        if (isFinite(v.currentTime) && isFinite(v.duration) && v.duration > 0) {
          postMsg('TIME::' + Math.floor(v.currentTime) + '::' + Math.floor(v.duration));
        }
      }
    } catch (e) {}
  }, 2000);
})();
true;
''';

const _cutJs = r'''
(function(){
  function cut(){
    var doc = document;
    var f = doc.querySelector('iframe[src*="videonode"], iframe[src*="iframe3"], iframe[src*="turbovip"], iframe[src*="hydrax"], #player iframe, iframe[src*="player"]');
    var v = doc.querySelector('video');
    var target = f || v;
    if(!target) return;
    target.style.position='fixed';
    target.style.inset='0';
    target.style.width='100vw';
    target.style.height='100vh';
    target.style.objectFit='contain';
    target.style.background='#000';
    target.style.zIndex='999999';
    target.style.border='0';
    target.style.margin='0';
    if(v){ v.style.position='fixed'; v.style.inset='0'; v.style.width='100vw'; v.style.height='100vh'; v.style.objectFit='contain'; v.style.background='#000'; v.style.zIndex='1000000'; }
    var all = doc.querySelectorAll('*');
    for(var i=0;i<all.length;i++){
      var el = all[i];
      if(el===f||el===v) continue;
      if(f&&f.contains(el)) continue;
      if(f&&el.contains(f)) continue;
      if(v&&v.contains(el)) continue;
      if(v&&el.contains(v)) continue;
      try { el.style.display='none'; } catch(e){}
    }
  }
  cut();
  setInterval(cut, 900);
})();
true;
''';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    this.url,
    this.page,
    this.mediaId,
    this.title,
    this.type = 'movie',
    this.season = 0,
    this.episode = 0,
    this.initialPositionSeconds = 0,
    this.hasNextEpisode = false,
    this.onNextEpisode,
  });

  final String? url;
  final String? page;
  final String? mediaId;
  final String? title;
  final String type;
  final int season;
  final int episode;
  final int initialPositionSeconds;
  final bool hasNextEpisode;
  final VoidCallback? onNextEpisode;

  static bool isDirectVideoStream(String rawUrl) {
    final trimmed = rawUrl.trim().toLowerCase();
    if (trimmed.isEmpty || trimmed.startsWith('blob:')) return false;
    return RegExp(
      r'\.(m3u8|mp4|mkv|webm)([?#].*)?$',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  WebViewController? _webController;
  VideoPlayerController? _nativeController;

  bool _loading = true;
  bool _wentToStream = false;
  bool _usingNative = false;
  bool _nativeFailed = false;
  bool _showControls = true;
  bool _landscape = false;
  double _speed = 1.0;

  String? _current;
  String? _detectedStreamUrl;
  String? _resumeBanner;
  int _lastPositionSeconds = 0;
  int _lastDurationSeconds = 0;
  Timer? _hideControlsTimer;
  Timer? _progressTimer;

  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    final url = (widget.url ?? '').trim();
    final page = (widget.page ?? '').trim();
    _lastPositionSeconds = widget.initialPositionSeconds;

    if (PlayerScreen.isDirectVideoStream(url)) {
      _startNativePlayer(url);
    } else {
      _current = (page.isNotEmpty && url.isNotEmpty && page != url)
          ? page
          : (url.isNotEmpty
                ? url
                : page.isEmpty
                ? _verifySrc
                : page);
      _initWebView(_current!);
    }

    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _saveProgress(syncRemote: false);
    });
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _progressTimer?.cancel();
    _saveProgress(syncRemote: true);
    _nativeController?.removeListener(_onNativeTick);
    _nativeController?.dispose();
    _restoreOrientation();
    super.dispose();
  }

  Future<void> _restoreOrientation() async {
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
  }

  Future<void> _toggleOrientation() async {
    final nextLandscape = !_landscape;
    setState(() => _landscape = nextLandscape);
    try {
      if (nextLandscape) {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        await SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.immersiveSticky,
        );
      } else {
        await _restoreOrientation();
      }
    } catch (_) {}
    _scheduleHideControls();
  }

  Future<void> _startNativePlayer(String streamUrl) async {
    _nativeController?.removeListener(_onNativeTick);
    await _nativeController?.dispose();

    setState(() {
      _loading = true;
      _usingNative = true;
      _nativeFailed = false;
      _detectedStreamUrl = streamUrl;
    });

    final referer = AppConfig.instance.refererForUrl(
      (widget.page ?? '').isNotEmpty ? widget.page! : streamUrl,
    );

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(streamUrl),
      httpHeaders: {'Referer': referer, 'User-Agent': _desktopUa},
    );
    _nativeController = controller;
    controller.addListener(_onNativeTick);

    try {
      await controller.initialize();
      if (!mounted) return;
      final durationSec = controller.value.duration.inSeconds;
      if (widget.initialPositionSeconds > 5 &&
          (durationSec == 0 || widget.initialPositionSeconds < durationSec - 10)) {
        await controller.seekTo(
          Duration(seconds: widget.initialPositionSeconds),
        );
        _resumeBanner =
            'Dilanjutkan dari ${WatchHistoryItem.formatDuration(widget.initialPositionSeconds)}';
        Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _resumeBanner = null);
        });
      }
      await controller.setPlaybackSpeed(_speed);
      await controller.play();
      if (mounted) {
        setState(() {
          _loading = false;
          _showControls = true;
        });
        _scheduleHideControls();
      }
    } catch (_) {
      controller.removeListener(_onNativeTick);
      await controller.dispose();
      _nativeController = null;
      if (!mounted) return;
      _fallbackToWebView();
    }
  }

  void _fallbackToWebView() {
    final fallbackTarget = (widget.url ?? '').trim().isNotEmpty
        ? widget.url!.trim()
        : ((widget.page ?? '').trim().isNotEmpty
              ? widget.page!.trim()
              : _verifySrc);
    setState(() {
      _usingNative = false;
      _nativeFailed = true;
      _loading = true;
    });
    if (_webController == null) {
      _current = fallbackTarget;
      _initWebView(fallbackTarget);
    } else {
      setState(() => _loading = false);
    }
  }

  void _onNativeTick() {
    if (!mounted) return;
    final c = _nativeController;
    if (c == null || !c.value.isInitialized) return;
    _lastPositionSeconds = c.value.position.inSeconds;
    _lastDurationSeconds = c.value.duration.inSeconds;
    setState(() {});
  }

  void _initWebView(String targetUrl) {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000));
    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    controller
      ..addJavaScriptChannel(
        'CinevaPlayer',
        onMessageReceived: (message) {
          final text = message.message;
          if (text.startsWith('SRC::')) {
            final srcUrl = text.substring(5).trim();
            if (!_nativeFailed &&
                !_usingNative &&
                PlayerScreen.isDirectVideoStream(srcUrl)) {
              _detectedStreamUrl = srcUrl;
              _startNativePlayer(srcUrl);
            }
          } else if (text.startsWith('TIME::')) {
            final parts = text.split('::');
            if (parts.length >= 3) {
              final pos = int.tryParse(parts[1]) ?? 0;
              final dur = int.tryParse(parts[2]) ?? 0;
              if (dur > 0) {
                _lastPositionSeconds = pos;
                _lastDurationSeconds = dur;
              }
            }
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (_) {},
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
            _runCut();
            _maybeSwapToStream();
          },
          onWebResourceError: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: _shouldBlock,
        ),
      );
    _webController = controller;

    final referer = AppConfig.instance.refererForUrl(targetUrl);
    controller.loadRequest(Uri.parse(targetUrl), headers: {'Referer': referer});

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _webController?.runJavaScript(_adBlockJs);
    });
  }

  NavigationDecision _shouldBlock(NavigationRequest request) {
    final u = request.url.toLowerCase();
    if (RegExp(
      r'^(intent:|market:|tel:|sms:|mailto:|geo:|fb:|whatsapp:|wa\.me|tg:|viber:|chrome:|about:chrome|android-app:)',
    ).hasMatch(u)) {
      return NavigationDecision.prevent;
    }
    if (u.endsWith('.apk') || u.endsWith('.mobileconfig')) {
      return NavigationDecision.prevent;
    }
    final bad = RegExp(
      r'(doubleclick\.net|googlesyndication\.com|adservice\.google|googleadservices|googletagservices|googletagmanager\.com|popunder|popad|popads|(^|\.)outbrain\.com|(^|\.)taboola\.com|gooo\.so|workink\.link|soxsok|trafficjunky|propellerads|cpmstar|adsterra|adf\.ly|shrink\.me|shortlink|adpushup|adbutler|exoclick|juicyads|any\.website|mobiledl|mtcaptcha|clickserve|adform\.net|adnxs\.com|advertising\.com|amazon-adsystem\.com|pubmatic\.com|rubiconproject|openx\.net|revcontent\.com|mgid\.com|zedo\.com|admarvel|adcolony|applovin|vungle|mopub|chartboost|inmobi|unityads|adwhirl|adtechus|smartadserver|yieldmo|spotxchange|lijit|sovrn|33across|undertone|tremorvideo|teads|komoona|criteo|rhythmone|indexww|casalemedia|contextweb|rubicon|undertonenetwork|taboolasyndication|contentclick|bidvertiser|zergnet|adcash|cpy\.ee|bit\.ly|l\.short\.|rebrand\.ly|cutt\.ly|shorturl\.at|tinyurl\.com|is\.gd|ow\.ly|boost\.link|fastredir|redirect.*\.php|adclick|click\.advert|/ad\.php|/banner\.|/pop\.php)',
    ).hasMatch(u);
    if (bad) return NavigationDecision.prevent;
    if (u.contains('about:blank')) return NavigationDecision.navigate;
    if (request.isMainFrame && !AppConfig.instance.isAllowedPlayerUrl(u)) {
      if (!RegExp(r'(moovweb\.google\.cn|\.mp4|\.m3u8|\.ts\?|\.ts$|\.ts)')
          .hasMatch(u)) {
        return NavigationDecision.prevent;
      }
    }
    return NavigationDecision.navigate;
  }

  void _runCut() {
    _webController?.runJavaScript(_playerCss);
    _webController?.runJavaScript(_cutJs);
  }

  void _maybeSwapToStream() {
    final url = (widget.url ?? '').trim();
    final page = (widget.page ?? '').trim();
    if (page.isEmpty || url.isEmpty || page == url) return;
    if (_wentToStream) return;
    _wentToStream = true;
    final js =
        '(function(){ var t=${_quote(url)};'
        '(function(){ var f=document.querySelector(\'iframe[src*="videonode"],iframe[src*="iframe3"],iframe[src*="turbovip"],iframe[src*="hydrax"],iframe[src*="player"]\'); if(f){f.src=t;} else {var n=document.createElement(\'iframe\');n.src=t;n.setAttribute(\'allowfullscreen\',\'true\');n.setAttribute(\'allow\',\'autoplay; encrypted-media; fullscreen\');n.style.position=\'fixed\';n.style.inset=\'0\';n.style.width=\'100vw\';n.style.height=\'100vh\';n.style.border=\'0\';n.style.zIndex=\'9998\';document.body.appendChild(n);} })(); })();';
    _webController?.runJavaScript(js);
  }

  String _quote(String s) {
    return "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";
  }

  void _saveProgress({required bool syncRemote}) {
    final mediaId = widget.mediaId;
    if (mediaId == null || mediaId.isEmpty) return;
    if (_lastPositionSeconds <= 0 && _lastDurationSeconds <= 0) return;

    WatchHistoryStore.instance.updateProgress(
      id: mediaId,
      positionSeconds: _lastPositionSeconds,
      durationSeconds: _lastDurationSeconds,
      season: widget.type == 'series' ? widget.season : null,
      episode: widget.type == 'series' ? widget.episode : null,
      syncRemote: syncRemote,
    );
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    if (!_usingNative) return;
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      final playing = _nativeController?.value.isPlaying ?? false;
      if (mounted && playing) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  Future<void> _seekBy(int deltaSeconds) async {
    final c = _nativeController;
    if (c == null || !c.value.isInitialized) return;
    final total = c.value.duration;
    final target = c.value.position + Duration(seconds: deltaSeconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > total ? total : target);
    await c.seekTo(clamped);
    _scheduleHideControls();
  }

  Future<void> _cycleSpeed() async {
    final nextIndex = (_speeds.indexOf(_speed) + 1) % _speeds.length;
    final nextSpeed = _speeds[nextIndex];
    setState(() => _speed = nextSpeed);
    await _nativeController?.setPlaybackSpeed(nextSpeed);
    _scheduleHideControls();
  }

  void _triggerNextEpisode() {
    final cb = widget.onNextEpisode;
    if (cb == null) return;
    _saveProgress(syncRemote: true);
    Navigator.of(context).pop();
    cb();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (_usingNative)
              _buildNativePlayer()
            else if (_webController != null)
              Positioned.fill(child: WebViewWidget(controller: _webController!)),
            if (_loading)
              const Positioned.fill(
                child: ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            color: AppColors.primary,
                            strokeWidth: 2.4,
                          ),
                        ),
                        SizedBox(height: AppSpacing.md),
                        Text('Menyiapkan pemutaran...', style: AppType.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            if (!_usingNative) _buildWebViewOverlayButtons(),
            if (_resumeBanner != null)
              Positioned(
                top: 64,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC050B14),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.primarySoft.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _resumeBanner!,
                      style: AppType.bodySmall.copyWith(color: AppColors.text),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebViewOverlayButtons() {
    return Stack(
      children: [
        Positioned(
          top: AppSpacing.sm,
          left: AppSpacing.sm,
          right: AppSpacing.sm,
          child: Row(
            children: [
              CinemaIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Tutup pemutar',
                onPressed: () => Navigator.of(context).pop(),
                iconSize: 22,
              ),
              if (widget.title != null && widget.title!.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    widget.type == 'series' && widget.season > 0
                        ? '${widget.title} · S${widget.season} E${widget.episode}'
                        : widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall.copyWith(
                      color: AppColors.text,
                      fontWeight: FontWeight.w600,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 8),
                      ],
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              CinemaIconButton(
                icon: _landscape
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                tooltip: _landscape ? 'Mode potret' : 'Layar penuh lanskap',
                onPressed: _toggleOrientation,
                iconSize: 20,
              ),
            ],
          ),
        ),
        if (widget.hasNextEpisode && widget.onNextEpisode != null)
          Positioned(
            right: AppSpacing.md,
            bottom: AppSpacing.lg,
            child: FilledButton.icon(
              onPressed: _triggerNextEpisode,
              icon: const Icon(Icons.skip_next_rounded, size: 20),
              label: const Text('Episode berikutnya'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary.withValues(alpha: 0.92),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm + 2,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNativePlayer() {
    final c = _nativeController;
    if (c == null || !c.value.isInitialized) {
      return const SizedBox.expand();
    }
    final duration = c.value.duration;
    final position = c.value.position;
    final maxMs = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final posMs = position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio > 0
                  ? c.value.aspectRatio
                  : 16 / 9,
              child: VideoPlayer(c),
            ),
          ),
          if (_showControls)
            Container(
              color: Colors.black.withValues(alpha: 0.44),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        CinemaIconButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Tutup pemutar',
                          onPressed: () => Navigator.of(context).pop(),
                          iconSize: 22,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            widget.type == 'series' && widget.season > 0
                                ? '${widget.title ?? ''} · S${widget.season} E${widget.episode}'
                                : (widget.title ?? ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _cycleSpeed,
                          child: Text(
                            '${_speed}x',
                            style: AppType.bodySmall.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_detectedStreamUrl != null)
                          CinemaIconButton(
                            icon: Icons.web_rounded,
                            tooltip: 'Buka pemutar web',
                            onPressed: _fallbackToWebView,
                            iconSize: 19,
                          ),
                        const SizedBox(width: 4),
                        CinemaIconButton(
                          icon: _landscape
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          tooltip: _landscape
                              ? 'Mode potret'
                              : 'Layar penuh lanskap',
                          onPressed: _toggleOrientation,
                          iconSize: 20,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CinemaIconButton(
                        icon: Icons.replay_10_rounded,
                        tooltip: 'Mundur 10 detik',
                        onPressed: () => _seekBy(-10),
                        size: 54,
                        iconSize: 28,
                      ),
                      const SizedBox(width: AppSpacing.xl),
                      Material(
                        color: AppColors.primary,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            if (c.value.isPlaying) {
                              c.pause();
                              _hideControlsTimer?.cancel();
                            } else {
                              c.play();
                              _scheduleHideControls();
                            }
                            setState(() {});
                          },
                          child: SizedBox(
                            width: 64,
                            height: 64,
                            child: Icon(
                              c.value.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: AppColors.text,
                              size: 38,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xl),
                      CinemaIconButton(
                        icon: Icons.forward_10_rounded,
                        tooltip: 'Maju 10 detik',
                        onPressed: () => _seekBy(10),
                        size: 54,
                        iconSize: 28,
                      ),
                    ],
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              WatchHistoryItem.formatDuration(
                                position.inSeconds,
                              ),
                              style: AppType.bodySmall.copyWith(
                                color: AppColors.text,
                              ),
                            ),
                            const Spacer(),
                            if (widget.hasNextEpisode &&
                                widget.onNextEpisode != null)
                              TextButton.icon(
                                onPressed: _triggerNextEpisode,
                                icon: const Icon(
                                  Icons.skip_next_rounded,
                                  color: AppColors.primarySoft,
                                  size: 18,
                                ),
                                label: Text(
                                  'Episode berikutnya',
                                  style: AppType.bodySmall.copyWith(
                                    color: AppColors.primarySoft,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            Text(
                              WatchHistoryItem.formatDuration(
                                duration.inSeconds,
                              ),
                              style: AppType.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: AppColors.primary,
                            inactiveTrackColor: Colors.white.withValues(
                              alpha: 0.24,
                            ),
                            thumbColor: AppColors.primarySoft,
                            trackHeight: 3,
                          ),
                          child: Slider(
                            value: posMs,
                            min: 0,
                            max: maxMs,
                            onChanged: (v) {
                              c.seekTo(Duration(milliseconds: v.round()));
                              _scheduleHideControls();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
