import 'package:flutter/material.dart';

import '../../../../app/widgets/member_avatar.dart';
import '../../../circle/domain/user_profile.dart';
import '../../domain/chat_mentions.dart';
import '../../domain/chat_message.dart';

/// Telegram-style message composer with mentions, reply/edit modes, and attachments.
///
/// Shared between group chat and direct messages. For DMs, pass empty list for
/// onlineUserIds and null for mention-related callbacks to disable @mentions.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.sharing,
    required this.replyingTo,
    required this.editing,
    required this.mentionDraft,
    required this.onlineUserIds,
    required this.onCancelReply,
    required this.onCancelEdit,
    required this.onMentionSelected,
    required this.onSend,
    required this.onShareLocation,
    required this.onPickGif,
    required this.onStartPoll,
    required this.onAttachFile,
    this.onContentInserted,
    this.hintText,
    this.showLocationButton = true,
    this.showGifButton = true,
    this.showPollButton = true,
    this.showAttachButton = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final bool sharing;
  final ChatMessage? replyingTo;
  final ChatMessage? editing;
  final ValueNotifier<ChatMentionDraft?> mentionDraft;
  final Set<String> onlineUserIds;
  final VoidCallback onCancelReply;
  final VoidCallback onCancelEdit;
  final ValueChanged<UserProfile> onMentionSelected;
  final VoidCallback onSend;
  final VoidCallback onShareLocation;
  final VoidCallback onPickGif;
  final VoidCallback onStartPoll;
  final VoidCallback onAttachFile;
  final ValueChanged<KeyboardInsertedContent>? onContentInserted;
  final String? hintText;
  final bool showLocationButton;
  final bool showGifButton;
  final bool showPollButton;
  final bool showAttachButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final editingMessage = editing;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: editingMessage != null
                ? _ComposerNoticeBar(
                    title: 'Editing your message',
                    preview: editingMessage.quotePreview,
                    cancelTooltip: 'Cancel edit',
                    onCancel: onCancelEdit,
                  )
                : replyingTo == null
                ? const SizedBox(width: double.infinity)
                : _ComposerNoticeBar(
                    title: 'Replying to ${replyingTo!.senderFirstName}',
                    preview: replyingTo!.quotePreview,
                    cancelTooltip: 'Cancel reply',
                    onCancel: onCancelReply,
                  ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: ValueListenableBuilder<ChatMentionDraft?>(
              valueListenable: mentionDraft,
              builder: (context, draft, _) {
                return draft == null
                    ? const SizedBox(width: double.infinity)
                    : _MentionPopover(
                        draft: draft,
                        onlineUserIds: onlineUserIds,
                        onSelect: onMentionSelected,
                      );
              },
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (showLocationButton)
                IconButton.filledTonal(
                  onPressed: sharing ? null : onShareLocation,
                  tooltip: 'Share my location',
                  icon: sharing
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 19),
                ),
              if (showLocationButton) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          minLines: 1,
                          maxLines: 6,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => onSend(),
                          contentInsertionConfiguration:
                              onContentInserted == null
                              ? null
                              : ContentInsertionConfiguration(
                                  allowedMimeTypes: const [
                                    'image/gif',
                                    'image/webp',
                                    'image/png',
                                    'image/jpeg',
                                  ],
                                  onContentInserted: (content) {
                                    if (content.hasData &&
                                        content.data != null) {
                                      onContentInserted!(content);
                                    }
                                  },
                                ),
                          decoration: InputDecoration(
                            hintText:
                                hintText ??
                                (editingMessage != null
                                    ? 'Edit your message'
                                    : replyingTo == null
                                    ? 'Message'
                                    : 'Write a reply'),
                            hintMaxLines: 1,
                            isDense: true,
                            contentPadding: const EdgeInsets.fromLTRB(
                              0,
                              6,
                              8,
                              6,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      // A GIF replaces the draft, so the picker stays out of
                      // edit mode. Collapse attachment actions while typing so
                      // the text field gets full width like Telegram.
                      if (editingMessage == null)
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: controller,
                          builder: (context, value, child) {
                            return AnimatedSize(
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.centerRight,
                              child: value.text.isEmpty
                                  ? child!
                                  : const SizedBox.shrink(),
                            );
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showAttachButton || showPollButton)
                                _BarAction(
                                  icon: showPollButton
                                      ? Icons.add_circle_outline_rounded
                                      : Icons.attach_file_rounded,
                                  tooltip: showPollButton
                                      ? 'Attach or vote'
                                      : 'Attach file',
                                  onPressed: sending || sharing
                                      ? null
                                      : () => _handlePlusAction(context),
                                ),
                              if (showGifButton)
                                _BarAction(
                                  icon: Icons.gif_box_rounded,
                                  tooltip: 'Stickers & GIFs',
                                  onPressed: sending || sharing
                                      ? null
                                      : onPickGif,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  final hasText = value.text.trim().isNotEmpty;
                  return hasText
                      ? IconButton.filled(
                          onPressed: sending ? null : onSend,
                          tooltip: editingMessage != null
                              ? 'Save changes'
                              : 'Send',
                          icon: sending
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  editingMessage != null
                                      ? Icons.check_rounded
                                      : Icons.send_rounded,
                                  size: 19,
                                ),
                        )
                      : IconButton.filledTonal(
                          onPressed: null,
                          tooltip: editingMessage != null
                              ? 'Save changes'
                              : 'Send',
                          icon: Icon(
                            editingMessage != null
                                ? Icons.check_rounded
                                : Icons.send_rounded,
                            size: 19,
                          ),
                        );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _handlePlusAction(BuildContext context) {
    if (!showPollButton) {
      onAttachFile();
      return;
    }
    if (!showAttachButton) {
      onStartPoll();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.attach_file_rounded),
                title: const Text('Attach file'),
                subtitle: const Text('Photo, GIF, or document'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onAttachFile();
                },
              ),
              ListTile(
                leading: const Icon(Icons.how_to_vote_rounded),
                title: const Text('Start a vote'),
                subtitle: const Text('Poll the crew on a plan'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onStartPoll();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}

/// Small icon slots that live inside the composer's text pill.
class _BarAction extends StatelessWidget {
  const _BarAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      iconSize: 19,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
      visualDensity: VisualDensity.compact,
      color: onPressed == null
          ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
          : scheme.onSurfaceVariant,
      icon: Icon(icon),
    );
  }
}

class _ComposerNoticeBar extends StatelessWidget {
  const _ComposerNoticeBar({
    required this.title,
    required this.preview,
    required this.cancelTooltip,
    required this.onCancel,
  });

  final String title;
  final String preview;
  final String cancelTooltip;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3.5, color: scheme.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: onCancel,
              tooltip: cancelTooltip,
              visualDensity: VisualDensity.compact,
              color: scheme.onSurfaceVariant,
              icon: const Icon(Icons.close_rounded, size: 17),
            ),
          ],
        ),
      ),
    );
  }
}

/// Members whose name matches the `@` run being typed.
class _MentionPopover extends StatelessWidget {
  const _MentionPopover({
    required this.draft,
    required this.onlineUserIds,
    required this.onSelect,
  });

  final ChatMentionDraft draft;
  final Set<String> onlineUserIds;
  final ValueChanged<UserProfile> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      constraints: const BoxConstraints(maxHeight: 232),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              child: Text(
                'Tag a member',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            for (final member in draft.matches)
              InkWell(
                onTap: () => onSelect(member),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                  child: Row(
                    children: [
                      MemberAvatar(
                        profile: member,
                        size: 28,
                        isOnline: onlineUserIds.contains(member.id),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          member.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        onlineUserIds.contains(member.id)
                            ? 'Online'
                            : 'Offline',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: onlineUserIds.contains(member.id)
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
