import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/widgets/member_avatar.dart';
import '../../../core/application/clock_provider.dart';
import '../../chat/domain/chat_mentions.dart';
import '../../chat/domain/chat_message.dart';
import '../../chat/presentation/widgets/chat_composer.dart';
import '../../circle/domain/circle_member.dart';
import '../../circle/presentation/member_status_label.dart';

/// 1-on-1 chat screen for direct messages between two circle members.
///
/// Reuses the same Telegram-style bubbles, composer, and swipe-to-reply
/// from group chat, but displays peer avatar/status and streams from
/// direct_threads/direct_messages instead of circles/chat_messages.
class DirectChatScreen extends ConsumerStatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.peerId,
    required this.peerMember,
  });

  final String peerId;
  final CircleMember? peerMember;

  @override
  ConsumerState<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends ConsumerState<DirectChatScreen> {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  final _mentionDraft = ValueNotifier<ChatMentionDraft?>(null);

  bool _sending = false;
  bool _sharing = false;
  ChatMessage? _replyTo;
  ChatMessage? _editing;

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    _mentionDraft.dispose();
    super.dispose();
  }

  void _send() {
    // TODO: Implement send message
    if (_textController.text.trim().isEmpty) return;
    setState(() => _sending = true);

    // Simulate sending
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        _textController.clear();
        setState(() => _sending = false);
      }
    });
  }

  void _shareLocation() {
    // TODO: Implement share location
  }

  void _pickGif() {
    // TODO: Implement GIF picker
  }

  void _startPoll() {
    // Polls might not make sense in DMs, so we can disable this
  }

  void _attachFile() {
    // TODO: Implement file attachment for DMs
    // Will follow same pattern as group chat once DM repository is ready
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = ref.watch(appClockProvider).value ?? DateTime.now();

    // TODO: Wire up direct_threads and direct_messages providers
    final peer = widget.peerMember;
    final status = peer?.status;
    final online = status?.isOnlineAt(now) ?? false;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 40,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            if (peer != null) ...[
              MemberAvatar(
                profile: peer.profile,
                size: 36,
                isOnline: online,
                isPaused: status?.isPaused ?? false,
                isApproximate: status?.isApproximate ?? false,
                showStatusBadge: status != null,
                animate: false,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peer.profile.firstName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (status != null)
                      Text(
                        describeMemberStatus(peer, now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ] else
              const Text('Direct message'),
          ],
        ),
        actions: [
          // Optional: Add more actions (video call, info, etc.)
          IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () {
              // TODO: Show DM thread options (mute, clear, block, etc.)
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (peer != null) ...[
                      MemberAvatar(
                        profile: peer.profile,
                        size: 72,
                        isOnline: online,
                        isPaused: status?.isPaused ?? false,
                        isApproximate: status?.isApproximate ?? false,
                        showStatusBadge: status != null,
                        animate: false,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        peer.profile.displayName,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your direct messages with ${peer.profile.firstName} '
                        'will appear here.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ] else
                      Text(
                        'Loading...',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // TODO: Add _Composer widget here
          // Real composer with same functionality as group chat
          SafeArea(
            top: false,
            child: ChatComposer(
              controller: _textController,
              focusNode: _focusNode,
              sending: _sending,
              sharing: _sharing,
              replyingTo: _replyTo,
              editing: _editing,
              mentionDraft: _mentionDraft,
              onlineUserIds: const {}, // No mentions in DMs
              onCancelReply: () => setState(() => _replyTo = null),
              onCancelEdit: () => setState(() => _editing = null),
              onMentionSelected: (_) {}, // Not used in DMs
              onSend: _send,
              onShareLocation: _shareLocation,
              onPickGif: _pickGif,
              onStartPoll: _startPoll,
              onAttachFile: _attachFile,
              hintText: peer != null
                  ? 'Message ${peer.profile.firstName}'
                  : 'Message',
              showPollButton: false, // Disable polls in DMs
            ),
          ),
        ],
      ),
    );
  }
}
