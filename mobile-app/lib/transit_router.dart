import 'dart:math' show asin, cos, max, min, sin, sqrt;
import 'package:latlong2/latlong.dart';
import 'transit_data.dart';
import 'places_data.dart';

const int maxWalkMeters = 900;

class TransitLeg {
  final String mode; // 'BRT', 'RED_BUS', 'EV_BUS', 'LOCAL_BUS', 'WALK', 'BYKEA'
  final TransitRoute? route;
  final TransitStop fromStop;
  final TransitStop toStop;
  final int boardStopIndex;
  final int alightStopIndex;
  final List<TransitStop> intermediateStops;
  final double distanceMeters;
  final int durationMinutes;
  final int fareRs;
  final List<LatLng> polyline;
  final String instruction;

  const TransitLeg({
    required this.mode,
    this.route,
    required this.fromStop,
    required this.toStop,
    this.boardStopIndex = 0,
    this.alightStopIndex = 0,
    this.intermediateStops = const [],
    required this.distanceMeters,
    required this.durationMinutes,
    required this.fareRs,
    required this.polyline,
    required this.instruction,
  });

  bool get isTransit => mode != 'WALK' && mode != 'BYKEA';
}

class TransitJourney {
  final String id;
  final String title;
  final String tag; // 'FASTEST_AND_CHEAPEST', 'FASTEST', 'CHEAPEST', 'DIRECT', 'RECOMMENDED'
  final bool isFastest;
  final bool isCheapest;
  final List<TransitLeg> legs;
  final KarachiPlace destination;
  final LatLng origin;
  final String originName;
  final int estimatedMinutes;
  final int fareRs;
  final double totalDistanceMeters;

  const TransitJourney({
    required this.id,
    required this.title,
    required this.tag,
    this.isFastest = false,
    this.isCheapest = false,
    required this.legs,
    required this.destination,
    required this.origin,
    required this.originName,
    required this.estimatedMinutes,
    required this.fareRs,
    required this.totalDistanceMeters,
  });

  TransitLeg get primaryTransitLeg =>
      legs.firstWhere((l) => l.isTransit, orElse: () => legs.first);

  TransitRoute get route =>
      primaryTransitLeg.route ?? transitRoutes.first;

  TransitStop get boardStop => primaryTransitLeg.fromStop;
  TransitStop get alightStop => primaryTransitLeg.toStop;
  int get stopsCount => legs
      .where((l) => l.isTransit)
      .fold(0, (sum, l) => sum + max(1, (l.alightStopIndex - l.boardStopIndex).abs()));
  int get transferCount => max(0, legs.where((l) => l.isTransit).length - 1);

  double get walkToBoardMeters =>
      legs.isNotEmpty && !legs.first.isTransit ? legs.first.distanceMeters : 0;
  double get walkToDestMeters =>
      legs.length > 1 && !legs.last.isTransit ? legs.last.distanceMeters : 0;
}

double haversineMeters(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = (b.latitude - a.latitude) * 3.141592653589793 / 180.0;
  final dLng = (b.longitude - a.longitude) * 3.141592653589793 / 180.0;
  final la1 = a.latitude * 3.141592653589793 / 180.0;
  final la2 = b.latitude * 3.141592653589793 / 180.0;
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(la1) * cos(la2) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(min(1.0, sqrt(h)));
}

double _polylineMeters(List<LatLng> pts) {
  if (pts.length < 2) return 0;
  double total = 0;
  for (int i = 1; i < pts.length; i++) {
    total += haversineMeters(pts[i - 1], pts[i]);
  }
  return total;
}

int calculateBykeaFareRs(double distKm) {
  if (distKm <= 0.4) return 50;
  final raw = ((50 + distKm * 28) / 10).round() * 10;
  return max(60, raw);
}

