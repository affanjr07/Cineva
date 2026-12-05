import 'package:flutter/material.dart';

import '../api/groq_client.dart';
import '../theme/app_theme.dart';
import 'cinema_ui.dart';

class ChatMessageBubble extends StatelessWidget {
  final ChatMessageData message;
  final ValueChanged<String>? onTapTitle;

  const ChatMessageBubble({
    super.key,
    required this.message,
    this.onTapTitle,
  });

  static final _titlePattern = RegExp(r'\[\[([^\[\]]+)\]\]');

  /// Mengekstrak daftar unik judul film/series bertanda `[[Judul]]` dari teks AI.
  static List<String> extractTitles(String text) {
    final seen = <String>{};
    final titles = <String>[];
    for (final match in _titlePattern.allMatches(text)) {
      final raw = (match.group(1) ?? '').trim();
      if (raw.length > 1 && seen.add(raw.toLowerCase())) {
        titles.add(raw);
      }
    }
    return titles;
  }

  /// Menghapus tanda `[[...]]` agar teks tampil alami sembari tetap menandai judul.
  static String displayText(String text) =>
      text.replaceAllMapped(_titlePattern, (m) => m.group(1) ?? '');

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final titles = !isUser ? extractTitles(message.text) : const <String>[];

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!isUser) ...[
            const AiBadge(size: 30, iconSize: 18, radius: 10, glow: true),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 360),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                gradient: isUser ? AppGradients.accent : null,
                color: isUser ? null : AppColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(AppRadius.lg),
                  topRight: const Radius.circular(AppRadius.lg),
                  bottomLeft: Radius.circular(isUser ? AppRadius.lg : 6),
                  bottomRight: Radius.circular(isUser ? 6 : AppRadius.lg),
                ),
                border: isUser
                    ? Border.all(
                        color: AppColors.primarySoft.withValues(alpha: 0.2),
                      )
                    : Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RichText(text: message.text, isUser: isUser),
                  if (titles.isNotEmpty && onTapTitle != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.xs + 2,
                      runSpacing: AppSpacing.xs + 2,
                      children: titles
                          .map(
                            (title) => _TitleActionChip(
                              title: title,
                              onTap: () => onTapTitle!(title),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleActionChip extends StatelessWidget {
  const _TitleActionChip({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      container: true,
      excludeSemantics: true,
      label: 'Buka $title di katalog',
      child: Material(
        color: AppColors.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs + 3,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: AppColors.primarySoft.withValues(alpha: 0.34),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.movie_outlined,
                  size: 14,
                  color: AppColors.primarySoft,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall.copyWith(
                      color: AppColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.north_east_rounded,
                  size: 13,
                  color: AppColors.primarySoft,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RichText extends StatelessWidget {
  final String text;
  final bool isUser;

  const _RichText({required this.text, required this.isUser});

  @override
  Widget build(BuildContext context) {
    final content = isUser ? text : GroqClient.sanitizeReply(text);
    final spans = <TextSpan>[];
    final tokenRegex = RegExp(r'(\[\[[^\[\]]+\]\]|\*\*[^*]+\*\*)');
    var cursor = 0;

    for (final match in tokenRegex.allMatches(content)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: content.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('[[') && token.endsWith(']]')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2).trim(),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isUser ? AppColors.text : AppColors.primarySoft,
            ),
          ),
        );
      } else if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isUser ? AppColors.text : AppColors.primarySoft,
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = match.end;
    }

    if (cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor)));
    }

    return Text.rich(
      TextSpan(
        style: AppType.body.copyWith(
          fontSize: 14,
          height: 1.5,
          color: AppColors.text,
        ),
        children: spans,
      ),
    );
  }
}
