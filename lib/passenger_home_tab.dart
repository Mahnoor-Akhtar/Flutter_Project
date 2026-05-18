import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'main.dart';
import 'sawari_localization.dart';
import 'services/ride_request_service.dart';
import 'package:zego_uikit/zego_uikit.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';
import 'chat_screen.dart';

class PassengerHomeTab extends StatefulWidget {
  final Map<String, dynamic> userData;

  const PassengerHomeTab({super.key, required this.userData});

  @override
  State<PassengerHomeTab> createState() => _PassengerHomeTabState();
}

class _PassengerHomeTabState extends State<PassengerHomeTab> {
  final MapController _mapController = MapController();

  // Default camera: Lahore, Pakistan
  static const LatLng _defaultPosition = LatLng(31.5204, 74.3587);
  static const double _defaultZoom = 14.5;

  LatLng? _currentPosition;

  // Search & Routing state variables
  String _pickupAddress = "Lahore, Pakistan";
  LatLng? _pickupLatLng = _defaultPosition;
  String _destinationAddress = "Where to & for how much?";
  LatLng? _destinationLatLng;

  bool _isSearching = false;
  bool _searchingForPickup = false;
  bool _isLoadingSearchResults = false;
  List<dynamic> _searchResults = [];

  final TextEditingController _pickupSearchController = TextEditingController();
  final TextEditingController _destinationSearchController =
      TextEditingController();
  final FocusNode _pickupFocusNode = FocusNode();
  final FocusNode _destinationFocusNode = FocusNode();

  Timer? _debounceTimer;
  bool _isRouteSelected = false;
  List<LatLng> _routePoints = [];
  double _routeDistanceKm = 0.0;
  double _routeDurationMin = 0.0;
  String _selectedVehicle = 'Ride';
  bool _isReverseGeocoding = false;
  double? _userSelectedFare;
  Map<String, dynamic>? _selectedDriverData;

  @override
  void initState() {
    super.initState();
    _pickupAddress = tr('lahore_pakistan');
    _destinationAddress = tr('where_to');
    _getCurrentLocation();
  }

  @override
  void dispose() {
    // Make sure we don't leave an orphan "searching" ride request behind.
    RideRequestService().cancelActiveRequest();
    super.dispose();
  }

  String _getLanguageCode() {
    switch (languageNotifier.value.toLowerCase()) {
      case 'urdu':
        return 'ur';
      case 'punjabi':
        return 'pa';
      case 'pashto':
        return 'ps';
      case 'balochi':
        return 'bal';
      case 'sindhi':
        return 'sd';
      case 'english':
      default:
        return 'en';
    }
  }

  String get displayPickup {
    if (_pickupAddress == "Lahore, Pakistan" ||
        _pickupAddress == "لاہور، پاکستان" ||
        _pickupAddress == "لاهور، پاکستان" ||
        _pickupAddress == "لاهور، پاڪستان") {
      return tr('lahore_pakistan');
    }
    return _pickupAddress;
  }

  String get displayDestination {
    if (_destinationAddress == "Where to & for how much?" ||
        _destinationAddress == "کہاں جانا ہے اور کتنے میں؟" ||
        _destinationAddress == "کتھے جانا اے تے کنے وچ؟" ||
        _destinationAddress == "چیرته ځئ او په څومره؟" ||
        _destinationAddress == "کوجا روگ اِنت ءُ چنت اِنت؟" ||
        _destinationAddress == "ڪاڏي وڃڻو آهي ۽ ڪيتري ۾؟") {
      return tr('where_to');
    }
    return _destinationAddress;
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint("Location services are disabled.");
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          debugPrint("Location permissions are denied.");
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint("Location permissions are permanently denied.");
        return;
      }

      // Fetch immediate current location
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      setState(() {
        _currentPosition = LatLng(position.latitude, position.longitude);
        _pickupLatLng = _currentPosition;
      });

      // Reverse geocode initial user coordinate to get real address
      _reverseGeocode(_currentPosition!);

      // Move camera to user's real coordinate
      _mapController.move(_currentPosition!, _defaultZoom);