int calculateTransitFareRs(
  TransitRoute route,
  int startIndex,
  int endIndex,
  double rideKm,
) {
  final cat = route.category;
  // Green Line BRT: Rs 15 minimum, +Rs 5 per 2 stations, max Rs 55
  if (route.id == 'ORANGE-LINE-BRT') {
    return 20;
  }
  if (cat == 'BRT') {
    final stations = max(1, (endIndex - startIndex).abs());
    return min(55, 15 + (stations ~/ 2) * 5);
  }
  // Peoples Bus Service (Red Bus & EV Bus): Rs 80 <= 15 km, Rs 120 > 15 km
  if (cat == 'RED_BUS' || cat == 'EV_BUS') {
    return rideKm > 15.0 ? 120 : 80;
  }
  // Local coaches & minibuses: Rs 40-100 stage fare
  if (rideKm <= 5.0) return 40;
  if (rideKm <= 10.0) return 50;
  if (rideKm <= 16.0) return 60;
  if (rideKm <= 22.0) return 80;
  return 90;
}

List<LatLng> _sliceRouteGeometry({
  required Map<String, dynamic>? routeGeometry,
  required String routeId,
  required int boardIndex,
  required int alightIndex,
  required List<LatLng> fallbackStops,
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

        if (idx1 < idx2) {
          final sub = allPoints.sublist(idx1, idx2 + 1);
          if (sub.length >= 2) return sub;
        } else if (idx1 > idx2) {
          final sub = allPoints.sublist(idx2, idx1 + 1).reversed.toList();
          if (sub.length >= 2) return sub;
        }
      }
    }
  } catch (_) {}
  return fallbackStops;
}

TransitLeg _buildAccessLeg(
  TransitStop fromStop,
  TransitStop toStop, {
  bool isBRTStation = false,
}) {
  final distM = haversineMeters(
    LatLng(fromStop.lat, fromStop.lng),
    LatLng(toStop.lat, toStop.lng),
  );
  final suffix = isBRTStation ? ' (BRT Station)' : '';
  if (distM <= maxWalkMeters) {
    final mins = max(1, (distM / 80.0).round());
    return TransitLeg(
      mode: 'WALK',
      fromStop: fromStop,
      toStop: toStop,
      distanceMeters: distM,
      durationMinutes: mins,
      fareRs: 0,
      polyline: [LatLng(fromStop.lat, fromStop.lng), LatLng(toStop.lat, toStop.lng)],
      instruction: 'Walk ${distM.round()}m (~$mins min) to ${toStop.name}$suffix',
    );
  }
  final distKm = distM / 1000.0;
  final mins = max(4, (3.5 + (distKm / 32.0) * 60).round());
  final fare = calculateBykeaFareRs(distKm);
  return TransitLeg(
    mode: 'BYKEA',
    fromStop: fromStop,
    toStop: toStop,
    distanceMeters: distM,
    durationMinutes: mins,
    fareRs: fare,
    polyline: [LatLng(fromStop.lat, fromStop.lng), LatLng(toStop.lat, toStop.lng)],
    instruction:
        'Take Bykea (${distKm.toStringAsFixed(1)} km, ~Rs $fare) to ${toStop.name}$suffix',
  );
}

