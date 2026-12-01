import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation/glass_dock.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../app/widgets/bento_card.dart';
import '../../../app/widgets/content_frame.dart';
import '../../../app/widgets/member_avatar.dart';
import '../../../core/application/clock_provider.dart';
import '../../direct_messages/presentation/direct_chat_screen.dart';
import '../../location/application/telemetry_providers.dart';
import '../../location/presentation/widgets/sharing_notice_banner.dart';
import '../../nudges/domain/nudge.dart';
import '../../nudges/presentation/warmth_actions.dart';
import '../../pet/application/pet_mood_providers.dart';
import '../../pet/application/pet_providers.dart';
import '../../pet/domain/ethiopian_pet.dart';
import '../../pet/domain/pet_care_action.dart';
import '../../pet/domain/shared_pet.dart';
import '../../pet/presentation/pet_mood_visuals.dart';
import '../../pet/presentation/widgets/animated_pet_sticker.dart';
import '../domain/circle_member.dart';
import '../domain/circle_snapshot.dart';
import 'member_status_label.dart';
import 'widgets/add_circle_sheet.dart';
import 'widgets/circle_settings_sheet.dart';
import 'widgets/circle_switcher.dart';
import 'widgets/group_type_badge.dart';
import 'widgets/member_detail_sheet.dart';

/// The circle tab: who is in it, how they are doing, the invite code and the
/// door to the membership settings.
class CircleTab extends ConsumerWidget {
  const CircleTab({
    super.key,
    required this.snapshot,
    required this.currentUserId,
  });

  final CircleSnapshot snapshot;
  final String currentUserId;

  void _openMember(BuildContext context, CircleMember member) {
    showMemberDetailSheet(
      context,
      memberId: member.profile.id,
      initialMember: member,
      isCurrentUser: member.profile.id == currentUserId,
      currentUserId: currentUserId,
    );
  }

  Future<void> _copyInviteCode(BuildContext context) async {
    final code = snapshot.circle.inviteCode;
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Invite code $code copied.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final circle = snapshot.circle;
    final now = ref.watch(appClockProvider).value ?? DateTime.now();
    final petState = SharedPet.fromCircle(circle);
    final pet = petState.decayed(now.difference(petState.updatedAt), now);
    final species = EthiopianPet.byId(circle.petId);
    final sharingNotice = ref.watch(
      telemetryControllerProvider(currentUserId).select(sharingNoticeFor),
    );
    final quickEmoji = NudgeWarmth.defaultFor(circle.type).emoji;
    final mood = ref.watch(petMoodProvider(circle.id));

    // Care action handler (inline, no modal sheet)
    Future<void> care(PetCareAction action) async {
      try {
        await ref.read(petRepositoryProvider(circle.id)).care(action);
        ref.read(lovedStateProvider(circle.id).notifier).trigger();
        if (context.mounted) {
          PetXpOverlay.show(context, xp: SharedPet.xpFor(action));
        }
      } catch (_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not reach your companion.')),
        );
      }
    }

    void showSpeciesInfo() {
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(species.commonName),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                species.scientificName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.landscape_rounded,
                    size: 16,
                    color: scheme.secondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Native to ${species.habitat}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        species.funFact,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }

    void addCircle() => showAddCircleSheet(context, userId: currentUserId);

    void quickWarmth(CircleMember member) => sendWarmth(
      context,
      ref,
      snapshot: snapshot,
      currentUserId: currentUserId,
      member: member,
      warmth: NudgeWarmth.defaultFor(circle.type),
    );

    void warmthOptions(CircleMember member) => pickWarmth(
      context,
      ref,
      snapshot: snapshot,
      currentUserId: currentUserId,
      member: member,
    );

