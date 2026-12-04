import 'package:flutter/material.dart';

import '../../../../core/utils/time_format.dart';
import '../../../circle/domain/user_profile.dart';
import '../../domain/chat_mentions.dart';
import '../../domain/chat_message.dart';

/// Text message bubble with mentions, timestamps, and optional quote.
///
/// Shared between group chat and direct messages.
class TextBubble extends StatelessWidget {
  const TextBubble({
    super.key,
    required this.message,
    required this.bubbleColor,
    required this.textColor,
    required this.mutedColor,
    required this.quote,
    required this.isMine,
    required this.members,
    required this.mentionColor,
    required this.mentionBackground,
  });

  final ChatMessage message;
  final Color bubbleColor;
  final Color textColor;
  final Color mutedColor;
  final Widget? quote;
  final bool isMine;
  final List<UserProfile> members;
  final Color mentionColor;
  final Color mentionBackground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = message.text ?? '';
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      color: textColor,
      height: 1.3,
    );
    final segments = mentionSegments(body, findMentions(body, members));
    final mentionStyle = TextStyle(
      color: mentionColor,
      fontWeight: FontWeight.w700,
      backgroundColor: mentionBackground,
    );

    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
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
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (quote != null) ...[quote!, const SizedBox(height: 6)],
          Text.rich(
            TextSpan(
              children: [
                for (final segment in segments)
                  if (segment.userId == null)
                    TextSpan(text: segment.text)
                  else
                    TextSpan(text: segment.text, style: mentionStyle),
              ],
            ),
            style: bodyStyle,
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeAgo(message.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: mutedColor,
                  fontSize: 9.5,
                ),
              ),
              if (message.isEdited) ...[
                const SizedBox(width: 3),
                Text(
                  'edited',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: mutedColor,
                    fontSize: 9.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              if (isMine) ...[
                const SizedBox(width: 3),
                Tooltip(
                  message: 'Sent',
                  child: Icon(Icons.done_rounded, size: 12, color: mutedColor),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
