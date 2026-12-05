import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';

import '../../../app/widgets/member_avatar.dart';
import '../../../core/application/clock_provider.dart';
import '../../../core/utils/image_compressor.dart';
import '../../../core/utils/keyboard_media.dart';
import '../../auth/application/auth_providers.dart';
import '../../chat/domain/chat_mentions.dart';
import '../../chat/domain/chat_message.dart';
import '../../chat/presentation/widgets/attachment_bubble.dart';
import '../../chat/presentation/widgets/chat_composer.dart';
import '../../chat/presentation/widgets/gif_bubble.dart';
import '../../chat/presentation/widgets/gif_picker_sheet.dart';
import '../../chat/presentation/widgets/location_bubble.dart';
import '../../chat/presentation/widgets/swipe_to_reply.dart';
import '../../chat/presentation/widgets/text_bubble.dart';
import '../../circle/domain/circle_member.dart';
import '../../circle/presentation/member_status_label.dart';
import '../../location/application/telemetry_providers.dart';
import '../../navigation/application/navigation_providers.dart';
import '../../navigation/domain/navigation_failure.dart';
import '../application/dm_providers.dart';
import '../domain/dm_failure.dart';
import '../domain/dm_message.dart';
import '../domain/dm_repository.dart';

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
  final _scroll = ScrollController();
  final _messageKeys = <String, GlobalKey>{};

  bool _sending = false;
  bool _sharing = false;
  String? _error;
  DmMessage? _replyTo;
  DmMessage? _editing;
  String? _threadId;
  String? _highlightedId;
  Timer? _highlightTimer;
  bool _loadingOlder = false;
  bool _markedInitialRead = false;
  String? _lastMarkedPeerMessageId;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    final currentUserId = ref.read(currentUserIdProvider);
    if (currentUserId != null) {
      _threadId =
          ref.read(dmThreadForPeerProvider(widget.peerId)).value?.id ??
          ref.read(dmThreadMapStoreProvider).read(currentUserId, widget.peerId);
    }
    if (_threadId != null) {
      _markReadOnce(_threadId!);
    }
    unawaited(_resolveThread());
  }

  void _onScroll() {
    final threadId = _threadId;
    if (_loadingOlder || threadId == null || !_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      unawaited(_loadOlderMessages(threadId));
    }
  }

  Future<void> _loadOlderMessages(String threadId) async {
    final repo = ref.read(dmRepositoryProvider(threadId));
    if (!repo.hasMoreOlder || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      await repo.loadOlder();
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _resolveThread() async {
    try {
      final thread = await ref.read(
        dmThreadForPeerProvider(widget.peerId).future,
      );
      if (!mounted) return;
      if (_threadId != thread.id) {
        setState(() => _threadId = thread.id);
      }
      _markReadOnce(thread.id);
    } catch (error, stack) {
      developer.log(
        'Failed to initialize DM thread',
        name: 'pathfinders.dm.screen',
        error: error,
        stackTrace: stack,
      );
      if (mounted && _threadId == null) {
        setState(() => _error = 'Failed to load conversation: $error');
      }
    }
  }

  void _markReadOnce(String threadId, {String? latestPeerMessageId}) {
    if (latestPeerMessageId != null) {
      if (_lastMarkedPeerMessageId == latestPeerMessageId) return;
      _lastMarkedPeerMessageId = latestPeerMessageId;
    } else {
      if (_markedInitialRead) return;
      _markedInitialRead = true;
    }
    unawaited(_markRead(threadId));
  }

  Future<void> _markRead(String threadId) async {
    try {
      await ref.read(dmRepositoryProvider(threadId)).markThreadRead(threadId);
    } catch (_) {
      // Ignore errors marking as read
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _textController.dispose();
    _focusNode.dispose();
    _mentionDraft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  DmSender? get _localEcho {
    final currentUserId = ref.read(currentUserIdProvider);
    final peer = widget.peerMember;
    if (currentUserId == null || peer == null) return null;

    return const DmSender(displayName: 'You', avatarColor: 0xFF6F9E62);
  }

  Future<void> _send() async {
    final threadId = _threadId;
    final currentUserId = ref.read(currentUserIdProvider);
    if (threadId == null || currentUserId == null) return;

    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;

    final editing = _editing;
    final replyTo = _replyTo;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      if (editing != null) {
        if (text != editing.text) {
          await ref
              .read(dmRepositoryProvider(threadId))
              .editText(messageId: editing.id, text: text);
        }
        if (!mounted) return;
        _leaveEditMode();
        return;
      }

      _textController.clear();
      setState(() => _replyTo = null);

      await ref
          .read(dmRepositoryProvider(threadId))
          .sendText(
            threadId: threadId,
            senderId: currentUserId,
            text: text,
            replyTo: replyTo,
            localEcho: _localEcho,
          );
    } on DmFailure catch (failure) {
      if (!mounted) return;
      if (editing == null) {
        setState(() {
          _replyTo ??= replyTo;
          if (_textController.text.isEmpty) {
            _textController.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
          _error = failure.message;
        });
        return;
      }
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _shareLocation() async {
    final threadId = _threadId;
    final currentUserId = ref.read(currentUserIdProvider);
    if (threadId == null || currentUserId == null || _sharing) return;

    setState(() {
      _sharing = true;
      _error = null;
    });

    final messenger = ScaffoldMessenger.of(context);
    try {
      final telemetry = ref.read(telemetryControllerProvider(currentUserId));
      var reading = telemetry.lastReading;

      if (reading == null) {
        await ref
            .read(telemetryControllerProvider(currentUserId).notifier)
            .requestAccess();
        if (!mounted) return;
        reading = ref
            .read(telemetryControllerProvider(currentUserId))
            .lastReading;
      }

      if (reading == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Waiting for a location fix…')),
        );
        return;
      }

      String? label;
      try {
        label = await ref
            .read(navigationGatewayProvider)
            .reverseGeocode(reading.point);
      } on NavigationFailure {
        label = null;
      }
      if (!mounted) return;

      await ref
          .read(dmRepositoryProvider(threadId))
          .shareLocation(
            threadId: threadId,
            senderId: currentUserId,
            latitude: reading.point.latitude,
            longitude: reading.point.longitude,
            placeLabel: label,
            replyTo: _replyTo,
            localEcho: _localEcho,
          );
      if (!mounted) return;
      setState(() => _replyTo = null);
    } on DmFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _pickGif() async {
    final threadId = _threadId;
    final currentUserId = ref.read(currentUserIdProvider);
    if (threadId == null ||
        currentUserId == null ||
        _sending ||
        _sharing ||
        _editing != null) {
      return;
    }

    final url = await showGifPickerSheet(context);
    if (!mounted || url == null) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await ref
          .read(dmRepositoryProvider(threadId))
          .sendGif(
            threadId: threadId,
            senderId: currentUserId,
            url: url,
            replyTo: _replyTo,
            localEcho: _localEcho,
          );
      if (!mounted) return;
      setState(() => _replyTo = null);
    } on DmFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attachFile() async {
    final threadId = _threadId;
    final currentUserId = ref.read(currentUserIdProvider);
    if (threadId == null ||
        currentUserId == null ||
        _sending ||
        _sharing ||
        _editing != null) {
      return;
    }

    final result = await FilePicker.pickFiles(type: FileType.any);
    if (!mounted || result.isEmpty) return;

    final file = result.first;
    final bytes = await file.readAsBytes();
    await _sendFileBytes(bytes: bytes, fileName: file.name);
  }

  Future<void> _onContentInserted(KeyboardInsertedContent content) async {
    final data = content.data;
    if (data == null ||
        data.isEmpty ||
        _sending ||
        _sharing ||
        _editing != null) {
      return;
    }
    await _sendFileBytes(
      bytes: data,
      fileName: keyboardInsertedFileName(content),
      explicitMimeType: content.mimeType,
    );
  }

  Future<void> _sendFileBytes({
    required Uint8List bytes,
    required String fileName,
    String? explicitMimeType,
  }) async {
    final threadId = _threadId;
    final currentUserId = ref.read(currentUserIdProvider);
    if (!mounted || threadId == null || currentUserId == null) return;

    if (bytes.length > 15 * 1024 * 1024) {
      setState(() => _error = 'File is too large (max 15 MB)');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final rawMime =
          explicitMimeType ??
          lookupMimeType(fileName, headerBytes: bytes) ??
          'application/octet-stream';
      final prepared = await compressImageIfNeeded(
        bytes: bytes,
        fileName: fileName,
        mimeType: rawMime,
      );

      await ref
          .read(dmRepositoryProvider(threadId))
          .sendFile(
            threadId: threadId,
            senderId: currentUserId,
            fileBytes: prepared.bytes,
            fileName: prepared.fileName,
            mimeType: prepared.mimeType,
            replyTo: _replyTo,
            localEcho: _localEcho,
          );
      if (!mounted) return;
      setState(() => _replyTo = null);
    } on DmFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startReply(DmMessage message) {
    final wasEditing = _editing != null;
    setState(() {
      _replyTo = message;
      _editing = null;
    });
    if (wasEditing) _textController.clear();
    _focusNode.requestFocus();
  }

  void _startEdit(DmMessage message) {
    setState(() {
      _editing = message;
      _replyTo = null;
    });
    final body = message.text ?? '';
    _textController.value = TextEditingValue(
      text: body,
      selection: TextSelection.collapsed(offset: body.length),
    );
    _focusNode.requestFocus();
  }

  void _leaveEditMode() {
    _textController.clear();
    _focusNode.unfocus();
    setState(() => _editing = null);
  }

  Future<void> _confirmDelete(DmMessage message) async {
    final threadId = _threadId;
    if (threadId == null) return;

    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this message?'),
        content: const Text(
          'It will be deleted for both you and the recipient.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await ref.read(dmRepositoryProvider(threadId)).deleteMessage(message.id);
      if (!mounted) return;
      if (_editing?.id == message.id) _leaveEditMode();
    } on DmFailure catch (failure) {
      if (!mounted) return;
      setState(() => _error = failure.message);
    }
  }

  Future<void> _showMessageActions(DmMessage message) async {
    final currentUserId = ref.read(currentUserIdProvider);
    if (currentUserId == null) return;

    const reply = 'reply';
    const edit = 'edit';
    const delete = 'delete';
    final isMine = message.senderId == currentUserId;
    final canEdit = isMine && message.kind == ChatMessageKind.text;

    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(Icons.reply_rounded, color: scheme.primary),
                  title: const Text('Reply'),
                  subtitle: Text(
                    'Quote ${message.senderFirstName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, reply),
                ),
                if (canEdit)
                  ListTile(
                    leading: Icon(Icons.edit_rounded, color: scheme.primary),
                    title: const Text('Edit message'),
                    subtitle: Text(
                      message.text ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(context, edit),
                  ),
                if (isMine)
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: scheme.error,
                    ),
                    title: Text(
                      'Delete message',
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () => Navigator.pop(context, delete),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted) return;
    switch (choice) {
      case reply:
        _startReply(message);
      case edit:
        _startEdit(message);
      case delete:
        await _confirmDelete(message);
    }
  }

  GlobalKey _keyFor(String messageId) =>
      _messageKeys.putIfAbsent(messageId, GlobalKey.new);

  /// Brings an older message back into view and flashes it.
  Future<void> _scrollToMessage(String messageId) async {
    final threadId = _threadId;
    if (threadId == null) return;
    final items = ref.read(dmMessagesProvider(threadId)).value;
    if (items == null) return;

    final index = items.indexWhere((message) => message.id == messageId);
    if (index < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That message is no longer in the thread.'),
        ),
      );
      return;
    }

    _highlightTimer?.cancel();
    setState(() => _highlightedId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _highlightedId = null);
    });

    final built = _messageKeys[messageId]?.currentContext;
    if (built != null) {
      await Scrollable.ensureVisible(
        built,
        alignment: 0.35,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (!_scroll.hasClients) return;
    final listIndex = items.length - 1 - index;
    final estimate = (listIndex * 72.0).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    await _scroll.animateTo(
      estimate,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;

    final revealed = _messageKeys[messageId]?.currentContext;
    if (revealed != null && revealed.mounted) {
      await Scrollable.ensureVisible(
        revealed,
        alignment: 0.35,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = ref.watch(appClockProvider).value ?? DateTime.now();
    final currentUserId = ref.watch(currentUserIdProvider);

    final peer = widget.peerMember;
    final status = peer?.status;
    final online = status?.isOnlineAt(now) ?? false;

    final resolvedThreadId =
        _threadId ??
        ref.watch(dmThreadForPeerProvider(widget.peerId)).value?.id;
    final messages = resolvedThreadId != null
        ? ref.watch(dmMessagesProvider(resolvedThreadId))
        : const AsyncValue<List<DmMessage>>.loading();

    if (resolvedThreadId != null) {
      ref.listen(dmMessagesProvider(resolvedThreadId), (_, next) {
        final items = next.value;
        if (items == null || items.isEmpty || currentUserId == null) return;
        for (var i = items.length - 1; i >= 0; i--) {
          final m = items[i];
          if (m.senderId != currentUserId) {
            _markReadOnce(resolvedThreadId, latestPeerMessageId: m.id);
            break;
          }
        }
      });
    }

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
            child: messages.when(
              data: (items) => items.isEmpty
                  ? _EmptyDmThread(peer: peer)
                  : ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      itemCount: items.length + (_loadingOlder ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (_loadingOlder && index == items.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        }
                        final message = items[items.length - 1 - index];
                        final isMine = message.senderId == currentUserId;
                        final highlighted = message.id == _highlightedId;
                        return RepaintBoundary(
                          child: GestureDetector(
                            key: _keyFor(message.id),
                            onLongPress: () => _showMessageActions(message),
                            child: SwipeToReply(
                              onReply: () => _startReply(message),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOut,
                                decoration: BoxDecoration(
                                  color: highlighted
                                      ? scheme.primary.withValues(alpha: 0.12)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: _DmMessageRow(
                                  message: message,
                                  isMine: isMine,
                                  onShowQuote: message.replyTo == null
                                      ? null
                                      : () => _scrollToMessage(
                                          message.replyTo!.id,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
              loading: () => const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: scheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Could not load messages',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        error.toString(),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        onPressed: () {
                          final id = resolvedThreadId;
                          if (id != null) {
                            ref.invalidate(dmMessagesProvider(id));
                          } else {
                            unawaited(_resolveThread());
                          }
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          SafeArea(
            top: false,
            child: ChatComposer(
              controller: _textController,
              focusNode: _focusNode,
              sending: _sending,
              sharing: _sharing,
              replyingTo: _replyTo?.toChatMessage(),
              editing: _editing?.toChatMessage(),
              mentionDraft: _mentionDraft,
              onlineUserIds: const {}, // No mentions in DMs
              onCancelReply: () => setState(() => _replyTo = null),
              onCancelEdit: _leaveEditMode,
              onMentionSelected: (_) {}, // Not used in DMs
              onSend: _send,
              onShareLocation: _shareLocation,
              onPickGif: _pickGif,
              onStartPoll: () {}, // Disabled in DMs
              onAttachFile: _attachFile,
              onContentInserted: _onContentInserted,
              hintText: peer != null
                  ? 'Message ${peer.profile.firstName}'
                  : 'Message',
              showPollButton: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDmThread extends StatelessWidget {
  const _EmptyDmThread({this.peer});

  final CircleMember? peer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (peer != null) ...[
              MemberAvatar(
                profile: peer!.profile,
                size: 72,
                isOnline: false,
                showStatusBadge: false,
                animate: false,
              ),
              const SizedBox(height: 16),
              Text(
                peer!.profile.displayName,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Your direct messages with ${peer!.profile.firstName} '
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
    );
  }
}

class _DmMessageRow extends StatelessWidget {
  const _DmMessageRow({
    required this.message,
    required this.isMine,
    this.onShowQuote,
  });

  final DmMessage message;
  final bool isMine;
  final VoidCallback? onShowQuote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final bubbleColor = isMine
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final textColor = isMine
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final mutedColor = textColor.withValues(alpha: 0.7);

    Widget bubble;
    if (message.isFile) {
      bubble = AttachmentBubble(
        message: message.toChatMessage(),
        bubbleColor: bubbleColor,
        textColor: textColor,
        mutedColor: mutedColor,
        isMine: isMine,
        quote: message.replyTo == null
            ? null
            : _QuoteCard(
                reply: message.replyTo!,
                isMine: isMine,
                onTap: onShowQuote,
              ),
      );
    } else if (message.isGif) {
      bubble = GifBubble(
        message: message.toChatMessage(),
        bubbleColor: bubbleColor,
        textColor: textColor,
        mutedColor: mutedColor,
        isMine: isMine,
        quote: message.replyTo == null
            ? null
            : _QuoteCard(
                reply: message.replyTo!,
                isMine: isMine,
                onTap: onShowQuote,
              ),
      );
    } else if (message.hasLocation) {
      bubble = LocationBubble(
        message: message.toChatMessage(),
        bubbleColor: bubbleColor,
        textColor: textColor,
        mutedColor: mutedColor,
        quote: message.replyTo == null
            ? null
            : _QuoteCard(
                reply: message.replyTo!,
                isMine: isMine,
                onTap: onShowQuote,
              ),
        onTap: null, // TODO: Show on map if needed
      );
    } else {
      bubble = TextBubble(
        message: message.toChatMessage(),
        bubbleColor: bubbleColor,
        textColor: textColor,
        mutedColor: mutedColor,
        isMine: isMine,
        members: const [], // No mentions in DMs
        mentionColor: textColor,
        mentionBackground: Colors.transparent,
        quote: message.replyTo == null
            ? null
            : _QuoteCard(
                reply: message.replyTo!,
                isMine: isMine,
                onTap: onShowQuote,
              ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!isMine) ...[const SizedBox(width: 48)],
          Flexible(child: bubble),
          if (isMine) const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.reply, required this.isMine, this.onTap});

  final ChatMessageReply reply;
  final bool isMine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final barColor = isMine
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final nameColor = barColor;
    final textColor = barColor.withValues(alpha: 0.7);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 2.5, color: barColor),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      reply.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: nameColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      reply.preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textColor,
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
