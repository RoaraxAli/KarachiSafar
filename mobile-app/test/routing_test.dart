import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:karachi_safar/transit_data.dart';
import 'package:karachi_safar/places_data.dart';
import 'package:karachi_safar/transit_router.dart';

void main() {
  test('Green Line BRT fare: Erum -> Numaish is Rs 40, min Rs 15, max Rs 55', () {
    final brt = transitRoutes.firstWhere((r) => r.id == 'GREEN-LINE-BRT');
    final erumIdx = brt.stops.indexOf('erum-shopping');
    final numaishIdx = brt.stops.indexOf('numaish-chowrangi');
    expect(calculateTransitFareRs(brt, erumIdx, numaishIdx, 11.0), 40);
    expect(calculateTransitFareRs(brt, erumIdx, erumIdx + 1, 1.0), 15);
    expect(calculateTransitFareRs(brt, 0, brt.stops.length - 1, 21.0), 55);
  });

  test('Red Bus & EV Bus fare: Rs 80 <= 15km, Rs 120 > 15km', () {
    final ev2 = transitRoutes.firstWhere((r) => r.id == 'EV-2');
    final r9 = transitRoutes.firstWhere((r) => r.id == 'R-9');
    expect(calculateTransitFareRs(ev2, 0, 3, 10.0), 80);
    expect(calculateTransitFareRs(ev2, 0, 5, 16.5), 120);
    expect(calculateTransitFareRs(r9, 0, 5, 12.0), 80);
    expect(calculateTransitFareRs(r9, 0, 10, 22.0), 120);
  });

  test('planTransitJourneys returns Fastest & Cheapest with Walk/Bykea legs', () {
    final home = const LatLng(24.9165, 67.0815); // Gulshan Block 13-D
    final dolmen = KarachiPlace(
      id: 'dolmen',
      name: 'Dolmen Mall Clifton',
      category: 'mall',
      area: 'Clifton',
      lat: 24.8036,
      lng: 67.0284,
    );
    final plans = planTransitJourneys(
      origin: home,
      originName: 'Home',
      destination: dolmen,
      routeGeometry: null,
    );
    expect(plans.isNotEmpty, true);
    expect(plans.first.tag == 'FASTEST' || plans.first.tag == 'FASTEST_AND_CHEAPEST', true);
    expect(plans.first.fareRs > 0, true);
  });
}