      // Listen to location updates to keep the dot live
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((Position position) {
        if (!mounted) return;
        setState(() {
          _currentPosition = LatLng(position.latitude, position.longitude);
        });
      });
    } catch (e) {
      debugPrint("Error fetching location: $e");
    }
  }

  // --- Map & Search APIs implementation ---

  Future<void> _reverseGeocode(LatLng point) async {
    if (_isRouteSelected)
      return; // Don't reverse geocode if route is already locked!
    setState(() {
      _isReverseGeocoding = true;
    });
    try {
      final client = HttpClient();
      final langCode = _getLanguageCode();
      final url =
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=${point.latitude}&lon=${point.longitude}&addressdetails=1&accept-language=$langCode';
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'SawariApp/1.0 (noorl@desktop.sawari)');
      final response = await request.close();

      if (response.statusCode == 200) {
        final responseBody = await response.transform(utf8.decoder).join();
        final data = json.decode(responseBody);

        String displayName = data['display_name'] ?? 'Selected Location';
        final address = data['address'];
        String simplified = '';
        if (address != null) {
          final road =
              address['road'] ??
              address['suburb'] ??
              address['neighbourhood'] ??
              address['village'] ??
              address['hamlet'];
          final city =
              address['city'] ??
              address['town'] ??
              address['suburb'] ??
              address['county'];
          if (road != null && city != null) {
            simplified = '$road, $city';
          } else if (road != null) {
            simplified = '$road';
          } else if (city != null) {
            simplified = '$city';
          } else {
            simplified = displayName.split(',').take(2).join(',');
          }
        } else {
          simplified = displayName.split(',').take(2).join(',');
        }

        if (mounted) {
          setState(() {
            _pickupAddress = simplified;
            _pickupLatLng = point;
            _isReverseGeocoding = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isReverseGeocoding = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error reverse geocoding: $e");
      if (mounted) {
        setState(() {
          _isReverseGeocoding = false;
        });
      }
    }
  }

  void _onMapMoved(LatLng center) {
    if (_isRouteSelected || _isSearching) return;
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      _reverseGeocode(center);
    });
  }

  Future<void> _searchPlaces(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isLoadingSearchResults = false;
      });
      return;
    }

    setState(() {
      _isLoadingSearchResults = true;
    });

    try {
      final client = HttpClient();
      final encodedQuery = Uri.encodeComponent(query);
      // OSM Nominatim autocomplete API. Focus in Pakistan context by default
      final langCode = _getLanguageCode();
      final url =
          'https://nominatim.openstreetmap.org/search?format=json&q=$encodedQuery&addressdetails=1&limit=6&countrycodes=pk&accept-language=$langCode';

      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'SawariApp/1.0 (noorl@desktop.sawari)');
      final response = await request.close();

      if (response.statusCode == 200) {
        final responseBody = await response.transform(utf8.decoder).join();
        final data = json.decode(responseBody);

        if (mounted) {
          setState(() {
            _searchResults = data as List? ?? [];
            _isLoadingSearchResults = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoadingSearchResults = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error searching places: $e");
      if (mounted) {
        setState(() {
          _isLoadingSearchResults = false;
        });
      }
    }
  }

  void _onSearchTextChanged(String text) {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () {
      _searchPlaces(text);
    });
  }

  Future<void> _calculateRoute() async {
    if (_pickupLatLng == null || _destinationLatLng == null) return;

    try {
      final client = HttpClient();
      final url =
          'http://router.project-osrm.org/route/v1/driving/'
          '${_pickupLatLng!.longitude},${_pickupLatLng!.latitude};'
          '${_destinationLatLng!.longitude},${_destinationLatLng!.latitude}'
          '?overview=full&geometries=geojson';

      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'SawariApp/1.0');
      final response = await request.close();

      if (response.statusCode == 200) {
        final responseBody = await response.transform(utf8.decoder).join();
        final data = json.decode(responseBody);

        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0];
          final distanceMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
          final durationSeconds =
              (route['duration'] as num?)?.toDouble() ?? 0.0;

          final geometry = route['geometry'];
          final coordinates = geometry['coordinates'] as List?;

          List<LatLng> points = [];
          if (coordinates != null) {
            for (var coord in coordinates) {
              final lon = (coord[0] as num).toDouble();
              final lat = (coord[1] as num).toDouble();
              points.add(LatLng(lat, lon));
            }
          }

          if (mounted) {
            setState(() {
              _routePoints = points;
              _routeDistanceKm = distanceMeters / 1000.0;
              _routeDurationMin = durationSeconds / 60.0;
              _isRouteSelected = true;
            });

            _fitMapBounds();
          }
        }
      }
    } catch (e) {
      debugPrint("Error calculating route: $e");
    }
  }

  void _fitMapBounds() {
    if (_pickupLatLng == null || _destinationLatLng == null) return;

    final bounds = LatLngBounds.fromPoints([
      _pickupLatLng!,
      _destinationLatLng!,
    ]);
    try {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.symmetric(
            horizontal: 50.0,
            vertical: 120.0,
          ),
        ),
      );
    } catch (e) {
      final centerLat =
          (_pickupLatLng!.latitude + _destinationLatLng!.latitude) / 2;
      final centerLng =
          (_pickupLatLng!.longitude + _destinationLatLng!.longitude) / 2;
      _mapController.move(LatLng(centerLat, centerLng), 12.0);
    }
  }

  void _clearTrip() {
    setState(() {
      _isRouteSelected = false;
      _destinationAddress = tr('where_to');
      _destinationLatLng = null;
      _routePoints = [];
      _routeDistanceKm = 0.0;
      _routeDurationMin = 0.0;
      _pickupAddress = tr('lahore_pakistan');
      _pickupLatLng = _currentPosition ?? _defaultPosition;
    });
    if (_currentPosition != null) {
      _mapController.move(_currentPosition!, _defaultZoom);
      _reverseGeocode(_currentPosition!);
    } else {
      _mapController.move(_defaultPosition, _defaultZoom);
      _reverseGeocode(_defaultPosition);
    }
  }

  double _calculateFare(String vehicleType) {
    if (!_isRouteSelected || _routeDistanceKm <= 0.0) return 0.0;
    switch (vehicleType) {
      case 'Rickshaw':
        return 80.0 + (_routeDistanceKm * 40.0) + (_routeDurationMin * 3.0);
      case 'Moto':
        return 50.0 + (_routeDistanceKm * 25.0) + (_routeDurationMin * 2.0);
      case 'City to City':
        return 300.0 + (_routeDistanceKm * 100.0);
      case 'Ride':
      default:
        return 150.0 + (_routeDistanceKm * 70.0) + (_routeDurationMin * 5.0);
    }
  }

  void _selectSearchResult(dynamic result) {
    final latStr = result['lat'] as String?;
    final lonStr = result['lon'] as String?;
    if (latStr == null || lonStr == null) return;

    final lat = double.tryParse(latStr);
    final lon = double.tryParse(lonStr);
    if (lat == null || lon == null) return;

    final point = LatLng(lat, lon);

    String displayName = result['display_name'] ?? 'Selected Location';
    final address = result['address'];
    String simplified = '';
    if (address != null) {
      final road =
          address['road'] ??
          address['suburb'] ??
          address['neighbourhood'] ??
          address['village'] ??
          address['hamlet'];
      final city =
          address['city'] ??
          address['town'] ??
          address['suburb'] ??
          address['county'];
      if (road != null && city != null) {
        simplified = '$road, $city';
      } else if (road != null) {
        simplified = '$road';
      } else if (city != null) {
        simplified = '$city';
      } else {
        simplified = displayName.split(',').take(2).join(',');
      }
    } else {
      simplified = displayName.split(',').take(2).join(',');
    }

    setState(() {
      if (_searchingForPickup) {
        _pickupAddress = simplified;
        _pickupLatLng = point;
        _pickupSearchController.text = simplified;
        _searchingForPickup = false;
        _searchResults = [];
        _isLoadingSearchResults = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _destinationFocusNode.requestFocus();
        });
      } else {
        _destinationAddress = simplified;
        _destinationLatLng = point;
        _destinationSearchController.text = simplified;
        _isSearching = false;
        _searchResults = [];
        _isLoadingSearchResults = false;

        _mapController.move(point, _defaultZoom);
        _calculateRoute();
      }
    });
  }

  Widget _buildSearchOverlay(bool isDark, ThemeData theme, double topPadding) {
    return Positioned.fill(
      child: Container(
        color: theme.scaffoldBackgroundColor,
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back,
                            color: theme.colorScheme.onSurface,
                          ),
                          onPressed: () {
                            setState(() {
                              _isSearching = false;
                            });
                          },
                        ),
                        Text(
                          tr('plan_ride'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _pickupSearchController,
                            focusNode: _pickupFocusNode,
                            onTap: () {
                              setState(() {
                                _searchingForPickup = true;
                                _searchResults = [];
                              });
                            },
                            onChanged: _onSearchTextChanged,
                            decoration: InputDecoration(
                              hintText: 'Search pickup location',
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF1F5F9),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              suffixIcon:
                                  _pickupSearchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _pickupSearchController.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _destinationSearchController,
                            focusNode: _destinationFocusNode,
                            onTap: () {
                              setState(() {
                                _searchingForPickup = false;
                                _searchResults = [];
                              });
                            },
                            onChanged: _onSearchTextChanged,
                            decoration: InputDecoration(
                              hintText: 'Where to?',
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF1F5F9),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              suffixIcon:
                                  _destinationSearchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _destinationSearchController.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_isLoadingSearchResults) const LinearProgressIndicator(),
              Expanded(
                child: _isLoadingSearchResults && _searchResults.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _searchResults.isNotEmpty
                    ? ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _searchResults.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, index) {
                          final result = _searchResults[index];
                          final displayName =
                              result['display_name'] as String? ?? '';
                          final nameList = displayName.split(',');
                          final primaryName = nameList.first;
                          final secondaryName = nameList
                              .skip(1)
                              .join(',')
                              .trim();

                          return ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.1,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.location_on,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              primaryName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              secondaryName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _selectSearchResult(result),
                          );
                        },
                      )
                    : _buildDefaultSuggestions(isDark, theme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDefaultSuggestions(bool isDark, ThemeData theme) {
    final popularLocations = [
      {
        'name': tr('use_current_location'),
        'sub': _currentPosition != null
            ? tr('use_gps_coords')
            : tr('gps_not_available'),
        'lat': _currentPosition?.latitude.toString(),
        'lon': _currentPosition?.longitude.toString(),
        'isCurrent': true,
      },
      {
        'name': tr('airport_name'),
        'sub': tr('airport_sub'),
        'lat': '31.5216',
        'lon': '74.4036',
      },
      {
        'name': tr('railway_name'),
        'sub': tr('railway_sub'),
        'lat': '31.5746',
        'lon': '74.3353',
      },
      {
        'name': tr('emporium_name'),
        'sub': tr('emporium_sub'),
        'lat': '31.4688',
        'lon': '74.2741',
      },
      {
        'name': tr('stadium_name'),
        'sub': tr('stadium_sub'),
        'lat': '31.5135',
        'lon': '74.3323',
      },
      {
        'name': tr('minar_name'),
        'sub': tr('minar_sub'),
        'lat': '31.5925',
        'lon': '74.3095',
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: Text(
            tr('popular_locations').toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: isDark ? Colors.grey[400] : const Color(0xFF64748B),
            ),
          ),
        ),
        ...popularLocations.map((loc) {
          final isCurrent = loc['isCurrent'] == true;
          final name = loc['name'] as String;
          final sub = loc['sub'] as String;
          return Column(
            children: [
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? Colors.green.withValues(alpha: 0.1)
                        : theme.colorScheme.primary.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isCurrent ? Icons.my_location : Icons.star,
                    color: isCurrent ? Colors.green : theme.colorScheme.primary,
                  ),
                ),
                title: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  if (loc['lat'] == null || loc['lon'] == null) return;
                  final result = {
                    'display_name': '$name, $sub',
                    'lat': loc['lat'],
                    'lon': loc['lon'],
                    'address': {'road': name, 'city': 'Lahore'},
                  };
                  _selectSearchResult(result);
                },
              ),
              const Divider(),
            ],
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;

    final photoUrl = widget.userData['photoUrl'] as String?;
    final name = widget.userData['name'] ?? 'Passenger';

    return ValueListenableBuilder<String>(
      valueListenable: languageNotifier,
      builder: (context, currentLanguage, _) {
        return Stack(
          children: [
        // 1. Real Map using OpenStreetMap
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _defaultPosition,
            initialZoom: _defaultZoom,
            onPositionChanged: (position, hasGesture) {
              if (hasGesture) {
                _onMapMoved(position.center);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
              subdomains: const ['0', '1', '2', '3'],
              userAgentPackageName: 'com.example.sawari',
              tileBuilder: isDark
                  ? (context, tileWidget, tile) {
                      return ColorFiltered(
                        colorFilter: const ColorFilter.matrix(<double>[
                          -0.90, 0, 0, 0, 230,
                          0, -0.90, 0, 0, 230,
                          0, 0, -0.90, 0, 230,
                          0, 0, 0, 1, 0,
                        ]),
                        child: tileWidget,
                      );
                    }
                  : null,
            ),
            if (_isRouteSelected && _routePoints.isNotEmpty)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _routePoints,
                    color: theme.colorScheme.primary,
                    strokeWidth: 5.5,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (_currentPosition != null && !_isRouteSelected)
                  Marker(
                    point: _currentPosition!,
                    width: 36,
                    height: 36,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E88E5),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.blue.withValues(alpha: 0.4),
                                blurRadius: 6,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_isRouteSelected && _pickupLatLng != null)
                  Marker(
                    point: _pickupLatLng!,
                    width: 45,
                    height: 55,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.my_location,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        Container(width: 2, height: 6, color: Colors.green),
                      ],
                    ),
                  ),
                if (_isRouteSelected && _destinationLatLng != null)
                  Marker(
                    point: _destinationLatLng!,
                    width: 45,
                    height: 55,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black26,
                                blurRadius: 4,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.location_on,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        Container(width: 2, height: 6, color: Colors.red),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),

        // 2. Floating Menu Button
        Positioned(
          top: topPadding + 12,
          left: 16,
          child: Builder(
            builder: (context) => Container(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FloatingActionButton(
                heroTag: 'menu_btn',
                backgroundColor: theme.scaffoldBackgroundColor,
                elevation: 0,
                mini: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onPressed: () => Scaffold.of(context).openDrawer(),
                child: Icon(Icons.menu, color: theme.colorScheme.primary),
              ),
            ),
          ),
        ),

        // 3. Search Box
        Positioned(
          top: topPadding + 12,
          left: 76,
          right: 68,
          child: GestureDetector(
            onTap: () {
              setState(() {
                _isSearching = true;
                _searchingForPickup = true;
                _pickupSearchController.text =
                    displayPickup == tr('lahore_pakistan') ? "" : displayPickup;
                _destinationSearchController.text =
                    displayDestination == tr('where_to')
                    ? ""
                    : displayDestination;
                _searchResults = [];
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _pickupFocusNode.requestFocus();
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor.withValues(
                  alpha: isDark ? 0.95 : 1.0,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _isReverseGeocoding
                          ? Colors.orange
                          : theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('pickup_point'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                            color: isDark
                                ? Colors.grey[400]
                                : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isReverseGeocoding ? tr('locating') : displayPickup,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.search,
                    color: isDark ? Colors.grey[500] : const Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 4. Profile Avatar (top-right) - shows signup photo
        Positioned(
          top: topPadding + 8,
          right: 16,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.primary, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: theme.colorScheme.primaryContainer,
              backgroundImage: getProfileImageProvider(photoUrl),
              child: photoUrl == null || photoUrl.isEmpty
                  ? Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'P',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    )
                  : null,
            ),
          ),
        ),

        // 5. Map type toggle + My Location buttons
        Positioned(
          bottom: MediaQuery.of(context).size.height * 0.45,
          right: 16,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.3 : 0.08,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: FloatingActionButton(
                  heroTag: 'location_btn',
                  backgroundColor: theme.scaffoldBackgroundColor,
                  elevation: 0,
                  mini: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onPressed: () {
                    if (_currentPosition != null) {
                      _mapController.move(_currentPosition!, _defaultZoom);
                    } else {
                      _mapController.move(_defaultPosition, _defaultZoom);
                    }
                  },
                  child: Icon(
                    Icons.my_location,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),

        // 6. Center Map Pin
        if (!_isRouteSelected)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(
                bottom: 50.0,
              ), // Offsets the marker so the bottom anchor dot aligns exactly with screen center
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Speech bubble card containing waving passenger icon
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.hail,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  // Small stem/line pointing down
                  Container(width: 2.5, height: 10, color: Colors.black),
                  // Exact Anchor Coordinate Dot
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

        // 7. Draggable Bottom Sheet
        _buildBottomSheet(isDark, theme),

        // 8. Search Overlay
        if (_isSearching) _buildSearchOverlay(isDark, theme, topPadding),
      ],
    );
      },
    );
  }

  void _showBookingConfirmationDialog(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    int bookingStage = 0;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return Dialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
              backgroundColor: Colors.transparent,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                    if (bookingStage == 0) ...[
                      Text(
                        tr('confirm_ride'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.my_location,
                                  color: Colors.green,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    displayPickup,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8.0),
                              child: Divider(),
                            ),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on,
                                  color: Colors.red,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    displayDestination,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _selectedVehicle == 'Rickshaw'
                                      ? Icons.electric_rickshaw
                                      : _selectedVehicle == 'Moto'
                                          ? Icons.two_wheeler
                                          : Icons.directions_car,
                                  color: theme.colorScheme.primary,
                                  size: 22,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _selectedVehicle,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Builder(
                            builder: (context) {
                              final baseFare = _calculateFare(_selectedVehicle);
                              final currentFare = _userSelectedFare ?? baseFare;
                              final minFare = (baseFare * 0.8).roundToDouble();
                              final maxFare = (baseFare * 1.5).roundToDouble();

                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Material(
                                    color: currentFare <= minFare
                                        ? Colors.grey.withValues(alpha: 0.1)
                                        : theme.colorScheme.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: currentFare <= minFare
                                          ? null
                                          : () {
                                              final nextFare = (currentFare - 10).clamp(minFare, maxFare);
                                              setState(() {
                                                _userSelectedFare = nextFare;
                                              });
                                              setStateDialog(() {});
                                            },
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        child: Icon(
                                          Icons.remove,
                                          size: 20,
                                          color: currentFare <= minFare
                                              ? Colors.grey
                                              : theme.colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Rs. ${currentFare.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                      if (_userSelectedFare != null && _userSelectedFare! < baseFare)
                                        Text(
                                          '-${(((baseFare - _userSelectedFare!) / baseFare) * 100).toStringAsFixed(0)}% reduced',
                                          style: const TextStyle(
                                            fontSize: 9,
                                            color: Colors.green,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(width: 6),
                                  Material(
                                    color: currentFare >= maxFare
                                        ? Colors.grey.withValues(alpha: 0.1)
                                        : theme.colorScheme.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: currentFare >= maxFare
                                          ? null
                                          : () {
                                              final nextFare = (currentFare + 10).clamp(minFare, maxFare);
                                              setState(() {
                                                _userSelectedFare = nextFare;
                                              });
                                              setStateDialog(() {});
                                            },
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        child: Icon(
                                          Icons.add,
                                          size: 20,
                                          color: currentFare >= maxFare
                                              ? Colors.grey
                                              : theme.colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${tr('estimated_distance')}: ${_routeDistanceKm.toStringAsFixed(1)} km (${_routeDurationMin.toStringAsFixed(0)} mins)',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'You can adjust/reduce your fare up to 20% off for quick driver acceptance.',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: Text(tr('cancel')),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                setStateDialog(() {
                                  bookingStage = 1;
                                });
                                final fare = _userSelectedFare ?? _calculateFare(_selectedVehicle);

                                // Broadcast a live ride request so any
                                // online driver gets notified in real-time.
                                if (_pickupLatLng != null && _destinationLatLng != null) {
                                  RideRequestService().startRideRequest(
                                    passengerId: widget.userData['uid'] ?? 'unknown',
                                    passengerName: widget.userData['name'] ?? 'Passenger',
                                    passengerPhone: widget.userData['phone'],
                                    pickup: _pickupLatLng!,
                                    pickupAddress: _pickupAddress,
                                    destination: _destinationLatLng!,
                                    destinationAddress: _destinationAddress,
                                    vehicleType: _selectedVehicle,
                                    fare: fare,
                                  ).catchError((e) {
                                    debugPrint('Failed to publish ride request: $e');
                                    return '';
                                  });
                                }
                              },
                              child: Text(
                                tr('book_now'),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (bookingStage == 1) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Select an Available Driver',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap on a driver to connect and start your journey',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 250,
                        child: StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('users')
                              .where('role', isEqualTo: 'driver')
                              .snapshots(),
                          builder: (context, snap) {
                            if (snap.hasError) {
                              return Center(
                                child: Text(
                                  'Error: ${snap.error}',
                                  style: const TextStyle(color: Colors.redAccent),
                                ),
                              );
                            }
                            if (snap.connectionState == ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(strokeWidth: 2),
                              );
                            }
                            final drivers = snap.data?.docs ?? [];
                            if (drivers.isEmpty) {
                              return Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const CircularProgressIndicator(strokeWidth: 2),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Looking for drivers online...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            return ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              itemCount: drivers.length,
                              itemBuilder: (context, idx) {
                                final dDoc = drivers[idx];
                                final dData = dDoc.data() as Map<String, dynamic>;
                                final dName = dData['name'] ?? 'Driver';
                                final dPhone = dData['phone'] ?? '';
                                final dPhoto = dData['photoUrl'] as String?;
                                final dVehicle = dData['vehicle'] ?? 'Ride';
                                final dPlate = dData['registration'] ?? '';

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(
                                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                                      width: 1,
                                    ),
                                  ),
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.03)
                                      : const Color(0xFFF8FAFC),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    leading: CircleAvatar(
                                      radius: 24,
                                      backgroundImage: getProfileImageProvider(dPhoto, isDriver: true),
                                      backgroundColor: Colors.transparent,
                                    ),
                                    title: Text(
                                      dName,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 2),
                                        Text(
                                          '$dVehicle • $dPlate',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            const Icon(Icons.star, color: Colors.amber, size: 12),
                                            const SizedBox(width: 4),
                                            Text(
                                              '4.9',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    trailing: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: theme.colorScheme.primary,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () async {
                                        final fare = _userSelectedFare ?? _calculateFare(_selectedVehicle);
                                        
                                        // Dynamic Match Processing
                                        try {
                                          final rideId = FirebaseFirestore.instance.collection('rides').doc().id;
                                          
                                          // 1. Create matching ride record in Firestore
                                          await FirebaseFirestore.instance.collection('rides').doc(rideId).set({
                                            'passengerId': widget.userData['uid'],
                                            'passengerName': widget.userData['name'] ?? 'Passenger',
                                            'driverId': dDoc.id,
                                            'driverName': dName,
                                            'driverPhone': dPhone,
                                            'driverPlate': dPlate,
                                            'driverVehicle': dVehicle,
                                            'driverPhotoUrl': dPhoto,
                                            'fromAddress': _pickupAddress,
                                            'toAddress': _destinationAddress,
                                            'fare': fare,
                                            'status': 'Active', // Real-time active match!
                                            'vehicleType': _selectedVehicle,
                                            'date': FieldValue.serverTimestamp(),
                                            'paymentType': 'Wallet',
                                          });

                                          // 2. Perform wallet balance transaction
                                          final userDocRef = FirebaseFirestore.instance.collection('users').doc(widget.userData['uid']);
                                          await FirebaseFirestore.instance.runTransaction((transaction) async {
                                            final userSnapshot = await transaction.get(userDocRef);
                                            if (userSnapshot.exists) {
                                              final data = userSnapshot.data() as Map<String, dynamic>;
                                              final double currentBalance = data['walletBalance'] is num 
                                                  ? (data['walletBalance'] as num).toDouble() 
                                                  : 0.0;
                                              final double currentSpend = data['totalSpend'] is num 
                                                  ? (data['totalSpend'] as num).toDouble() 
                                                  : 0.0;
                                              
                                              transaction.update(userDocRef, {
                                                'walletBalance': currentBalance - fare,
                                                'totalSpend': currentSpend + fare,
                                              });
                                            }
                                          });
                                          
                                          // Update live ride request status to matched
                                          // so driver gets it instantly.
                                          await RideRequestService().markMatched(
                                            driverId: dDoc.id,
                                            driverName: dName,
                                          );

                                          // Update state
                                          setState(() {
                                            _selectedDriverData = {
                                              'uid': dDoc.id,
                                              'name': dName,
                                              'phone': dPhone,
                                              'vehicle': dVehicle,
                                              'registration': dPlate,
                                              'photoUrl': dPhoto,
                                            };
                                          });

                                          setStateDialog(() {
                                            bookingStage = 2;
                                          });
                                        } catch (e) {
                                          debugPrint("Error matched booking: $e");
                                        }
                                      },
                                      child: const Text(
                                        'Select',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_circle,
                          color: Colors.green,
                          size: 48,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('ride_confirmed'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('driver_arriving'),
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.1,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundImage: getProfileImageProvider(
                                _selectedDriverData?['photoUrl'],
                                isDriver: true,
                              ),
                              backgroundColor: Colors.transparent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedDriverData?['name'] ?? 'Driver',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.star,
                                        color: Colors.amber,
                                        size: 13,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '4.9 (Pro Driver)',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.6),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      _selectedDriverData?['registration'] ?? 'Plate',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _selectedDriverData?['vehicle'] ?? 'Vehicle',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            ZegoSendCallInvitationButton(
                              isVideoCall: false,
                              invitees: [
                                ZegoUIKitUser(
                                  id: _selectedDriverData?['uid'] ?? 'unknown_driver',
                                  name: _selectedDriverData?['name'] ?? 'Driver',
                                ),
                              ],
                              icon: ButtonIcon(
                                icon: const Icon(Icons.phone, color: Colors.white, size: 16),
                                backgroundColor: Colors.green,
                              ),
                              iconSize: const Size(32, 32),
                              buttonSize: const Size(38, 38),
                              borderRadius: 12,
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              icon: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.chat_bubble, color: Colors.white, size: 16),
                              ),
                              onPressed: () {
                                final passengerId = widget.userData['uid'] ?? '';
                                final driverId = _selectedDriverData?['uid'] ?? '';
                                final chatRoomId = 'chat_${passengerId}_$driverId';
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      chatRoomId: chatRoomId,
                                      senderId: passengerId,
                                      senderName: widget.userData['name'] ?? 'Passenger',
                                      receiverId: driverId,
                                      receiverName: _selectedDriverData?['name'] ?? 'Driver',
                                      receiverPhotoUrl: _selectedDriverData?['photoUrl'],
                                      isReceiverDriver: true,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.colorScheme.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(context);
                            _clearTrip();
                          },
                          child: Text(
                            tr('awesome'),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
          },
        );
      },
    );
  }

  Widget _buildBottomSheet(bool isDark, ThemeData theme) {
    return DraggableScrollableSheet(
      initialChildSize: 0.42,
      minChildSize: 0.25,
      maxChildSize: 0.85,
      snap: true,
      snapSizes: const [0.42, 0.85],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag Handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.grey[700]
                          : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),

                // Toll Road Warning
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? theme.colorScheme.primary.withValues(alpha: 0.15)
                          : const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? theme.colorScheme.primary.withValues(alpha: 0.3)
                            : const Color(0xFFBFDBFE),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.toll,
                            color: Color(0xFFD97706),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            tr('toll_warning'),
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1E3A8A),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Vehicle Types
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _buildVehicleOption(
                        'Ride',
                        'lib/assets/images/car.png',
                        isSelected: _selectedVehicle == 'Ride',
                        onTap: () => setState(() {
                          _selectedVehicle = 'Ride';
                          _userSelectedFare = null;
                        }),
                      ),
                      const SizedBox(width: 12),
                      _buildVehicleOption(
                        'Rickshaw',
                        'lib/assets/images/car.png',
                        icon: Icons.electric_rickshaw,
                        isSelected: _selectedVehicle == 'Rickshaw',
                        onTap: () => setState(() {
                          _selectedVehicle = 'Rickshaw';
                          _userSelectedFare = null;
                        }),
                      ),
                      const SizedBox(width: 12),
                      _buildVehicleOption(
                        'Moto',
                        'lib/assets/images/car.png',
                        icon: Icons.two_wheeler,
                        isSelected: _selectedVehicle == 'Moto',
                        onTap: () => setState(() {
                          _selectedVehicle = 'Moto';
                          _userSelectedFare = null;
                        }),
                      ),
                      const SizedBox(width: 12),
                      _buildVehicleOption(
                        'City to City',
                        'lib/assets/images/car.png',
                        isSelected: _selectedVehicle == 'City to City',
                        onTap: () => setState(() {
                          _selectedVehicle = 'City to City';
                          _userSelectedFare = null;
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Active Trip Search Destination Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _isSearching = true;
                        _searchingForPickup = false;
                        _pickupSearchController.text =
                            displayPickup == tr('lahore_pakistan')
                            ? ""
                            : displayPickup;
                        _destinationSearchController.text =
                            displayDestination == tr('where_to')
                            ? ""
                            : displayDestination;
                        _searchResults = [];
                      });
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _destinationFocusNode.requestFocus();
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(16),
                        border: _isRouteSelected
                            ? Border.all(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.4,
                                  ),
                                width: 1.5,
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isRouteSelected ? Icons.directions : Icons.search,
                            color: theme.colorScheme.primary,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_isRouteSelected)
                                  Text(
                                    'TO',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                Text(
                                  displayDestination,
                                  style: TextStyle(
                                    color: _isRouteSelected
                                        ? theme.colorScheme.onSurface
                                        : theme.colorScheme.onSurface
                                              .withValues(alpha: 0.6),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (_isRouteSelected)
                            IconButton(
                              icon: const Icon(Icons.close, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: _clearTrip,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Quick Actions
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildActionItem(
                        Icons.schedule,
                        tr('scheduled'),
                        subtitle: 'Day 6:00 PM',
                      ),
                      _buildActionItem(
                        Icons.add_location_alt_outlined,
                        tr('add_stop'),
                      ),
                      _buildActionItem(Icons.card_giftcard, tr('promotions')),
                      _buildActionItem(Icons.history, tr('ride_history')),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Promo Cards & Checkout
                Container(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildPromoCard(
                              title: 'Share your ride',
                              imagePath: 'lib/assets/images/share.png',
                              height: 120,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildPromoCard(
                              title: 'Request a car',
                              imagePath: 'lib/assets/images/car.png',
                              height: 120,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildPromoCard(
                              title: 'Send a parcel',
                              imagePath: 'lib/assets/images/percel.png',
                              height: 120,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 3,
                            child: ElevatedButton(
                              onPressed: _isRouteSelected
                                  ? () {
                                      _showBookingConfirmationDialog(
                                        context,
                                        theme,
                                        isDark,
                                      );
                                    }
                                  : () {
                                      setState(() {
                                        _isSearching = true;
                                        _searchingForPickup = false;
                                        _pickupSearchController.text =
                                            _pickupAddress == "Lahore, Pakistan"
                                            ? ""
                                            : _pickupAddress;
                                        _destinationSearchController.text =
                                            _destinationAddress ==
                                                "Where to & for how much?"
                                            ? ""
                                            : _destinationAddress;
                                        _searchResults = [];
                                      });
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                            _destinationFocusNode
                                                .requestFocus();
                                          });
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 18,
                                ),
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                _isRouteSelected
                                    ? tr('confirm_go')
                                    : tr('enter_destination'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.credit_card,
                                      size: 16,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Visa 4242',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _isRouteSelected
                                      ? 'Rs. ${(_userSelectedFare ?? _calculateFare(_selectedVehicle)).toStringAsFixed(0)}'
                                      : 'No route',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildVehicleOption(
    String title,
    String imagePath, {
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 86,
            height: 60,
            decoration: BoxDecoration(
              color: isSelected
                  ? theme.colorScheme.primary.withValues(alpha: 0.15)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: icon != null
                ? Icon(
                    icon,
                    size: 28,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface,
                  )
                : Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Image.asset(imagePath, fit: BoxFit.contain),
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: TextStyle(
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionItem(IconData icon, String title, {String? subtitle}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : const Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 11,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPromoCard({
    required String title,
    required String imagePath,
    required double height,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.bottomRight,
            child: Image.asset(
              imagePath,
              height: height * 0.45,
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }
}
