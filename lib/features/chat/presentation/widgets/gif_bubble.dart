import 'package:flutter/material.dart';

import '../../../../core/utils/time_format.dart';
import '../../domain/chat_message.dart';

/// GIF message bubble with animated preview.
///
/// Shared between group chat and direct messages.
class GifBubble extends StatelessWidget {
  const GifBubble({
    super.key,
    required this.message,
    required this.bubbleColor,
    required this.textColor,
    required this.mutedColor,
    required this.quote,
    required this.isMine,
  });

  final ChatMessage message;
  final Color bubbleColor;
  final Color textColor;
  final Color mutedColor;
  final Widget? quote;
  final bool isMine;

  static const _maxWidth = 260.0;
  static const _maxHeight = 240.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final url = message.gifUrl;
    final hasQuote = quote != null;

    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: hasQuote ? _maxWidth : 0,
        maxWidth: _maxWidth,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 5),
            bottomRight: Radius.circular(isMine ? 5 : 16),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: hasQuote
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            if (quote != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                child: quote,
              ),
            if (url == null)
              _GifUnavailable(
                color: scheme.surfaceContainerHighest,
                iconColor: scheme.onSurfaceVariant,
                fillWidth: hasQuote,
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: _maxWidth,
                  maxHeight: _maxHeight,
                ),
                child: Image.network(
                  url,
                  width: hasQuote ? double.infinity : null,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : Container(
                          width: hasQuote ? double.infinity : _maxWidth,
                          height: 150,
                          color: scheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          child: const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                  errorBuilder: (_, _, _) => _GifUnavailable(
                    color: scheme.surfaceContainerHighest,
                    iconColor: scheme.onSurfaceVariant,
                    fillWidth: hasQuote,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.gif_box_rounded, size: 15, color: textColor),
                  const SizedBox(width: 4),
                  Text(
                    'GIF',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    timeAgo(message.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedColor,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GifUnavailable extends StatelessWidget {
  const _GifUnavailable({
    required this.color,
    required this.iconColor,
    this.fillWidth = false,
  });

  final Color color;
  final Color iconColor;
  final bool fillWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: fillWidth ? double.infinity : GifBubble._maxWidth,
      height: 140,
      color: color,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.gif_box_outlined, size: 26, color: iconColor),
          const SizedBox(height: 4),
          Text(
            'GIF unavailable',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: iconColor),
          ),
        ],
      ),
    );
  }
}
