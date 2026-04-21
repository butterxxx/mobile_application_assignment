import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class LocationPickerPage extends StatefulWidget {
  final String? initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;

  const LocationPickerPage({
    super.key,
    this.initialAddress,
    this.initialLatitude,
    this.initialLongitude,
  });

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  final MapController _mapController = MapController();
  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocusNode = FocusNode();

  final LatLng defaultCenter = const LatLng(5.4164, 100.3327);

  LatLng? selectedLatLng;
  String selectedAddress = '';

  bool isLoadingAddress = false;
  bool isSearching = false;
  bool showSuggestions = false;

  Timer? _debounce;

  List<Map<String, dynamic>> suggestions = [];

  @override
  void initState() {
    super.initState();

    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      selectedLatLng = LatLng(
        widget.initialLatitude!,
        widget.initialLongitude!,
      );
    }

    if ((widget.initialAddress ?? '').trim().isNotEmpty) {
      selectedAddress = widget.initialAddress!.trim();
      searchController.text = selectedAddress;
    }

    searchController.addListener(_onSearchChanged);

    searchFocusNode.addListener(() {
      if (!mounted) return;
      setState(() {
        showSuggestions = searchFocusNode.hasFocus &&
            searchController.text.trim().isNotEmpty &&
            suggestions.isNotEmpty;
      });
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (selectedLatLng != null) {
        _mapController.move(selectedLatLng!, 16);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    searchController.removeListener(_onSearchChanged);
    searchController.dispose();
    searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = searchController.text.trim();

    _debounce?.cancel();

    if (query.isEmpty) {
      setState(() {
        suggestions = [];
        showSuggestions = false;
        isSearching = false;
      });
      return;
    }

    if (query.length < 2) {
      setState(() {
        suggestions = [];
        showSuggestions = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () {
      _searchSuggestions(query);
    });
  }

  Future<void> _searchSuggestions(String query) async {
    setState(() {
      isSearching = true;
    });

    try {
      List<Map<String, dynamic>> results = await _searchWithPhoton(query);

      if (results.isEmpty) {
        results = await _searchWithNominatim(query);
      }

      if (!mounted) return;
      setState(() {
        suggestions = results;
        showSuggestions = searchFocusNode.hasFocus &&
            searchController.text.trim().isNotEmpty &&
            results.isNotEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        suggestions = [];
        showSuggestions = false;
      });
    } finally {
      if (!mounted) return;
      setState(() {
        isSearching = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _searchWithPhoton(String query) async {
    final url = Uri.parse(
      'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&limit=6',
    );

    final response = await http.get(url);

    if (response.statusCode != 200) return [];

    final data = jsonDecode(response.body);
    final features = (data['features'] as List?) ?? [];

    return features.map<Map<String, dynamic>>((feature) {
      final props = feature['properties'] ?? {};
      final coords = feature['geometry']?['coordinates'] ?? [];

      if (coords.length < 2) return {};

      final lon = (coords[0] as num).toDouble();
      final lat = (coords[1] as num).toDouble();

      final name = (props['name'] ?? '').toString();
      final street = (props['street'] ?? '').toString();
      final city = (props['city'] ?? props['county'] ?? props['state'] ?? '')
          .toString();
      final country = (props['country'] ?? '').toString();

      final labelParts = [
        name,
        street,
        city,
        country,
      ].where((e) => e.trim().isNotEmpty).toList();

      return {
        'label': labelParts.isEmpty ? '$lat, $lon' : labelParts.join(', '),
        'latitude': lat,
        'longitude': lon,
      };
    }).where((e) => e.isNotEmpty).toList();
  }

  Future<List<Map<String, dynamic>>> _searchWithNominatim(String query) async {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/search?format=json&q=${Uri.encodeComponent(query)}&limit=6&addressdetails=1',
    );

    final response = await http.get(
      url,
      headers: {
        'User-Agent': 'ecoscan-app/1.0',
      },
    );

    if (response.statusCode != 200) return [];

    final data = jsonDecode(response.body) as List;

    return data.map<Map<String, dynamic>>((item) {
      return {
        'label': (item['display_name'] ?? '').toString(),
        'latitude': double.tryParse(item['lat'].toString()) ?? 0.0,
        'longitude': double.tryParse(item['lon'].toString()) ?? 0.0,
      };
    }).toList();
  }

  Future<void> _selectSuggestion(Map<String, dynamic> item) async {
    final lat = item['latitude'] as double;
    final lng = item['longitude'] as double;
    final label = (item['label'] ?? '').toString();

    final point = LatLng(lat, lng);

    FocusScope.of(context).unfocus();

    setState(() {
      selectedLatLng = point;
      selectedAddress = label;
      searchController.text = label;
      suggestions = [];
      showSuggestions = false;
    });

    _mapController.move(point, 16);

    await _reverseGeocode(point, fallbackAddress: label);
  }

  Future<void> _goToCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showMsg('Location service disabled');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMsg('Location permission denied');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final latLng = LatLng(position.latitude, position.longitude);

      setState(() {
        selectedLatLng = latLng;
      });

      _mapController.move(latLng, 16);
      await _reverseGeocode(latLng);
    } catch (e) {
      _showMsg('Failed to get location: $e');
    }
  }

  Future<void> _reverseGeocode(
      LatLng point, {
        String? fallbackAddress,
      }) async {
    setState(() {
      isLoadingAddress = true;
    });

    try {
      final placemarks = await placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      );

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;

        final addressParts = [
          p.name,
          p.street,
          p.subLocality,
          p.locality,
          p.administrativeArea,
          p.postalCode,
          p.country,
        ].where((e) => e != null && e.trim().isNotEmpty).toList();

        setState(() {
          selectedAddress = addressParts.join(', ');
          searchController.text = selectedAddress;
        });
      } else {
        setState(() {
          selectedAddress = fallbackAddress ??
              '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
          searchController.text = selectedAddress;
        });
      }
    } catch (_) {
      setState(() {
        selectedAddress = fallbackAddress ??
            '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
        searchController.text = selectedAddress;
      });
    } finally {
      if (!mounted) return;
      setState(() {
        isLoadingAddress = false;
      });
    }
  }

  void _confirmLocation() {
    if (selectedLatLng == null) {
      _showMsg('Please select a location');
      return;
    }

    Navigator.pop(context, {
      'address': selectedAddress,
      'latitude': selectedLatLng!.latitude,
      'longitude': selectedLatLng!.longitude,
    });
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  Widget _buildSuggestionPanel() {
    if (!showSuggestions) return const SizedBox.shrink();

    return Positioned(
      top: 116,
      left: 16,
      right: 16,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(18),
        color: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: suggestions.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade200),
            itemBuilder: (context, index) {
              final item = suggestions[index];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: const Icon(
                  Icons.location_on_outlined,
                  color: Color(0xFF64748B),
                ),
                title: Text(
                  item['label'] ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                onTap: () => _selectSuggestion(item),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _circleMapButton({
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF0E9F6E),
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 3,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, color: iconColor),
        ),
      ),
    );
  }

  Widget _buildTopControls() {
    return Positioned(
      top: 44,
      left: 14,
      right: 14,
      child: Row(
        children: [
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(context),
              child: const SizedBox(
                width: 42,
                height: 42,
                child: Icon(Icons.arrow_back_ios_new, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.search, color: Color(0xFF09A66D)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: searchController,
                      focusNode: searchFocusNode,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search location',
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF9CA3AF),
                          fontWeight: FontWeight.w500,
                        ),
                        suffixIcon: isSearching
                            ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          ),
                        )
                            : (searchController.text.trim().isNotEmpty
                            ? IconButton(
                          onPressed: () {
                            searchController.clear();
                            setState(() {
                              suggestions = [];
                              showSuggestions = false;
                            });
                          },
                          icon: const Icon(Icons.close),
                        )
                            : null),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF111827),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomCard() {
    final hasLocation = selectedLatLng != null && selectedAddress.trim().isNotEmpty;

    return Positioned(
      left: 14,
      right: 14,
      bottom: 18,
      child: SafeArea(
        top: false,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          elevation: 4,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 16,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Selected Location',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isLoadingAddress
                            ? 'Loading address...'
                            : (hasLocation
                            ? selectedAddress
                            : 'Search or tap on map to choose location'),
                        style: TextStyle(
                          height: 1.4,
                          fontSize: 13,
                          color: hasLocation
                              ? const Color(0xFF111827)
                              : const Color(0xFF6B7280),
                          fontWeight:
                          hasLocation ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      if (selectedLatLng != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Lat: ${selectedLatLng!.latitude.toStringAsFixed(6)}, '
                              'Lng: ${selectedLatLng!.longitude.toStringAsFixed(6)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _confirmLocation,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF09A66D),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      'Use This Location',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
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

  @override
  Widget build(BuildContext context) {
    final center = selectedLatLng ?? defaultCenter;

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        setState(() {
          showSuggestions = false;
        });
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: selectedLatLng == null ? 15 : 16,
                onTap: (tapPosition, point) async {
                  FocusScope.of(context).unfocus();

                  setState(() {
                    selectedLatLng = point;
                    showSuggestions = false;
                  });

                  await _reverseGeocode(point);
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                  'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.example.ecoscan',
                ),
                if (selectedLatLng != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: selectedLatLng!,
                        width: 28,
                        height: 34,
                        child: const Icon(
                          Icons.location_on,
                          size: 28,
                          color: Color(0xFF0E9F6E),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            _buildTopControls(),
            _buildSuggestionPanel(),
            Positioned(
              right: 16,
              bottom: 220,
              child: Column(
                children: [
                  _circleMapButton(
                    icon: Icons.my_location,
                    onTap: _goToCurrentLocation,
                  ),
                  const SizedBox(height: 12),
                  _circleMapButton(
                    icon: Icons.add,
                    onTap: () {
                      final currentZoom = _mapController.camera.zoom;
                      _mapController.move(
                        _mapController.camera.center,
                        currentZoom + 1,
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _circleMapButton(
                    icon: Icons.remove,
                    onTap: () {
                      final currentZoom = _mapController.camera.zoom;
                      _mapController.move(
                        _mapController.camera.center,
                        currentZoom - 1,
                      );
                    },
                  ),
                ],
              ),
            ),
            _buildBottomCard(),
          ],
        ),
      ),
    );
  }
}