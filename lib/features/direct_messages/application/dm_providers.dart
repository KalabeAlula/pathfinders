import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/application/offline_status.dart';
import '../../../core/storage/storage_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/dm_cache.dart';
import '../data/supabase_dm_repository.dart';
import '../domain/dm_message.dart';
import '../domain/dm_repository.dart';
import '../domain/dm_thread.dart';

part 'dm_providers.g.dart';

/// Repository for a specific DM thread
@Riverpod(keepAlive: true)
DmRepository dmRepository(Ref ref, String threadId) =>
    SupabaseDmRepository(
      ref.watch(supabaseClientProvider),
      threadId: threadId,
      cache: DmCache(
        ref.watch(sharedPreferencesProvider),
        threadId: threadId,
      ),
      offlineStatus: ref.watch(offlineStatusProvider),
    );

/// Stream of messages in a specific DM thread
@riverpod
Stream<List<DmMessage>> dmMessages(Ref ref, String threadId) =>
    ref.watch(dmRepositoryProvider(threadId)).watchMessages(threadId);

/// Get or create a thread between two users
@riverpod
Future<DmThread> dmThreadForPeer(Ref ref, String peerId) async {
  final currentUserId = ref.watch(currentUserIdProvider);
  if (currentUserId == null) {
    throw Exception('Not authenticated');
  }

  // Create a temporary repository just to get/create the thread
  final repo = SupabaseDmRepository(
    ref.watch(supabaseClientProvider),
    threadId: 'temp',
  );

  return repo.getOrCreateThread(
    currentUserId: currentUserId,
    peerId: peerId,
  );
}
