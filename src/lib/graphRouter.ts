import { STOPS, ROUTES, getStop } from '../data/transitData';
import { ROAD_POLYLINES, ROUTE_STOP_OFFSETS } from '../data/roadPolylines';
import type {
  TransitStop,
  TransitRoute,
  TripPlan,
  TripLeg,
  TransitMode,
  JourneyEndpoint,
} from '../types/transit';

export const MODE_SPEEDS: Record<TransitMode, number> = {
  BRT: 40,       // Dedicated grade-separated rapid transit corridor
  EV_BUS: 26,    // Peoples Electric Bus
  RED_BUS: 25,   // Peoples Red Bus
  LOCAL_BUS: 23, // Local Minibuses & Coaches
  WALK: 4.8,     // ~80 meters/min walking
  BYKEA: 32,     // Motorbike first/last mile
};

export const MODE_WAIT_TIMES: Record<TransitMode, number> = {
  BRT: 2.5,
  LOCAL_BUS: 3.0,
  RED_BUS: 6.0,
  EV_BUS: 7.5,
  WALK: 0.0,
  BYKEA: 3.5,
};

export const MAX_WALK_METERS = 900;

export function calculateDistanceKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 6371;
  const dLat = ((lat2 - lat1) * Math.PI) / 180;
  const dLon = ((lon2 - lon1) * Math.PI) / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos((lat1 * Math.PI) / 180) *
      Math.cos((lat2 * Math.PI) / 180) *
      Math.sin(dLon / 2) *
      Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

export function calculateDistanceMeters(lat1: number, lon1: number, lat2: number, lon2: number): number {
  return Math.round(calculateDistanceKm(lat1, lon1, lat2, lon2) * 1000);
}

export function calculatePolylineKm(poly: [number, number][]): number {
  if (poly.length < 2) return 0;
  let km = 0;
  for (let i = 1; i < poly.length; i++) {
    km += calculateDistanceKm(poly[i - 1][0], poly[i - 1][1], poly[i][0], poly[i][1]);
  }
  return km;
}

export function calculateBykeaFarePKR(distKm: number): number {
  if (distKm <= 0.4) return 50;
  return Math.max(60, Math.round((50 + distKm * 28) / 10) * 10);
}

export function calculateTransitFarePKR(
  route: TransitRoute,
  startIndex: number,
  endIndex: number,
  rideKm: number
): number {
  // Green Line BRT: Rs 15 minimum (1 station), +Rs 5 per 2 stations, max Rs 55
  // Matches: 1 station = Rs 15; Erum Shopping (#10) -> Numaish (#21) = 11 stations = Rs 40; full 21 hops = Rs 55
  if (route.id === 'ORANGE-LINE-BRT') {
    return 20;
  }
  if (route.category === 'BRT') {
    const stationsTraveled = Math.max(1, Math.abs(endIndex - startIndex));
    return Math.min(55, 15 + Math.floor(stationsTraveled / 2) * 5);
  }

  // Peoples Bus Service (Red Bus & EV Bus): Rs 80 up to 15 km, Rs 120 above 15 km
  if (route.category === 'RED_BUS' || route.category === 'EV_BUS') {
    return rideKm > 15.0 ? 120 : 80;
  }

  // Local minibuses & coaches: stage/distance-based Rs 40-100
  const minFare = typeof route.fare === 'number' ? route.fare : route.fare.min;
  const maxFare = typeof route.fare === 'number' ? route.fare : route.fare.max;
  let est = 40;
  if (rideKm <= 5) est = 40;
  else if (rideKm <= 10) est = 50;
  else if (rideKm <= 16) est = 60;
  else if (rideKm <= 22) est = 80;
  else est = 100;

  return Math.max(minFare, Math.min(maxFare, est));
}

export function findNearbyStops(
  lat: number,
  lng: number,
  maxDistanceMeters = 2500
): { stop: TransitStop; distanceMeters: number }[] {
  const results: { stop: TransitStop; distanceMeters: number }[] = [];
  for (const stop of Object.values(STOPS)) {
    const dist = calculateDistanceMeters(lat, lng, stop.lat, stop.lng);
    if (dist <= maxDistanceMeters) {
      results.push({ stop, distanceMeters: dist });
    }
  }
  return results.sort((a, b) => a.distanceMeters - b.distanceMeters);
}

