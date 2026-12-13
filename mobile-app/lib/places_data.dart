import 'dart:convert';
import 'dart:math' show asin, cos, sin, sqrt;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'transit_data.dart';

class KarachiPlace {
  final String id;
  final String name;
  final String category; // 'fast_food', 'hospital', 'school', 'university', 'beach', 'landmark', 'mall', 'transit'
  final String area;
  final double lat;
  final double lng;
  final String? address;

  const KarachiPlace({
    required this.id,
    required this.name,
    required this.category,
    required this.area,
    required this.lat,
    required this.lng,
    this.address,
  });

  LatLng get location => LatLng(lat, lng);
}

double _calcDistance(LatLng a, LatLng b) {
  const r = 6371000.0;
  final dLat = (b.latitude - a.latitude) * pi / 180.0;
  final dLng = (b.longitude - a.longitude) * pi / 180.0;
  final la1 = a.latitude * pi / 180.0, la2 = b.latitude * pi / 180.0;
  final h = sin(dLat / 2) * sin(dLat / 2) +
      cos(la1) * cos(la2) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

/// Comprehensive Karachi Places & POIs Database
final List<KarachiPlace> curatedKarachiPlaces = [
  // ================= KFC LOCATIONS IN KARACHI =================
  const KarachiPlace(
    id: 'kfc-boat-basin',
    name: 'KFC - Boat Basin',
    category: 'fast_food',
    area: 'Clifton',
    lat: 24.8234,
    lng: 67.0312,
    address: 'Boat Basin, Block 5, Clifton',
  ),
  const KarachiPlace(
    id: 'kfc-26th-street',
    name: 'KFC - 26th Street',
    category: 'fast_food',
    area: 'DHA Phase 5',
    lat: 24.8012,
    lng: 67.0425,
    address: 'Badar Commercial, 26th Street, DHA Phase 5',
  ),
  const KarachiPlace(
    id: 'kfc-smchs',
    name: 'KFC - Sindhi Muslim (SMCHS)',
    category: 'fast_food',
    area: 'Sindhi Muslim',
    lat: 24.8621,
    lng: 67.0543,
    address: 'SMCHS Food Street, Shahrah-e-Faisal',
  ),
  const KarachiPlace(
    id: 'kfc-gulshan-13d',
    name: 'KFC - Gulshan Block 13-D',
    category: 'fast_food',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9189,
    lng: 67.0864,
    address: 'Main University Road, Gulshan-e-Iqbal Block 13-D',
  ),
  const KarachiPlace(
    id: 'kfc-north-nazimabad',
    name: 'KFC - North Nazimabad',
    category: 'fast_food',
    area: 'North Nazimabad',
    lat: 24.9387,
    lng: 67.0456,
    address: 'Block H, Near Five Star Chowrangi, North Nazimabad',
  ),
  const KarachiPlace(
    id: 'kfc-bahadurabad',
    name: 'KFC - Bahadurabad',
    category: 'fast_food',
    area: 'Bahadurabad',
    lat: 24.8814,
    lng: 67.0678,
    address: 'Alamgir Road, Char Minar Chowrangi, Bahadurabad',
  ),
  const KarachiPlace(
    id: 'kfc-atrium-mall',
    name: 'KFC - Atrium Mall Saddar',
    category: 'fast_food',
    area: 'Saddar',
    lat: 24.8561,
    lng: 67.0298,
    address: 'Food Court, Atrium Mall, Fatima Jinnah Rd, Saddar',
  ),
  const KarachiPlace(
    id: 'kfc-lucky-one',
    name: 'KFC - Lucky One Mall',
    category: 'fast_food',
    area: 'Federal B Area',
    lat: 24.9456,
    lng: 67.0872,
    address: 'Food Court, Lucky One Mall, Rashid Minhas Road',
  ),
  const KarachiPlace(
    id: 'kfc-dolmen-clifton',
    name: 'KFC - Dolmen Mall Clifton',
    category: 'fast_food',
    area: 'Clifton',
    lat: 24.8098,
    lng: 67.0305,
    address: 'Food Court, Dolmen Mall Clifton, Sea View',
  ),
  const KarachiPlace(
    id: 'kfc-malir-cantt',
    name: 'KFC - Malir Cantt',
    category: 'fast_food',
    area: 'Malir Cantt',
    lat: 24.9254,
    lng: 67.1983,
    address: 'Falcon Complex, Main Malir Cantt Road',
  ),
  const KarachiPlace(
    id: 'kfc-korangi-road',
    name: 'KFC - Korangi Road DHA',
    category: 'fast_food',
    area: 'DHA Phase 1 / 2',
    lat: 24.8389,
    lng: 67.0674,
    address: 'Main Korangi Road, Near Defence Mor',
  ),
  const KarachiPlace(
    id: 'kfc-north-karachi',
    name: 'KFC - North Karachi (4K)',
    category: 'fast_food',
    area: 'North Karachi',
    lat: 25.0041,
    lng: 67.0638,
    address: 'Sector 5-A, Near 4K Chowrangi, North Karachi',
  ),
  const KarachiPlace(
    id: 'kfc-jauhar',
    name: 'KFC - Gulistan-e-Jauhar',
    category: 'fast_food',
    area: 'Gulistan-e-Jauhar',
    lat: 24.9142,
    lng: 67.1356,
    address: 'Chowrangi No 1, Block 13, Gulistan-e-Jauhar',
  ),
  const KarachiPlace(
    id: 'kfc-ii-chundrigar',
    name: 'KFC - I.I. Chundrigar',
    category: 'fast_food',
    area: 'I.I. Chundrigar',
    lat: 24.8519,
    lng: 67.0112,
    address: 'Techno City, I.I. Chundrigar Road',
  ),
  const KarachiPlace(
    id: 'kfc-sea-view',
    name: 'KFC - Sea View Beach',
    category: 'fast_food',
    area: 'DHA Phase 8',
    lat: 24.7821,
    lng: 67.0512,
    address: 'Abdul Sattar Edhi Avenue, Sea View Beach',
  ),

  // ================= OTHER RESTAURANTS & FOOD =================
  const KarachiPlace(
    id: 'mcdonalds-seaview',
    name: "McDonald's - Sea View",
    category: 'fast_food',
    area: 'Clifton / Sea View',
    lat: 24.7932,
    lng: 67.0421,
    address: 'Sea View Beach, Abdul Sattar Edhi Ave',
  ),
  const KarachiPlace(
    id: 'mcdonalds-tariq-road',
    name: "McDonald's - Tariq Road",
    category: 'fast_food',
    area: 'PECHS',
    lat: 24.8712,
    lng: 67.0623,
    address: 'Main Tariq Road, PECHS Block 2',
  ),
  const KarachiPlace(
    id: 'burns-road-food',
    name: 'Burns Road Food Street',
    category: 'fast_food',
    area: 'Saddar',
    lat: 24.8576,
    lng: 67.0189,
    address: 'Shahrah-e-Liaquat, Burns Road',
  ),
  const KarachiPlace(
    id: 'kolachi-restaurant',
    name: 'Kolachi Restaurant (Do Darya)',
    category: 'fast_food',
    area: 'DHA Phase 8',
    lat: 24.7645,
    lng: 67.0891,
    address: 'Do Darya, Captain Farhan Shaheed Park, DHA Phase 8',
  ),
  const KarachiPlace(
    id: 'student-biryani-saddar',
    name: 'Student Biryani Saddar',
    category: 'fast_food',
    area: 'Saddar',
    lat: 24.8598,
    lng: 67.0251,
    address: 'Mansfield Street, Saddar',
  ),

  // ================= BEACHES & PARKS =================
  const KarachiPlace(
    id: 'clifton-beach',
    name: 'Clifton Beach / Sea View',
    category: 'beach',
    area: 'Clifton',
    lat: 24.7981,
    lng: 67.0345,
    address: 'Clifton Beach, Abdul Sattar Edhi Ave',
  ),
  const KarachiPlace(
    id: 'hawksbay-beach',
    name: 'Hawksbay Beach',
    category: 'beach',
    area: 'Keamari / Hawksbay',
    lat: 24.8552,
    lng: 66.8621,
    address: 'Hawksbay Road, Karachi',
  ),
  const KarachiPlace(
    id: 'sandspit-beach',
    name: 'Sandspit Beach',
    category: 'beach',
    area: 'Hawksbay',
    lat: 24.8412,
    lng: 66.9087,
    address: 'Sandspit, Karachi Coast',
  ),
  const KarachiPlace(
    id: 'do-darya',
    name: 'Do Darya Promenade',
    category: 'beach',
    area: 'DHA Phase 8',
    lat: 24.7661,
    lng: 67.0874,
    address: 'Seafront Strip, DHA Phase 8',
  ),
  const KarachiPlace(
    id: 'port-grand',
    name: 'Port Grand Karachi',
    category: 'beach',
    area: 'Keamari',
    lat: 24.8465,
    lng: 66.9856,
    address: 'Near Native Jetty Bridge, Keamari',
  ),
  const KarachiPlace(
    id: 'safari-park',
    name: 'Safari Park Karachi',
    category: 'beach',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9287,
    lng: 67.1123,
    address: 'Main University Road, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'karachi-zoo',
    name: 'Karachi Zoo (Gandhi Garden)',
    category: 'beach',
    area: 'Garden West',
    lat: 24.8789,
    lng: 67.0212,
    address: 'Nishtar Road, Garden West',
  ),
  const KarachiPlace(
    id: 'hill-park',
    name: 'Hill Park Karachi',
    category: 'beach',
    area: 'PECHS',
    lat: 24.8698,
    lng: 67.0789,
    address: 'PECHS Block 6, Karachi',
  ),
  const KarachiPlace(
    id: 'bagh-ibne-qasim',
    name: 'Bagh Ibne Qasim',
    category: 'beach',
    area: 'Clifton',
    lat: 24.8145,
    lng: 67.0312,
    address: 'Shahrah-e-Firdousi, Clifton Block 3',
  ),

  // ================= LANDMARKS & TRANSIT HUBS =================
  const KarachiPlace(
    id: 'numaish-chowrangi',
    name: 'Numaish Chowrangi (Mazar-e-Quaid)',
    category: 'landmark',
    area: 'M.A. Jinnah Road',
    lat: 24.8724,
    lng: 67.0348,
    address: 'M.A. Jinnah Road / Green Line BRT Terminal',
  ),
  const KarachiPlace(
    id: 'mazar-e-quaid',
    name: "Mazar-e-Quaid (Founder's Mausoleum)",
    category: 'landmark',
    area: 'Numaish',
    lat: 24.8752,
    lng: 67.0401,
    address: 'M.A. Jinnah Road, Central Karachi',
  ),
  const KarachiPlace(
    id: 'empress-market',
    name: 'Empress Market',
    category: 'landmark',
    area: 'Saddar',
    lat: 24.8569,
    lng: 67.0245,
    address: 'Preedy Street, Saddar',
  ),
  const KarachiPlace(
    id: 'teen-talwar',
    name: 'Teen Talwar (Three Swords)',
    category: 'landmark',
    area: 'Clifton',
    lat: 24.8289,
    lng: 67.0334,
    address: 'Main Clifton Road, Clifton Block 7',
  ),
  const KarachiPlace(
    id: 'do-talwar',
    name: 'Do Talwar (Two Swords)',
    category: 'landmark',
    area: 'Clifton',
    lat: 24.8212,
    lng: 67.0345,
    address: 'Khayaban-e-Iqbal, Clifton Block 5',
  ),
  const KarachiPlace(
    id: 'tower-merewether',
    name: 'Tower / Merewether Clock Tower',
    category: 'landmark',
    area: 'Kharadar',
    lat: 24.8489,
    lng: 66.9998,
    address: 'I.I. Chundrigar Rd / M.A. Jinnah Rd',
  ),
  const KarachiPlace(
    id: 'frere-hall',
    name: 'Frere Hall & Bagh-e-Jinnah',
    category: 'landmark',
    area: 'Saddar / Civil Lines',
    lat: 24.8471,
    lng: 67.0325,
    address: 'Fatima Jinnah Road, Civil Lines',
  ),
  const KarachiPlace(
    id: 'five-star-chowrangi-place',
    name: 'Five Star Chowrangi',
    category: 'landmark',
    area: 'North Nazimabad',
    lat: 24.9427,
    lng: 67.0476,
    address: 'Shahrah-e-Sher Shah Suri, North Nazimabad',
  ),
  const KarachiPlace(
    id: 'kda-chowrangi-place',
    name: 'KDA Chowrangi',
    category: 'landmark',
    area: 'North Nazimabad',
    lat: 24.9351,
    lng: 67.0412,
    address: 'North Nazimabad Block A',
  ),
  const KarachiPlace(
    id: 'nagan-chowrangi-place',
    name: 'Nagan Chowrangi',
    category: 'landmark',
    area: 'North Karachi',
    lat: 24.9682,
    lng: 67.0674,
    address: 'Intersection of Shahrah-e-Usman, North Karachi',
  ),
  const KarachiPlace(
    id: '4k-chowrangi-place',
    name: '4K Chowrangi',
    category: 'landmark',
    area: 'Surjani / North Karachi',
    lat: 25.0064,
    lng: 67.0644,
    address: 'North Karachi Sector 5-A',
  ),
  const KarachiPlace(
    id: 'sohrab-goth-place',
    name: 'Sohrab Goth Bus Terminal',
    category: 'landmark',
    area: 'Super Highway',
    lat: 24.9542,
    lng: 67.0987,
    address: 'Al-Asif Square, Super Highway',
  ),
  const KarachiPlace(
    id: 'national-stadium',
    name: 'National Bank Stadium (Cricket Stadium)',
    category: 'landmark',
    area: 'Stadium Road',
    lat: 24.8934,
    lng: 67.0789,
    address: 'National Stadium Road, Gulshan-e-Iqbal',
  ),

  // ================= HOSPITALS =================
  const KarachiPlace(
    id: 'civil-hospital',
    name: 'Civil Hospital Karachi (Dr. Ruth Pfau)',
    category: 'hospital',
    area: 'Saddar',
    lat: 24.8587,
    lng: 67.0112,
    address: 'Mission Road, Near DMC, Saddar',
  ),
  const KarachiPlace(
    id: 'agakhan-hospital',
    name: 'Aga Khan University Hospital (AKUH)',
    category: 'hospital',
    area: 'Stadium Road',
    lat: 24.8912,
    lng: 67.0745,
    address: 'Stadium Road, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'liaquat-national',
    name: 'Liaquat National Hospital',
    category: 'hospital',
    area: 'Stadium Road',
    lat: 24.8945,
    lng: 67.0712,
    address: 'National Stadium Road, Karachi',
  ),
  const KarachiPlace(
    id: 'jpmc-hospital',
    name: 'Jinnah Hospital (JPMC)',
    category: 'hospital',
    area: 'Cantt',
    lat: 24.8512,
    lng: 67.0498,
    address: 'Rafiqui Shaheed Road, Karachi Cantt',
  ),
  const KarachiPlace(
    id: 'nicvd-hospital',
    name: 'NICVD (Heart Hospital)',
    category: 'hospital',
    area: 'Cantt',
    lat: 24.8525,
    lng: 67.0482,
    address: 'Rafiqui Shaheed Road, Karachi Cantt',
  ),
  const KarachiPlace(
    id: 'siut-hospital',
    name: 'SIUT (Sindh Institute of Urology)',
    category: 'hospital',
    area: 'Saddar',
    lat: 24.8574,
    lng: 67.0105,
    address: 'Sardar Yaqoob Ali Khan Rd, Near Civil Hospital',
  ),
  const KarachiPlace(
    id: 'dow-ojha-hospital',
    name: 'Dow University Hospital (Ojha Campus)',
    category: 'hospital',
    area: 'Gulzar-e-Hijri',
    lat: 24.9432,
    lng: 67.1265,
    address: 'Suparco Road, Gulzar-e-Hijri',
  ),
  const KarachiPlace(
    id: 'indus-hospital',
    name: 'The Indus Hospital',
    category: 'hospital',
    area: 'Korangi',
    lat: 24.8298,
    lng: 67.1287,
    address: 'Crossing, Korangi Sector 31-M',
  ),
  const KarachiPlace(
    id: 'patel-hospital',
    name: 'Patel Hospital',
    category: 'hospital',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9212,
    lng: 67.1045,
    address: 'Block 4, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'ziauddin-clifton',
    name: 'Ziauddin Hospital Clifton',
    category: 'hospital',
    area: 'Clifton',
    lat: 24.8198,
    lng: 67.0287,
    address: 'Shahrah-e-Ghalib, Clifton Block 6',
  ),
  const KarachiPlace(
    id: 'ziauddin-nazimabad',
    name: 'Ziauddin Hospital North Nazimabad',
    category: 'hospital',
    area: 'North Nazimabad',
    lat: 24.9512,
    lng: 67.0542,
    address: 'Block B, North Nazimabad',
  ),
  const KarachiPlace(
    id: 'abbasi-shaheed',
    name: 'Abbasi Shaheed Hospital',
    category: 'hospital',
    area: 'Nazimabad',
    lat: 24.9187,
    lng: 67.0345,
    address: 'Paposh Nagar, Nazimabad No. 3',
  ),
  const KarachiPlace(
    id: 'holy-family-hospital',
    name: 'Holy Family Hospital',
    category: 'hospital',
    area: 'Soldier Bazaar',
    lat: 24.8765,
    lng: 67.0289,
    address: 'Soldier Bazaar, Garden East',
  ),
  const KarachiPlace(
    id: 'south-city-hospital',
    name: 'South City Hospital',
    category: 'hospital',
    area: 'Clifton',
    lat: 24.8174,
    lng: 67.0341,
    address: 'Rodi Garden, Block 3, Clifton',
  ),

  // ================= UNIVERSITIES & COLLEGES =================
  const KarachiPlace(
    id: 'karachi-university',
    name: 'University of Karachi (KU)',
    category: 'university',
    area: 'University Road',
    lat: 24.9412,
    lng: 67.1145,
    address: 'Main University Road, Karachi',
  ),
  const KarachiPlace(
    id: 'ned-university',
    name: 'NED University of Engineering & Tech',
    category: 'university',
    area: 'University Road',
    lat: 24.9325,
    lng: 67.1112,
    address: 'University Road, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'iba-city-campus',
    name: 'IBA Karachi (City Campus)',
    category: 'university',
    area: 'Garden / Saddar',
    lat: 24.8698,
    lng: 67.0256,
    address: 'Garden Road / Kiyani Shaheed Road',
  ),
  const KarachiPlace(
    id: 'iba-main-campus',
    name: 'IBA Karachi (Main Campus)',
    category: 'university',
    area: 'KU Campus',
    lat: 24.9445,
    lng: 67.1189,
    address: 'Inside Karachi University Campus',
  ),
  const KarachiPlace(
    id: 'fast-nuces',
    name: 'FAST NUCES University',
    category: 'university',
    area: 'Shahrah-e-Faisal / Malir',
    lat: 24.8569,
    lng: 67.2645,
    address: 'ST-4, Sector 17-D, National Highway',
  ),
  const KarachiPlace(
    id: 'dow-medical-college',
    name: 'Dow Medical College (DMC)',
    category: 'university',
    area: 'Saddar',
    lat: 24.8598,
    lng: 67.0125,
    address: 'Baba-e-Urdu Road, Saddar',
  ),
  const KarachiPlace(
    id: 'dawood-uet',
    name: 'Dawood UET',
    category: 'university',
    area: 'New Town',
    lat: 24.8876,
    lng: 67.0543,
    address: 'M.A. Jinnah Rd, Muslim Town',
  ),
  const KarachiPlace(
    id: 'habib-university',
    name: 'Habib University',
    category: 'university',
    area: 'Gulistan-e-Jauhar',
    lat: 24.8998,
    lng: 67.1423,
    address: 'Block 18, Gulistan-e-Jauhar',
  ),
  const KarachiPlace(
    id: 'sir-syed-university',
    name: 'Sir Syed University (SSUET)',
    category: 'university',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9254,
    lng: 67.0987,
    address: 'University Road, Gulshan Block 5',
  ),

  // ================= SCHOOLS =================
  const KarachiPlace(
    id: 'kgs-clifton',
    name: 'Karachi Grammar School (KGS Clifton)',
    category: 'school',
    area: 'Clifton',
    lat: 24.8245,
    lng: 67.0356,
    address: 'Khayaban-e-Saadi, Block 5, Clifton',
  ),
  const KarachiPlace(
    id: 'kgs-saddar',
    name: 'Karachi Grammar School (KGS Saddar)',
    category: 'school',
    area: 'Saddar',
    lat: 24.8542,
    lng: 67.0312,
    address: 'Mansfield Street, Saddar',
  ),
  const KarachiPlace(
    id: 'st-patricks-school',
    name: "Saint Patrick's High School",
    category: 'school',
    area: 'Saddar',
    lat: 24.8589,
    lng: 67.0321,
    address: 'Ahmed Munir Shaheed Rd, Saddar',
  ),
  const KarachiPlace(
    id: 'st-pauls-school',
    name: "Saint Paul's English High School",
    category: 'school',
    area: 'Saddar',
    lat: 24.8562,
    lng: 67.0345,
    address: 'Near Saint Patrick Cathedral, Saddar',
  ),
  const KarachiPlace(
    id: 'city-school-paf',
    name: 'The City School (PAF Chapter)',
    category: 'school',
    area: 'Shaheed-e-Millat',
    lat: 24.8698,
    lng: 67.0812,
    address: 'Shaheed-e-Millat Road, Karachi',
  ),
  const KarachiPlace(
    id: 'city-school-gulshan',
    name: 'The City School (Gulshan Campus)',
    category: 'school',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9212,
    lng: 67.0898,
    address: 'Block 6, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'city-school-nn',
    name: 'The City School (North Nazimabad)',
    category: 'school',
    area: 'North Nazimabad',
    lat: 24.9412,
    lng: 67.0421,
    address: 'Block F, North Nazimabad',
  ),
  const KarachiPlace(
    id: 'beaconhouse-defence',
    name: 'Beaconhouse School System (Defence)',
    category: 'school',
    area: 'DHA Phase 6',
    lat: 24.8089,
    lng: 67.0623,
    address: 'Khayaban-e-Seher, DHA Phase 6',
  ),
  const KarachiPlace(
    id: 'beaconhouse-gulshan',
    name: 'Beaconhouse School (Gulshan Campus)',
    category: 'school',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9198,
    lng: 67.0945,
    address: 'Block 2, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'beaconhouse-nn',
    name: 'Beaconhouse School (North Nazimabad)',
    category: 'school',
    area: 'North Nazimabad',
    lat: 24.9456,
    lng: 67.0489,
    address: 'Block J, North Nazimabad',
  ),
  const KarachiPlace(
    id: 'habib-public-school',
    name: 'Habib Public School',
    category: 'school',
    area: 'M.T. Khan Road',
    lat: 24.8432,
    lng: 67.0145,
    address: 'Moulvi Tamizuddin Khan Road',
  ),
  const KarachiPlace(
    id: 'bvs-parsi-school',
    name: 'BVS Parsi High School',
    category: 'school',
    area: 'Saddar',
    lat: 24.8576,
    lng: 67.0212,
    address: 'Abdullah Haroon Road, Saddar',
  ),
  const KarachiPlace(
    id: 'karachi-american-school',
    name: 'Karachi American School (KAS)',
    category: 'school',
    area: 'KDA Scheme 1',
    lat: 24.8712,
    lng: 67.0945,
    address: 'Amir Khusro Road, KDA Scheme 1',
  ),

  // ================= SHOPPING MALLS & MARKETS =================
  const KarachiPlace(
    id: 'dolmen-mall-clifton',
    name: 'Dolmen Mall Clifton',
    category: 'mall',
    area: 'Clifton',
    lat: 24.8098,
    lng: 67.0305,
    address: 'Sea View Beach, Block 4, Clifton',
  ),
  const KarachiPlace(
    id: 'dolmen-mall-tariq-rd',
    name: 'Dolmen Mall Tariq Road',
    category: 'mall',
    area: 'PECHS',
    lat: 24.8723,
    lng: 67.0634,
    address: 'Main Tariq Road, PECHS Block 2',
  ),
  const KarachiPlace(
    id: 'lucky-one-mall',
    name: 'Lucky One Mall',
    category: 'mall',
    area: 'Federal B Area',
    lat: 24.9456,
    lng: 67.0872,
    address: 'Rashid Minhas Road, FB Area',
  ),
  const KarachiPlace(
    id: 'atrium-mall',
    name: 'Atrium Mall & Cinemas',
    category: 'mall',
    area: 'Saddar',
    lat: 24.8561,
    lng: 67.0298,
    address: 'Fatima Jinnah Road, Saddar',
  ),
  const KarachiPlace(
    id: 'ocean-mall',
    name: 'Ocean Mall & Tower',
    category: 'mall',
    area: 'Clifton',
    lat: 24.8245,
    lng: 67.0321,
    address: 'Khayaban-e-Iqbal, Clifton Block 9',
  ),
  const KarachiPlace(
    id: 'millenium-mall',
    name: 'Millenium Mall',
    category: 'mall',
    area: 'Gulistan-e-Jauhar',
    lat: 24.9012,
    lng: 67.1189,
    address: 'Rashid Minhas Road, Gulshan / Jauhar',
  ),
  const KarachiPlace(
    id: 'zainab-market',
    name: 'Zainab Market',
    category: 'mall',
    area: 'Saddar',
    lat: 24.8532,
    lng: 67.0278,
    address: 'Abdullah Haroon Road, Saddar',
  ),
  const KarachiPlace(
    id: 'pso-nursery',
    name: 'PSO Petrol Pump - Nursery',
    category: 'fuel',
    area: 'PECHS Block 6',
    lat: 24.8613,
    lng: 67.0664,
    address: 'Shahrah-e-Faisal, Nursery',
  ),
  const KarachiPlace(
    id: 'pso-saddar',
    name: 'PSO Petrol Pump - Saddar',
    category: 'fuel',
    area: 'Saddar',
    lat: 24.8712,
    lng: 67.0340,
    address: 'M.A. Jinnah Road, Parsi Colony',
  ),
  const KarachiPlace(
    id: 'pso-gulshan',
    name: 'PSO Petrol Pump - Gulshan',
    category: 'fuel',
    area: 'Gulshan-e-Iqbal',
    lat: 24.9278,
    lng: 67.0899,
    address: 'Block 3, Gulshan-e-Iqbal',
  ),
  const KarachiPlace(
    id: 'shell-clifton',
    name: 'Shell Petrol Pump - Clifton',
    category: 'fuel',
    area: 'Clifton',
    lat: 24.8327,
    lng: 67.0352,
    address: 'Teen Talwar, Clifton',
  ),
  const KarachiPlace(
    id: 'total-jauhar',
    name: 'Total Parco Petrol Pump - Jauhar',
    category: 'fuel',
    area: 'Gulistan-e-Jauhar',
    lat: 24.9108,
    lng: 67.1296,
    address: 'Jauhar Chowrangi Road',
  ),
  const KarachiPlace(
    id: 'pso-malir',
    name: 'PSO Petrol Pump - Malir Halt',
    category: 'fuel',
    area: 'Malir',
    lat: 24.8868,
    lng: 67.1715,
    address: 'Shahrah-e-Faisal, Malir Halt',
  ),
  const KarachiPlace(
    id: 'jama-cloth-market',
    name: 'Jama Cloth Market',
    category: 'mall',
    area: 'Bunder Road',
    lat: 24.8567,
    lng: 67.0145,
    address: 'M.A. Jinnah Road, Central Karachi',
  ),
];

/// Converts all 263 transit stops into searchable Karachi places
List<KarachiPlace> get allPlacesWithTransitStops {
  final list = <KarachiPlace>[...curatedKarachiPlaces];
  for (final stop in transitStops) {
    list.add(
      KarachiPlace(
        id: 'transit-${stop.id}',
        name: stop.name,
        category: 'transit',
        area: 'Transit Stop',
        lat: stop.lat,
        lng: stop.lng,
        address: 'Public Transit Stop (${stop.name})',
      ),
    );
  }
  return list;
}

/// Dynamic Search: Searches places matching query and sorts by distance to user (Near me -> Far from me)
List<({KarachiPlace place, double distanceMeters})> searchKarachiPlaces({
  required String query,
  required LatLng userLocation,
  String? filterCategory,
}) {
  final q = query.trim().toLowerCase();
  final all = allPlacesWithTransitStops;

  final matches = <({KarachiPlace place, double distanceMeters})>[];

  // Specific keyword alias expansions
  final isFastFood = q.contains('kfc') || q.contains('mcdonald') || q.contains('burger') || q.contains('food') || q.contains('restaurant');
  final isHospital = q.contains('hosp') || q.contains('clinic') || q.contains('medical') || q.contains('doctor');
  final isSchool = q.contains('school') || q.contains('college') || q.contains('grammar') || q.contains('campus');
  final isBeach = q.contains('beach') || q.contains('sea') || q.contains('park');
  final isFuel = q.contains('petrol') || q.contains('pump') || q.contains('gas') || q.contains('fuel') || q.contains('pso') || q.contains('shell') || q.contains('total');

  for (final p in all) {
    if (filterCategory != null && filterCategory != 'all' && p.category != filterCategory) {
      continue;
    }

    bool matched = false;
    if (q.isEmpty) {
      matched = true;
    } else {
      final nameLower = p.name.toLowerCase();
      final areaLower = p.area.toLowerCase();
      final addrLower = (p.address ?? '').toLowerCase();

      if (nameLower.contains(q) || areaLower.contains(q) || addrLower.contains(q)) {
        matched = true;
      } else if (isFastFood && (p.category == 'fast_food' || nameLower.contains('kfc'))) {
        matched = true;
      } else if (isHospital && p.category == 'hospital') {
        matched = true;
      } else if (isSchool && (p.category == 'school' || p.category == 'university')) {
        matched = true;
      } else if (isBeach && p.category == 'beach') {
        matched = true;
      } else if (isFuel && p.category == 'fuel') {
        matched = true;
      }
    }

    if (matched) {
      final dist = _calcDistance(userLocation, p.location);
      matches.add((place: p, distanceMeters: dist));
    }
  }

  // Sort strictly by distance from near to far!
  matches.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
  return matches;
}

/// Online search via Photon + OSM Nominatim across full Greater Karachi bbox
Future<List<({KarachiPlace place, double distanceMeters})>> searchOnlineNominatim({
  required String query,
  required LatLng userLocation,
}) async {
  final q = query.trim();
  if (q.length < 2) return [];
  final results = <({KarachiPlace place, double distanceMeters})>[];
  final seen = <String>{};

  void addItem(KarachiPlace place) {
    if (place.lat < 24.70 || place.lat > 25.25 || place.lng < 66.65 || place.lng > 67.60) return;
    final k = '${place.name.toLowerCase()}-${place.lat.toStringAsFixed(3)}-${place.lng.toStringAsFixed(3)}';
    if (seen.contains(k)) return;
    seen.add(k);
    results.add((place: place, distanceMeters: _calcDistance(userLocation, place.location)));
  }

  try {
    final photonUri = Uri.parse(
      'https://photon.komoot.io/api/?q=${Uri.encodeComponent('$q Karachi')}&lat=${userLocation.latitude}&lon=${userLocation.longitude}&limit=8',
    );
    final nomUri = Uri.parse(
      'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent('$q, Karachi')}&format=json&bounded=1&viewbox=66.65,24.70,67.60,25.25&limit=6',
    );

    final responses = await Future.wait([
      http.get(photonUri, headers: {'User-Agent': 'KarachiSafarMobileApp/1.0.19'}).timeout(const Duration(seconds: 4)).catchError((_) => http.Response('', 500)),
      http.get(nomUri, headers: {'User-Agent': 'KarachiSafarMobileApp/1.0.19'}).timeout(const Duration(seconds: 4)).catchError((_) => http.Response('', 500)),
    ]);

    if (responses[0].statusCode == 200) {
      final decoded = json.decode(responses[0].body) as Map<String, dynamic>;
      final feats = (decoded['features'] as List<dynamic>? ?? []);
      for (final f in feats) {
        final coords = f['geometry']?['coordinates'] as List<dynamic>?;
        if (coords == null || coords.length < 2) continue;
        final lon = (coords[0] as num).toDouble();
        final lat = (coords[1] as num).toDouble();
        final props = (f['properties'] as Map<String, dynamic>? ?? {});
        final name = (props['name'] ?? props['street'] ?? props['district'] ?? q).toString();
        final area = [props['street'], props['district'], props['city']]
            .where((e) => e != null && e.toString().isNotEmpty)
            .join(', ');
        final osmVal = (props['osm_value'] ?? '').toString().toLowerCase();
        String cat = 'landmark';
        if (osmVal.contains('hospital') || osmVal.contains('clinic')) cat = 'hospital';
        else if (osmVal.contains('fuel')) cat = 'fuel';
        else if (osmVal.contains('fast_food') || osmVal.contains('restaurant')) cat = 'fast_food';
        else if (osmVal.contains('school') || osmVal.contains('university') || osmVal.contains('college')) cat = 'school';
        else if (osmVal.contains('mall')) cat = 'mall';

        addItem(KarachiPlace(
          id: 'ph-${props['osm_id'] ?? '$lat,$lon'}',
          name: name,
          category: cat,
          area: area.isEmpty ? 'Karachi' : area,
          lat: lat,
          lng: lon,
          address: area.isEmpty ? 'Karachi' : area,
        ));
      }
    }

    if (responses[1].statusCode == 200) {
      final list = json.decode(responses[1].body) as List<dynamic>;
      for (final item in list) {
        final displayName = (item['display_name'] as String? ?? '').split(',').take(3).join(', ');
        final lat = double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
        final lon = double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;
        if (lat == 0.0 || lon == 0.0) continue;
        addItem(KarachiPlace(
          id: 'osm-${item['osm_id'] ?? item['place_id']}',
          name: item['name'] != null && (item['name'] as String).isNotEmpty
              ? item['name'] as String
              : displayName.split(',').first,
          category: 'landmark',
          area: displayName,
          lat: lat,
          lng: lon,
          address: displayName,
        ));
      }
    }
  } catch (_) {}

  results.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
  return results.take(12).toList();
}

Future<String> reverseGeocodeKarachi(LatLng pos) async {
  try {
    final uri = Uri.parse(
      'https://nominatim.openstreetmap.org/reverse?lat=${pos.latitude}&lon=${pos.longitude}&format=json&zoom=17',
    );
    final res = await http.get(uri, headers: {'User-Agent': 'KarachiSafarMobileApp/1.0.19'}).timeout(const Duration(seconds: 4));
    if (res.statusCode == 200) {
      final data = json.decode(res.body) as Map<String, dynamic>;
      final addr = (data['address'] as Map<String, dynamic>? ?? {});
      final parts = [
        addr['road'] ?? addr['neighbourhood'] ?? addr['suburb'],
        addr['city_district'] ?? addr['town'] ?? addr['suburb'],
      ].where((e) => e != null && e.toString().isNotEmpty).toList();
      if (parts.isNotEmpty) return parts.join(', ');
      if (data['display_name'] != null) {
        return data['display_name'].toString().split(',').take(2).join(', ');
      }
    }
  } catch (_) {}
  return 'Pinned (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
}