TransitLeg _buildTransitLeg({
  required TransitRoute route,
  required int startIdx,
  required int endIdx,
  required Map<String, dynamic>? routeGeometry,
}) {
  final boardStop = findStop(route.stops[startIdx])!;
  final alightStop = findStop(route.stops[endIdx])!;

  final interStops = <TransitStop>[];
  final step = startIdx < endIdx ? 1 : -1;
  for (int i = startIdx + step;
      step > 0 ? i < endIdx : i > endIdx;
      i += step) {
    final s = findStop(route.stops[i]);
    if (s != null) interStops.add(s);
  }

  final fallbackPts = [
    LatLng(boardStop.lat, boardStop.lng),
    ...interStops.map((s) => LatLng(s.lat, s.lng)),
    LatLng(alightStop.lat, alightStop.lng),
  ];

  final poly = _sliceRouteGeometry(
    routeGeometry: routeGeometry,
    routeId: route.id,
    boardIndex: startIdx,
    alightIndex: endIdx,
    fallbackStops: fallbackPts,
  );

  final polyM = _polylineMeters(poly);
  final rideM = polyM > 100
      ? polyM
      : max(400.0, haversineMeters(LatLng(boardStop.lat, boardStop.lng), LatLng(alightStop.lat, alightStop.lng)) * 1.15);
  final rideKm = rideM / 1000.0;

  final cat = route.category;
  final speedKmh = cat == 'BRT'
      ? 40.0
      : cat == 'EV_BUS'
          ? 26.0
          : cat == 'RED_BUS'
              ? 25.0
              : 23.0;
  final waitMin = cat == 'BRT'
      ? 2.5
      : cat == 'LOCAL_BUS'
          ? 3.0
          : cat == 'RED_BUS'
              ? 6.0
              : 7.5;
  final dwellMin = interStops.length * (cat == 'BRT' ? 0.5 : 0.65);
  final mins = max(3, (waitMin + (rideKm / speedKmh) * 60 + dwellMin).round());
  final fare = calculateTransitFareRs(route, startIdx, endIdx, rideKm);

  final hops = (endIdx - startIdx).abs();
  final instr = cat == 'BRT'
      ? 'Board ${route.code} at ${boardStop.name} BRT Station → ${alightStop.name} BRT Station ($hops stations · Rs $fare)'
      : 'Take ${route.code} from ${boardStop.name} → ${alightStop.name} ($hops stops · Rs $fare)';

  return TransitLeg(
    mode: cat,
    route: route,
    fromStop: boardStop,
    toStop: alightStop,
    boardStopIndex: startIdx,
    alightStopIndex: endIdx,
    intermediateStops: interStops,
    distanceMeters: rideM,
    durationMinutes: mins,
    fareRs: fare,
    polyline: poly,
    instruction: instr,
  );
}

List<({TransitStop stop, double distM})> _findNearbyStops(LatLng p, {double maxM = 2500, int limit = 10}) {
  final list = <({TransitStop stop, double distM})>[];
  for (final s in transitStops) {
    final d = haversineMeters(p, LatLng(s.lat, s.lng));
    if (d <= maxM) {
      list.add((stop: s, distM: d));
    }
  }
  list.sort((a, b) => a.distM.compareTo(b.distM));
  if (list.isNotEmpty) return list.take(limit).toList();

  // Fallback to closest stops (connected via Bykea)
  final all = transitStops
      .map((s) => (stop: s, distM: haversineMeters(p, LatLng(s.lat, s.lng))))
      .toList()
    ..sort((a, b) => a.distM.compareTo(b.distM));
  return all.take(min(5, all.length)).toList();
}

