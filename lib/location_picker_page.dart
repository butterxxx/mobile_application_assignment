import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class LocationPickerPage extends StatefulWidget {
  const LocationPickerPage({super.key});

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  final MapController _mapController = MapController();
  final TextEditingController searchController = TextEditingController();
  final FocusNode searchFocusNode = FocusNode();

  final LatLng defaultCenter = const LatLng(5.4164, 100.3327); // Penang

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

    searchController.addListener(_onSearchChanged);

    searchFocusNode.addListener(() {
      if (!mounted) return;
      setState(() {
        showSuggestions =
            searchFocusNode.hasFocus &&
                searchController.text.trim().isNotEmpty &&
                suggestions.isNotEmpty;
      });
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

    _debounce = Timer(const Duration(milliseconds: 400), () {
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
        showSuggestions =
            searchFocusNode.hasFocus &&
                searchController.text.trim().isNotEmpty &&
                results.isNotEmpty;
      });
    } catch (e) {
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

      final position = await Geolocator.getCurrentPosition();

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
        });
      } else {
        setState(() {
          selectedAddress = fallbackAddress ??
              '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
        });
      }
    } catch (_) {
      setState(() {
        selectedAddress = fallbackAddress ??
            '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      });
    } finally {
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
      left: 18,
      right: 18,
      child: Material(
        elevation: 10,
        borderRadius: BorderRadius.circular(20),
        color: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: suggestions.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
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
                initialZoom: 15,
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
                  'https://a.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.example.ecoscan',
                ),
                if (selectedLatLng != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: selectedLatLng!,
                        width: 64,
                        height: 64,
                        child: const Icon(
                          Icons.location_pin,
                          size: 50,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: Row(
                  children: [
                    Material(
                      elevation: 5,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.arrow_back_ios_new,
                            size: 20,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Material(
                        elevation: 5,
                        borderRadius: BorderRadius.circular(18),
                        child: TextField(
                          controller: searchController,
                          focusNode: searchFocusNode,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search location...',
                            prefixIcon: const Icon(Icons.search),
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
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide.none,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            _buildSuggestionPanel(),

            Positioned(
              right: 16,
              bottom: 170,
              child: FloatingActionButton(
                heroTag: 'gps',
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                onPressed: _goToCurrentLocation,
                child: const Icon(Icons.my_location),
              ),
            ),

            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      blurRadius: 12,
                      color: Colors.black12,
                      offset: Offset(0, -2),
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
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isLoadingAddress
                          ? 'Loading address...'
                          : (selectedAddress.isEmpty
                          ? 'Search or tap on map to choose location'
                          : selectedAddress),
                      style: const TextStyle(
                        height: 1.4,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (selectedLatLng != null)
                      Text(
                        'Lat: ${selectedLatLng!.latitude.toStringAsFixed(6)}, '
                            'Lng: ${selectedLatLng!.longitude.toStringAsFixed(6)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _confirmLocation,
                        style: ElevatedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: const Text(
                          'Confirm Location',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}