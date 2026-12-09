import '../../location/domain/geo_point.dart';
import 'route_step.dart';

/// A route from one member's live position to the shared destination.
class RoutePlan {
  const RoutePlan({
    required this.geometry,
    required this.distanceMeters,
    required this.duration,
    required this.fetchedAt,
    this.steps = const [],
    this.alternatives = const [],
  });

  final List<GeoPoint> geometry;
  final double distanceMeters;
  final Duration duration;

  /// Turn-by-turn legs, ordered from departure to arrival. Empty when the
  /// provider did not return steps.
  final List<RouteStep> steps;

  /// Secondary route geometries returned when `alternatives=true` is requested.
  final List<List<GeoPoint>> alternatives;

  /// When the route was calculated. ETA is this plus [duration], so it keeps
  /// ageing honestly on screen without another request.
  final DateTime fetchedAt;

  DateTime get eta => fetchedAt.add(duration);

  bool get hasArrived => distanceMeters <= 40;
}
