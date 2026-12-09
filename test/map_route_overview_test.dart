import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pathfinders/app/theme/app_colors.dart';
import 'package:pathfinders/features/circle/domain/circle_member.dart';
import 'package:pathfinders/features/circle/domain/user_profile.dart';
import 'package:pathfinders/features/location/domain/geo_point.dart';
import 'package:pathfinders/features/location/domain/member_status.dart';
import 'package:pathfinders/features/location/domain/privacy_mode.dart';
import 'package:pathfinders/features/location/presentation/widgets/map_circle_view.dart';
import 'package:pathfinders/features/location/presentation/widgets/mapbox_live_annotations.dart';
import 'package:pathfinders/features/navigation/application/navigation_state.dart';
import 'package:pathfinders/features/navigation/domain/navigation_destination.dart'
    as nav;
import 'package:pathfinders/features/navigation/domain/route_plan.dart';

MapMemberPin _pin(String id, double latitude, double longitude) => MapMemberPin(
  id: id,
  initials: 'KA',
  avatarId: 'fox',
  latitude: latitude,
  longitude: longitude,
  accent: const Color(0xFFB86B4F),
  background: const Color(0xFFFFFBF5),
  approximate: false,
  isCurrentUser: id == 'you',
);

void main() {
  test('overview covers every member, route point and the destination', () {
    final overview = MapCircleView(
      pins: [_pin('you', 9.010, 38.760), _pin('peer', 9.040, 38.800)],
      lines: [
        const MapRouteLine(
          memberId: 'you',
          points: [
            GeoPoint(latitude: 9.010, longitude: 38.760),
            GeoPoint(latitude: 9.025, longitude: 38.785),
            GeoPoint(latitude: 9.040, longitude: 38.800),
          ],
          color: Color(0xFFB86B4F),
          width: 6,
        ),
      ],
      routes: const [],
      colors: const {},
      locatedCount: 2,
      pausedCount: 0,
    );
    const destination = GeoPoint(latitude: 9.041, longitude: 38.802);

    final points = routeOverviewPoints(view: overview, destination: destination);

    expect(points, hasLength(6));
    expect(
      points.map((point) => (point.latitude, point.longitude)),
      containsAll(<(double, double)>[
        (9.010, 38.760),
        (9.040, 38.800),
        (9.025, 38.785),
        (9.041, 38.802),
      ]),
    );
  });

  test('an empty circle still includes the destination', () {
    final points = routeOverviewPoints(
      view: const MapCircleView(
        pins: [],
        lines: [],
        routes: [],
        colors: {},
        locatedCount: 0,
        pausedCount: 0,
      ),
      destination: const GeoPoint(latitude: 9.041, longitude: 38.802),
    );

    expect(points, hasLength(1));
    expect(points.single.latitude, 9.041);
    expect(points.single.longitude, 38.802);
  });

  test('renders dimmed alternatives and distinct peer routes with self on top', () {
    final now = DateTime(2026, 12, 9, 20);
    const dest = GeoPoint(latitude: 9.01, longitude: 38.79);
    final members = [
      CircleMember(
        profile: const UserProfile(
          id: 'you',
          displayName: 'You',
          avatarColor: 0xFFB86B4F,
        ),
        status: MemberStatus(
          userId: 'you',
          location: const GeoPoint(latitude: 8.99, longitude: 38.74),
          batteryPercent: 90,
          isCharging: false,
          speedKph: 0,
          isOnline: true,
          privacyMode: PrivacyMode.exact,
          updatedAt: now,
        ),
      ),
      CircleMember(
        profile: const UserProfile(
          id: 'peer',
          displayName: 'Peer',
          avatarColor: 0xFF3F6FA8,
        ),
        status: MemberStatus(
          userId: 'peer',
          location: const GeoPoint(latitude: 9.00, longitude: 38.78),
          batteryPercent: 80,
          isCharging: false,
          speedKph: 0,
          isOnline: false,
          privacyMode: PrivacyMode.exact,
          updatedAt: now.subtract(const Duration(minutes: 20)),
        ),
      ),
    ];

    final navigation = NavigationState(
      destination: nav.NavigationDestination(
        latitude: dest.latitude,
        longitude: dest.longitude,
        label: 'Century Mall',
        setBy: 'you',
        updatedAt: now,
      ),
      routes: {
        'you': MemberRoute(
          memberId: 'you',
          origin: const GeoPoint(latitude: 8.99, longitude: 38.74),
          computedAt: now,
          plan: RoutePlan(
            geometry: const [GeoPoint(latitude: 8.99, longitude: 38.74), dest],
            alternatives: const [
              [
                GeoPoint(latitude: 8.99, longitude: 38.74),
                GeoPoint(latitude: 8.98, longitude: 38.77),
                dest,
              ],
            ],
            distanceMeters: 5000,
            duration: const Duration(minutes: 10),
            fetchedAt: now,
          ),
        ),
        'peer': MemberRoute(
          memberId: 'peer',
          origin: const GeoPoint(latitude: 9.00, longitude: 38.78),
          computedAt: now,
          plan: RoutePlan(
            geometry: const [GeoPoint(latitude: 9.00, longitude: 38.78), dest],
            distanceMeters: 1200,
            duration: const Duration(minutes: 4),
            fetchedAt: now,
          ),
        ),
      },
      isConfigured: true,
    );

    final view = MapCircleView.from(
      members: members,
      currentUserId: 'you',
      navigation: navigation,
      scheme: AppColors.lightScheme,
    );

    expect(view.lines.map((l) => l.memberId), ['you_alt_0', 'peer', 'you']);
    expect(view.lines[0].color.a, lessThan(0.5));
    expect(view.lines[1].color, isNot(view.lines[2].color));
    expect(view.lines[2].width, 6);
  });
}
