import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:http/http.dart' as http;
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

import 'transit_data.dart';
import 'places_data.dart';
import 'transit_router.dart';

const String webBaseUrl = 'http://84.12.151.204';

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
  String _currentVersion = '1.0.17';
  String _newVersion = '';
  bool _updateAvailable = false;
  bool _checkingUpdate = false;
  String _updateUrl = '';
  String _updateStatus = '';
  bool _isDownloading = false;
  int _downloadProgress = 0;

  // Active Journey / Route state
  List<TransitJourney> _plannedJourneys = [];
  int _selectedJourneyIndex = 0;
  TransitJourney? get _activeJourney =>
      _plannedJourneys.isNotEmpty && _selectedJourneyIndex < _plannedJourneys.length
          ? _plannedJourneys[_selectedJourneyIndex]
          : null;
  LatLng? _customOrigin;
  String _customOriginName = 'My Location';
  String? _pickMode; // 'ORIGIN' or 'DEST'
  LatLng get _effectiveOrigin => _customOrigin ?? _currentLocation;
  TransitRoute? _browseRoute;
  List<LatLng> _browseRoutePoints = [];
  List<Marker> _browseRouteMarkers = [];

  @override
  void initState() {
    super.initState();
    _requestNotificationPermission();
    _checkLocationPermission();
    _checkForAppUpdate();
    _loadGeometry();
  }

  Future<void> _requestNotificationPermission() async {
    try {
      if (await Permission.notification.isDenied) {
        await Permission.notification.request();
      }
    } catch (_) {}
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

  void _openOriginSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationSearchSheet(
        userLocation: _effectiveOrigin,
        title: 'Choose Starting Point',
        showGpsOption: true,
        onUseGps: () {
          Navigator.pop(context);
          setState(() {
            _customOrigin = null;
            _customOriginName = 'My Location';
          });
          if (_activeJourney != null) {
            _planJourneyToPlace(_activeJourney!.destination);
          }
        },
        onPickOnMap: () {
          Navigator.pop(context);
          setState(() => _pickMode = 'ORIGIN');
        },
        onSelectPlace: (place) {
          Navigator.pop(context);
          setState(() {
            _customOrigin = place.location;
            _customOriginName = place.name;
          });
          if (_activeJourney != null) {
            _planJourneyToPlace(_activeJourney!.destination);
          }
        },
      ),
    );
  }

  void _openDestinationSearch() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationSearchSheet(
        userLocation: _effectiveOrigin,
        onPickOnMap: () {
          Navigator.pop(context);
          setState(() => _pickMode = 'DEST');
        },
        onSelectPlace: (place) {
          Navigator.pop(context);
          _planJourneyToPlace(place);
        },
      ),
    );
  }

  void _planJourneyToPlace(KarachiPlace place) {
    _browseRoute = null;
    _browseRoutePoints = [];
    _browseRouteMarkers = [];

    final journeys = planTransitJourneys(
      origin: _effectiveOrigin,
      originName: _customOriginName,
      destination: place,
      routeGeometry: _routeGeometry,
    );

    setState(() {
      _plannedJourneys = journeys;
      _selectedJourneyIndex = 0;
    });

    if (journeys.isNotEmpty) {
      _fitCameraToJourney(journeys.first);
    }
  }

  void _fitCameraToJourney(TransitJourney journey) {
    final allPoints = <LatLng>[
      journey.origin,
      for (final leg in journey.legs) ...leg.polyline,
      journey.destination.location,
    ];
    if (allPoints.length >= 2) {
      final bounds = LatLngBounds.fromPoints(allPoints);
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(60)),
      );
    }
  }

  void _clearActiveJourney() {
    setState(() {
      _plannedJourneys = [];
      _selectedJourneyIndex = 0;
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
      _plannedJourneys = [];
      _selectedJourneyIndex = 0;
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
        if (!isTerm) continue; // Only keep start and end terminus markers, NO dots!
        _browseRouteMarkers.add(
          Marker(
            point: LatLng(stop.lat, stop.lng),
            width: 32,
            height: 32,
            child: Container(
              decoration: BoxDecoration(
                color: i == 0 ? Colors.green.shade700 : Colors.red.shade700,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 4),
                ],
              ),
              child: Icon(i == 0 ? Icons.trip_origin : Icons.flag,
                  color: Colors.white, size: 16),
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
    }

    // Browsing full route markers
    markers.addAll(_browseRouteMarkers);

    // Build Polylines
    final polylines = <Polyline>[];

    if (_activeJourney != null) {
      final j = _activeJourney!;
      for (final leg in j.legs) {
        if (leg.polyline.length < 2) continue;
        if (leg.mode == 'WALK') {
          polylines.add(
            Polyline(
              points: leg.polyline,
              strokeWidth: 4.0,
              color: Colors.blueGrey.shade500,
              pattern: StrokePattern.dashed(segments: const [8, 6]),
            ),
          );
        } else if (leg.mode == 'BYKEA') {
          polylines.add(
            Polyline(
              points: leg.polyline,
              strokeWidth: 4.5,
              color: const Color(0xFF059669),
              pattern: StrokePattern.dashed(segments: const [8, 6]),
            ),
          );
        } else {
          final routeColor = colorFromHex(leg.route?.color ?? '#1565C0');
          polylines.add(
            Polyline(
              points: leg.polyline,
              strokeWidth: 8.5,
              color: routeColor.withOpacity(0.32),
            ),
          );
          polylines.add(
            Polyline(
              points: leg.polyline,
              strokeWidth: 5.0,
              color: routeColor,
            ),
          );
        }
      }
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
        onTap: (_, point) async {
          if (_pickMode == null) return;
          final mode = _pickMode!;
          setState(() => _pickMode = null);
          final label = await reverseGeocodeKarachi(point);
          if (!mounted) return;
          if (mode == 'ORIGIN') {
            setState(() {
              _customOrigin = point;
              _customOriginName = label;
            });
            if (_activeJourney != null) {
              _planJourneyToPlace(_activeJourney!.destination);
            }
          } else {
            _planJourneyToPlace(KarachiPlace(
              id: 'pin-${point.latitude.toStringAsFixed(5)}',
              name: label,
              category: 'landmark',
              area: 'Pinned on Map',
              lat: point.latitude,
              lng: point.longitude,
              address: label,
            ));
          }
        },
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
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AppUpdateScreen(
                  currentVersion: _currentVersion,
                  latestVersion: _newVersion,
                  updateUrl: _updateUrl,
                ),
              ),
            );
          },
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

    // Pin-on-Map banner
    if (_pickMode != null) {
      return Positioned(
        bottom: 24,
        left: 14,
        right: 14,
        child: Card(
          color: const Color(0xFF0F172A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.touch_app, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Tap anywhere on map to set ${_pickMode == 'ORIGIN' ? 'Starting Point' : 'Destination'}',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _pickMode = null),
                  child: const Text('Cancel', style: TextStyle(color: Colors.amber)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Default: Origin + Destination Search Card
    return Positioned(
      bottom: 20,
      left: 14,
      right: 14,
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _openOriginSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.my_location, color: Color(0xFF059669), size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'From: $_customOriginName',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Text('Change', style: TextStyle(fontSize: 11, color: Color(0xFF1565C0), fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
              const Divider(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _openDestinationSearch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.search, color: Color(0xFF1565C0), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Where to? (KFC, pump, school, block...)',
                          style: TextStyle(color: Colors.grey.shade700, fontSize: 13.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Go',
                          style: TextStyle(color: Color(0xFF1565C0), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Floating Projected Journey Card (Fastest + Cheapest + Multi-Leg Breakdown)
  Widget _buildJourneyCard(TransitJourney j) {
    final routeColor = colorFromHex(j.route.color);
    final badgeText = j.tag == 'FASTEST_AND_CHEAPEST'
        ? '⚡ Fastest & 💰 Cheapest'
        : j.tag == 'FASTEST'
            ? '⚡ Fastest'
            : j.tag == 'CHEAPEST'
                ? '💰 Cheapest'
                : j.transferCount == 0
                    ? 'Direct'
                    : '1 Transfer';

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(13.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_plannedJourneys.length > 1) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_plannedJourneys.length, (idx) {
                    final item = _plannedJourneys[idx];
                    final sel = idx == _selectedJourneyIndex;
                    final label = item.tag == 'FASTEST'
                        ? '⚡ Fastest'
                        : item.tag == 'CHEAPEST'
                            ? '💰 Cheapest'
                            : item.route.code;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      child: ChoiceChip(
                        label: Text(
                          '$label · ${item.estimatedMinutes}m · Rs ${item.fareRs}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: sel ? Colors.white : Colors.black87,
                          ),
                        ),
                        selected: sel,
                        selectedColor: const Color(0xFF1565C0),
                        onSelected: (_) {
                          setState(() => _selectedJourneyIndex = idx);
                          _fitCameraToJourney(item);
                        },
                      ),
                    );
                  }),
                ),
              ),
            ],
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: routeColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeText,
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
                        j.destination.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${j.estimatedMinutes} min · Rs ${j.fareRs} · ${(j.totalDistanceMeters / 1000).toStringAsFixed(1)} km',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w700,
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
            const Divider(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: SingleChildScrollView(
                child: Column(
                  children: j.legs.map((leg) {
                    IconData icon = Icons.directions_bus;
                    Color iconColor = colorFromHex(leg.route?.color ?? '#1565C0');
                    if (leg.mode == 'WALK') {
                      icon = Icons.directions_walk;
                      iconColor = Colors.blueGrey;
                    } else if (leg.mode == 'BYKEA') {
                      icon = Icons.two_wheeler;
                      iconColor = const Color(0xFF059669);
                    } else if (leg.mode == 'BRT') {
                      icon = Icons.directions_transit;
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 17, color: iconColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              leg.instruction,
                              style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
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
          ListTile(
            leading: Icon(
              Icons.system_update_alt,
              color: _updateAvailable ? Colors.green : const Color(0xFF1565C0),
            ),
            title: Text(
              _updateAvailable ? 'Update Available (v$_newVersion)' : 'Check for Updates',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: _updateAvailable ? Colors.green : null,
              ),
            ),
            subtitle: Text(
              _updateAvailable
                  ? 'Tap to open download & install page'
                  : 'Current: v$_currentVersion Â· Tap to check',
            ),
            trailing: _updateAvailable
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text('NEW', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  )
                : null,
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AppUpdateScreen(
                    currentVersion: _currentVersion,
                    latestVersion: _newVersion,
                    updateUrl: _updateUrl,
                    initialCheck: true,
                  ),
                ),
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
  final String title;
  final bool showGpsOption;
  final VoidCallback? onUseGps;
  final VoidCallback? onPickOnMap;
  final void Function(KarachiPlace place) onSelectPlace;

  const DestinationSearchSheet({
    super.key,
    required this.userLocation,
    this.title = 'Where to?',
    this.showGpsOption = false,
    this.onUseGps,
    this.onPickOnMap,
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
    ('fuel', '⛽ Petrol Pumps', Icons.local_gas_station),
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
      case 'fuel':
        return Icons.local_gas_station;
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
      case 'fuel':
        return Colors.amber.shade800;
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
                Text(
                  widget.title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
          if (widget.showGpsOption || widget.onPickOnMap != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Row(
                children: [
                  if (widget.showGpsOption && widget.onUseGps != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: widget.onUseGps,
                        icon: const Icon(Icons.my_location, size: 16),
                        label: const Text('Use My GPS', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  if (widget.showGpsOption && widget.onPickOnMap != null)
                    const SizedBox(width: 8),
                  if (widget.onPickOnMap != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: widget.onPickOnMap,
                        icon: const Icon(Icons.push_pin_outlined, size: 16),
                        label: const Text('Pin on Map', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                ],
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

// ====================================================================
// DEDICATED IN-APP UPDATER SCREEN (Crash Protected & Persistent APK Cache)
// ====================================================================

class AppUpdateScreen extends StatefulWidget {
  final String currentVersion;
  final String latestVersion;
  final String updateUrl;
  final String releaseNotes;
  final bool initialCheck;

  const AppUpdateScreen({
    super.key,
    required this.currentVersion,
    this.latestVersion = '',
    this.updateUrl = '',
    this.releaseNotes = '',
    this.initialCheck = false,
  });

  @override
  State<AppUpdateScreen> createState() => _AppUpdateScreenState();
}

class _AppUpdateScreenState extends State<AppUpdateScreen> {
  late String _currentVersion;
  String _latestVersion = '';
  String _updateUrl = '';
  String _releaseNotes = '';
  bool _isChecking = false;
  bool _isDownloading = false;
  int _downloadProgress = 0;
  String _downloadedMb = '';
  String _totalMb = '';
  String _statusMessage = '';
  bool _isDownloaded = false;
  String? _downloadedFilePath;
  bool _notificationGranted = false;

  @override
  void initState() {
    super.initState();
    _currentVersion = widget.currentVersion;
    _latestVersion = widget.latestVersion;
    _updateUrl = widget.updateUrl;
    _releaseNotes = widget.releaseNotes;

    _checkNotificationStatus();
    _checkExistingDownloadedApk();

    if (widget.initialCheck || _latestVersion.isEmpty) {
      _checkForUpdate();
    }
  }

  Future<void> _checkNotificationStatus() async {
    try {
      final status = await Permission.notification.status;
      if (mounted) {
        setState(() {
          _notificationGranted = status.isGranted;
        });
      }
    } catch (_) {}
  }

  Future<void> _requestNotificationPermission() async {
    try {
      final res = await Permission.notification.request();
      if (res.isPermanentlyDenied) {
        await openAppSettings();
      }
      _checkNotificationStatus();
    } catch (_) {}
  }

  Future<void> _checkExistingDownloadedApk() async {
    try {
      final dir = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final targetVersion =
          _latestVersion.isNotEmpty ? _latestVersion : _currentVersion;
      final file = File('${dir.path}/karachi_safar_v$targetVersion.apk');
      if (await file.exists()) {
        final size = await file.length();
        if (size > 5 * 1024 * 1024) {
          if (mounted) {
            setState(() {
              _downloadedFilePath = file.path;
              _isDownloaded = true;
              _downloadProgress = 100;
              _statusMessage =
                  'APK is already saved on your phone (${(size / (1024 * 1024)).toStringAsFixed(1)} MB). Ready to install!';
            });
          }
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _checkForUpdate() async {
    if (_isChecking) return;
    setState(() {
      _isChecking = true;
      _statusMessage = 'Connecting to server...';
    });

    try {
      final res = await http.get(Uri.parse(
          '$webBaseUrl/version.json?t=${DateTime.now().millisecondsSinceEpoch}'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final serverVersion = data['version'].toString();
        final apk = data['apkUrl'] ?? '$webBaseUrl/apk/karachi-safar-universal.apk';
        final notes = data['releaseNotes'] ?? '';

        setState(() {
          _latestVersion = serverVersion;
          _updateUrl = apk;
          _releaseNotes = notes;
          _isChecking = false;
        });

        await _checkExistingDownloadedApk();

        if (!_isDownloaded) {
          final isNew = _compareVersions(_currentVersion, serverVersion) < 0;
          setState(() {
            _statusMessage = isNew
                ? 'Update v$serverVersion is available to download!'
                : 'Your app is completely up to date.';
          });
        }
      } else {
        setState(() {
          _isChecking = false;
          _statusMessage = 'Server error (HTTP ${res.statusCode})';
        });
      }
    } catch (e) {
      setState(() {
        _isChecking = false;
        _statusMessage = 'Could not reach update server.';
      });
    }
  }

  int _compareVersions(String v1, String v2) {
    try {
      final p1 = v1.split('.').map(int.parse).toList();
      final p2 = v2.split('.').map(int.parse).toList();
      for (int i = 0; i < 3; i++) {
        final a = i < p1.length ? p1[i] : 0;
        final b = i < p2.length ? p2[i] : 0;
        if (a < b) return -1;
        if (a > b) return 1;
      }
    } catch (_) {}
    return v1.compareTo(v2);
  }

  Future<void> _startDownload() async {
    if (_updateUrl.isEmpty || _isDownloading) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0;
      _statusMessage = 'Starting download...';
    });

    try {
      final dir = await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
      final targetVersion =
          _latestVersion.isNotEmpty ? _latestVersion : 'latest';
      final filePath = '${dir.path}/karachi_safar_v$targetVersion.apk';

      // Remove any partial file first
      final f = File(filePath);
      if (await f.exists()) {
        await f.delete();
      }

      final dio = Dio();
      await dio.download(
        _updateUrl,
        filePath,
        onReceiveProgress: (received, total) {
          if (total > 0 && mounted) {
            final pct = ((received / total) * 100).toInt();
            setState(() {
              _downloadProgress = pct;
              _downloadedMb = (received / (1024 * 1024)).toStringAsFixed(1);
              _totalMb = (total / (1024 * 1024)).toStringAsFixed(1);
              _statusMessage = 'Downloading update ($pct%)...';
            });
          }
        },
      );

      final downloaded = File(filePath);
      if (await downloaded.exists() && (await downloaded.length()) > 5 * 1024 * 1024) {
        if (mounted) {
          setState(() {
            _isDownloading = false;
            _isDownloaded = true;
            _downloadProgress = 100;
            _downloadedFilePath = filePath;
            _statusMessage =
                'Download completed! APK file is safely saved on your device.';
          });
        }
      } else {
        throw Exception('Download was incomplete');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _statusMessage = 'Download failed. Tap retry or use browser download.';
        });
      }
    }
  }

  Future<void> _installApk() async {
    if (_downloadedFilePath == null) return;
    final file = File(_downloadedFilePath!);
    if (!file.existsSync()) {
      setState(() {
        _isDownloaded = false;
        _statusMessage = 'APK file not found. Please re-download.';
      });
      return;
    }

    setState(() {
      _statusMessage = 'Opening Android installer...';
    });

    try {
      final result = await OpenFilex.open(_downloadedFilePath!);
      if (result.type != ResultType.done && mounted) {
        setState(() {
          _statusMessage =
              'Installer closed. If blocked: In Settings > Apps > Karachi Safar, enable "Install unknown apps", then tap Install Update again without redownloading.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Could not open package installer. Tap "Browser Download".';
        });
      }
    }
  }

  Future<void> _launchBrowserDownload() async {
    final url = _updateUrl.isNotEmpty
        ? _updateUrl
        : '$webBaseUrl/apk/karachi-safar-universal.apk';
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isNewAvailable = _latestVersion.isNotEmpty &&
        _compareVersions(_currentVersion, _latestVersion) < 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Check for Updates'),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: _isChecking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _isChecking ? null : _checkForUpdate,
            tooltip: 'Check now',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Header card
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/bus_logo.png',
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Karachi Safar',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Installed Version: v$_currentVersion',
                          style: const TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                        if (_latestVersion.isNotEmpty)
                          Text(
                            'Latest on Server: v$_latestVersion',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isNewAvailable ? Colors.green : Colors.blueGrey,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (isNewAvailable)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'NEW',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Notification Settings Card
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            color: _notificationGranted ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Row(
                children: [
                  Icon(
                    _notificationGranted ? Icons.notifications_active : Icons.notifications_off,
                    color: _notificationGranted ? Colors.green : Colors.orange,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _notificationGranted ? 'Notifications Allowed' : 'Notifications Blocked',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: _notificationGranted ? Colors.green[800] : Colors.orange[900],
                          ),
                        ),
                        Text(
                          _notificationGranted
                              ? 'You will receive arrival & update notifications.'
                              : 'Tap to allow notifications in phone settings.',
                          style: TextStyle(
                            fontSize: 11,
                            color: _notificationGranted ? Colors.green[700] : Colors.orange[800],
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _requestNotificationPermission,
                    child: Text(_notificationGranted ? 'Settings' : 'Enable'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Status & Progress Card
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _isDownloaded
                            ? Icons.check_circle
                            : (_isDownloading ? Icons.cloud_download : Icons.info_outline),
                        color: _isDownloaded ? Colors.green : const Color(0xFF1565C0),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Update Status',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _statusMessage.isNotEmpty
                        ? _statusMessage
                        : (_isChecking
                            ? 'Checking for updates...'
                            : (isNewAvailable
                                ? 'Update v$_latestVersion is ready to download.'
                                : 'Your app is on the latest version.')),
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),

                  // Progress bar when downloading
                  if (_isDownloading) ...[
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _downloadProgress / 100.0,
                        minHeight: 8,
                        backgroundColor: Colors.blue.withOpacity(0.15),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1565C0)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Progress: $_downloadProgress%',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        if (_downloadedMb.isNotEmpty && _totalMb.isNotEmpty)
                          Text('$_downloadedMb MB / $_totalMb MB',
                              style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ],

                  const SizedBox(height: 18),

                  // Action Buttons:
                  // 1. If ALREADY DOWNLOADED -> Big prominent "Install Update Now" button!
                  if (_isDownloaded) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _installApk,
                        icon: const Icon(Icons.install_mobile),
                        label: const Text('Install Update Now',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Tip: If your phone blocks the install or crashes, the APK file remains safely saved! You do NOT need to redownload. Simply tap "Install Update Now" again after allowing unknown apps.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF1565C0), height: 1.3),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _startDownload,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Re-download', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _launchBrowserDownload,
                            icon: const Icon(Icons.open_in_browser, size: 16),
                            label: const Text('Browser Link', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ]
                  // 2. If NOT DOWNLOADED & NEW VERSION AVAILABLE -> "Download Update" button!
                  else if (isNewAvailable || _latestVersion.isNotEmpty) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1565C0),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _isDownloading ? null : _startDownload,
                        icon: const Icon(Icons.download),
                        label: Text(
                          _isDownloading ? 'Downloading ($_downloadProgress%)...' : 'Download Update',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton.icon(
                        onPressed: _launchBrowserDownload,
                        icon: const Icon(Icons.open_in_browser, size: 16),
                        label: const Text('Download via Web Browser instead'),
                      ),
                    ),
                  ]
                  // 3. Up to date
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: _isChecking ? null : _checkForUpdate,
                        icon: const Icon(Icons.search),
                        label: const Text('Check Again'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (_releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('What\'s New in this Update',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 8),
                    Text(_releaseNotes, style: const TextStyle(fontSize: 13, height: 1.4)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
