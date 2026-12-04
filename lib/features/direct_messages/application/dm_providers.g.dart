// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dm_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(dmThreadMapStore)
final dmThreadMapStoreProvider = DmThreadMapStoreProvider._();

final class DmThreadMapStoreProvider
    extends
        $FunctionalProvider<
          DmThreadMapStore,
          DmThreadMapStore,
          DmThreadMapStore
        >
    with $Provider<DmThreadMapStore> {
  DmThreadMapStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'dmThreadMapStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$dmThreadMapStoreHash();

  @$internal
  @override
  $ProviderElement<DmThreadMapStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DmThreadMapStore create(Ref ref) {
    return dmThreadMapStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DmThreadMapStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DmThreadMapStore>(value),
    );
  }
}

String _$dmThreadMapStoreHash() => r'1a7df7bed6be53f369288581f9c5b060a1614f4e';

/// Repository for a specific DM thread. Watches [currentUserIdProvider] so
/// signing out disposes all in-memory thread state.

@ProviderFor(dmRepository)
final dmRepositoryProvider = DmRepositoryFamily._();

/// Repository for a specific DM thread. Watches [currentUserIdProvider] so
/// signing out disposes all in-memory thread state.

final class DmRepositoryProvider
    extends $FunctionalProvider<DmRepository, DmRepository, DmRepository>
    with $Provider<DmRepository> {
  /// Repository for a specific DM thread. Watches [currentUserIdProvider] so
  /// signing out disposes all in-memory thread state.
  DmRepositoryProvider._({
    required DmRepositoryFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'dmRepositoryProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$dmRepositoryHash();

  @override
  String toString() {
    return r'dmRepositoryProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<DmRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DmRepository create(Ref ref) {
    final argument = this.argument as String;
    return dmRepository(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DmRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DmRepository>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is DmRepositoryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$dmRepositoryHash() => r'826626f970aabf03d78a0f1aaa15a36d8e8e8d2a';

/// Repository for a specific DM thread. Watches [currentUserIdProvider] so
/// signing out disposes all in-memory thread state.

final class DmRepositoryFamily extends $Family
    with $FunctionalFamilyOverride<DmRepository, String> {
  DmRepositoryFamily._()
    : super(
        retry: null,
        name: r'dmRepositoryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// Repository for a specific DM thread. Watches [currentUserIdProvider] so
  /// signing out disposes all in-memory thread state.

  DmRepositoryProvider call(String threadId) =>
      DmRepositoryProvider._(argument: threadId, from: this);

  @override
  String toString() => r'dmRepositoryProvider';
}

/// Stream of messages in a specific DM thread, kept alive for visited threads
/// so reopening a DM renders instantaneously with zero loading spinner.

@ProviderFor(dmMessages)
final dmMessagesProvider = DmMessagesFamily._();

/// Stream of messages in a specific DM thread, kept alive for visited threads
/// so reopening a DM renders instantaneously with zero loading spinner.

final class DmMessagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<DmMessage>>,
          List<DmMessage>,
          Stream<List<DmMessage>>
        >
    with $FutureModifier<List<DmMessage>>, $StreamProvider<List<DmMessage>> {
  /// Stream of messages in a specific DM thread, kept alive for visited threads
  /// so reopening a DM renders instantaneously with zero loading spinner.
  DmMessagesProvider._({
    required DmMessagesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'dmMessagesProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$dmMessagesHash();

  @override
  String toString() {
    return r'dmMessagesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<DmMessage>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<DmMessage>> create(Ref ref) {
    final argument = this.argument as String;
    return dmMessages(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is DmMessagesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$dmMessagesHash() => r'017e2d3c750ae756f31667cddb20cc0ab9a97f26';

/// Stream of messages in a specific DM thread, kept alive for visited threads
/// so reopening a DM renders instantaneously with zero loading spinner.

final class DmMessagesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<DmMessage>>, String> {
  DmMessagesFamily._()
    : super(
        retry: null,
        name: r'dmMessagesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// Stream of messages in a specific DM thread, kept alive for visited threads
  /// so reopening a DM renders instantaneously with zero loading spinner.

  DmMessagesProvider call(String threadId) =>
      DmMessagesProvider._(argument: threadId, from: this);

  @override
  String toString() => r'dmMessagesProvider';
}

/// Get or create a thread between two users, kept alive and persisted to
/// [DmThreadMapStore] so future opens resolve synchronously on frame 1.

@ProviderFor(dmThreadForPeer)
final dmThreadForPeerProvider = DmThreadForPeerFamily._();

/// Get or create a thread between two users, kept alive and persisted to
/// [DmThreadMapStore] so future opens resolve synchronously on frame 1.

final class DmThreadForPeerProvider
    extends
        $FunctionalProvider<AsyncValue<DmThread>, DmThread, FutureOr<DmThread>>
    with $FutureModifier<DmThread>, $FutureProvider<DmThread> {
  /// Get or create a thread between two users, kept alive and persisted to
  /// [DmThreadMapStore] so future opens resolve synchronously on frame 1.
  DmThreadForPeerProvider._({
    required DmThreadForPeerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'dmThreadForPeerProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$dmThreadForPeerHash();

  @override
  String toString() {
    return r'dmThreadForPeerProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<DmThread> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<DmThread> create(Ref ref) {
    final argument = this.argument as String;
    return dmThreadForPeer(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is DmThreadForPeerProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$dmThreadForPeerHash() => r'130b7c48d773c2ded0e62616348cffc22196cbb5';

/// Get or create a thread between two users, kept alive and persisted to
/// [DmThreadMapStore] so future opens resolve synchronously on frame 1.

final class DmThreadForPeerFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<DmThread>, String> {
  DmThreadForPeerFamily._()
    : super(
        retry: null,
        name: r'dmThreadForPeerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// Get or create a thread between two users, kept alive and persisted to
  /// [DmThreadMapStore] so future opens resolve synchronously on frame 1.

  DmThreadForPeerProvider call(String peerId) =>
      DmThreadForPeerProvider._(argument: peerId, from: this);

  @override
  String toString() => r'dmThreadForPeerProvider';
}
