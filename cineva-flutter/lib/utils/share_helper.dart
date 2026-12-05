import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Membagikan info film/serial lewat Android native Share Sheet jika tersedia,
/// atau menyalinnya ke clipboard dengan konfirmasi SnackBar.
Future<void> shareTitleInfo(
  BuildContext context, {
  required String title,
  required String type,
  String? extra,
  String? url,
}) async {
  final kind = type == 'series' ? 'Serial' : 'Film';
  final parts = <String>[
    'Tonton $kind "$title" di Cineva',
    if (extra != null && extra.trim().isNotEmpty) extra.trim(),
    if (url != null && url.trim().isNotEmpty) url.trim(),
  ];
  final shareText = parts.join('\n');

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      const channel = MethodChannel('com.cineva.app/share');
      final shared = await channel.invokeMethod<bool>('shareText', {
        'subject': title,
        'text': shareText,
      });
      if (shared == true) return;
    } catch (_) {}
  }

  await Clipboard.setData(ClipboardData(text: shareText));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Info tontonan disalin ke clipboard.'),
      ),
    );
  }
}
