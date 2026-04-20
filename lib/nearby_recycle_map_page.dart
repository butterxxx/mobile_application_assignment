import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'locationdetailspage.dart';
import 'recyclingcenterlistpage.dart';

enum RecycleMapStyle {
  street,
  light,
  dark,
}

class NearbyRecycleMapPage extends StatefulWidget {
  final bool selectionMode;
  final List<String> initialSelectedCategories;
  final bool autoRecommendNearest;

  const NearbyRecycleMapPage({
    super.key,
    this.selectionMode = false,
    this.initialSelectedCategories = const [],
    this.autoRecommendNearest = false,
  });

  @override
  State<NearbyRecycleMapPage> createState() => _NearbyRecycleMapPageState();
}

class _NearbyRecycleMapPageState extends State<NearbyRecycleMapPage>
    with SingleTickerProviderStateMixin {
  final SupabaseClient _supabase = Supabase.instance.client;
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  static const double nearbyRadiusKm = 10.0;
  static const String recentSearchKey = 'recent_recycle_searches';

  bool _isLoading = true;
  bool _isSearching = false;
  bool _hasAppliedInitialFilter = false;

  Position? _currentPosition;

  List<Map<String, dynamic>> _allPoints = [];
  List<Map<String, dynamic>> _nearbyPoints = [];
  List<Map<String, dynamic>> _searchResults = [];
  List<String> _recentSearches = [];

  Map<String, dynamic>? _selectedPoint;

  String _selectedLocationType = 'all';
  String _selectedAccessibility = 'all';
  final Set<String> _selectedCategories = {};

  RecycleMapStyle _selectedMapStyle = RecycleMapStyle.street;

  Timer? _searchDebounce;
  StreamSubscription<ServiceStatus>? _gpsStatusSubscription;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    _selectedCategories.addAll(
      widget.initialSelectedCategories.map(_normalizeCategory),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(
      begin: 0.85,
      end: 1.2,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _searchController.addListener(_onSearchChanged);
    _initPage();

    _gpsStatusSubscription =
        Geolocator.getServiceStatusStream().listen((ServiceStatus status) async {
          if (status == ServiceStatus.enabled) {
            await _reloadAfterGpsEnabled();
          }
        });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _searchDebounce?.cancel();
    _gpsStatusSubscription?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initPage() async {
    await _loadRecentSearches();
    await _loadCurrentLocationAndData();
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final recent = prefs.getStringList(recentSearchKey) ?? [];

    if (!mounted) return;
    setState(() {
      _recentSearches = recent.take(3).toList();
    });
  }

  Future<void> _saveRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    List<String> recent = prefs.getStringList(recentSearchKey) ?? [];

    recent.removeWhere((e) => e.toLowerCase() == trimmed.toLowerCase());
    recent.insert(0, trimmed);

    if (recent.length > 3) {
      recent = recent.take(3).toList();
    }

    await prefs.setStringList(recentSearchKey, recent);

    if (!mounted) return;
    setState(() {
      _recentSearches = recent;
    });
  }

  Future<void> _loadCurrentLocationAndData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      await _loadCurrentLocation();
      await _fetchRecyclePoints();
    } catch (e) {
      _currentPosition = null;
      await _fetchRecyclePoints();
      _showSnackBar('Turn on location to see nearby recycle points.');
    } finally {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _reloadAfterGpsEnabled() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (!mounted) return;

      setState(() {
        _currentPosition = position;
      });

      await _fetchRecyclePoints();
      _moveToCurrentLocation();
    } catch (e) {
      debugPrint('GPS reload failed: $e');
    }
  }

  Future<void> _loadCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw 'Please enable location service.';
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw 'Location permission denied.';
    }

    if (permission == LocationPermission.deniedForever) {
      throw 'Location permission permanently denied.';
    }

    _currentPosition = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  Future<void> _fetchRecyclePoints() async {
    final response = await _supabase
        .from('recycling_centers')
        .select()
        .eq('is_active', true)
        .eq('status', 'approved');

    final rawList = List<Map<String, dynamic>>.from(response);

    final mapped = rawList.map((item) {
      final latitude = _getLatitude(item);
      final longitude = _getLongitude(item);

      final distanceKm = _calculateDistanceKm(latitude, longitude);

      final openTime = (item['open_time'] ?? '').toString();
      final closeTime = (item['close_time'] ?? '').toString();
      final closedDays = _toStringList(item['closed_days']);

      final isClosedToday = _isTodayClosed(closedDays);
      final isOpenNow = !isClosedToday && _isOpenNow(openTime, closeTime);

      return {
        ...item,
        'distance_km': distanceKm,
        'is_open_now': isOpenNow,
      };
    }).toList();

    _allPoints = mapped;
    _applyAllFiltersAndSearch();

    if (!_hasAppliedInitialFilter &&
        widget.initialSelectedCategories.isNotEmpty &&
        widget.autoRecommendNearest &&
        _nearbyPoints.isNotEmpty) {
      _hasAppliedInitialFilter = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showNearestPoint();
      });
    }
  }

  void _applyAllFiltersAndSearch() {
    List<Map<String, dynamic>> filtered = _allPoints.where((item) {
      final distance = item['distance_km'] as double?;
      if (_currentPosition != null) {
        if (distance == null || distance > nearbyRadiusKm) return false;
      }

      final type = (item['type'] ?? item['point_type'] ?? 'station')
          .toString()
          .toLowerCase()
          .trim();

      final normalizedType = _normalizeType(type);

      final accessibility =
      (item['access_type'] ?? item['accessibility'] ?? 'public')
          .toString()
          .toLowerCase()
          .trim();

      final categories = _toStringList(item['materials'] ?? item['categories'])
          .map((e) => _normalizeCategory(e))
          .toList();

      if (_selectedLocationType != 'all' &&
          normalizedType != _selectedLocationType) {
        return false;
      }

      if (_selectedAccessibility != 'all' &&
          accessibility != _selectedAccessibility) {
        return false;
      }

      if (_selectedCategories.isNotEmpty) {
        final hasMatch = _selectedCategories.any(
              (selected) => categories.contains(_normalizeCategory(selected)),
        );
        if (!hasMatch) return false;
      }

      return true;
    }).toList();

    filtered.sort((a, b) {
      final aDistance = a['distance_km'] as double? ?? 999999;
      final bDistance = b['distance_km'] as double? ?? 999999;
      return aDistance.compareTo(bDistance);
    });

    _nearbyPoints = filtered;

    if (_selectedPoint != null) {
      final selectedId = _selectedPoint!['id'];
      final match = filtered.where((e) => e['id'] == selectedId).toList();
      _selectedPoint = match.isNotEmpty ? match.first : null;
    }

    _runSearch();

    if (!mounted) return;
    setState(() {});
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      _runSearch();
    });
  }

  void _runSearch() {
    final keyword = _searchController.text.trim().toLowerCase();

    if (keyword.isEmpty) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _searchResults = [];
      });
      return;
    }

    final results = _nearbyPoints.where((item) {
      final name =
      (item['name'] ?? item['point_name'] ?? '').toString().toLowerCase();
      final address =
      (item['address'] ?? item['location_name'] ?? '').toString().toLowerCase();
      final materials =
      _toStringList(item['materials'] ?? item['categories'])
          .join(' ')
          .toLowerCase();

      return name.contains(keyword) ||
          address.contains(keyword) ||
          materials.contains(keyword);
    }).toList();

    results.sort((a, b) {
      final aDistance = a['distance_km'] as double? ?? 999999;
      final bDistance = b['distance_km'] as double? ?? 999999;
      return aDistance.compareTo(bDistance);
    });

    if (!mounted) return;
    setState(() {
      _isSearching = true;
      _searchResults = results;
    });
  }

  List<Map<String, dynamic>> _visiblePointsForMap() {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) return _nearbyPoints;
    return _searchResults;
  }

  Future<void> _submitSearchKeyword(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;

    _searchController.text = trimmed;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: trimmed.length),
    );

    await _saveRecentSearch(trimmed);
    _runSearch();

    if (_searchResults.isNotEmpty) {
      final point = _searchResults.first;
      _focusPoint(point);

      if (!mounted) return;
      setState(() {
        _selectedPoint = point;
        _isSearching = false;
        _searchController.clear();
        _searchResults = [];
      });
    }
  }

  void _focusPoint(Map<String, dynamic> item) {
    final lat = _getLatitude(item);
    final lng = _getLongitude(item);
    if (lat == null || lng == null) return;

    _mapController.move(LatLng(lat, lng), 16);
  }

  void _moveToCurrentLocation() {
    if (_currentPosition == null) return;

    _mapController.move(
      LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      15,
    );
  }

  void _showNearestPoint() {
    if (_nearbyPoints.isEmpty) {
      _showSnackBar('No nearby recycle point found.');
      return;
    }

    final openPoints =
    _nearbyPoints.where((point) => point['is_open_now'] == true).toList();

    final point = openPoints.isNotEmpty ? openPoints.first : _nearbyPoints.first;

    setState(() {
      _selectedPoint = point;
    });

    _focusPoint(point);

    if (openPoints.isEmpty) {
      _showSnackBar('No open point nearby. Showing the closest location instead.');
    }
  }

  Future<void> _openGoogleMaps(double? lat, double? lng) async {
    if (lat == null || lng == null) return;

    final url =
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      _showSnackBar('Could not open Google Maps.');
    }
  }

  Future<void> _openWaze(double? lat, double? lng) async {
    if (lat == null || lng == null) return;

    final url = Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      _showSnackBar('Could not open Waze.');
    }
  }

  Future<void> _showMapOptionsSheet(Map<String, dynamic> item) async {
    final lat = _getLatitude(item);
    final lng = _getLongitude(item);

    if (lat == null || lng == null) {
      _showSnackBar('Location coordinate not available');
      return;
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Open with',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 18),
                _buildMapOptionTile(
                  icon: Icons.map_outlined,
                  title: 'Google Maps',
                  subtitle: 'Open route in Google Maps',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await _openGoogleMaps(lat, lng);
                  },
                ),
                const SizedBox(height: 12),
                _buildMapOptionTile(
                  icon: Icons.navigation_outlined,
                  title: 'Waze',
                  subtitle: 'Open route in Waze',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await _openWaze(lat, lng);
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFE5E7EB)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF374151),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openNearbyListPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecyclingCenterListPage(
          nearbyPoints: _nearbyPoints,
          currentLatitude: _currentPosition?.latitude,
          currentLongitude: _currentPosition?.longitude,
        ),
      ),
    );
  }

  void _openSelectedDetails() {
    if (_selectedPoint == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LocationDetailsPage(location: _selectedPoint!),
      ),
    );
  }

  double? _getLatitude(Map<String, dynamic> item) {
    return _toDouble(item['latitude'] ?? item['lat']);
  }

  double? _getLongitude(Map<String, dynamic> item) {
    return _toDouble(item['longitude'] ?? item['lng']);
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return double.tryParse(value.toString());
  }

  double? _calculateDistanceKm(double? latitude, double? longitude) {
    if (_currentPosition == null || latitude == null || longitude == null) {
      return null;
    }

    final distanceMeters = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      latitude,
      longitude,
    );

    return distanceMeters / 1000;
  }

  List<String> _toStringList(dynamic value) {
    if (value == null) return [];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    if (value is String && value.trim().isNotEmpty) {
      return value
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return [];
  }

  String _normalizeCategory(String value) {
    final text = value.toLowerCase().trim();

    if (text == 'paper' ||
        text == 'papers' ||
        text == 'cardboard' ||
        text == 'cardboards' ||
        text == 'paper & cardboard' ||
        text == 'paper and cardboard' ||
        text == 'paper/cardboard') {
      return 'paper and cardboards';
    }

    if (text == 'ewaste' ||
        text == 'e waste' ||
        text == 'electronic waste') {
      return 'e-waste';
    }

    if (text == 'clothes' || text == 'textile') {
      return 'clothing';
    }

    return text;
  }

  bool _isTodayClosed(List<String> closedDays) {
    final todayName = _getTodayName();
    final normalized = closedDays.map((e) => e.toLowerCase().trim()).toList();
    return normalized.contains(todayName);
  }

  String _getTodayName() {
    switch (DateTime.now().weekday) {
      case 1:
        return 'monday';
      case 2:
        return 'tuesday';
      case 3:
        return 'wednesday';
      case 4:
        return 'thursday';
      case 5:
        return 'friday';
      case 6:
        return 'saturday';
      case 7:
        return 'sunday';
      default:
        return '';
    }
  }

  bool _isOpenNow(String openTime, String closeTime) {
    final open = _parseTimeToMinutes(openTime);
    final close = _parseTimeToMinutes(closeTime);

    if (open == null || close == null) return false;

    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;

    if (close >= open) {
      return nowMinutes >= open && nowMinutes <= close;
    }

    return nowMinutes >= open || nowMinutes <= close;
  }

  int? _parseTimeToMinutes(dynamic value) {
    if (value == null) return null;

    final text = value.toString().trim();
    final parts = text.split(':');
    if (parts.length < 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) return null;

    return hour * 60 + minute;
  }

  String _normalizeType(String type) {
    if (type == 'recycle_bin') return 'bin';
    return type;
  }

  String _getTypeLabel(String type) {
    final normalized = _normalizeType(type.toLowerCase());
    if (normalized == 'bin') return 'Recycle Bin';
    return 'Station';
  }

  void _toggleSetValue(Set<String> target, String value) {
    if (target.contains(value)) {
      target.remove(value);
    } else {
      target.add(value);
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _currentTileUrl() {
    switch (_selectedMapStyle) {
      case RecycleMapStyle.street:
        return 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png';
      case RecycleMapStyle.light:
        return 'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png';
      case RecycleMapStyle.dark:
        return 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';
    }
  }

  void _showMapStyleSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 18),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Map Type',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111827),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildGoogleMapStyleTile(
                  icon: Icons.map_outlined,
                  title: 'Default',
                  subtitle: 'Normal street map',
                  selected: _selectedMapStyle == RecycleMapStyle.street,
                  onTap: () {
                    setState(() {
                      _selectedMapStyle = RecycleMapStyle.street;
                    });
                    Navigator.pop(sheetContext);
                  },
                ),
                const SizedBox(height: 10),
                _buildGoogleMapStyleTile(
                  icon: Icons.wb_sunny_outlined,
                  title: 'Light',
                  subtitle: 'Clean bright style',
                  selected: _selectedMapStyle == RecycleMapStyle.light,
                  onTap: () {
                    setState(() {
                      _selectedMapStyle = RecycleMapStyle.light;
                    });
                    Navigator.pop(sheetContext);
                  },
                ),
                const SizedBox(height: 10),
                _buildGoogleMapStyleTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Dark',
                  subtitle: 'Dark mode map',
                  selected: _selectedMapStyle == RecycleMapStyle.dark,
                  onTap: () {
                    setState(() {
                      _selectedMapStyle = RecycleMapStyle.dark;
                    });
                    Navigator.pop(sheetContext);
                  },
                ),
                const SizedBox(height: 14),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Satellite style needs another map provider key later.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Marker> _buildMapMarkers() {
    final markers = <Marker>[];
    final visiblePoints = _visiblePointsForMap();

    if (_currentPosition != null) {
      markers.add(
        Marker(
          width: 26,
          height: 26,
          point: LatLng(
            _currentPosition!.latitude,
            _currentPosition!.longitude,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blueAccent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.my_location,
              color: Colors.white,
              size: 13,
            ),
          ),
        ),
      );
    }

    for (final item in visiblePoints) {
      final lat = _getLatitude(item);
      final lng = _getLongitude(item);
      if (lat == null || lng == null) continue;

      final accessType =
      (item['access_type'] ?? item['accessibility'] ?? 'public')
          .toString()
          .toLowerCase()
          .trim();

      final markerColor = accessType == 'private'
          ? const Color(0xFFE74C3C)
          : const Color(0xFF0E9F6E);

      markers.add(
        Marker(
          width: 24,
          height: 30,
          point: LatLng(lat, lng),
          child: GestureDetector(
            onTap: () {
              setState(() {
                _selectedPoint = item;
              });
            },
            child: Icon(
              Icons.location_on,
              size: 24,
              color: markerColor,
            ),
          ),
        ),
      );
    }

    return markers;
  }

  void _showFilterBottomSheet() {
    String tempLocationType = _selectedLocationType;
    String tempAccessibility = _selectedAccessibility;
    Set<String> tempCategories = {..._selectedCategories};

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.78,
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
              decoration: const BoxDecoration(
                color: Color(0xFFF6F6F6),
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 60,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Filter',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'LOCATION TYPE',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildSegmentContainer(
                    children: [
                      _buildSegmentButton(
                        label: 'Station',
                        selected: tempLocationType == 'station',
                        onTap: () {
                          setModalState(() => tempLocationType = 'station');
                        },
                      ),
                      _buildSegmentButton(
                        label: 'E-Waste Bin',
                        selected: tempLocationType == 'bin',
                        onTap: () {
                          setModalState(() => tempLocationType = 'bin');
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'ACCESSIBILITY',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildSegmentContainer(
                    children: [
                      _buildSegmentButton(
                        label: 'Public',
                        selected: tempAccessibility == 'public',
                        onTap: () {
                          setModalState(() => tempAccessibility = 'public');
                        },
                      ),
                      _buildSegmentButton(
                        label: 'Private',
                        selected: tempAccessibility == 'private',
                        onTap: () {
                          setModalState(() => tempAccessibility = 'private');
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'RECYCLE CATEGORY',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _buildCategoryTile(
                            icon: Icons.recycling,
                            iconColor: Colors.blue,
                            title: 'Plastic',
                            selected: tempCategories.contains('plastic'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'plastic');
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.wine_bar_outlined,
                            iconColor: Colors.green,
                            title: 'Glass',
                            selected: tempCategories.contains('glass'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'glass');
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.precision_manufacturing_outlined,
                            iconColor: Colors.teal,
                            title: 'Metal',
                            selected: tempCategories.contains('metal'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'metal');
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.description_outlined,
                            iconColor: Colors.orange,
                            title: 'Paper and Cardboards',
                            selected: tempCategories.contains('paper and cardboards'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(
                                  tempCategories,
                                  'paper and cardboards',
                                );
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.restaurant_outlined,
                            iconColor: Colors.brown,
                            title: 'Food Waste',
                            selected: tempCategories.contains('food waste'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'food waste');
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.checkroom_outlined,
                            iconColor: Colors.purple,
                            title: 'Clothing',
                            selected: tempCategories.contains('clothing'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'clothing');
                              });
                            },
                          ),
                          _buildCategoryTile(
                            icon: Icons.devices_other_outlined,
                            iconColor: Colors.redAccent,
                            title: 'E-Waste',
                            selected: tempCategories.contains('e-waste'),
                            onTap: () {
                              setModalState(() {
                                _toggleSetValue(tempCategories, 'e-waste');
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _bottomActionButton(
                          label: 'Reset',
                          backgroundColor: const Color(0xFFE8ECEF),
                          textColor: Colors.black87,
                          onTap: () {
                            setModalState(() {
                              tempLocationType = 'all';
                              tempAccessibility = 'all';
                              tempCategories.clear();
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _bottomActionButton(
                          label: 'Apply',
                          backgroundColor: const Color(0xFF09A66D),
                          textColor: Colors.white,
                          onTap: () {
                            setState(() {
                              _selectedLocationType = tempLocationType;
                              _selectedAccessibility = tempAccessibility;
                              _selectedCategories
                                ..clear()
                                ..addAll(tempCategories);
                            });
                            _applyAllFiltersAndSearch();
                            Navigator.pop(context);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSegmentContainer({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFE9EDF1),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(children: children),
    );
  }

  Widget _buildSegmentButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF09A66D) : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFD7F5EA)
                    : const Color(0xFFE6EAED),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: selected
                      ? const Color(0xFF09A66D)
                      : Colors.transparent,
                  width: 1.4,
                ),
              ),
              child: selected
                  ? const Icon(Icons.check, size: 18, color: Color(0xFF09A66D))
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomActionButton({
    required String label,
    required Color backgroundColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          elevation: 3,
          shadowColor: const Color(0x2609A66D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        onPressed: onTap,
        child: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildMapOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5EE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: const Color(0xFF138A5E),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF9CA3AF),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleMapStyleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? const Color(0xFFEAF8F1) : const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: const Color(0xFF0E9F6E)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected
                    ? const Color(0xFF0E9F6E)
                    : const Color(0xFF9CA3AF),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator(bool isOpenNow) {
    if (isOpenNow) {
      return Flexible(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseAnimation.value,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF09A66D),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 5),
            const Flexible(
              child: Text(
                'Open',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF09A66D),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          const Flexible(
            child: Text(
              'Closed',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Colors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedPointCard() {
    final point = _selectedPoint;

    if (point == null) {
      return const SizedBox.shrink();
    }

    final name =
    (point['name'] ?? point['point_name'] ?? 'Unknown Location').toString();
    final type = (point['type'] ?? point['point_type'] ?? 'station').toString();
    final distanceKm = point['distance_km'] as double?;
    final imageUrl = (point['image_url'] ?? '').toString();
    final accessType = (point['access_type'] ?? point['accessibility'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    final isOpenNow = point['is_open_now'] == true;

    return SafeArea(
      top: false,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        elevation: 3,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: _openSelectedDetails,
          child: Container(
            padding: const EdgeInsets.all(12),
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
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: imageUrl.isNotEmpty
                          ? Image.network(
                        imageUrl,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, error, __) =>
                            _imagePlaceholderSmall(),
                      )
                          : _imagePlaceholderSmall(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F7F0),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _getTypeLabel(type).toUpperCase(),
                                  style: const TextStyle(
                                    color: Color(0xFF138A5E),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (accessType == 'private')
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFE2E2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'PRIVATE',
                                    style: TextStyle(
                                      color: Color(0xFFD15B5B),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: Colors.grey,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  distanceKm == null
                                      ? '-- km away'
                                      : '${distanceKm.toStringAsFixed(1)} km away',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildStatusIndicator(isOpenNow),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: const [
                              Icon(
                                Icons.info_outline,
                                size: 13,
                                color: Color(0xFF6B7280),
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Tap card to view details',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF6B7280),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (widget.selectionMode) ...[
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF09A66D),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pop(context, {
                                'id': point['id'],
                                'name': point['name'] ?? point['point_name'],
                                'address':
                                point['address'] ?? point['full_address'] ?? '',
                                'latitude': _getLatitude(point),
                                'longitude': _getLongitude(point),
                                'type': point['type'] ?? point['point_type'],
                                'image_url': point['image_url'],
                              });
                            },
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Use This Location',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ] else ...[
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFE8ECEF),
                              foregroundColor: Colors.black87,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            onPressed: _openSelectedDetails,
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'More Details',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 40,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF09A66D),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: () => _showMapOptionsSheet(point),
                          icon: const Icon(
                            Icons.navigation_outlined,
                            size: 15,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Directions',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _imagePlaceholderSmall() {
    return Container(
      width: 64,
      height: 64,
      color: const Color(0xFFE8ECEF),
      child: const Icon(Icons.image_outlined, color: Colors.grey),
    );
  }

  Widget _buildSearchSuggestionPanel() {
    if (_searchController.text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final items = _searchResults.take(8).toList();

    return Positioned(
      top: 104,
      left: 16,
      right: 16,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(maxHeight: 280),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: items.isEmpty
              ? const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'No matching recycle point found.',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          )
              : ListView.separated(
            shrinkWrap: true,
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                Divider(height: 1, color: Colors.grey.shade200),
            itemBuilder: (_, index) {
              final point = items[index];
              final name =
              (point['name'] ?? point['point_name'] ?? '').toString();
              final type =
              (point['type'] ?? point['point_type'] ?? 'station')
                  .toString();
              final distanceKm = point['distance_km'] as double?;
              final accessType =
              (point['access_type'] ?? point['accessibility'] ?? '')
                  .toString()
                  .toLowerCase();

              final isBin = _normalizeType(type.toLowerCase()) == 'bin';

              return ListTile(
                onTap: () async {
                  FocusScope.of(context).unfocus();
                  await _submitSearchKeyword(name);
                },
                leading: Icon(
                  isBin ? Icons.delete_outline : Icons.storefront_outlined,
                  color: const Color(0xFF09A66D),
                ),
                title: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${distanceKm == null ? '--' : distanceKm.toStringAsFixed(1)} km • ${_getTypeLabel(type)}',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: accessType == 'private'
                    ? const Text(
                  'PRIVATE',
                  style: TextStyle(
                    color: Color(0xFFD15B5B),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                )
                    : null,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopControls() {
    return Positioned(
      top: 44,
      left: 14,
      right: 14,
      child: Column(
        children: [
          Row(
            children: [
              _circleIconButton(
                icon: Icons.arrow_back_ios_new,
                onTap: () => Navigator.pop(context),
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
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _submitSearchKeyword,
                          decoration: const InputDecoration(
                            hintText: 'Search recycle points',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: Color(0xFF9CA3AF),
                              fontWeight: FontWeight.w500,
                            ),
                            border: InputBorder.none,
                            isCollapsed: true,
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF111827),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (_searchController.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _isSearching = false;
                              _searchResults = [];
                            });
                          },
                          child: const Icon(Icons.close, size: 18),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _circleIconButton(
                icon: Icons.tune,
                iconColor: const Color(0xFF09A66D),
                onTap: _showFilterBottomSheet,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _dropdownChip(
                onSelected: (value) async {
                  await _submitSearchKeyword(value);
                },
                items: _recentSearches,
              ),
              const SizedBox(width: 10),
              _simpleActionChip(
                label: 'Nearest',
                onTap: _showNearestPoint,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _circleIconButton({
    required IconData icon,
    Color iconColor = Colors.black87,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, color: iconColor, size: 20),
        ),
      ),
    );
  }

  Widget _dropdownChip({
    required List<String> items,
    required Future<void> Function(String value) onSelected,
  }) {
    return PopupMenuButton<String>(
      onSelected: (value) async {
        await onSelected(value);
      },
      itemBuilder: (_) {
        if (items.isEmpty) {
          return const [
            PopupMenuItem<String>(
              enabled: false,
              value: '',
              child: Text(
                'No recent search',
                style: TextStyle(fontSize: 14),
              ),
            ),
          ];
        }

        return items
            .map(
              (e) => PopupMenuItem<String>(
            value: e,
            child: Text(
              e,
              style: const TextStyle(fontSize: 14),
            ),
          ),
        )
            .toList();
      },
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF0E9E69),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: const [
            Icon(Icons.history, color: Colors.white, size: 16),
            SizedBox(width: 6),
            Text(
              'Recent',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _simpleActionChip({
    required String label,
    IconData icon = Icons.near_me_outlined,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 16, color: Colors.black54),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRightFloatingControls(bool shouldHideBottomContent) {
    return Positioned(
      right: 16,
      bottom: shouldHideBottomContent
          ? 24
          : (_selectedPoint != null ? 230 : 120),
      child: Column(
        children: [
          _mapFloatingButton(
            icon: Icons.layers_outlined,
            onTap: _showMapStyleSheet,
          ),
          const SizedBox(height: 12),
          _mapFloatingButton(
            icon: Icons.my_location,
            onTap: _moveToCurrentLocation,
          ),
          const SizedBox(height: 12),
          _mapFloatingButton(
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
          _mapFloatingButton(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter = _currentPosition == null
        ? const LatLng(5.4164, 100.3327)
        : LatLng(_currentPosition!.latitude, _currentPosition!.longitude);

    final bool shouldHideBottomContent =
        _searchController.text.trim().isNotEmpty ||
            MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F7),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: 15,
              onTap: (_, __) {
                FocusScope.of(context).unfocus();
                if (_searchController.text.trim().isNotEmpty) {
                  setState(() {
                    _isSearching = false;
                  });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _currentTileUrl(),
                subdomains: const ['a', 'b', 'c', 'd'],
              ),
              MarkerLayer(
                markers: _buildMapMarkers(),
              ),
            ],
          ),
          _buildTopControls(),
          _buildSearchSuggestionPanel(),
          _buildRightFloatingControls(shouldHideBottomContent),
          if (!shouldHideBottomContent && _selectedPoint != null)
            Positioned(
              left: 14,
              right: 14,
              bottom: 74,
              child: _buildSelectedPointCard(),
            ),
          if (!shouldHideBottomContent)
            Positioned(
              left: 14,
              bottom: 18,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                elevation: 3,
                child: InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: _openNearbyListPage,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Text(
                      '${_nearbyPoints.length} found nearby',
                      style: const TextStyle(
                        color: Color(0xFF158D70),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _mapFloatingButton({
    required IconData icon,
    required VoidCallback onTap,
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
          child: Icon(icon, color: const Color(0xFF0E9E69)),
        ),
      ),
    );
  }
}