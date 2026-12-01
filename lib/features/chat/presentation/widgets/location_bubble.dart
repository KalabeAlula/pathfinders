import 'package:flutter/material.dart';

import '../../../../core/utils/time_format.dart';
import '../../domain/chat_message.dart';
import 'chat_map_preview.dart';

/// Location share bubble with map preview.
///
/// Shared between group chat and direct messages.
class LocationBubble extends StatelessWidget {
  const LocationBubble({
    super.key,
    required this.message,
    required this.bubbleColor,
    required this.textColor,
    required this.mutedColor,
    required this.quote,
    required this.onTap,
  });

  final ChatMessage message;
  final Color bubbleColor;
  final Color textColor;
  final Color mutedColor;
  final Widget? quote;
  final VoidCallback? onTap;

  static const _width = 232.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final latitude = message.latitude;
    final longitude = message.longitude;
    final preview = latitude == null || longitude == null
        ? null
        : chatMapPreviewUrl(
            latitude: latitude,
            longitude: longitude,
            dark: scheme.brightness == Brightness.dark,
          );

    return Material(
      color: bubbleColor,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: _width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (quote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  child: quote,
                ),
              SizedBox(
                height: 112,
                width: _width,
                child: preview == null
                    ? Container(
                        color: scheme.surfaceContainerHighest,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.map_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : Image(
                        image: ResizeImage(
                          NetworkImage(preview),
                          width:
                              (_width * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          height: (112 * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                          policy: ResizeImagePolicy.fit,
                        ),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: scheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.map_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  children: [
                    Icon(Icons.place_rounded, size: 15, color: textColor),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        message.placeLabel ?? 'Shared location',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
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
      ),
    );
  }
}
