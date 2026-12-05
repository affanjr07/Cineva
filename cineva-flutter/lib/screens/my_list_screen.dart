import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../screens/auth/auth_validators.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/movie_detail_screen.dart';
import '../screens/series_detail_screen.dart';
import '../services/auth_service.dart';
import '../stores/bookmark_store.dart';
import '../stores/watch_history_store.dart';
import '../theme/app_theme.dart';
import '../utils/avatar_helper.dart';
import '../utils/routes.dart';
import '../widgets/cinema_ui.dart';
import '../widgets/states.dart';
import '../widgets/user_avatar.dart';

class MyListScreen extends StatefulWidget {
  const MyListScreen({super.key, this.onExplore});

  final VoidCallback? onExplore;

  @override
  State<MyListScreen> createState() => _MyListScreenState();
}

class _MyListScreenState extends State<MyListScreen> {
  int _selectedTab = 0; // 0 = saved, 1 = watch history

  @override
  void initState() {
    super.initState();
    AuthService.instance.refreshProfile().then((_) {
      if (mounted) setState(() {});
    });
  }

  late final _libraryListenable = Listenable.merge([
    BookmarkStore.instance,
    WatchHistoryStore.instance,
    AuthService.instance,
  ]);

  String get _accountInitial {
    final name = AuthService.instance.displayName.trim();
    return name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
  }

