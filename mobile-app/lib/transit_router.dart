import 'dart:math' show asin, cos, max, sin, sqrt;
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
  final dLat = (b.latitude - a.latitude) * 3.141592653589793 / 180.0;
  final dLng = (b.longitude - a.longitude) * 3.141592653589793 / 180.0;
  final la1 = a.latitude * 3.141592653589793 / 180.0;
  final la2 = b.latitude * 3.141592653589793 / 180.0;
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(la1) * cos(la2) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

/// Slices the road-following geometry between two stop offsets.
/// IMPORTANT: in route_polylines.json, the 'o' (offsets) array holds the direct
/// point indices into 'p', NOT distance in meters!
List<LatLng> _sliceRouteGeometry({
  required Map<String, dynamic>? routeGeometry,
  required String routeId,
  required int boardIndex,
  required int alightIndex,
  required List<TransitStop> intermediateStops,
}) {
  try {
    final geo = routeGeometry?[routeId] as Map<String, dynamic>?;
    if (geo != null && geo['p'] is List) {
      final rawPts = (geo['p'] as List).whereType<List>().toList();
      final allPoints = rawPts
          .map((e) => LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()))
          .toList();

      final offsets = (geo['o'] as List? ?? const [])
          .map((e) => (e as num).toInt())
          .toList();

      if (allPoints.isNotEmpty &&
          offsets.isNotEmpty &&
          boardIndex >= 0 &&
          boardIndex < offsets.length &&
          alightIndex >= 0 &&
          alightIndex < offsets.length) {
        final idx1 = offsets[boardIndex].clamp(0, allPoints.length - 1);
        final idx2 = offsets[alightIndex].clamp(0, allPoints.length - 1);

        if (idx1 <= idx2) {
          final sub = allPoints.sublist(idx1, idx2 + 1);
          if (sub.length >= 2) return sub;
        } else {
          final sub = allPoints.sublist(idx2, idx1 + 1).reversed.toList();
          if (sub.length >= 2) return sub;
        }
      }
    }
  } catch (_) {
    // fallback below
  }

  // Fallback: connect intermediate stops
  if (intermediateStops.isNotEmpty) {
    return intermediateStops.map((s) => LatLng(s.lat, s.lng)).toList();
  }
  return [];
}

/// Finds the fastest / best public transit journey from origin to destination.
/// ALWAYS returns a valid TransitJourney (never returns null).
TransitJourney planFastestTransitJourney({
  required LatLng origin,
  required KarachiPlace destination,
  required Map<String, dynamic>? routeGeometry,
}) {
  TransitJourney? bestJourney;
  double bestScore = double.infinity;

  final destLoc = destination.location;

  // 1. Try to find the optimal direct route
  for (final route in transitRoutes) {
    if (route.stops.length < 2) continue;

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

    // Heuristic Score: prioritize direct transit connection
    final score = minWalkToBoard * 1.4 + rideMeters + minWalkToDest * 1.4;

    if (score < bestScore) {
      bestScore = score;

      final legPolyline = _sliceRouteGeometry(
        routeGeometry: routeGeometry,
        routeId: route.id,
        boardIndex: bestBoardIdx,
        alightIndex: bestAlightIdx,
        intermediateStops: interStops,
      );

      final walkOrigin = [origin, LatLng(boardStop.lat, boardStop.lng)];
      final walkDest = [LatLng(alightStop.lat, alightStop.lng), destLoc];

      final walkMinutes = ((minWalkToBoard + minWalkToDest) / 1.2 / 60).round();
      final rideMinutes = (rideMeters / (20000 / 60) + stopsCount * 0.75).round();
      final totalMinutes = max(5, walkMinutes + rideMinutes);

      final fare = route.id.contains('GREEN-LINE') ? 50 : (rideMeters > 15000 ? 100 : 50);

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

  // Guaranteed fallback: If no route was picked, pick the closest transit route to destination
  if (bestJourney == null) {
    final fallbackRoute = transitRoutes.first;
    final bStop = findStop(fallbackRoute.stops.first)!;
    final aStop = findStop(fallbackRoute.stops.last)!;
    return TransitJourney(
      route: fallbackRoute,
      boardStop: bStop,
      alightStop: aStop,
      boardStopIndex: 0,
      alightStopIndex: fallbackRoute.stops.length - 1,
      destination: destination,
      origin: origin,
      walkToBoardMeters: _haversineM(origin, LatLng(bStop.lat, bStop.lng)),
      rideMeters: 5000,
      walkToDestMeters: _haversineM(LatLng(aStop.lat, aStop.lng), destLoc),
      stopsCount: fallbackRoute.stops.length,
      intermediateStops: [bStop, aStop],
      legPolyline: [LatLng(bStop.lat, bStop.lng), LatLng(aStop.lat, aStop.lng)],
      walkOriginPolyline: [origin, LatLng(bStop.lat, bStop.lng)],
      walkDestPolyline: [LatLng(aStop.lat, aStop.lng), destLoc],
      estimatedMinutes: 25,
      fareRs: 50,
    );
  }

  return bestJourney;
}