/// Plans Fastest, Cheapest, and alternative transit journeys (supports Direct, 1-Transfer, BRT Station rules, and Walk/Bykea).
List<TransitJourney> planTransitJourneys({
  required LatLng origin,
  String originName = 'My Location',
  required KarachiPlace destination,
  required Map<String, dynamic>? routeGeometry,
}) {
  final destLoc = destination.location;
  final directM = haversineMeters(origin, destLoc);

  final originStopStub = TransitStop(
    id: 'origin-pt',
    name: originName,
    lat: origin.latitude,
    lng: origin.longitude,
  );
  final destStopStub = TransitStop(
    id: 'dest-pt',
    name: destination.name,
    lat: destLoc.latitude,
    lng: destLoc.longitude,
  );

  final candidates = <TransitJourney>[];

  // 0. Short walk option <= 1200m
  if (directM <= 1200) {
    final walkLeg = _buildAccessLeg(originStopStub, destStopStub);
    if (walkLeg.mode == 'WALK') {
      candidates.add(
        TransitJourney(
          id: 'walk-only',
          title: 'Walk to ${destination.name}',
          tag: 'DIRECT',
          legs: [walkLeg],
          destination: destination,
          origin: origin,
          originName: originName,
          estimatedMinutes: walkLeg.durationMinutes,
          fareRs: 0,
          totalDistanceMeters: walkLeg.distanceMeters,
        ),
      );
    }
  }

  final nearOrigin = _findNearbyStops(origin, maxM: 2500, limit: 8);
  final nearDest = _findNearbyStops(destLoc, maxM: 2500, limit: 8);

  TransitJourney makePlan(String id, String title, List<TransitLeg> legs) {
    final mins = legs.fold<int>(0, (s, l) => s + l.durationMinutes);
    final fare = legs.fold<int>(0, (s, l) => s + l.fareRs);
    final dist = legs.fold<double>(0, (s, l) => s + l.distanceMeters);
    return TransitJourney(
      id: id,
      title: title,
      tag: 'DIRECT',
      legs: legs,
      destination: destination,
      origin: origin,
      originName: originName,
      estimatedMinutes: mins,
      fareRs: fare,
      totalDistanceMeters: dist,
    );
  }

  // 1. Direct Routes (0 Transfers)
  for (final oItem in nearOrigin) {
    for (final dItem in nearDest) {
      if (oItem.stop.id == dItem.stop.id) continue;
      for (final route in transitRoutes) {
        final i1 = route.stops.indexOf(oItem.stop.id);
        final i2 = route.stops.indexOf(dItem.stop.id);
        if (i1 == -1 || i2 == -1 || i1 == i2) continue;
        if (directM > 1500 && (oItem.distM + dItem.distM) > directM * 1.45) continue;

        final legs = <TransitLeg>[];
        if (oItem.distM > 60) {
          legs.add(_buildAccessLeg(originStopStub, oItem.stop, isBRTStation: route.category == 'BRT'));
        }
        legs.add(_buildTransitLeg(route: route, startIdx: i1, endIdx: i2, routeGeometry: routeGeometry));
        if (dItem.distM > 60) {
          legs.add(_buildAccessLeg(dItem.stop, destStopStub, isBRTStation: route.category == 'BRT'));
        }

        candidates.add(makePlan(
          'direct-${route.id}-${oItem.stop.id}-${dItem.stop.id}',
          '${route.code} (${oItem.stop.name} → ${dItem.stop.name})',
          legs,
        ));
      }
    }
  }

  // 2. 1-Transfer Routes
  final topO = nearOrigin.take(5).toList();
  final topD = nearDest.take(5).toList();

  for (final oItem in topO) {
    for (final r1 in transitRoutes) {
      final idx1 = r1.stops.indexOf(oItem.stop.id);
      if (idx1 == -1) continue;

      for (int t = 0; t < r1.stops.length; t++) {
        if (t == idx1) continue;
        final t1 = findStop(r1.stops[t]);
        if (t1 == null) continue;
        final remM = haversineMeters(LatLng(t1.lat, t1.lng), destLoc);
        if (remM > directM * 1.15 + 600) continue;

        final tNear = _findNearbyStops(LatLng(t1.lat, t1.lng), maxM: 450, limit: 6);
        for (final t2Item in tNear) {
          for (final r2 in transitRoutes) {
            if (r1.id == r2.id) continue;
            final idx2 = r2.stops.indexOf(t2Item.stop.id);
            if (idx2 == -1) continue;

            final r1NearDest = r1.stops.any((sid) {
              final s = findStop(sid);
              return s != null && haversineMeters(LatLng(s.lat, s.lng), destLoc) <= 900;
            });
            if (r1NearDest) continue;

            final r2NearOrigin = r2.stops.any((sid) {
              final s = findStop(sid);
              return s != null && haversineMeters(LatLng(s.lat, s.lng), origin) <= 900;
            });
            if (r2NearOrigin) continue;

            for (final dItem in topD) {
              final destIdx = r2.stops.indexOf(dItem.stop.id);
              if (destIdx == -1 || destIdx == idx2) continue;
              if (haversineMeters(LatLng(dItem.stop.lat, dItem.stop.lng), destLoc) >= remM + 400) continue;

              final legs = <TransitLeg>[];
              if (oItem.distM > 60) {
                legs.add(_buildAccessLeg(originStopStub, oItem.stop, isBRTStation: r1.category == 'BRT'));
              }
              legs.add(_buildTransitLeg(route: r1, startIdx: idx1, endIdx: t, routeGeometry: routeGeometry));
              if (t2Item.distM > 60) {
                legs.add(_buildAccessLeg(t1, t2Item.stop, isBRTStation: r2.category == 'BRT'));
              }
              legs.add(_buildTransitLeg(route: r2, startIdx: idx2, endIdx: destIdx, routeGeometry: routeGeometry));
              if (dItem.distM > 60) {
                legs.add(_buildAccessLeg(dItem.stop, destStopStub, isBRTStation: r2.category == 'BRT'));
              }

              final totalD = legs.fold<double>(0, (s, l) => s + l.distanceMeters);
              if (totalD > directM * 2.3 + 1500) continue;

              candidates.add(makePlan(
                'xfer-${r1.id}-${r2.id}-${t1.id}-${oItem.stop.id}-${dItem.stop.id}',
                '${r1.code} → ${r2.code}',
                legs,
              ));
            }
          }
        }
      }
    }
  }

  // Fallback if empty
  if (candidates.isEmpty) {
    final access = _buildAccessLeg(originStopStub, destStopStub);
    candidates.add(makePlan('direct-access', '${access.mode == 'WALK' ? 'Walk' : 'Bykea'} to ${destination.name}', [access]));
  }

  // Deduplicate by route chain
  final bestByChain = <String, TransitJourney>{};
  for (final j in candidates) {
    final chain = j.legs.where((l) => l.isTransit).map((l) => l.route?.code ?? l.mode).join('→');
    final key = chain.isEmpty ? j.id : chain;
    final ex = bestByChain[key];
    if (ex == null ||
        j.estimatedMinutes < ex.estimatedMinutes ||
        (j.estimatedMinutes == ex.estimatedMinutes && j.fareRs < ex.fareRs)) {
      bestByChain[key] = j;
    }
  }

  final rawUnique = bestByChain.values.toList();
  final unique = rawUnique.where((b) {
    return !rawUnique.any((a) =>
        a.id != b.id &&
        a.transferCount <= b.transferCount &&
        a.estimatedMinutes <= b.estimatedMinutes &&
        a.fareRs <= b.fareRs &&
        (a.estimatedMinutes < b.estimatedMinutes ||
            a.fareRs < b.fareRs ||
            a.transferCount < b.transferCount));
  }).toList();
  final byFastest = [...unique]..sort((a, b) {
      final c = a.estimatedMinutes.compareTo(b.estimatedMinutes);
      if (c != 0) return c;
      final t = a.transferCount.compareTo(b.transferCount);
      return t != 0 ? t : a.fareRs.compareTo(b.fareRs);
    });
  final byCheapest = [...unique]..sort((a, b) {
      final c = a.fareRs.compareTo(b.fareRs);
      if (c != 0) return c;
      return a.estimatedMinutes.compareTo(b.estimatedMinutes);
    });

  final fastest = byFastest.first;
  final cheapest = byCheapest.first;
  final same = fastest.id == cheapest.id;

  final results = <TransitJourney>[];
  final used = <String>{};

  TransitJourney withTag(TransitJourney j, String tag, {bool f = false, bool c = false}) =>
      TransitJourney(
        id: j.id,
        title: j.title,
        tag: tag,
        isFastest: f,
        isCheapest: c,
        legs: j.legs,
        destination: j.destination,
        origin: j.origin,
        originName: j.originName,
        estimatedMinutes: j.estimatedMinutes,
        fareRs: j.fareRs,
        totalDistanceMeters: j.totalDistanceMeters,
      );

  if (same) {
    results.add(withTag(fastest, 'FASTEST_AND_CHEAPEST', f: true, c: true));
    used.add(fastest.id);
  } else {
    results.add(withTag(fastest, 'FASTEST', f: true));
    used.add(fastest.id);
    results.add(withTag(cheapest, 'CHEAPEST', c: true));
    used.add(cheapest.id);
  }

  for (final j in byFastest) {
    if (results.length >= 5) break;
    if (!used.contains(j.id)) {
      results.add(withTag(j, j.transferCount == 0 ? 'DIRECT' : 'RECOMMENDED'));
      used.add(j.id);
    }
  }

  return results;
}

/// Backwards-compatible single-best helper
TransitJourney planFastestTransitJourney({
  required LatLng origin,
  required KarachiPlace destination,
  required Map<String, dynamic>? routeGeometry,
}) {
  return planTransitJourneys(
    origin: origin,
    destination: destination,
    routeGeometry: routeGeometry,
  ).first;
}