    return SafeArea(
      bottom: false,
      child: ContentFrame(
        maxWidth: ContentWidths.circle,
        child: ListView(
          padding: EdgeInsets.only(
            top: AppSpacing.md,
            bottom: AppSpacing.xxl + ShellDock.contentInset(context),
          ),
          children: [
            // Hero: the one circle and its one companion.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACTIVE CIRCLE',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          circle.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      GroupTypeBadge(type: circle.type, showIcon: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sharingNotice != null) ...[
                    SharingNoticeBanner(
                      notice: sharingNotice,
                      onTap: () {
                        final me = snapshot.memberById(currentUserId);
                        if (me != null) _openMember(context, me);
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  BentoCard(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Column(
                      children: [
                        // Interactive pet sticker
                        AnimatedPetSticker(pet: species, mood: mood, size: 112),
                        const SizedBox(height: AppSpacing.sm),
                        // Pet name with info button
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              pet.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.info_outline,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                              onPressed: showSpeciesInfo,
                              tooltip: 'About ${species.commonName}',
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: const EdgeInsets.all(4),
                            ),
                          ],
                        ),
                        // Dynamic mood line
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            key: ValueKey(mood),
                            '${mood.emoji} ${mood.label} · Level ${pet.level}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: mood.accent(scheme),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        // Compact stats row
                        _CompactStatsRow(
                          energy: pet.energy,
                          xpToNextLevel:
                              SharedPet.experiencePerLevel - pet.xpIntoLevel,
                          nextLevel: pet.level + 1,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        // Care action buttons
                        Row(
                          children: [
                            for (
                              var i = 0;
                              i < PetCareAction.values.length;
                              i++
                            ) ...[
                              if (i > 0) const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: _CareButton(
                                  action: PetCareAction.values[i],
                                  petName: pet.name,
                                  onTap: () => care(PetCareAction.values[i]),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        // Member count + invite
                        Row(
                          children: [
                            Icon(
                              Icons.group_rounded,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${snapshot.members.length} of '
                                '${circle.capacity} members'
                                ' • ${snapshot.onlineCount} active now',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            FilledButton.tonalIcon(
                              key: const ValueKey('invite-copy'),
                              onPressed: () => _copyInviteCode(context),
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 16,
                              ),
                              label: const Text('Invite'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Row(
                children: [
                  Text('Members', style: theme.textTheme.titleMedium),
                  const Spacer(),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final member in snapshot.members)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: _MemberRow(
                  member: member,
                  isCurrentUser: member.profile.id == currentUserId,
                  isCreator: member.profile.id == circle.createdBy,
                  now: now,
                  warmthEmoji: member.profile.id == currentUserId
                      ? null
                      : quickEmoji,
                  onTap: () => _openMember(context, member),
                  onWarmth: () => quickWarmth(member),
                  onWarmthOptions: () => warmthOptions(member),
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('circle-settings'),
                  onPressed: () => showCircleSettings(
                    context,
                    userId: currentUserId,
                    snapshot: snapshot,
                  ),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Circle settings'),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text('Switch circle', style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: AppSpacing.sm),
            CircleSwitcher(
              userId: currentUserId,
              onAdd: addCircle,
              activeMood: mood,
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.isCurrentUser,
    required this.isCreator,
    required this.now,
    required this.onTap,
    required this.onWarmth,
    required this.onWarmthOptions,
    this.warmthEmoji,
  });

  final CircleMember member;
  final bool isCurrentUser;
  final bool isCreator;
  final DateTime now;
  final String? warmthEmoji;
  final VoidCallback onTap;
  final VoidCallback onWarmth;
  final VoidCallback onWarmthOptions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = member.status;
    final online = status?.isOnlineAt(now) ?? false;
    final radius = BorderRadius.circular(AppRadius.tile);

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              MemberAvatar(
                profile: member.profile,
                size: 40,
                isOnline: online,
                isPaused: status?.isPaused ?? false,
                isApproximate: status?.isApproximate ?? false,
                showStatusBadge: status != null,
                animate: true, // Animate in group/circle view
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            member.profile.firstName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isCurrentUser) ...[
                          const SizedBox(width: 5),
                          _Pill(label: 'you'),
                        ],
                        if (isCreator) ...[
                          const SizedBox(width: 5),
                          Tooltip(
                            message: 'Group creator',
                            child: Icon(
                              Icons.workspace_premium_rounded,
                              size: 14,
                              color: scheme.tertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      describeMemberStatus(member, now),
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
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (status?.batteryPercent == null)
                            Text(
                              '·',
                              style: TextStyle(
                                color: scheme.outline,
                                fontSize: 11,
                              ),
                            )
                          else ...[
                            Text(
                              '${status!.batteryPercent}%',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (status.isCharging) ...[
                              const SizedBox(width: 3),
                              Icon(
                                Icons.bolt_rounded,
                                size: 11,
                                color: scheme.tertiary,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    if (!isCurrentUser) ...[
                      const SizedBox(width: 6),
                      _MessageButton(
                        member: member,
                        unreadCount: 0, // TODO: Wire up unread provider
                      ),
                    ],
                    if (warmthEmoji != null) ...[
                      const SizedBox(width: 6),
                      _WarmthPill(
                        emoji: warmthEmoji!,
                        memberId: member.profile.id,
                        memberName: member.profile.firstName,
                        onTap: onWarmth,
                        onLongPress: onWarmthOptions,
                      ),
                    ],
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

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(fontSize: 9, color: scheme.onSecondaryContainer),
      ),
    );
  }
}

class _WarmthPill extends StatelessWidget {
  const _WarmthPill({
    required this.emoji,
    required this.memberId,
    required this.memberName,
    required this.onTap,
    required this.onLongPress,
  });

  final String emoji;
  final String memberId;
  final String memberName;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Send $memberName warmth. Hold for more options.',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('warmth-$memberId'),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(emoji, style: const TextStyle(fontSize: 13)),
          ),
        ),
      ),
    );
  }
}

/// Compact stats row showing energy and XP progress
class _CompactStatsRow extends StatelessWidget {
  const _CompactStatsRow({
    required this.energy,
    required this.xpToNextLevel,
    required this.nextLevel,
  });

  final double energy;
  final int xpToNextLevel;
  final int nextLevel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        // Energy stat
        Icon(Icons.bolt_rounded, size: 13, color: scheme.primary),
        const SizedBox(width: 4),
        Text(
          'Energy ${energy.round()}%',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        // XP progress
        Expanded(
          child: Row(
            children: [
              Icon(Icons.star_rounded, size: 13, color: scheme.tertiary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '$xpToNextLevel XP to Lv $nextLevel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Compact pill care button
class _CareButton extends StatelessWidget {
  const _CareButton({
    required this.action,
    required this.petName,
    required this.onTap,
  });

  final PetCareAction action;
  final String petName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (action) {
      PetCareAction.feed => Icons.restaurant_rounded,
      PetCareAction.clean => Icons.water_drop_rounded,
      PetCareAction.play => Icons.sports_esports_rounded,
    };
    final color = switch (action) {
      PetCareAction.feed => const Color(0xFFD98548),
      PetCareAction.clean => const Color(0xFF6C93A8),
      PetCareAction.play => scheme.primary,
    };

    return Tooltip(
      message: '${action.label} $petName (+${action.experience} XP)',
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(
                  action.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact message button with unread badge for DMs
class _MessageButton extends ConsumerWidget {
  const _MessageButton({required this.member, required this.unreadCount});

  final CircleMember member;
  final int unreadCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Message',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DirectChatScreen(
                  peerId: member.profile.id,
                  peerMember: member,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.forum_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                if (unreadCount > 0)
                  Positioned(
                    right: -6,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      constraints: const BoxConstraints(minWidth: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.error,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: scheme.surfaceContainerLow,
                          width: 1.3,
                        ),
                      ),
                      child: Text(
                        unreadCount > 9 ? '9+' : '$unreadCount',
                        style: TextStyle(
                          color: scheme.onError,
                          fontSize: 8,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
