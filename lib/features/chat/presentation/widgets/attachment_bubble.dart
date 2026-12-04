import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/file_downloader.dart';
import '../../../auth/application/auth_providers.dart';
import '../../domain/chat_message.dart';
import '../../data/attachment_service.dart';

/// A bubble widget for displaying file attachments in chat.
///
/// Shows file icon, name, size, and expiration info. Supports downloading
/// and opening files. Shows "expired" placeholder for expired files.
class AttachmentBubble extends ConsumerStatefulWidget {
  const AttachmentBubble({
    super.key,
    required this.message,
    required this.bubbleColor,
    required this.textColor,
    required this.mutedColor,
    this.quote,
    this.isMine = false,
  });

  final ChatMessage message;
  final Color bubbleColor;
  final Color textColor;
  final Color mutedColor;
  final Widget? quote;
  final bool isMine;

  @override
  ConsumerState<AttachmentBubble> createState() => _AttachmentBubbleState();
}

class _AttachmentBubbleState extends ConsumerState<AttachmentBubble> {
  bool _downloading = false;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;

    // Show expired placeholder if file is no longer available
    if (!message.attachmentIsAvailable) {
      return _ExpiredPlaceholder(
        bubbleColor: widget.bubbleColor,
        mutedColor: widget.mutedColor,
      );
    }

    final fileName = message.attachmentName ?? 'File';
    final fileSize = message.attachmentSizeFormatted;
    final daysLeft = message.daysUntilExpiration;

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.bubbleColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quote (if any)
          if (widget.quote != null) ...[
            widget.quote!,
            const SizedBox(height: 8),
          ],

          // File info row
          Row(
            children: [
              // File type icon
              _FileTypeIcon(
                mimeType: message.attachmentMime,
                color: widget.textColor,
              ),
              const SizedBox(width: 12),

              // File name and size
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      style: TextStyle(
                        color: widget.textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fileSize,
                      style: TextStyle(color: widget.mutedColor, fontSize: 12),
                    ),
                  ],
                ),
              ),

              // Download button
              if (_downloading)
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(widget.textColor),
                  ),
                )
              else
                IconButton(
                  icon: Icon(Icons.download_rounded, color: widget.textColor),
                  iconSize: 24,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: _downloadAndOpen,
                ),
            ],
          ),

          // Expiration info
          if (daysLeft != null) ...[
            const SizedBox(height: 8),
            _ExpirationLabel(daysLeft: daysLeft, mutedColor: widget.mutedColor),
          ],
        ],
      ),
    );
  }

  Future<void> _downloadAndOpen() async {
    final message = widget.message;
    if (!message.attachmentIsAvailable) {
      _showMessage('This file has expired');
      return;
    }

    setState(() => _downloading = true);

    try {
      final client = ref.read(supabaseClientProvider);
      final service = AttachmentService(client);
      final fileName = message.attachmentName ?? 'file';

      final outcome = await service.downloadAndOpenFile(
        path: message.attachmentPath!,
        fileName: fileName,
        expiresAt: message.attachmentExpiresAt,
        expired: message.attachmentExpired,
        mimeType: message.attachmentMime,
      );

      if (!mounted) return;
      switch (outcome) {
        case FileDownloadOutcome.downloaded:
          _showMessage('Downloaded $fileName');
        case FileDownloadOutcome.openedInBrowser:
          _showMessage('Opened $fileName in a new tab');
        case FileDownloadOutcome.opened:
          break;
      }
    } catch (error) {
      _showMessage(error.toString());
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}

/// Icon representing the file type based on MIME type.
class _FileTypeIcon extends StatelessWidget {
  const _FileTypeIcon({required this.mimeType, required this.color});

  final String? mimeType;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final icon = _getIconForMimeType(mimeType);
    return Icon(icon, color: color, size: 40);
  }

  IconData _getIconForMimeType(String? mime) {
    if (mime == null) return Icons.insert_drive_file_rounded;

    // Images
    if (mime.startsWith('image/')) {
      return Icons.image_rounded;
    }

    // Videos
    if (mime.startsWith('video/')) {
      return Icons.videocam_rounded;
    }

    // Audio
    if (mime.startsWith('audio/')) {
      return Icons.audiotrack_rounded;
    }

    // Documents
    if (mime == 'application/pdf') {
      return Icons.picture_as_pdf_rounded;
    }
    if (mime.contains('word') || mime.contains('document')) {
      return Icons.description_rounded;
    }
    if (mime.contains('sheet') || mime.contains('excel')) {
      return Icons.table_chart_rounded;
    }
    if (mime.contains('presentation') || mime.contains('powerpoint')) {
      return Icons.slideshow_rounded;
    }

    // Archives
    if (mime.contains('zip') || mime.contains('compressed')) {
      return Icons.folder_zip_rounded;
    }

    // Text files
    if (mime.startsWith('text/')) {
      return Icons.text_snippet_rounded;
    }

    // Default
    return Icons.insert_drive_file_rounded;
  }
}

/// Label showing how many days until the file expires.
class _ExpirationLabel extends StatelessWidget {
  const _ExpirationLabel({required this.daysLeft, required this.mutedColor});

  final int daysLeft;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    final text = daysLeft == 0
        ? 'Expires today'
        : daysLeft == 1
        ? 'Expires tomorrow'
        : 'Expires in ${daysLeft}d';

    // Color code based on urgency
    final color = daysLeft >= 3
        ? mutedColor
        : daysLeft >= 1
        ? Colors.orange.shade700
        : Colors.red.shade700;

    return Row(
      children: [
        Icon(Icons.schedule_rounded, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// Placeholder shown when a file has expired.
class _ExpiredPlaceholder extends StatelessWidget {
  const _ExpiredPlaceholder({
    required this.bubbleColor,
    required this.mutedColor,
  });

  final Color bubbleColor;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bubbleColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: mutedColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, color: mutedColor, size: 20),
          const SizedBox(width: 8),
          Text(
            'File expired',
            style: TextStyle(
              color: mutedColor,
              fontSize: 14,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}
