import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/application/offline_status.dart';
import '../../../core/storage/storage_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/dm_cache.dart';
import '../data/dm_thread_map_store.dart';
import '../data/supabase_dm_repository.dart';
import '../domain/dm_message.dart';
import '../domain/dm_repository.dart';
import '../domain/dm_thread.dart';

part 'dm_providers.g.dart';

@Riverpod(keepAlive: true)
DmThreadMapStore dmThreadMapStore(Ref ref) =>
    DmThreadMapStore(ref.watch(sharedPreferencesProvider));

/// Repository for a specific DM thread. Watches [currentUserIdProvider] so
/// signing out disposes all in-memory thread state.
@Riverpod(keepAlive: true)
DmRepository dmRepository(Ref ref, String threadId) {
  ref.watch(currentUserIdProvider);
  return SupabaseDmRepository(
    ref.watch(supabaseClientProvider),
    threadId: threadId,
    cache: DmCache(
      ref.watch(sharedPreferencesProvider),
      threadId: threadId,
    ),
    offlineStatus: ref.watch(offlineStatusProvider),
  );
}

/// Stream of messages in a specific DM thread, kept alive for visited threads
/// so reopening a DM renders instantaneously with zero loading spinner.
@Riverpod(keepAlive: true)
Stream<List<DmMessage>> dmMessages(Ref ref, String threadId) {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(dmRepositoryProvider(threadId)).watchMessages(threadId);
}

/// Get or create a thread between two users, kept alive and persisted to
/// [DmThreadMapStore] so future opens resolve synchronously on frame 1.
@Riverpod(keepAlive: true)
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

  final thread = await repo.getOrCreateThread(
    currentUserId: currentUserId,
    peerId: peerId,
  );
  await ref
      .read(dmThreadMapStoreProvider)
      .write(currentUserId, peerId, thread.id);
  return thread;
}
