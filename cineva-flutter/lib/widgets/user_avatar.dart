import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/avatar_helper.dart';

/// Widget avatar profil yang mendukung foto lokal/cloud (`data:image/...`),
/// URL gambar `http(s)://`, serta fallback inisial nama pengguna.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.initial,
    this.avatarUrl,
    this.size = 48,
    this.radius,
    this.glow = false,
    this.badge,
    this.onTap,
    this.semanticsLabel,
  });

  final String initial;
  final String? avatarUrl;
  final double size;
  final double? radius;
  final bool glow;
  final Widget? badge;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius ?? size / 2);
    final rawUrl = avatarUrl?.trim() ?? '';
    final memoryBytes = AvatarHelper.decodeDataUri(rawUrl);
    final hasNetworkUrl =
        rawUrl.startsWith('http://') || rawUrl.startsWith('https://');

    Widget content;
    if (memoryBytes != null) {
      content = Image.memory(
        memoryBytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _InitialFallback(initial: initial, size: size),
      );
    } else if (hasNetworkUrl) {
      content = CachedNetworkImage(
        imageUrl: rawUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => _InitialFallback(initial: initial, size: size),
        errorWidget: (_, _, _) => _InitialFallback(initial: initial, size: size),
      );
    } else {
      content = _InitialFallback(initial: initial, size: size);
    }

    Widget avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: (memoryBytes != null || hasNetworkUrl)
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.08),
        ),
        boxShadow: glow
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );

    if (badge != null) {
      avatar = Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(right: -3, bottom: -3, child: badge!),
        ],
      );
    }

    if (onTap == null) return avatar;

    final wrapped = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: avatar,
      ),
    );

    if (semanticsLabel == null) return wrapped;
    return Semantics(
      button: true,
      container: true,
      excludeSemantics: true,
      label: semanticsLabel,
      child: wrapped,
    );
  }
}

class _InitialFallback extends StatelessWidget {
  const _InitialFallback({required this.initial, required this.size});

  final String initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fontSize = (size * 0.39).clamp(13.0, 26.0);
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(gradient: AppGradients.accentGlow),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: AppType.title.copyWith(
          color: AppColors.text,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
