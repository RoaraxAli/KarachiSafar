import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

import 'transit_data.dart';
import 'places_data.dart';
import 'transit_router.dart';

const String webBaseUrl = 'http://20.15.201.126';

Map<String, dynamic>? _routeGeometry;

Color colorFromHex(String hex, [Color fallback = Colors.blue]) {
  try {
    var s = hex.replaceAll('#', '').trim();
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return fallback;
    return Color(int.parse(s, radix: 16));
  } catch (_) {
    return fallback;
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KarachiSafarApp());
}

class KarachiSafarApp extends StatelessWidget {
  const KarachiSafarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Karachi Safar',
      debugShowCheckedModeBanner: false,
      locale: const Locale('en', 'US'),
      supportedLocales: const [Locale('en', 'US')],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          primary: const Color(0xFF1565C0),
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const MapHomePage(),
    );
  }
}

class MapHomePage extends StatefulWidget {
  const MapHomePage({super.key});

  @override
  State<MapHomePage> createState() => _MapHomePageState();
}

class _MapHomePageState extends State<MapHomePage> {
  final MapController _mapController = MapController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  LatLng _currentLocation = const LatLng(24.8607, 67.0011); // Karachi Central
  bool _locationEnabled = false;
  bool _isLoadingLocation = false;

  // In-app updater state
  String _currentVersion = '1.0.16';
  String _newVersion = '';
  bool _updateAvailable = false;
  bool _checkingUpdate = false;
  String _updateUrl = '';
  String _updateStatus = '';
  bool _isDownloading = false;
  int _downloadProgress = 0;

  // Active Journey / Route state
  TransitJourney? _activeJourney;
  TransitRoute? _browseRoute;
  List<LatLng> _browseRoutePoints = [];
  List<Marker> _browseRouteMarkers = [];

  @override
  void initState() {
    super.initState();
    _checkLocationPermission();
    _checkForAppUpdate();
    _loadGeometry();
  }