export function findClosestStops(lat: number, lng: number, limit = 5): { stop: TransitStop; distanceMeters: number }[] {
  return Object.values(STOPS)
    .map((stop) => ({
      stop,
      distanceMeters: calculateDistanceMeters(lat, lng, stop.lat, stop.lng),
    }))
    .sort((a, b) => a.distanceMeters - b.distanceMeters)
    .slice(0, limit);
}

function endpointToStop(ep: JourneyEndpoint): TransitStop {
  if (ep.stopId && STOPS[ep.stopId]) return STOPS[ep.stopId];
  return {
    id: ep.id,
    name: ep.name,
    urduName: ep.name,
    lat: ep.lat,
    lng: ep.lng,
    area: ep.area || 'Karachi',
  };
}

function buildTransitLeg(
  route: TransitRoute,
  fromStop: TransitStop,
  toStop: TransitStop,
  startIndex: number,
  endIndex: number
): TripLeg {
  const intermediateStops: TransitStop[] = [];
  const step = startIndex < endIndex ? 1 : -1;
  const isForward = step > 0;

  for (let i = startIndex + step; isForward ? i <= endIndex : i >= endIndex; i += step) {
    const stopId = route.stops[i];
    const stop = getStop(stopId);
    if (stop && (isForward ? i < endIndex : i > endIndex)) {
      intermediateStops.push(stop);
    }
  }

  let polyline: [number, number][] = [];
  const fullRoadPolyline = ROAD_POLYLINES[route.id];
  const stopOffsets = ROUTE_STOP_OFFSETS[route.id];

  if (fullRoadPolyline && fullRoadPolyline.length > 1) {
    if (stopOffsets && stopOffsets.length === route.stops.length) {
      const startVertex = stopOffsets[startIndex];
      const endVertex = stopOffsets[endIndex];
      if (Number.isInteger(startVertex) && Number.isInteger(endVertex) && startVertex !== endVertex) {
        polyline =
          startVertex < endVertex
            ? fullRoadPolyline.slice(startVertex, endVertex + 1)
            : fullRoadPolyline.slice(endVertex, startVertex + 1).slice().reverse();
      }
    }
    if (polyline.length < 2) {
      polyline = [
        [fromStop.lat, fromStop.lng],
        ...intermediateStops.map((s) => [s.lat, s.lng] as [number, number]),
        [toStop.lat, toStop.lng],
      ];
    }
  } else {
    polyline = [
      [fromStop.lat, fromStop.lng],
      ...intermediateStops.map((s) => [s.lat, s.lng] as [number, number]),
      [toStop.lat, toStop.lng],
    ];
  }

  const rideKm = Math.max(
    0.4,
    calculatePolylineKm(polyline) || calculateDistanceKm(fromStop.lat, fromStop.lng, toStop.lat, toStop.lng) * 1.15
  );
  const speed = MODE_SPEEDS[route.category] || 24;
  const runningTimeMinutes = (rideKm / speed) * 60;
  const dwellTimeMinutes = intermediateStops.length * (route.category === 'BRT' ? 0.5 : 0.65);
  const waitTime = MODE_WAIT_TIMES[route.category] || 4.0;
  const totalDurationMinutes = Math.max(3, Math.round(waitTime + runningTimeMinutes + dwellTimeMinutes));
  const farePKR = calculateTransitFarePKR(route, startIndex, endIndex, rideKm);

  const stopsCount = Math.abs(endIndex - startIndex);
  const stationSuffix = route.category === 'BRT' ? ' BRT Station' : '';
  const instruction =
    route.category === 'BRT'
      ? `Board ${route.code} at ${fromStop.name}${stationSuffix} and alight at ${toStop.name}${stationSuffix} (${stopsCount} station${stopsCount > 1 ? 's' : ''}, Rs ${farePKR}).`
      : `Take ${route.code} from ${fromStop.name} to ${toStop.name} (${stopsCount} stop${stopsCount > 1 ? 's' : ''}, Rs ${farePKR}).`;
  const urduInstruction = `${fromStop.urduName} سے ${route.code} لیں اور ${toStop.urduName} اتریں۔`;

  return {
    mode: route.category,
    routeId: route.id,
    routeCode: route.code,
    routeName: route.name,
    routeUrduName: route.urduName,
    color: route.color,
    vehicleType: route.vehicleType,
    fromStop,
    toStop,
    intermediateStops,
    distanceMeters: Math.round(rideKm * 1000),
    durationMinutes: totalDurationMinutes,
    farePKR,
    instruction,
    urduInstruction,
    polyline,
  };
}