  String _formatTimeAgo(int timestamp) {
    if (timestamp <= 0) return '';
    final diff = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(timestamp),
    );
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Hapus riwayat tontonan?', style: AppType.h3),
        content: Text(
          'Semua film dan serial di riwayat tontonanmu akan dihapus. '
          'Tindakan ini tidak dapat dibatalkan.',
          style: AppType.body.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await WatchHistoryStore.instance.clearAll();
    }
  }

  void _openTitle(
    String id,
    String type,
    String poster, {
    int? season,
    int? episode,
  }) {
    if (type == 'series') {
      Navigator.of(context).push(
        cinevaPageRoute(
          SeriesDetailScreen(
            id: id,
            poster: poster,
            initialSeason: season,
            initialEpisode: episode,
          ),
        ),
      );
    } else {
      Navigator.of(context)
          .push(cinevaPageRoute(MovieDetailScreen(id: id, poster: poster)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _libraryListenable,
      builder: (context, _) {
        final saved = BookmarkStore.instance.items;
        final history = WatchHistoryStore.instance.items;
        final showingSaved = _selectedTab == 0;

        final subtitle = showingSaved
            ? (saved.isEmpty
                  ? 'Simpan film dan serial untuk ditonton nanti.'
                  : '${saved.length} judul tersimpan siap ditonton.')
            : (history.isEmpty
                  ? 'Film dan serial yang kamu putar akan muncul di sini.'
                  : '${history.length} judul baru-baru ini ditonton.');

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScreenHeader(
                  title: 'Daftar Saya',
                  eyebrow: 'KOLEKSI KAMU',
                  subtitle: subtitle,
                  trailing: _AccountButton(
                    initial: _accountInitial,
                    avatarUrl: AuthService.instance.avatarUrl,
                    onTap: _showAccountSheet,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: _LibraryTabs(
                    selectedIndex: _selectedTab,
                    savedCount: saved.length,
                    historyCount: history.length,
                    onChanged: (index) {
                      if (index != _selectedTab) {
                        setState(() => _selectedTab = index);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: showingSaved
                      ? _buildSavedList(saved)
                      : _buildHistoryList(history),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSavedList(List<BookmarkItem> items) {
    if (items.isEmpty) {
      return EmptyState(
        icon: Icons.bookmark_border_rounded,
        title: 'Daftar tontonan kosong',
        message:
            'Ketuk ikon simpan pada film atau serial mana saja untuk menambahkannya ke sini.',
        actionLabel: 'Jelajahi film',
        onAction: widget.onExplore,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return _SavedTile(
          item: item,
          index: index,
          onOpen: () => _openTitle(item.id, item.type, item.posterImg),
          onRemove: () async {
            await BookmarkStore.instance.remove(item.id);
            if (mounted) setState(() {});
          },
        );
      },
    );
  }

  Widget _buildHistoryList(List<WatchHistoryItem> items) {
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.history_rounded,
        title: 'Belum ada riwayat tontonan',
        message: 'Film dan serial yang kamu putar akan muncul di sini.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${items.length} judul terakhir ditonton',
                  style: AppType.bodySmall.copyWith(color: AppColors.textMuted),
                ),
              ),
              TextButton.icon(
                onPressed: _confirmClearHistory,
                icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                label: const Text('Hapus semua'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.error,
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  textStyle: AppType.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xxxl,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return _HistoryTile(
                item: item,
                index: index,
                timeAgo: _formatTimeAgo(item.watchedAt),
                onOpen: () => _openTitle(
                  item.id,
                  item.type,
                  item.posterImg,
                  season: item.season > 0 ? item.season : null,
                  episode: item.episode > 0 ? item.episode : null,
                ),
                onRemove: () async {
                  await WatchHistoryStore.instance.removeItem(item.id);
                  if (mounted) setState(() {});
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _editProfileName() async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _EditDisplayNameDialog(
        initialName: AuthService.instance.displayName,
      ),
    );
    if (updated == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama profil diperbarui.')),
      );
    }
  }

  Future<void> _pickAvatarFromGallery() async {
    try {
      final bytes = await AvatarHelper.pickFromGallery();
      if (bytes == null) return;
      await AuthService.instance.updateAvatarBytes(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto profil diperbarui.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is Exception
                ? error.toString().replaceFirst('Exception: ', '')
                : AuthService.instance.friendlyError(error),
          ),
        ),
      );
    }
  }

  Future<void> _editAvatarByUrl() async {
    final current = AuthService.instance.avatarUrl ?? '';
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _AvatarUrlDialog(
        initialUrl: current.startsWith('http') ? current : '',
      ),
    );
    if (updated == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil diperbarui.')),
      );
    }
  }

  Future<void> _removeAvatar() async {
    try {
      await AuthService.instance.removeAvatar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto profil dihapus.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.instance.friendlyError(error))),
      );
    }
  }

  Future<void> _openAvatarChooser() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final hasAvatar = AuthService.instance.avatarUrl != null;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xs,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'FOTO PROFIL',
                  style: AppType.caption.copyWith(color: AppColors.primarySoft),
                ),
                const SizedBox(height: 2),
                const Text('Pilih sumber foto', style: AppType.h3),
                const SizedBox(height: AppSpacing.lg),
                if (AvatarHelper.supportsGalleryPicker) ...[
                  _DrawerMenuItem(
                    icon: Icons.photo_library_outlined,
                    title: 'Pilih dari Galeri',
                    subtitle: 'Ambil foto dari penyimpanan perangkat',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _pickAvatarFromGallery();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                _DrawerMenuItem(
                  icon: Icons.link_rounded,
                  title: 'Gunakan Tautan Foto',
                  subtitle: 'Tempel URL gambar (http/https)',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _editAvatarByUrl();
                  },
                ),
                if (hasAvatar) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _DrawerMenuItem(
                    icon: Icons.delete_outline_rounded,
                    title: 'Hapus Foto Profil',
                    subtitle: 'Kembalikan ke inisial nama',
                    destructive: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _removeAvatar();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAccountSheet() async {
    final auth = AuthService.instance;
    await auth.refreshProfile();
    if (!mounted) return;
    final drawerWidth = math.min(
      MediaQuery.sizeOf(context).width * 0.84,
      340.0,
    );
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Tutup menu akun',
      barrierColor: Colors.black.withValues(alpha: 0.66),
      transitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 260),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: drawerWidth,
              height: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(AppRadius.xxl),
                ),
                border: Border(left: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                left: false,
                child: ListenableBuilder(
                  listenable: Listenable.merge([
                    auth,
                    BookmarkStore.instance,
                    WatchHistoryStore.instance,
                  ]),
                  builder: (context, _) {
                    final name = auth.displayName;
                    final email = auth.currentUser?.email ?? '';
                    final savedCount = BookmarkStore.instance.items.length;
                    final historyCount = WatchHistoryStore.instance.items.length;
                    final initial = name.trim().isEmpty
                        ? '?'
                        : name.trim().substring(0, 1).toUpperCase();

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.lg,
                        AppSpacing.xl,
                        AppSpacing.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'AKUN',
                                      style: AppType.caption.copyWith(
                                        color: AppColors.primarySoft,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Profil Saya',
                                      style: AppType.h3,
                                    ),
                                  ],
                                ),
                              ),
                              CinemaIconButton(
                                icon: Icons.close_rounded,
                                tooltip: 'Tutup menu akun',
                                size: 42,
                                iconSize: 20,
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  AppColors.surfaceLight,
                                  AppColors.surfaceHigh.withValues(alpha: 0.85),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(AppRadius.xl),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    UserAvatar(
                                      initial: initial,
                                      avatarUrl: auth.avatarUrl,
                                      size: 58,
                                      radius: AppRadius.lg,
                                      glow: true,
                                      semanticsLabel: 'Ubah foto profil',
                                      onTap: () {
                                        Navigator.of(dialogContext).pop();
                                        _openAvatarChooser();
                                      },
                                      badge: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color: AppColors.primary,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppColors.surface,
                                            width: 2,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.camera_alt_rounded,
                                          size: 11,
                                          color: AppColors.text,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppType.title.copyWith(
                                              fontSize: 17,
                                            ),
                                          ),
                                          if (email.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              email,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.bodySmall,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _DrawerStatPill(
                                        label: 'Tersimpan',
                                        value: '$savedCount',
                                        onTap: () {
                                          Navigator.of(dialogContext).pop();
                                          if (mounted) {
                                            setState(() => _selectedTab = 0);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: _DrawerStatPill(
                                        label: 'Riwayat',
                                        value: '$historyCount',
                                        onTap: () {
                                          Navigator.of(dialogContext).pop();
                                          if (mounted) {
                                            setState(() => _selectedTab = 1);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          Text(
                            'PENGATURAN AKUN',
                            style: AppType.caption.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 9.5,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _DrawerMenuItem(
                            icon: Icons.photo_camera_outlined,
                            title: 'Foto profil',
                            subtitle: 'Pilih dari galeri atau tautan',
                            onTap: () {
                              Navigator.of(dialogContext).pop();
                              _openAvatarChooser();
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _DrawerMenuItem(
                            icon: Icons.edit_outlined,
                            title: 'Ubah nama',
                            subtitle: 'Perbarui nama tampilan profil',
                            onTap: () {
                              Navigator.of(dialogContext).pop();
                              _editProfileName();
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _DrawerMenuItem(
                            icon: Icons.lock_reset_rounded,
                            title: 'Kata sandi',
                            subtitle: 'Ganti kata sandi akun kamu',
                            onTap: () {
                              Navigator.of(dialogContext).pop();
                              Navigator.of(this.context).push(
                                cinevaPageRoute(const ResetPasswordScreen()),
                              );
                            },
                          ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.of(dialogContext).pop();
                              try {
                                await auth.signOut();
                              } catch (error) {
                                if (!mounted) return;
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(auth.friendlyError(error)),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.logout_rounded, size: 19),
                            label: const Text('Keluar'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: BorderSide(
                                color: AppColors.error.withValues(alpha: 0.42),
                              ),
                              backgroundColor: AppColors.error.withValues(
                                alpha: 0.08,
                              ),
                              minimumSize: const Size(48, 54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthService.instance.updateProfile(fullName: _controller.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AuthService.instance.friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Ubah nama tampilan', style: AppType.h3),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: AppType.bodySmall.copyWith(color: AppColors.error),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            TextFormField(
              controller: _controller,
              validator: AuthValidators.fullName,
              textCapitalization: TextCapitalization.words,
              style: AppType.body.copyWith(color: AppColors.text),
              decoration: const InputDecoration(hintText: 'Nama kamu'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text(
            'Batal',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }
}

class _AvatarUrlDialog extends StatefulWidget {
  const _AvatarUrlDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_AvatarUrlDialog> createState() => _AvatarUrlDialogState();
}

class _AvatarUrlDialogState extends State<_AvatarUrlDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialUrl,
  );
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthService.instance.updateAvatarUrl(_controller.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AuthService.instance.friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Tautan Foto Profil', style: AppType.h3),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: AppType.bodySmall.copyWith(color: AppColors.error),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            TextFormField(
              controller: _controller,
              keyboardType: TextInputType.url,
              style: AppType.body.copyWith(color: AppColors.text),
              decoration: const InputDecoration(
                hintText: 'https://contoh.com/foto.jpg',
              ),
              validator: (value) {
                final raw = (value ?? '').trim();
                if (raw.isEmpty) return 'Masukkan tautan foto terlebih dahulu.';
                final uri = Uri.tryParse(raw);
                if (uri == null ||
                    !uri.hasScheme ||
                    (!uri.isScheme('http') && !uri.isScheme('https'))) {
                  return 'Gunakan URL diawali http:// atau https://';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text(
            'Batal',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }
}

class _DrawerStatPill extends StatelessWidget {
  const _DrawerStatPill({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: AppType.title.copyWith(
                  fontSize: 16,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                style: AppType.bodySmall.copyWith(
                  color: AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerMenuItem extends StatelessWidget {
  const _DrawerMenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accent = destructive ? AppColors.error : AppColors.primarySoft;
    return Material(
      color: AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: destructive
                  ? AppColors.error.withValues(alpha: 0.28)
                  : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppType.body.copyWith(
                        color: destructive ? AppColors.error : AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: destructive ? AppColors.error : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryTabs extends StatelessWidget {
  const _LibraryTabs({
    required this.selectedIndex,
    required this.savedCount,
    required this.historyCount,
    required this.onChanged,
  });

  final int selectedIndex;
  final int savedCount;
  final int historyCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _LibraryTabButton(
              label: 'Tersimpan',
              icon: Icons.bookmark_rounded,
              count: savedCount,
              active: selectedIndex == 0,
              onTap: () => onChanged(0),
            ),
          ),
          Expanded(
            child: _LibraryTabButton(
              label: 'Riwayat',
              icon: Icons.history_rounded,
              count: historyCount,
              active: selectedIndex == 1,
              onTap: () => onChanged(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryTabButton extends StatelessWidget {
  const _LibraryTabButton({
    required this.label,
    required this.icon,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? AppColors.text : AppColors.textMuted;
    return Semantics(
      button: true,
      selected: active,
      label: count > 0 ? '$label, $count' : label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: foreground),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppType.bodySmall.copyWith(
                    color: foreground,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.white.withValues(alpha: 0.22)
                          : AppColors.surfaceLight,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '$count',
                      style: AppType.caption.copyWith(
                        color: foreground,
                        fontSize: 9,
                        letterSpacing: 0.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.initial,
    required this.avatarUrl,
    required this.onTap,
  });

  final String initial;
  final String? avatarUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return UserAvatar(
      initial: initial,
      avatarUrl: avatarUrl,
      size: 48,
      radius: 24,
      glow: true,
      semanticsLabel: 'Buka menu akun',
      onTap: onTap,
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.item,
    required this.index,
    required this.timeAgo,
    required this.onOpen,
    required this.onRemove,
  });

  final WatchHistoryItem item;
  final int index;
  final String timeAgo;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final isSeries = item.type == 'series';
    final seasonLabel = isSeries && item.season > 0
        ? 'S${item.season} E${item.episode}'
        : null;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : Duration(milliseconds: 260 + (index % 5) * 50),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Semantics(
          button: true,
          label: '${item.title}, ${isSeries ? 'serial' : 'film'}',
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpen,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 70,
                      height: 104,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item.posterImg.isEmpty)
                            const PosterFallback(iconSize: 20)
                          else
                            CachedNetworkImage(
                              imageUrl: item.posterImg,
                              fit: BoxFit.cover,
                              placeholder: (_, _) =>
                                  const PosterFallback(iconSize: 20),
                              errorWidget: (_, _, _) =>
                                  const PosterFallback(iconSize: 20),
                            ),
                          Center(
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: AppColors.text,
                                size: 17,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                TypeBadge(
                                  label: isSeries ? 'Serial' : 'Film',
                                  color: isSeries
                                      ? AppColors.secondary
                                      : AppColors.primary,
                                ),
                                if (seasonLabel != null) ...[
                                  const SizedBox(width: AppSpacing.sm),
                                  Text(
                                    seasonLabel,
                                    style: AppType.caption.copyWith(
                                      color: AppColors.primarySoft,
                                      fontSize: 9,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.title.copyWith(fontSize: 15),
                            ),
                            if (timeAgo.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 12,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    timeAgo,
                                    style: AppType.bodySmall.copyWith(
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus dari riwayat tontonan',
                      onPressed: onRemove,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textMuted,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SavedTile extends StatelessWidget {
  const _SavedTile({
    required this.item,
    required this.index,
    required this.onOpen,
    required this.onRemove,
  });

  final BookmarkItem item;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : Duration(milliseconds: 280 + (index % 5) * 55),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - v)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Semantics(
          button: true,
          label: '${item.title}, ${item.type == 'series' ? 'serial' : 'film'}',
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onOpen,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 70,
                      height: 104,
                      child: CachedNetworkImage(
                        imageUrl: item.posterImg,
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            const PosterFallback(iconSize: 20),
                        errorWidget: (_, _, _) =>
                            const PosterFallback(iconSize: 20),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TypeBadge(
                              label: item.type == 'series' ? 'Serial' : 'Film',
                              color: item.type == 'series'
                                  ? AppColors.secondarySoft
                                  : AppColors.primary,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.title.copyWith(fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus ${item.title} dari Daftar Saya',
                      onPressed: onRemove,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.textMuted,
                        size: 21,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