  Future<void> _loadGeometry() async {
    try {
      final raw = await rootBundle.loadString('assets/route_polylines.json');
      final decoded = json.decode(raw) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => _routeGeometry = decoded);
    } catch (_) {
      // asset missing -> straight lines fallback
    }
  }

  // ---------- In-app update with percentage loader ----------

  Future<void> _checkForAppUpdate() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _currentVersion = packageInfo.version);

      final response = await http.get(Uri.parse(
          '$webBaseUrl/version.json?t=${DateTime.now().millisecondsSinceEpoch}'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (!mounted) return;
        if (data['version'] != null && data['version'] != _currentVersion) {
          setState(() {
            _updateAvailable = true;
            _newVersion = data['version'].toString();
            _updateUrl = data['apkUrl'] ??
                '$webBaseUrl/apk/karachi-safar-universal.apk';
            _updateStatus = '';
          });
        }
      }
    } catch (_) {
      // offline / network error
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _downloadUpdate() async {
    if (_updateUrl.isEmpty || _isDownloading) return;
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
      _updateStatus = 'Downloading update (0%)...';
    });

    try {
      final dir = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final filePath = '${dir.path}/karachi_safar_v$_newVersion.apk';
      final dio = Dio();

      await dio.download(
        _updateUrl,
        filePath,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            final progress = ((received / total) * 100).toInt();
            if (mounted) {
              setState(() {
                _downloadProgress = progress;
                _updateStatus = 'Downloading update ($progress%)...';
              });
            }
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadProgress = 100;
          _updateStatus = 'Opening installer...';
        });
      }

      await OpenFilex.open(filePath);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _updateStatus = 'Opening browser...';
        });
      }
      await launchUrl(Uri.parse(_updateUrl),
          mode: LaunchMode.externalApplication);
    }
  }

  // ---------- Location ----------

  Future<void> _checkLocationPermission() async {
    setState(() => _isLoadingLocation = true);

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      setState(() {
        _isLoadingLocation = false;
        _locationEnabled = false;
      });
      return;
    }

    if (permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always) {
      _getCurrentLocation();
    } else {
      setState(() {
        _isLoadingLocation = false;
        _locationEnabled = false;
      });
    }
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLoadingLocation = true);
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (!mounted) return;
      setState(() {
        _currentLocation = LatLng(position.latitude, position.longitude);
        _locationEnabled = true;
        _isLoadingLocation = false;
      });
      _mapController.move(_currentLocation, 15.5);
    } catch (e) {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  // ---------- Navigation / Destination Planning ----------

  void _openDestinationSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationSearchSheet(
        userLocation: _currentLocation,
        onSelectPlace: (place) {
          Navigator.pop(context);
          _planJourneyToPlace(place);
        },
      ),
    );
  }

  void _planJourneyToPlace(KarachiPlace place) {
    // Clear any full route browsing state
    _browseRoute = null;
    _browseRoutePoints = [];
    _browseRouteMarkers = [];

    // Project the FASTEST transit route leg
    final journey = planFastestTransitJourney(
      origin: _currentLocation,
      destination: place,
      routeGeometry: _routeGeometry,
    );

    if (journey == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No direct transit route found to ${place.name}. Walk or take taxi to nearest stop.'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      _mapController.move(place.location, 15.0);
      return;
    }

    setState(() {
      _activeJourney = journey;
    });

    // Fit camera to ONLY this journey (not the whole route corridor!)
    final allPoints = <LatLng>[
      _currentLocation,
      ...journey.legPolyline,
      place.location,
    ];

    if (allPoints.length >= 2) {
      final bounds = LatLngBounds.fromPoints(allPoints);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(55)),
      );
    }
  }

  void _clearActiveJourney() {
    setState(() {
      _activeJourney = null;
    });
  }

  // ---------- Full Route Explorer (From Drawer) ----------

  void _showAllRoutesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RouteListSheet(onSelect: (route, {focusStop}) {
        Navigator.pop(context);
        _browseFullRoute(route, focusStop: focusStop);
      }),
    );
  }

  void _browseFullRoute(TransitRoute route, {TransitStop? focusStop}) {
    setState(() {
      _activeJourney = null;
      _browseRoute = route;
      _browseRoutePoints = [];
      _browseRouteMarkers = [];

      final geo = _routeGeometry?[route.id] as Map<String, dynamic>?;
      if (geo != null && geo['p'] is List && (geo['p'] as List).isNotEmpty) {
        final rawPts = (geo['p'] as List).whereType<List>().toList();
        _browseRoutePoints = rawPts
            .map((e) =>
                LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()))
            .toList();
      } else {
        for (final stopId in route.stops) {
          final s = findStop(stopId);
          if (s != null) _browseRoutePoints.add(LatLng(s.lat, s.lng));
        }
      }

      for (int i = 0; i < route.stops.length; i++) {
        final stop = findStop(route.stops[i]);
        if (stop == null) continue;
        final isTerm = i == 0 || i == route.stops.length - 1;
        _browseRouteMarkers.add(
          Marker(
            point: LatLng(stop.lat, stop.lng),
            width: isTerm ? 28 : 12,
            height: isTerm ? 28 : 12,
            child: Container(
              decoration: BoxDecoration(
                color: isTerm
                    ? (i == 0 ? Colors.green : Colors.red)
                    : colorFromHex(route.color),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        );
      }
    });

    if (_browseRoutePoints.length >= 2) {
      final bounds = LatLngBounds.fromPoints(_browseRoutePoints);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50)),
      );
      if (focusStop != null) {
        Future.delayed(const Duration(milliseconds: 100), () {
          _mapController.move(LatLng(focusStop.lat, focusStop.lng), 16.5);
        });
      }
    }
  }

  // ---------- UI BUILD ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      // Navbar: Strictly ONLY hamburger menu and app name! No other icons.
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu, size: 26),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          tooltip: 'Menu',
        ),
        title: const Text(
          'Karachi Safar',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            letterSpacing: 0.3,
          ),
        ),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        elevation: 2,
        actions: const [], // Removed all other icons!
      ),
      drawer: _buildDrawer(),
      body: Stack(
        children: [
          _buildMap(),
          if (_updateAvailable) _buildUpdateBanner(),
          _buildFloatingGpsButton(),
          _buildBottomPanel(),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final markers = <Marker>[];

    // Current Location Marker
    if (_locationEnabled) {
      markers.add(
        Marker(
          point: _currentLocation,
          width: 32,
          height: 32,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1976D2),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.my_location, color: Colors.white, size: 16),
          ),
        ),
      );
    }

    // Active Journey Markers
    if (_activeJourney != null) {
      final j = _activeJourney!;
      // 1. Boarding Stop Marker (Green)
      markers.add(
        Marker(
          point: LatLng(j.boardStop.lat, j.boardStop.lng),
          width: 40,
          height: 40,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF00C853),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 5),
              ],
            ),
            child: const Icon(Icons.directions_bus, color: Colors.white, size: 22),
          ),
        ),
      );

      // 2. Alighting Stop Marker (Blue)
      markers.add(
        Marker(
          point: LatLng(j.alightStop.lat, j.alightStop.lng),
          width: 34,
          height: 34,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1976D2),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 4),
              ],
            ),
            child: const Icon(Icons.transfer_within_a_station,
                color: Colors.white, size: 18),
          ),
        ),
      );

      // 3. Destination Pin (Red)
      markers.add(
        Marker(
          point: j.destination.location,
          width: 38,
          height: 38,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFD32F2F),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 6),
              ],
            ),
            child: const Icon(Icons.place, color: Colors.white, size: 22),
          ),
        ),
      );

      // Intermediate small stop dots
      for (final s in j.intermediateStops) {
        if (s.id == j.boardStop.id || s.id == j.alightStop.id) continue;
        markers.add(
          Marker(
            point: LatLng(s.lat, s.lng),
            width: 10,
            height: 10,
            child: Container(
              decoration: BoxDecoration(
                color: colorFromHex(j.route.color),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
        );
      }
    }

    // Browsing full route markers
    markers.addAll(_browseRouteMarkers);

    // Build Polylines
    final polylines = <Polyline>[];

    if (_activeJourney != null) {
      final j = _activeJourney!;
      final routeColor = colorFromHex(j.route.color);

      // Walk to boarding stop (light blue)
      polylines.add(
        Polyline(
          points: j.walkOriginPolyline,
          strokeWidth: 4.0,
          color: Colors.blue.shade400,
        ),
      );

      // Transit ride leg (vibrant solid with casing)
      polylines.add(
        Polyline(
          points: j.legPolyline,
          strokeWidth: 8.0,
          color: routeColor.withOpacity(0.35),
        ),
      );
      polylines.add(
        Polyline(
          points: j.legPolyline,
          strokeWidth: 5.0,
          color: routeColor,
        ),
      );

      // Walk to destination (orange)
      polylines.add(
        Polyline(
          points: j.walkDestPolyline,
          strokeWidth: 4.0,
          color: Colors.amber.shade800,
        ),
      );
    } else if (_browseRoute != null && _browseRoutePoints.isNotEmpty) {
      final color = colorFromHex(_browseRoute!.color);
      polylines.add(
        Polyline(
          points: _browseRoutePoints,
          strokeWidth: 8.0,
          color: color.withOpacity(0.35),
        ),
      );
      polylines.add(
        Polyline(
          points: _browseRoutePoints,
          strokeWidth: 4.5,
          color: color,
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _currentLocation,
        initialZoom: 13.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://a.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.karachisafar.transit',
          maxZoom: 19,
          tileProvider: NetworkTileProvider(),
        ),
        PolylineLayer(polylines: polylines),
        MarkerLayer(markers: markers),
      ],
    );
  }

  // Floating GPS Button
  Widget _buildFloatingGpsButton() {
    return Positioned(
      bottom: _activeJourney != null ? 220 : 100,
      right: 16,
      child: FloatingActionButton(
        heroTag: 'gps_fab',
        onPressed: _isLoadingLocation ? null : _getCurrentLocation,
        backgroundColor: Colors.white,
        elevation: 4,
        child: _isLoadingLocation
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : const Icon(Icons.my_location, color: Color(0xFF1565C0)),
      ),
    );
  }

  // In-app Update Banner with Percentage Loader
  Widget _buildUpdateBanner() {
    return Positioned(
      top: 12,
      left: 12,
      right: 12,
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFF2E7D32),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _isDownloading ? null : _downloadUpdate,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.system_update,
                        color: Colors.white, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isDownloading
                                ? 'Downloading update ($_downloadProgress%)...'
                                : 'Update v$_newVersion available',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            _isDownloading
                                ? 'Please wait while update downloads...'
                                : 'Tap to install the latest version',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Changes download icon to percentage when downloading!
                    if (_isDownloading)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white70),
                        ),
                        child: Text(
                          '$_downloadProgress%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      )
                    else
                      const Icon(Icons.download, color: Colors.white, size: 22),
                  ],
                ),
                if (_isDownloading) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _downloadProgress / 100.0,
                      backgroundColor: Colors.white24,
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(Colors.white),
                      minHeight: 5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Bottom Panel (Search bar OR Projected Journey card)
  Widget _buildBottomPanel() {
    if (_activeJourney != null) {
      return Positioned(
        bottom: 20,
        left: 14,
        right: 14,
        child: _buildJourneyCard(_activeJourney!),
      );
    }

    if (_browseRoute != null) {
      return Positioned(
        bottom: 20,
        left: 14,
        right: 14,
        child: Card(
          elevation: 6,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colorFromHex(_browseRoute!.color),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _browseRoute!.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${_browseRoute!.stops.length} stops along corridor',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _browseRoute = null;
                    _browseRoutePoints = [];
                    _browseRouteMarkers = [];
                  }),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Default: Full-Width Search Input Field
    return Positioned(
      bottom: 24,
      left: 14,
      right: 14,
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openDestinationSearch,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.search, color: Color(0xFF1565C0), size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'from my location',
                        style: TextStyle(
                          color: Colors.black87,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        'Search destination (Numaish, KFC, Clifton...)',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Where to?',
                    style: TextStyle(
                      color: Color(0xFF1565C0),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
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

  // Floating Projected Journey Card
  Widget _buildJourneyCard(TransitJourney j) {
    final routeColor = colorFromHex(j.route.color);

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar: Route info + Close
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: routeColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    j.route.code,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        j.route.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '~${j.estimatedMinutes} mins · ${(j.totalDistanceMeters / 1000).toStringAsFixed(1)} km · Rs. ${j.fareRs}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: _clearActiveJourney,
                ),
              ],
            ),
            const Divider(height: 16),
            // Step 1: Walk to Boarding
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.directions_walk,
                    size: 18, color: Colors.blueGrey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                            text: 'Walk ',
                            style: TextStyle(color: Colors.black87)),
                        TextSpan(
                          text: '${j.walkToBoardMeters.round()}m',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const TextSpan(text: ' to '),
                        TextSpan(
                          text: j.boardStop.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00C853),
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Step 2: Bus Ride
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.directions_bus, size: 18, color: routeColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Ride for '),
                        TextSpan(
                          text: '${j.stopsCount} stops',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const TextSpan(text: ' on '),
                        TextSpan(
                          text: j.route.name,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: routeColor,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Step 3: Alight & Walk to Destination
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.place, size: 18, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Alight at '),
                        TextSpan(
                          text: j.alightStop.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1976D2),
                          ),
                        ),
                        const TextSpan(text: ' · Walk '),
                        TextSpan(
                          text: '${j.walkToDestMeters.round()}m',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const TextSpan(text: ' to '),
                        TextSpan(
                          text: j.destination.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // App Drawer with Karachi Safar Bus Logo
  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1565C0), Color(0xFF0D47A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Karachi Safar Bus Logo
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/bus_logo.png',
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Karachi Safar',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'v$_currentVersion · Public Transit',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.search, color: Color(0xFF1565C0)),
            title: const Text('Where to?'),
            subtitle: const Text('Search places, KFC, hospitals, schools'),
            onTap: () {
              Navigator.pop(context);
              _openDestinationSearch();
            },
          ),
          ListTile(
            leading: const Icon(Icons.route, color: Colors.blueGrey),
            title: const Text('All Routes'),
            subtitle: const Text('Explore complete corridors & BRT lines'),
            onTap: () {
              Navigator.pop(context);
              _showAllRoutesSheet();
            },
          ),
          ListTile(
            leading: const Icon(Icons.my_location, color: Colors.blueGrey),
            title: const Text('My Location'),
            onTap: () {
              Navigator.pop(context);
              _getCurrentLocation();
            },
          ),
          const Divider(),
          if (_updateAvailable)
            ListTile(
              leading: const Icon(Icons.system_update, color: Colors.green),
              title: const Text(
                'Update Available',
                style: TextStyle(
                    color: Colors.green, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(_updateStatus.isEmpty
                  ? 'v$_newVersion tap to download & install'
                  : _updateStatus),
              onTap: () {
                Navigator.pop(context);
                _downloadUpdate();
              },
            )
          else
            ListTile(
              leading: const Icon(Icons.system_update_alt),
              title: const Text('Check for Updates'),
              subtitle: Text(_checkingUpdate ? 'Checking...' : 'v$_currentVersion (Up to date)'),
              onTap: () {
                Navigator.pop(context);
                _checkForAppUpdate();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Checking for updates...')),
                );
              },
            ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('About Karachi Safar'),
            subtitle: Text('Fastest public transit navigation for Karachi'),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
// DESTINATION SEARCH SHEET: Dynamic POI Search sorted by distance
// ====================================================================

class DestinationSearchSheet extends StatefulWidget {
  final LatLng userLocation;
  final void Function(KarachiPlace place) onSelectPlace;

  const DestinationSearchSheet({
    super.key,
    required this.userLocation,
    required this.onSelectPlace,
  });

  @override
  State<DestinationSearchSheet> createState() => _DestinationSearchSheetState();
}

class _DestinationSearchSheetState extends State<DestinationSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'all';
  Timer? _debounceTimer;
  List<({KarachiPlace place, double distanceMeters})> _results = [];
  bool _isSearchingOnline = false;

  final categories = [
    ('all', 'All Places', Icons.explore),
    ('fast_food', '🍔 KFC & Food', Icons.fastfood),
    ('hospital', '🏥 Hospitals', Icons.local_hospital),
    ('school', '🎓 Schools & Unis', Icons.school),
    ('beach', '🏖️ Beaches & Parks', Icons.beach_access),
    ('landmark', '🏛️ Landmarks', Icons.location_city),
    ('mall', '🛍️ Malls', Icons.shopping_bag),
    ('transit', '🚏 Bus Stops', Icons.directions_bus),
  ];

  @override
  void initState() {
    super.initState();
    _performSearch('');
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _performSearch(String query) {
    // 1. Instant local search sorted by distance (near me to far from me)
    final localMatches = searchKarachiPlaces(
      query: query,
      userLocation: widget.userLocation,
      filterCategory: _selectedCategory,
    );

    setState(() {
      _results = localMatches;
    });

    // 2. Debounced online Nominatim fallback for unique queries
    _debounceTimer?.cancel();
    if (query.trim().length >= 3) {
      _debounceTimer = Timer(const Duration(milliseconds: 400), () async {
        if (!mounted) return;
        setState(() => _isSearchingOnline = true);
        final onlineMatches = await searchOnlineNominatim(
          query: query,
          userLocation: widget.userLocation,
        );
        if (!mounted) return;

        final seen = <String>{..._results.map((r) => r.place.name.toLowerCase())};
        final combined = [..._results];
        for (final m in onlineMatches) {
          if (!seen.contains(m.place.name.toLowerCase())) {
            combined.add(m);
            seen.add(m.place.name.toLowerCase());
          }
        }
        combined.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));

        setState(() {
          _results = combined;
          _isSearchingOnline = false;
        });
      });
    }
  }

  IconData _iconForCategory(String cat) {
    switch (cat) {
      case 'fast_food':
        return Icons.fastfood;
      case 'hospital':
        return Icons.local_hospital;
      case 'school':
      case 'university':
        return Icons.school;
      case 'beach':
        return Icons.beach_access;
      case 'mall':
        return Icons.shopping_bag;
      case 'transit':
        return Icons.directions_bus;
      default:
        return Icons.place;
    }
  }

  Color _colorForCategory(String cat) {
    switch (cat) {
      case 'fast_food':
        return Colors.orange.shade700;
      case 'hospital':
        return Colors.red.shade600;
      case 'school':
      case 'university':
        return Colors.purple.shade700;
      case 'beach':
        return Colors.teal.shade700;
      case 'mall':
        return Colors.pink.shade600;
      case 'transit':
        return Colors.green.shade700;
      default:
        return Colors.blue.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Drag handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 8),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.near_me, color: Color(0xFF1565C0)),
                const SizedBox(width: 8),
                const Text(
                  'Where to?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          // Search Input Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search place (Numaish, KFC, Clifton Beach, Hospital...)',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF1565C0)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          _performSearch('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.grey.shade100,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              onChanged: _performSearch,
            ),
          ),
          // Category chips filter
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: categories.map((c) {
                final selected = _selectedCategory == c.$1;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: Text(c.$2, style: TextStyle(fontSize: 12, color: selected ? Colors.white : Colors.black87)),
                    selected: selected,
                    selectedColor: const Color(0xFF1565C0),
                    backgroundColor: Colors.grey.shade100,
                    showCheckmark: false,
                    onSelected: (val) {
                      setState(() {
                        _selectedCategory = c.$1;
                      });
                      _performSearch(_searchController.text);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),
          if (_isSearchingOnline)
            const LinearProgressIndicator(minHeight: 2.5),
          // Results list (Sorted by distance)
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Text(
                      'No matching places found.\nTry "Numaish", "KFC", "Clifton", or "Hospital"',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (context, i) {
                      final item = _results[i];
                      final place = item.place;
                      final distKm = item.distanceMeters / 1000.0;
                      final catColor = _colorForCategory(place.category);

                      return ListTile(
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: catColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(_iconForCategory(place.category),
                              color: catColor, size: 22),
                        ),
                        title: Text(
                          place.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          place.area,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            distKm < 1.0
                                ? '${item.distanceMeters.round()} m'
                                : '${distKm.toStringAsFixed(1)} km',
                            style: const TextStyle(
                              color: Color(0xFF1565C0),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        onTap: () => widget.onSelectPlace(place),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
// ALL ROUTES SHEET (Full corridor browser from drawer)
// ====================================================================

class RouteListSheet extends StatefulWidget {
  final void Function(TransitRoute route, {TransitStop? focusStop}) onSelect;

  const RouteListSheet({super.key, required this.onSelect});

  @override
  State<RouteListSheet> createState() => _RouteListSheetState();
}

class _RouteListSheetState extends State<RouteListSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final visible = transitRoutes
        .where((r) =>
            q.isEmpty ||
            r.name.toLowerCase().contains(q) ||
            r.code.toLowerCase().contains(q) ||
            r.stops
                .any((id) => (findStop(id)?.name ?? '').toLowerCase().contains(q)))
        .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Row(
            children: [
              const SizedBox(width: 16),
              const Icon(Icons.route, color: Color(0xFF1565C0)),
              const SizedBox(width: 8),
              const Text('All Transit Routes',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search route or corridor...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final route = visible[index];
                final routeColor = colorFromHex(route.color);
                return ListTile(
                  leading: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: routeColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      route.code,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(route.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: Text('${route.stops.length} stops',
                      style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.onSelect(route),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
