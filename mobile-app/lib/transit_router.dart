import 'dart:math' show asin, cos, max, min, sin, sqrt;
import 'package:latlong2/latlong.dart';
import 'transit_data.dart';
import 'places_data.dart';

class TransitJourney {
  final TransitRoute route;
  final TransitStop boardStop;
  final TransitStop alightStop;
  final int boardStopIndex;
  final int alightStopIndex;
  final KarachiPlace destination;
  final LatLng origin;
  final double walkToBoardMeters;
  final double rideMeters;
  final double walkToDestMeters;
  final int stopsCount;
  final List<TransitStop> intermediateStops;
  final List<LatLng> legPolyline; // Road-following geometry ONLY for this leg!
  final List<LatLng> walkOriginPolyline; // Walk line from user to boardStop
  final List<LatLng> walkDestPolyline; // Walk line from alightStop to destination
  final int estimatedMinutes;
  final int fareRs;

  const TransitJourney({
    required this.route,
    required this.boardStop,
    required this.alightStop,
    required this.boardStopIndex,
    required this.alightStopIndex,
    required this.destination,
    required this.origin,
    required this.walkToBoardMeters,
    required this.rideMeters,
    required this.walkToDestMeters,
    required this.stopsCount,
    required this.intermediateStops,
    required this.legPolyline,
    required this.walkOriginPolyline,
    required this.walkDestPolyline,
    required this.estimatedMinutes,
    required this.fareRs,
  });

  double get totalDistanceMeters => walkToBoardMeters + rideMeters + walkToDestMeters;
}

double _haversineM(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = (b.latitude - a.latitude) * pi / 180.0;
  final dLng = (b.longitude - a.longitude) * pi / 180.0;
  final la1 = a.latitude * pi / 180.0, la2 = b.latitude * pi / 180.0;
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(la1) * cos(la2) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

List<double> _cumulativeMeters(List<LatLng> pts) {
  final cum = <double>[0.0];
  for (int i = 1; i < pts.length; i++) {
    cum.add(cum.last + _haversineM(pts[i - 1], pts[i]));
  }
  return cum;
}

LatLng _pointAtOffset(List<LatLng> pts, List<double> cum, double target) {
  if (target <= 0) return pts.first;
  for (int i = 1; i < cum.length; i++) {
    if (cum[i] >= target) {
      final seg = cum[i] - cum[i - 1];
      final t = seg <= 0 ? 0.0 : (target - cum[i - 1]) / seg;
      final a = pts[i - 1], b = pts[i];
      return LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
    }
  }
  return pts.last;
}

/// Slices the road-following geometry between two stop offsets
List<LatLng> _sliceRouteGeometry({
  required Map<String, dynamic>? routeGeometry,
  required String routeId,
  required int boardIndex,
  required int alightIndex,
  required List<TransitStop> intermediateStops,
}) {
  try {
    final geo = routeGeometry?[routeId] as Map<String, dynamic>?;
    if (geo != null && geo['p'] is List && geo['o'] is List) {
      final rawPts = (geo['p'] as List).whereType<List>().toList();
      final allPoints = rawPts
          .map((e) => LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()))
          .toList();
      final offsets = (geo['o'] as List).map((e) => (e as num).toDouble()).toList();

      if (allPoints.length >= 2 &&
          boardIndex >= 0 &&
          boardIndex < offsets.length &&
          alightIndex >= 0 &&
          alightIndex < offsets.length) {
        final o1 = offsets[boardIndex];
        final o2 = offsets[alightIndex];
        final startOffset = min(o1, o2);
        final endOffset = max(o1, o2);

        final cum = _cumulativeMeters(allPoints);
        final sliced = <LatLng>[];

        // Start point
        sliced.add(_pointAtOffset(allPoints, cum, startOffset));

        // Intermediate road curve points between offsets
        for (int i = 0; i < allPoints.length; i++) {
          if (cum[i] > startOffset && cum[i] < endOffset) {
            sliced.add(allPoints[i]);
          }
        }

        // End point
        sliced.add(_pointAtOffset(allPoints, cum, endOffset));

        // If travel is in reverse direction of route definition, reverse coordinates
        if (boardIndex > alightIndex) {
          return sliced.reversed.toList();
        }
        return sliced;
      }
    }
  } catch (_) {
    // fallback below
  }

  // Fallback: straight lines connecting intermediate stops
  return intermediateStops.map((s) => LatLng(s.lat, s.lng)).toList();
}

