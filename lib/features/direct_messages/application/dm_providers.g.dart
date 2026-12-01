// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dm_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Repository for a specific DM thread

@ProviderFor(dmRepository)
final dmRepositoryProvider = DmRepositoryFamily._();

/// Repository for a specific DM thread

final class DmRepositoryProvider
    extends $FunctionalProvider<DmRepository, DmRepository, DmRepository>
    with $Provider<DmRepository> {
  /// Repository for a specific DM thread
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

String _$dmRepositoryHash() => r'e3ccf0b3259e390f8eaa280803a14bf6f9644007';

/// Repository for a specific DM thread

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

  /// Repository for a specific DM thread

  DmRepositoryProvider call(String threadId) =>
      DmRepositoryProvider._(argument: threadId, from: this);

  @override
  String toString() => r'dmRepositoryProvider';
}

/// Stream of messages in a specific DM thread

@ProviderFor(dmMessages)
final dmMessagesProvider = DmMessagesFamily._();

/// Stream of messages in a specific DM thread

final class DmMessagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<DmMessage>>,
          List<DmMessage>,
          Stream<List<DmMessage>>
        >
    with $FutureModifier<List<DmMessage>>, $StreamProvider<List<DmMessage>> {
  /// Stream of messages in a specific DM thread
  DmMessagesProvider._({
    required DmMessagesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'dmMessagesProvider',
         isAutoDispose: true,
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

String _$dmMessagesHash() => r'a7febed00b27cfbc24840b3341097b2303db1b9a';

/// Stream of messages in a specific DM thread

final class DmMessagesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<DmMessage>>, String> {
  DmMessagesFamily._()
    : super(
        retry: null,
        name: r'dmMessagesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Stream of messages in a specific DM thread

  DmMessagesProvider call(String threadId) =>
      DmMessagesProvider._(argument: threadId, from: this);

  @override
  String toString() => r'dmMessagesProvider';
}

/// Get or create a thread between two users

@ProviderFor(dmThreadForPeer)
final dmThreadForPeerProvider = DmThreadForPeerFamily._();

/// Get or create a thread between two users

final class DmThreadForPeerProvider
    extends
        $FunctionalProvider<AsyncValue<DmThread>, DmThread, FutureOr<DmThread>>
    with $FutureModifier<DmThread>, $FutureProvider<DmThread> {
  /// Get or create a thread between two users
  DmThreadForPeerProvider._({
    required DmThreadForPeerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'dmThreadForPeerProvider',
         isAutoDispose: true,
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

String _$dmThreadForPeerHash() => r'ed01e82eb3e4c9dd58f840726fba917bc95c696a';

/// Get or create a thread between two users

final class DmThreadForPeerFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<DmThread>, String> {
  DmThreadForPeerFamily._()
    : super(
        retry: null,
        name: r'dmThreadForPeerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Get or create a thread between two users

  DmThreadForPeerProvider call(String peerId) =>
      DmThreadForPeerProvider._(argument: peerId, from: this);

  @override
  String toString() => r'dmThreadForPeerProvider';
}