function buildAccessLeg(fromStop: TransitStop, toStop: TransitStop, isBRTStation = false): TripLeg {
  const distMeters = calculateDistanceMeters(fromStop.lat, fromStop.lng, toStop.lat, toStop.lng);
  const stationNote = isBRTStation ? ' (BRT Station)' : '';
  if (distMeters <= MAX_WALK_METERS) {
    const durationMinutes = Math.max(1, Math.round((distMeters / 1000 / MODE_SPEEDS.WALK) * 60));
    return {
      mode: 'WALK',
      color: '#64748b',
      fromStop,
      toStop,
      intermediateStops: [],
      distanceMeters: distMeters,
      durationMinutes,
      farePKR: 0,
      instruction: `Walk ${distMeters}m (~${durationMinutes} min) from ${fromStop.name} to ${toStop.name}${stationNote}.`,
      urduInstruction: `${fromStop.urduName} سے ${toStop.urduName} تک پیدل چلیں۔`,
      polyline: [
        [fromStop.lat, fromStop.lng],
        [toStop.lat, toStop.lng],
      ],
    };
  }
  const distKm = distMeters / 1000;
  const durationMinutes = Math.max(4, Math.round(MODE_WAIT_TIMES.BYKEA + (distKm / MODE_SPEEDS.BYKEA) * 60));
  const farePKR = calculateBykeaFarePKR(distKm);
  return {
    mode: 'BYKEA',
    color: '#059669',
    vehicleType: 'Bykea / Ride',
    fromStop,
    toStop,
    intermediateStops: [],
    distanceMeters: distMeters,
    durationMinutes,
    farePKR,
    instruction: `Take Bykea / Ride (${distKm.toFixed(1)} km, ~Rs ${farePKR}) from ${fromStop.name} to ${toStop.name}${stationNote}.`,
    urduInstruction: `${fromStop.urduName} سے ${toStop.urduName} تک بائیکیا لیں۔`,
    polyline: [
      [fromStop.lat, fromStop.lng],
      [toStop.lat, toStop.lng],
    ],
  };
}

function generateBadges(legs: TripLeg[]): TripPlan['summaryBadges'] {
  return legs.map((leg) => {
    let icon = 'bus';
    let label = leg.routeCode || leg.mode;

    if (leg.mode === 'BRT') {
      icon = 'brt';
      label = leg.routeCode || 'Green Line';
    } else if (leg.mode === 'WALK') {
      icon = 'walk';
      label = `Walk ${leg.distanceMeters}m`;
    } else if (leg.mode === 'BYKEA') {
      icon = 'bykea';
      label = `Bykea ${(leg.distanceMeters / 1000).toFixed(1)}km`;
    } else {
      icon = 'bus';
      label = leg.routeCode || 'Bus';
    }

    return {
      mode: leg.mode,
      label,
      duration: leg.durationMinutes,
      farePKR: leg.farePKR,
      color: leg.color,
      icon,
    };
  });
}

function createTripPlan(
  id: string,
  title: string,
  urduTitle: string,
  tag: TripPlan['tag'],
  tagUrdu: string,
  legs: TripLeg[]
): TripPlan {
  const totalDurationMinutes = legs.reduce((acc, l) => acc + l.durationMinutes, 0);
  const totalFarePKR = legs.reduce((acc, l) => acc + l.farePKR, 0);
  const totalDistanceKm = Number((legs.reduce((acc, l) => acc + l.distanceMeters, 0) / 1000).toFixed(1));
  const transitLegs = legs.filter((l) => l.mode !== 'WALK' && l.mode !== 'BYKEA');
  const transferCount = Math.max(0, transitLegs.length - 1);
  const modes = Array.from(new Set(legs.map((l) => l.mode)));

  return {
    id,
    title,
    urduTitle,
    tag,
    tagUrdu,
    totalDurationMinutes,
    totalFarePKR,
    totalDistanceKm,
    transferCount,
    modes,
    legs,
    summaryBadges: generateBadges(legs),
  };
}

