import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';

const String _osmPackageName = 'com.example.fashion_app';
const Map<String, String> _osmHeaders = {
  'User-Agent': 'SivaSilksFashionApp/1.0 (com.example.fashion_app)',
  'Accept': 'application/json',
};

enum _MapLayerMode { streets, crisp, satellite }

class _PlaceResult {
  final String name;
  final String subtitle;
  final double lat;
  final double lng;
  final String kind;

  const _PlaceResult({
    required this.name,
    required this.subtitle,
    required this.lat,
    required this.lng,
    this.kind = 'place',
  });

  LatLng get point => LatLng(lat, lng);
}

class _MapLookupService {
  static Future<List<_PlaceResult>> searchPlaces(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return const [];

    Future<List<_PlaceResult>> runQuery(String suffixCountry) async {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent(query)}'
        '&format=jsonv2&addressdetails=1&limit=7$suffixCountry',
      );
      final resp = await http
          .get(uri, headers: _osmHeaders)
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const [];
      final list = jsonDecode(resp.body);
      if (list is! List) return const [];

      return list.whereType<Map>().map((item) {
        final lat = double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
        final lng = double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;
        final display = (item['display_name']?.toString() ?? '').trim();
        final explicitName = (item['name']?.toString() ?? '').trim();
        final parts = display.split(',').map((e) => e.trim()).toList();
        final title = explicitName.isNotEmpty
            ? explicitName
            : (parts.isNotEmpty ? parts.first : query);
        final sub = parts.length > 1
            ? parts.skip(1).take(3).join(', ')
            : display;
        return _PlaceResult(
          name: title,
          subtitle: sub,
          lat: lat,
          lng: lng,
          kind: item['type']?.toString() ?? 'place',
        );
      }).where((p) => p.lat != 0.0 || p.lng != 0.0).toList();
    }

    try {
      final indiaResults = await runQuery('&countrycodes=in');
      if (indiaResults.isNotEmpty) return indiaResults;
      return await runQuery('');
    } catch (e) {
      debugPrint('Place search error: $e');
      return const [];
    }
  }

  static Future<String?> reverseLabel(LatLng point) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?lat=${point.latitude}&lon=${point.longitude}'
        '&format=jsonv2&zoom=17&addressdetails=1',
      );
      final resp = await http
          .get(uri, headers: _osmHeaders)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body);
      if (data is! Map) return null;
      final addr = data['address'];
      if (addr is Map) {
        final pieces = <String>[];
        for (final k in const [
          'road',
          'neighbourhood',
          'suburb',
          'village',
          'town',
          'city',
          'state_district',
        ]) {
          final v = addr[k]?.toString().trim() ?? '';
          if (v.isNotEmpty && !pieces.contains(v)) {
            pieces.add(v);
          }
        }
        if (pieces.isNotEmpty) {
          return pieces.take(3).join(', ');
        }
      }
      final display = data['display_name']?.toString().trim() ?? '';
      return display.isNotEmpty
          ? display.split(',').take(3).join(', ')
          : null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<_PlaceResult>> fetchNearbyPlaces(LatLng center) async {
    try {
      final overpassQuery = '[out:json][timeout:6];('
          'node["name"](around:1800,${center.latitude},${center.longitude});'
          'way["name"]["amenity"](around:1800,${center.latitude},${center.longitude});'
          'way["name"]["shop"](around:1800,${center.latitude},${center.longitude});'
          ');out center 18;';
      final resp = await http
          .post(
            Uri.parse('https://overpass-api.de/api/interpreter'),
            headers: {
              ..._osmHeaders,
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: 'data=${Uri.encodeComponent(overpassQuery)}',
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return const [];
      final elements = decoded['elements'];
      if (elements is! List) return const [];

      final seen = <String>{};
      final results = <_PlaceResult>[];
      for (final el in elements.whereType<Map>()) {
        final tags = el['tags'];
        if (tags is! Map) continue;
        final name = (tags['name']?.toString() ?? '').trim();
        if (name.isEmpty || !seen.add(name.toLowerCase())) continue;

        double? lat = (el['lat'] as num?)?.toDouble();
        double? lng = (el['lon'] as num?)?.toDouble();
        if ((lat == null || lng == null) && el['center'] is Map) {
          lat = (el['center']['lat'] as num?)?.toDouble();
          lng = (el['center']['lon'] as num?)?.toDouble();
        }
        if (lat == null || lng == null) continue;

        final kind = (tags['amenity'] ??
                tags['shop'] ??
                tags['place'] ??
                tags['highway'] ??
                'landmark')
            .toString();
        results.add(_PlaceResult(
          name: name,
          subtitle: kind.replaceAll('_', ' '),
          lat: lat,
          lng: lng,
          kind: kind,
        ));
        if (results.length >= 12) break;
      }
      return results;
    } catch (e) {
      debugPrint('Nearby places lookup note: $e');
      return const [];
    }
  }
}

List<Widget> _buildMapTileLayers(_MapLayerMode mode) {
  switch (mode) {
    case _MapLayerMode.streets:
      return [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: _osmPackageName,
          maxZoom: 19,
        ),
      ];
    case _MapLayerMode.crisp:
      return [
        TileLayer(
          urlTemplate:
              'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png',
          userAgentPackageName: _osmPackageName,
          maxZoom: 19,
        ),
      ];
    case _MapLayerMode.satellite:
      return [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _osmPackageName,
          maxZoom: 18,
        ),
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _osmPackageName,
          maxZoom: 18,
        ),
      ];
  }
}

