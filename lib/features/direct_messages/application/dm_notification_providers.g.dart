// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dm_notification_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The DM thread a notification tap asked to open. The shell consumes it once.

@ProviderFor(DmNotificationTarget)
final dmNotificationTargetProvider = DmNotificationTargetProvider._();

/// The DM thread a notification tap asked to open. The shell consumes it once.
final class DmNotificationTargetProvider
    extends
        $NotifierProvider<
          DmNotificationTarget,
          ({String peerId, String threadId})?
        > {
  /// The DM thread a notification tap asked to open. The shell consumes it once.
  DmNotificationTargetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'dmNotificationTargetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$dmNotificationTargetHash();

  @$internal
  @override
  DmNotificationTarget create() => DmNotificationTarget();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(({String peerId, String threadId})? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<({String peerId, String threadId})?>(
        value,
      ),
    );
  }
}

String _$dmNotificationTargetHash() =>
    r'473aab5fa8738687c488c3d5128fa9f6363d3aa0';

/// The DM thread a notification tap asked to open. The shell consumes it once.

abstract class _$DmNotificationTarget
    extends $Notifier<({String peerId, String threadId})?> {
  ({String peerId, String threadId})? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              ({String peerId, String threadId})?,
              ({String peerId, String threadId})?
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                ({String peerId, String threadId})?,
                ({String peerId, String threadId})?
              >,
              ({String peerId, String threadId})?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