export function planJourneyBetweenPoints(
  origin: JourneyEndpoint,
  dest: JourneyEndpoint
): TripPlan[] {
  const originPointStop = endpointToStop(origin);
  const destPointStop = endpointToStop(dest);
  const directDistance = calculateDistanceMeters(origin.lat, origin.lng, dest.lat, dest.lng);

  if (directDistance < 30) return [];

  const plans: TripPlan[] = [];

  // 0. Short-distance Walk option (<= 1200m)
  if (directDistance <= 1200) {
    const walkLeg = buildAccessLeg(originPointStop, destPointStop);
    if (walkLeg.mode === 'WALK') {
      plans.push(
        createTripPlan(
          `plan-walk-${origin.id}-${dest.id}`,
          `Walk to ${dest.name}`,
          `${dest.name} تک پیدل چلیں`,
          'DIRECT',
          'براہ راست',
          [walkLeg]
        )
      );
    }
  }

  // Candidate stops near origin and destination (adaptive radius; fallback to closest 5)
  let nearbyOrigin = findNearbyStops(origin.lat, origin.lng, 2500).slice(0, 10);
  if (nearbyOrigin.length === 0) nearbyOrigin = findClosestStops(origin.lat, origin.lng, 5);

  let nearbyDest = findNearbyStops(dest.lat, dest.lng, 2500).slice(0, 10);
  if (nearbyDest.length === 0) nearbyDest = findClosestStops(dest.lat, dest.lng, 5);

  const buildDirectPlansForPair = (
    startStop: TransitStop,
    endStop: TransitStop,
    initDist: number,
    endDist: number
  ) => {
    if (startStop.id === endStop.id) return;
    for (const route of ROUTES) {
      const fromIdx = route.stops.indexOf(startStop.id);
      const toIdx = route.stops.indexOf(endStop.id);
      if (fromIdx === -1 || toIdx === -1 || fromIdx === toIdx) continue;

      const legs: TripLeg[] = [];
      if (initDist > 60) {
        legs.push(buildAccessLeg(originPointStop, startStop, Boolean(route.category === 'BRT' || startStop.isBRTStation)));
      }
      const transitLeg = buildTransitLeg(route, startStop, endStop, fromIdx, toIdx);
      legs.push(transitLeg);
      if (endDist > 60) {
        legs.push(buildAccessLeg(endStop, destPointStop, Boolean(route.category === 'BRT' || endStop.isBRTStation)));
      }

      // Skip absurdly long access/egress vs ride when a real ride exists
      if (directDistance > 1500 && initDist + endDist > directDistance * 1.45) continue;

      plans.push(
        createTripPlan(
          `plan-direct-${route.id}-${startStop.id}-${endStop.id}`,
          `${route.code} (${startStop.name} → ${endStop.name})`,
          `${route.code} (${startStop.urduName} تا ${endStop.urduName})`,
          'DIRECT',
          'براہ راست',
          legs
        )
      );
    }
  };

  // 1. Direct routes across nearby origin/destination stop pairs
  for (const { stop: startStop, distanceMeters: d1 } of nearbyOrigin.slice(0, 8)) {
    for (const { stop: endStop, distanceMeters: d2 } of nearbyDest.slice(0, 8)) {
      buildDirectPlansForPair(startStop, endStop, d1, d2);
    }
  }

  // 2. 1-Transfer routes (combines feeders with Green Line BRT, Red Bus, EV Bus, Coaches)
  const topOrigins = nearbyOrigin.slice(0, 5);
  const topDests = nearbyDest.slice(0, 5);

  for (const { stop: startStop, distanceMeters: initDist } of topOrigins) {
    for (const route1 of ROUTES) {
      const idx1 = route1.stops.indexOf(startStop.id);
      if (idx1 === -1) continue;

      for (let t = 0; t < route1.stops.length; t++) {
        if (t === idx1) continue;
        const transferStop1 = getStop(route1.stops[t]);
        if (!transferStop1) continue;

        const remDist = calculateDistanceMeters(transferStop1.lat, transferStop1.lng, dest.lat, dest.lng);
        if (remDist > directDistance * 1.15 + 600) continue;

        const transferNearby = findNearbyStops(transferStop1.lat, transferStop1.lng, 450);

        for (const { stop: transferStop2, distanceMeters: tWalkDist } of transferNearby) {
          for (const route2 of ROUTES) {
            if (route1.id === route2.id) continue;
            const idx2 = route2.stops.indexOf(transferStop2.id);
            if (idx2 === -1) continue;

            // Never transfer onto route2 if route1 already goes within 900m of destination
            const r1NearDest = route1.stops.some((sid) => {
              const s = getStop(sid);
              return s ? calculateDistanceMeters(s.lat, s.lng, dest.lat, dest.lng) <= 900 : false;
            });
            if (r1NearDest) continue;

            // Never transfer from route1 if route2 already starts within 900m of origin
            const r2NearOrigin = route2.stops.some((sid) => {
              const s = getStop(sid);
              return s ? calculateDistanceMeters(s.lat, s.lng, origin.lat, origin.lng) <= 900 : false;
            });
            if (r2NearOrigin) continue;

            for (const { stop: endStop, distanceMeters: endDist } of topDests) {
              const destIdx = route2.stops.indexOf(endStop.id);
              if (destIdx === -1 || destIdx === idx2) continue;
              if (calculateDistanceMeters(endStop.lat, endStop.lng, dest.lat, dest.lng) >= remDist + 400) continue;

              const legs: TripLeg[] = [];
              if (initDist > 60) {
                legs.push(buildAccessLeg(originPointStop, startStop, route1.category === 'BRT'));
              }
              legs.push(buildTransitLeg(route1, startStop, transferStop1, idx1, t));
              if (tWalkDist > 60) {
                legs.push(buildAccessLeg(transferStop1, transferStop2, route2.category === 'BRT'));
              }
              legs.push(buildTransitLeg(route2, transferStop2, endStop, idx2, destIdx));
              if (endDist > 60) {
                legs.push(buildAccessLeg(endStop, destPointStop, route2.category === 'BRT'));
              }

              const totalDistM = legs.reduce((acc, l) => acc + l.distanceMeters, 0);
              if (totalDistM > directDistance * 2.3 + 1500) continue;

              plans.push(
                createTripPlan(
                  `plan-xfer-${route1.id}-${route2.id}-${transferStop1.id}-${startStop.id}-${endStop.id}`,
                  `${route1.code} → ${route2.code}`,
                  `${route1.code} ← ${route2.code}`,
                  'RECOMMENDED',
                  'تجویز کردہ',
                  legs
                )
              );
            }
          }
        }
      }
    }
  }

  // Fallback if still empty (very remote edge): closest stop to closest stop or direct Bykea
  if (plans.length === 0) {
    const fallbackStart = nearbyOrigin[0].stop;
    const fallbackEnd = nearbyDest[0].stop;
    if (fallbackStart.id !== fallbackEnd.id) {
      buildDirectPlansForPair(fallbackStart, fallbackEnd, nearbyOrigin[0].distanceMeters, nearbyDest[0].distanceMeters);
    }
    if (plans.length === 0) {
      const rideLeg = buildAccessLeg(originPointStop, destPointStop);
      plans.push(
        createTripPlan(
          `plan-fallback-${origin.id}-${dest.id}`,
          `${rideLeg.mode === 'WALK' ? 'Walk' : 'Bykea Direct'} to ${dest.name}`,
          `${dest.name} تک سفر`,
          'RECOMMENDED',
          'تجویز کردہ',
          [rideLeg]
        )
      );
    }
  }

  // Deduplicate by transit route sequence, keeping fastest & cheapest candidate per route chain
  const bestByChain = new Map<string, TripPlan>();
  for (const plan of plans) {
    const transitKey = plan.legs
      .filter((l) => l.mode !== 'WALK')
      .map((l) => (l.mode === 'BYKEA' ? 'BYKEA' : `${l.routeId}:${l.fromStop.id}-${l.toStop.id}`))
      .join('|') || 'WALK_ONLY';
    // Group by route codes so we keep best stop boarding pair per route option
    const routeChainKey =
      plan.legs
        .filter((l) => l.mode !== 'WALK' && l.mode !== 'BYKEA')
        .map((l) => l.routeCode || l.mode)
        .join('→') || transitKey;

    const existing = bestByChain.get(routeChainKey);
    if (
      !existing ||
      plan.totalDurationMinutes < existing.totalDurationMinutes ||
      (plan.totalDurationMinutes === existing.totalDurationMinutes && plan.totalFarePKR < existing.totalFarePKR)
    ) {
      bestByChain.set(routeChainKey, plan);
    }
  }

  const rawCandidates = Array.from(bestByChain.values());
  // Remove strictly dominated plans (slower AND more expensive AND >= transfers than another plan)
  const candidates = rawCandidates.filter((b) => {
    return !rawCandidates.some(
      (a) =>
        a.id !== b.id &&
        a.transferCount <= b.transferCount &&
        a.totalDurationMinutes <= b.totalDurationMinutes &&
        a.totalFarePKR <= b.totalFarePKR &&
        (a.totalDurationMinutes < b.totalDurationMinutes ||
          a.totalFarePKR < b.totalFarePKR ||
          a.transferCount < b.transferCount)
    );
  });
  if (candidates.length === 0) return [];

  // Identify Fastest and Cheapest
  const sortedByFastest = [...candidates].sort((a, b) => {
    if (a.totalDurationMinutes !== b.totalDurationMinutes) return a.totalDurationMinutes - b.totalDurationMinutes;
    if (a.transferCount !== b.transferCount) return a.transferCount - b.transferCount;
    return a.totalFarePKR - b.totalFarePKR;
  });

  const sortedByCheapest = [...candidates].sort((a, b) => {
    if (a.totalFarePKR !== b.totalFarePKR) return a.totalFarePKR - b.totalFarePKR;
    if (a.totalDurationMinutes !== b.totalDurationMinutes) return a.totalDurationMinutes - b.totalDurationMinutes;
    return a.transferCount - b.transferCount;
  });

  const fastest = sortedByFastest[0];
  const cheapest = sortedByCheapest[0];
  const isSamePlan = fastest.id === cheapest.id;

  const finalResults: TripPlan[] = [];
  const usedIds = new Set<string>();

  if (isSamePlan) {
    fastest.tag = 'FASTEST_AND_CHEAPEST';
    fastest.tagUrdu = 'تیز ترین اور سستا ترین';
    fastest.isFastest = true;
    fastest.isCheapest = true;
    finalResults.push(fastest);
    usedIds.add(fastest.id);
  } else {
    fastest.tag = 'FASTEST';
    fastest.tagUrdu = 'تیز ترین';
    fastest.isFastest = true;
    finalResults.push(fastest);
    usedIds.add(fastest.id);

    cheapest.tag = 'CHEAPEST';
    cheapest.tagUrdu = 'سستا ترین';
    cheapest.isCheapest = true;
    finalResults.push(cheapest);
    usedIds.add(cheapest.id);
  }

  for (const p of sortedByFastest) {
    if (finalResults.length >= 5) break;
    if (!usedIds.has(p.id)) {
      p.tag = p.transferCount === 0 ? 'DIRECT' : 'RECOMMENDED';
      p.tagUrdu = p.transferCount === 0 ? 'براہ راست' : 'تجویز کردہ';
      finalResults.push(p);
      usedIds.add(p.id);
    }
  }

  return finalResults;
}

// Backwards-compatible wrapper for stop-to-stop calls and unit tests
export function planJourney(originStopId: string, destStopId: string): TripPlan[] {
  const origin = getStop(originStopId);
  const dest = getStop(destStopId);
  if (!origin || !dest || origin.id === dest.id) return [];

  return planJourneyBetweenPoints(
    { id: origin.id, stopId: origin.id, name: origin.name, area: origin.area, lat: origin.lat, lng: origin.lng },
    { id: dest.id, stopId: dest.id, name: dest.name, area: dest.area, lat: dest.lat, lng: dest.lng }
  );
}