/// Finds the fastest / best public transit journey from origin to destination
TransitJourney? planFastestTransitJourney({
  required LatLng origin,
  required KarachiPlace destination,
  required Map<String, dynamic>? routeGeometry,
}) {
  TransitJourney? bestJourney;
  double bestScore = double.infinity;

  final destLoc = destination.location;

  // Check each route
  for (final route in transitRoutes) {
    if (route.stops.length < 2) continue;

    // Find closest stop on this route to origin
    int bestBoardIdx = -1;
    double minWalkToBoard = double.infinity;

    for (int i = 0; i < route.stops.length; i++) {
      final stop = findStop(route.stops[i]);
      if (stop == null) continue;
      final d = _haversineM(origin, LatLng(stop.lat, stop.lng));
      if (d < minWalkToBoard) {
        minWalkToBoard = d;
        bestBoardIdx = i;
      }
    }

    // Find closest stop on this route to destination
    int bestAlightIdx = -1;
    double minWalkToDest = double.infinity;

    for (int i = 0; i < route.stops.length; i++) {
      final stop = findStop(route.stops[i]);
      if (stop == null) continue;
      final d = _haversineM(destLoc, LatLng(stop.lat, stop.lng));
      if (d < minWalkToDest) {
        minWalkToDest = d;
        bestAlightIdx = i;
      }
    }

    if (bestBoardIdx == -1 || bestAlightIdx == -1) continue;

    // Reject routes where walk distances are unreasonably far (> 3.5 km walking)
    if (minWalkToBoard > 3500 || minWalkToDest > 3500) continue;

    final boardStop = findStop(route.stops[bestBoardIdx])!;
    final alightStop = findStop(route.stops[bestAlightIdx])!;

    // Extract intermediate stops in travel direction
    final interStops = <TransitStop>[];
    if (bestBoardIdx <= bestAlightIdx) {
      for (int i = bestBoardIdx; i <= bestAlightIdx; i++) {
        final s = findStop(route.stops[i]);
        if (s != null) interStops.add(s);
      }
    } else {
      for (int i = bestBoardIdx; i >= bestAlightIdx; i--) {
        final s = findStop(route.stops[i]);
        if (s != null) interStops.add(s);
      }
    }

    final stopsCount = max(1, (bestAlightIdx - bestBoardIdx).abs());

    // Approximate ride distance along stops
    double rideMeters = 0;
    for (int i = 1; i < interStops.length; i++) {
      rideMeters += _haversineM(
        LatLng(interStops[i - 1].lat, interStops[i - 1].lng),
        LatLng(interStops[i].lat, interStops[i].lng),
      );
    }
    if (rideMeters == 0) {
      rideMeters = _haversineM(
        LatLng(boardStop.lat, boardStop.lng),
        LatLng(alightStop.lat, alightStop.lng),
      );
    }

    // Heuristic Score: prioritize minimal walking and direct transit
    final score = minWalkToBoard * 1.6 + rideMeters + minWalkToDest * 1.6;

    if (score < bestScore) {
      bestScore = score;

      // Slice the precise road geometry for this leg ONLY!
      final legPolyline = _sliceRouteGeometry(
        routeGeometry: routeGeometry,
        routeId: route.id,
        boardIndex: bestBoardIdx,
        alightIndex: bestAlightIdx,
        intermediateStops: interStops,
      );

      // Walking lines
      final walkOrigin = [origin, LatLng(boardStop.lat, boardStop.lng)];
      final walkDest = [LatLng(alightStop.lat, alightStop.lng), destLoc];

      // Time estimate:
      // Walking @ 1.2 m/s, bus @ 5.5 m/s + 45s per stop
      final walkMinutes = ((minWalkToBoard + minWalkToDest) / 1.2 / 60).round();
      final rideMinutes = (rideMeters / (20000 / 60) + stopsCount * 0.75).round();
      final totalMinutes = max(4, walkMinutes + rideMinutes);

      // Fare estimate: standard Karachi transit fare
      final fare = route.id.contains('green-line') ? 50 : (rideMeters > 15000 ? 100 : 50);

      bestJourney = TransitJourney(
        route: route,
        boardStop: boardStop,
        alightStop: alightStop,
        boardStopIndex: bestBoardIdx,
        alightStopIndex: bestAlightIdx,
        destination: destination,
        origin: origin,
        walkToBoardMeters: minWalkToBoard,
        rideMeters: rideMeters,
        walkToDestMeters: minWalkToDest,
        stopsCount: stopsCount,
        intermediateStops: interStops,
        legPolyline: legPolyline,
        walkOriginPolyline: walkOrigin,
        walkDestPolyline: walkDest,
        estimatedMinutes: totalMinutes,
        fareRs: fare,
      );
    }
  }

  return bestJourney;
}