/// 1. Admin Screen: Search or tap anywhere on the map to place the Red Pin,
///    then save latitude & longitude to Firestore (`banners/store_about`).
class AdminPinLocationScreen extends StatefulWidget {
  final double initialLat;
  final double initialLng;
  final String locationTitle;
  final AppState? appState;
  final bool persistImmediately;

  const AdminPinLocationScreen({
    super.key,
    this.initialLat = 11.3410,
    this.initialLng = 77.7172,
    this.locationTitle = 'Siva Silks — Pallakkapalayam',
    this.appState,
    this.persistImmediately = true,
  });

  @override
  State<AdminPinLocationScreen> createState() => _AdminPinLocationScreenState();
}

class _AdminPinLocationScreenState extends State<AdminPinLocationScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  late LatLng _pinnedLocation;
  double _currentZoom = 16.5;
  _MapLayerMode _layerMode = _MapLayerMode.streets;
  bool _isSaving = false;
  bool _isSearching = false;
  String? _areaLabel;
  List<_PlaceResult> _searchResults = const [];
  List<_PlaceResult> _nearbyPlaces = const [];

  @override
  void initState() {
    super.initState();
    _pinnedLocation = LatLng(widget.initialLat, widget.initialLng);
    _refreshPlaceContext(_pinnedLocation);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshPlaceContext(LatLng point) async {
    final results = await Future.wait([
      _MapLookupService.reverseLabel(point),
      _MapLookupService.fetchNearbyPlaces(point),
    ]);
    if (!mounted) return;
    setState(() {
      _areaLabel = results[0] as String?;
      _nearbyPlaces = results[1] as List<_PlaceResult>;
    });
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.length < 2) {
      setState(() {
        _searchResults = const [];
        _isSearching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 420), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _isSearching = true);
    final found = await _MapLookupService.searchPlaces(query);
    if (!mounted) return;
    setState(() {
      _searchResults = found;
      _isSearching = false;
    });
    if (found.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No matching place found. Try a nearby town or road.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _selectSearchResult(_PlaceResult place) {
    FocusScope.of(context).unfocus();
    setState(() {
      _pinnedLocation = place.point;
      _areaLabel = place.subtitle.isNotEmpty
          ? '${place.name}, ${place.subtitle}'
          : place.name;
      _searchResults = const [];
      _currentZoom = 17.0;
    });
    _mapController.move(place.point, 17.0);
    _refreshPlaceContext(place.point);
  }

  void _zoomBy(double delta) {
    final nextZoom = (_currentZoom + delta).clamp(4.0, 19.0);
    setState(() => _currentZoom = nextZoom);
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  Future<void> _saveLocationToDatabase() async {
    if (_isSaving) return;
    final double lat = _pinnedLocation.latitude;
    final double lng = _pinnedLocation.longitude;

    if (widget.persistImmediately && widget.appState != null) {
      setState(() => _isSaving = true);
      final err = await widget.appState!.updateShopLocation(
        latitude: lat,
        longitude: lng,
      );
      if (!mounted) return;
      setState(() => _isSaving = false);

      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err),
            backgroundColor: AppTheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Location Saved Successfully!'),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.pop(context, _pinnedLocation);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Admin: Pin Store Location',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Center on Pin',
            icon: const Icon(Icons.my_location_rounded),
            onPressed: () {
              setState(() => _currentZoom = 17.0);
              _mapController.move(_pinnedLocation, 17.0);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _pinnedLocation,
              initialZoom: _currentZoom,
              minZoom: 4,
              maxZoom: 19,
              onPositionChanged: (camera, _) {
                _currentZoom = camera.zoom;
              },
              onTap: (tapPosition, point) {
                FocusScope.of(context).unfocus();
                setState(() {
                  _pinnedLocation = point;
                  _searchResults = const [];
                });
                _refreshPlaceContext(point);
              },
            ),
            children: [
              ..._buildMapTileLayers(_layerMode),
              MarkerLayer(
                markers: [
                  ..._nearbyPlaces.map(
                    (place) => Marker(
                      point: place.point,
                      width: 118,
                      height: 34,
                      child: GestureDetector(
                        onTap: () {
                          _mapController.move(place.point, 17.2);
                        },
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.primary.withValues(alpha: 0.45),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.place_rounded,
                                  size: 11,
                                  color: AppTheme.primary,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    place.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Marker(
                    point: _pinnedLocation,
                    width: 56,
                    height: 56,
                    alignment: Alignment.topCenter,
                    child: const Icon(
                      Icons.location_pin,
                      color: Colors.red,
                      size: 46,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Search Bar + Results Dropdown + Area Summary
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapSearchBox(
                  controller: _searchCtrl,
                  hintText: 'Search area, street, temple, or city...',
                  isLoading: _isSearching,
                  onChanged: _onSearchChanged,
                  onSubmitted: _runSearch,
                  onClear: () {
                    _searchCtrl.clear();
                    setState(() => _searchResults = const []);
                  },
                ),
                if (_searchResults.isNotEmpty)
                  _SearchResultsList(
                    results: _searchResults,
                    onSelect: _selectSearchResult,
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        elevation: 2,
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white.withValues(alpha: 0.94),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.touch_app_rounded,
                                size: 15,
                                color: AppTheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _areaLabel ??
                                      'Lat: ${_pinnedLocation.latitude.toStringAsFixed(5)}, '
                                          'Lng: ${_pinnedLocation.longitude.toStringAsFixed(5)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _LayerSwitchPill(
                      current: _layerMode,
                      onChanged: (m) => setState(() => _layerMode = m),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Zoom Controls
          Positioned(
            right: 12,
            bottom: _nearbyPlaces.isNotEmpty ? 132 : 88,
            child: _ZoomControls(
              onZoomIn: () => _zoomBy(1.0),
              onZoomOut: () => _zoomBy(-1.0),
              onCenter: () {
                setState(() => _currentZoom = 17.0);
                _mapController.move(_pinnedLocation, 17.0);
              },
            ),
          ),

          // Nearby Places Chips + Save Button
          Positioned(
            bottom: 14,
            left: 14,
            right: 14,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_nearbyPlaces.isNotEmpty) ...[
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _nearbyPlaces.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final p = _nearbyPlaces[i];
                        return ActionChip(
                          avatar: const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: AppTheme.primaryDark,
                          ),
                          label: Text(
                            p.name,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          backgroundColor: Colors.white.withValues(alpha: 0.95),
                          side: BorderSide(
                            color: AppTheme.primary.withValues(alpha: 0.3),
                          ),
                          onPressed: () {
                            _mapController.move(p.point, 17.5);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveLocationToDatabase,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 20),
                  label: Text(
                    _isSaving ? 'Saving Location...' : 'Save Pinned Location',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 2. User Screen: Shows the Admin's fixed Red Store Pin, detailed places nearby,
///    map layer toggle, and live location search (users cannot move the store pin).
class UserViewLocationScreen extends StatefulWidget {
  final double savedLat;
  final double savedLng;
  final String locationTitle;
  final String address;

  const UserViewLocationScreen({
    super.key,
    required this.savedLat,
    required this.savedLng,
    this.locationTitle = 'Shop Location',
    this.address = '',
  });

  @override
  State<UserViewLocationScreen> createState() => _UserViewLocationScreenState();
}

class _UserViewLocationScreenState extends State<UserViewLocationScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  late final LatLng _adminLocation;
  LatLng? _searchedPoint;
  String? _searchedLabel;
  double _currentZoom = 16.8;
  _MapLayerMode _layerMode = _MapLayerMode.streets;
  bool _isSearching = false;
  List<_PlaceResult> _searchResults = const [];
  List<_PlaceResult> _nearbyPlaces = const [];

  @override
  void initState() {
    super.initState();
    _adminLocation = LatLng(widget.savedLat, widget.savedLng);
    _loadNearby(_adminLocation);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadNearby(LatLng center) async {
    final nearby = await _MapLookupService.fetchNearbyPlaces(center);
    if (!mounted) return;
    setState(() => _nearbyPlaces = nearby);
  }

  void _onSearchChanged(String val) {
    _debounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.length < 2) {
      setState(() {
        _searchResults = const [];
        _isSearching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 420), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _isSearching = true);
    final found = await _MapLookupService.searchPlaces(query);
    if (!mounted) return;
    setState(() {
      _searchResults = found;
      _isSearching = false;
    });
    if (found.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No location found for that search.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _selectSearchResult(_PlaceResult place) {
    FocusScope.of(context).unfocus();
    setState(() {
      _searchedPoint = place.point;
      _searchedLabel = place.name;
      _searchResults = const [];
      _currentZoom = 17.0;
    });
    _mapController.move(place.point, 17.0);
    _loadNearby(place.point);
  }

  void _focusBackOnStore() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searchedPoint = null;
      _searchedLabel = null;
      _searchResults = const [];
      _currentZoom = 16.8;
    });
    _mapController.move(_adminLocation, 16.8);
    _loadNearby(_adminLocation);
  }

  void _zoomBy(double delta) {
    final nextZoom = (_currentZoom + delta).clamp(4.0, 19.0);
    setState(() => _currentZoom = nextZoom);
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  Future<void> _openDirections(BuildContext context) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${widget.savedLat},${widget.savedLng}',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open external Maps app.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open Maps: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.locationTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Back to Store Pin',
            icon: const Icon(Icons.store_mall_directory_rounded),
            onPressed: _focusBackOnStore,
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _adminLocation,
              initialZoom: _currentZoom,
              minZoom: 4,
              maxZoom: 19,
              onPositionChanged: (camera, _) {
                _currentZoom = camera.zoom;
              },
            ),
            children: [
              ..._buildMapTileLayers(_layerMode),
              MarkerLayer(
                markers: [
                  ..._nearbyPlaces.map(
                    (place) => Marker(
                      point: place.point,
                      width: 120,
                      height: 34,
                      child: GestureDetector(
                        onTap: () => _mapController.move(place.point, 17.2),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.primary.withValues(alpha: 0.45),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.place_rounded,
                                  size: 11,
                                  color: AppTheme.primary,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    place.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_searchedPoint != null)
                    Marker(
                      point: _searchedPoint!,
                      width: 130,
                      height: 62,
                      alignment: Alignment.topCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1565C0),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _searchedLabel ?? 'Searched',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFF1565C0),
                            size: 34,
                          ),
                        ],
                      ),
                    ),
                  Marker(
                    point: _adminLocation,
                    width: 135,
                    height: 68,
                    alignment: Alignment.topCenter,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.shade700,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: const Text(
                            'Siva Silks Store',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.location_pin,
                          color: Colors.red,
                          size: 42,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Top Search Bar + Results + Layer Switcher
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MapSearchBox(
                  controller: _searchCtrl,
                  hintText: 'Search places, streets, or landmarks...',
                  isLoading: _isSearching,
                  onChanged: _onSearchChanged,
                  onSubmitted: _runSearch,
                  onClear: () {
                    _searchCtrl.clear();
                    setState(() => _searchResults = const []);
                  },
                ),
                if (_searchResults.isNotEmpty)
                  _SearchResultsList(
                    results: _searchResults,
                    onSelect: _selectSearchResult,
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (_searchedPoint != null)
                      ActionChip(
                        avatar: const Icon(
                          Icons.storefront_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'Back to Store',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: Colors.red.shade700,
                        side: BorderSide.none,
                        onPressed: _focusBackOnStore,
                      )
                    else
                      const SizedBox.shrink(),
                    const Spacer(),
                    _LayerSwitchPill(
                      current: _layerMode,
                      onChanged: (m) => setState(() => _layerMode = m),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Zoom Controls
          Positioned(
            right: 12,
            bottom: _nearbyPlaces.isNotEmpty ? 196 : 154,
            child: _ZoomControls(
              onZoomIn: () => _zoomBy(1.0),
              onZoomOut: () => _zoomBy(-1.0),
              onCenter: _focusBackOnStore,
            ),
          ),

          // Bottom Nearby Places + Store Card + Get Directions
          Positioned(
            bottom: 14,
            left: 14,
            right: 14,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_nearbyPlaces.isNotEmpty) ...[
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _nearbyPlaces.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final p = _nearbyPlaces[i];
                        return ActionChip(
                          avatar: const Icon(
                            Icons.place_rounded,
                            size: 14,
                            color: AppTheme.primaryDark,
                          ),
                          label: Text(
                            p.name,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          backgroundColor: Colors.white.withValues(alpha: 0.96),
                          side: BorderSide(
                            color: AppTheme.primary.withValues(alpha: 0.3),
                          ),
                          onPressed: () {
                            _mapController.move(p.point, 17.5);
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(16),
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.location_pin,
                              color: Colors.red,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                widget.locationTitle,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (widget.address.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          onPressed: () => _openDirections(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryDark,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.directions_rounded, size: 18),
                          label: const Text(
                            'Get Directions',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapSearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool isLoading;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  const _MapSearchBox({
    required this.controller,
    required this.hintText,
    required this.isLoading,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      color: Colors.white,
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(fontSize: 13, color: AppTheme.textLight),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppTheme.primaryDark,
            size: 20,
          ),
          suffixIcon: isLoading
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : (controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: onClear,
                    )
                  : IconButton(
                      tooltip: 'Search',
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppTheme.primary,
                        size: 19,
                      ),
                      onPressed: () => onSubmitted(controller.text),
                    )),
          filled: false,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}

class _SearchResultsList extends StatelessWidget {
  final List<_PlaceResult> results;
  final ValueChanged<_PlaceResult> onSelect;

  const _SearchResultsList({
    required this.results,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: results.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 1, color: AppTheme.divider),
        itemBuilder: (_, i) {
          final r = results[i];
          return ListTile(
            dense: true,
            leading: const Icon(
              Icons.location_on_outlined,
              color: AppTheme.primary,
              size: 20,
            ),
            title: Text(
              r.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            subtitle: r.subtitle.isNotEmpty
                ? Text(
                    r.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textSecondary,
                    ),
                  )
                : null,
            onTap: () => onSelect(r),
          );
        },
      ),
    );
  }
}

class _LayerSwitchPill extends StatelessWidget {
  final _MapLayerMode current;
  final ValueChanged<_MapLayerMode> onChanged;

  const _LayerSwitchPill({
    required this.current,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(_MapLayerMode mode, String label) {
      final active = current == mode;
      return GestureDetector(
        onTap: () => onChanged(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: active ? AppTheme.primaryDark : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : AppTheme.textPrimary,
            ),
          ),
        ),
      );
    }

    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      color: Colors.white.withValues(alpha: 0.96),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            chip(_MapLayerMode.streets, 'Streets'),
            chip(_MapLayerMode.crisp, 'Crisp'),
            chip(_MapLayerMode.satellite, 'Satellite'),
          ],
        ),
      ),
    );
  }
}

class _ZoomControls extends StatelessWidget {
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onCenter;

  const _ZoomControls({
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onCenter,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      color: Colors.white.withValues(alpha: 0.96),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Zoom in',
            icon: const Icon(Icons.add_rounded, size: 20),
            onPressed: onZoomIn,
          ),
          Container(width: 28, height: 1, color: AppTheme.divider),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Zoom out',
            icon: const Icon(Icons.remove_rounded, size: 20),
            onPressed: onZoomOut,
          ),
          Container(width: 28, height: 1, color: AppTheme.divider),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Center pin',
            icon: const Icon(
              Icons.my_location_rounded,
              size: 18,
              color: AppTheme.primary,
            ),
            onPressed: onCenter,
          ),
        ],
      ),
    );
  }
}
