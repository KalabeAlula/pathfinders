import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/file_downloader.dart';
import '../../auth/application/auth_providers.dart';
import '../domain/chat_failure.dart';

/// Cached signed URL for a chat attachment in `chat-attachments`.
final attachmentSignedUrlProvider = FutureProvider.autoDispose
    .family<String, String>((ref, path) {
      final client = ref.watch(supabaseClientProvider);
      return client.storage.from('chat-attachments').createSignedUrl(path, 3600);
    });

/// Handles file uploads and downloads for chat attachments.
///
/// Files are stored in Supabase Storage bucket 'chat-attachments' with
/// 5-day expiration. Supports both group chat and direct messages.
class AttachmentService {
  AttachmentService(this._client);

  final SupabaseClient _client;

  static const _maxFileSize = 15 * 1024 * 1024; // 15 MB
  static const _bucketId = 'chat-attachments';

  /// Uploads a file to storage and returns the storage path.
  ///
  /// Path format for group chat: `group/{circleId}/{senderId}/{uuid}_{filename}`
  /// Path format for DM: `dm/{threadId}/{senderId}/{uuid}_{filename}`
  ///
  /// Throws [ChatFailure] if the file is too large or upload fails.
  Future<String> uploadFile({
    required Uint8List fileBytes,
    required String fileName,
    required String senderId,
    String? circleId,
    String? threadId,
  }) async {
    // Validate that either circleId or threadId is provided
    if (circleId == null && threadId == null) {
      throw const ChatFailure('Either circleId or threadId must be provided');
    }
    if (circleId != null && threadId != null) {
      throw const ChatFailure('Cannot specify both circleId and threadId');
    }

    // Validate file size
    if (fileBytes.length > _maxFileSize) {
      final sizeMB = (_maxFileSize / (1024 * 1024)).toStringAsFixed(0);
      throw ChatFailure('File is too large. Maximum size is $sizeMB MB.');
    }

    // Generate UUID for unique filename
    final uuid = _generateUuid();
    final sanitizedName = _sanitizeFilename(fileName);

    // Build storage path
    final pathPrefix = circleId != null ? 'group/$circleId' : 'dm/$threadId';
    final path = '$pathPrefix/$senderId/${uuid}_$sanitizedName';

    try {
      // Upload to Supabase Storage
      await _client.storage
          .from(_bucketId)
          .uploadBinary(
            path,
            fileBytes,
            fileOptions: FileOptions(
              contentType: lookupMimeType(fileName),
              upsert: false, // Never overwrite
            ),
          );

      return path;
    } on StorageException catch (e) {
      // Try to delete the file if it was partially uploaded
      try {
        await _client.storage.from(_bucketId).remove([path]);
      } catch (_) {
        // Ignore cleanup errors
      }

      throw ChatFailure('Could not upload file: ${e.message}');
    } catch (e) {
      throw ChatFailure('Could not upload file: $e');
    }
  }

  /// Downloads a file from storage and opens or saves it for the platform.
  ///
  /// On mobile/desktop, caches the file in the temp directory and opens it
  /// with the native viewer. On Web, triggers a browser Blob download (with a
  /// new-tab fallback if a fetch/CORS error occurs).
  ///
  /// Throws [ChatFailure] if the file is expired or download fails.
  Future<FileDownloadOutcome> downloadAndOpenFile({
    required String path,
    required String fileName,
    required DateTime? expiresAt,
    required bool expired,
    String? mimeType,
  }) async {
    // Check if file is expired
    if (expired || (expiresAt != null && expiresAt.isBefore(DateTime.now()))) {
      throw const ChatFailure(
        'This file has expired and is no longer available.',
      );
    }

    try {
      return await FileDownloader.downloadAndOpen(
        fileName: fileName,
        mimeType: mimeType,
        fetchBytes: () => _client.storage.from(_bucketId).download(path),
        fallbackUrl: () => _client.storage.from(_bucketId).createSignedUrl(
          path,
          300, // 5 minutes
        ),
      );
    } on StorageException catch (e) {
      throw ChatFailure('Could not download file: ${e.message}');
    } on FileDownloadException catch (e) {
      throw ChatFailure(e.message);
    } catch (e) {
      if (e is ChatFailure) rethrow;
      throw ChatFailure('Could not download file: $e');
    }
  }

  /// Saves an image attachment to the device gallery on mobile or triggers a
  /// browser download on Web.
  ///
  /// Throws [ChatFailure] if the file is expired or saving fails.
  Future<FileDownloadOutcome> saveImageFile({
    required String path,
    required String fileName,
    required DateTime? expiresAt,
    required bool expired,
    String? mimeType,
  }) async {
    if (expired || (expiresAt != null && expiresAt.isBefore(DateTime.now()))) {
      throw const ChatFailure(
        'This file has expired and is no longer available.',
      );
    }

    try {
      return await FileDownloader.saveImage(
        fileName: fileName,
        mimeType: mimeType,
        fetchBytes: () => _client.storage.from(_bucketId).download(path),
        fallbackUrl: () => _client.storage.from(_bucketId).createSignedUrl(
          path,
          300,
        ),
      );
    } on StorageException catch (e) {
      throw ChatFailure('Could not save image: ${e.message}');
    } on FileDownloadException catch (e) {
      throw ChatFailure(e.message);
    } catch (e) {
      if (e is ChatFailure) rethrow;
      throw ChatFailure('Could not save image: $e');
    }
  }

  /// Deletes a file from storage (for rollback if message insert fails).
  Future<void> deleteFile(String path) async {
    try {
      await _client.storage.from(_bucketId).remove([path]);
    } on StorageException catch (e) {
      // Log but don't throw - this is cleanup, failure is not critical
      debugPrint('Failed to delete file $path: ${e.message}');
    }
  }

  /// Sanitizes filename to remove potentially problematic characters.
  String _sanitizeFilename(String fileName) {
    // Remove path separators and other unsafe characters
    var safe = fileName.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');

    // Limit length to 100 chars (UUID + underscore takes ~37 chars)
    if (safe.length > 100) {
      final ext = _getFileExtension(safe);
      final nameWithoutExt = safe.substring(0, safe.length - ext.length);
      safe = '${nameWithoutExt.substring(0, 100 - ext.length)}$ext';
    }

    return safe;
  }

  String _getFileExtension(String fileName) {
    final lastDot = fileName.lastIndexOf('.');
    return lastDot == -1 ? '' : fileName.substring(lastDot);
  }

  /// Generates a UUID v4 for unique file identification.
  String _generateUuid() {
    // Simple UUID v4 generation (not cryptographically secure but good enough)
    final random = DateTime.now().microsecondsSinceEpoch;
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
      RegExp(r'[xy]'),
      (match) {
        final r = (random + (random / 16).floor()) % 16 | 0;
        final v = match.group(0) == 'x' ? r : (r & 0x3 | 0x8);
        return v.toRadixString(16);
      },
    );
  }
}
