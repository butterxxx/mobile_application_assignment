import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'locationdetailspage.dart';
import 'newrecyclepointpage.dart';

class RecyclingCenterListPage extends StatefulWidget {
  final List<Map<String, dynamic>> nearbyPoints;
  final double? currentLatitude;
  final double? currentLongitude;

  const RecyclingCenterListPage({
    super.key,
    required this.nearbyPoints,
    this.currentLatitude,
    this.currentLongitude,
  });

  @override
  State<RecyclingCenterListPage> createState() =>
      _RecyclingCenterListPageState();
}

class _RecyclingCenterListPageState extends State<RecyclingCenterListPage> {
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = true;
  bool _isRefreshingLocation = false;
  bool _showOpenOnly = false;
  bool _showPublicOnly = false;
  bool _showScrollToTopButton = false;

  String? _errorMessage;
  Position? _currentPosition;
  String _areaName = 'Your Area';

  List<Map<String, dynamic>> _locations = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _prepareLocations();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    final shouldShow = _scrollController.offset > 220;

    if (shouldShow != _showScrollToTopButton && mounted) {
      setState(() {
        _showScrollToTopButton = shouldShow;
      });
    }
  }

  Future<void> _scrollToTop() async {
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  Future<void> _prepareLocations() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _loadCurrentLocation();

      if (_currentPosition == null &&
          widget.currentLatitude != null &&
          widget.currentLongitude != null) {
        _currentPosition = Position(
          longitude: widget.currentLongitude!,
          latitude: widget.currentLatitude!,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
          floor: null,
          isMocked: false,
        );
      }

      await _getAreaName();
      _applyFiltersAndSort();
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load recycling centers: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _refreshLocationAndResort() async {
    setState(() {
      _isRefreshingLocation = true;
    });

    try {
      await _loadCurrentLocation();

      if (_currentPosition == null &&
          widget.currentLatitude != null &&
          widget.currentLongitude != null) {
        _currentPosition = Position(
          longitude: widget.currentLongitude!,
          latitude: widget.currentLatitude!,
          timestamp: DateTime.now(),
          accuracy: 0,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
          floor: null,
          isMocked: false,
        );
      }

      await _getAreaName();
      _applyFiltersAndSort();
    } catch (e) {
      debugPrint('Refresh location error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingLocation = false;
        });
      }
    }
  }

  Future<void> _loadCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _currentPosition = null;
      return;
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _currentPosition = null;
      return;
    }

    _currentPosition = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  Future<void> _getAreaName() async {
    if (_currentPosition == null) {
      if (mounted) {
        setState(() {
          _areaName = 'Your Area';
        });
      }
      return;
    }

    try {
      final placemarks = await placemarkFromCoordinates(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
      );

      if (placemarks.isEmpty) {
        if (mounted) {
          setState(() {
            _areaName = 'Your Area';
          });
        }
        return;
      }

      final place = placemarks.first;

      final candidates = [
        place.subLocality,
        place.locality,
        place.subAdministrativeArea,
        place.administrativeArea,
      ];

      String finalArea = 'Your Area';

      for (final value in candidates) {
        final text = value?.trim();
        if (text != null && text.isNotEmpty) {
          finalArea = text;
          break;
        }
      }

      if (mounted) {
        setState(() {
          _areaName = finalArea;
        });
      }
    } catch (e) {
      debugPrint('Area detect error: $e');
      if (mounted) {
        setState(() {
          _areaName = 'Your Area';
        });
      }
    }
  }

  void _applyFiltersAndSort() {
    final rawList = List<Map<String, dynamic>>.from(widget.nearbyPoints);

    final mapped = rawList.map((item) {
      final latitude = _getLatitude(item);
      final longitude = _getLongitude(item);

      double? distanceKm = (item['distance_km'] is num)
          ? (item['distance_km'] as num).toDouble()
          : null;

      distanceKm ??= _calculateDistanceKm(latitude, longitude);

      bool isOpenNow = item['is_open_now'] == true;

      if (item['is_open_now'] == null) {
        final openTime = (item['open_time'] ?? '').toString();
        final closeTime = (item['close_time'] ?? '').toString();
        final closedDays = _toStringList(item['closed_days']);

        final isClosedToday = _isTodayClosed(closedDays);
        isOpenNow = !isClosedToday && _isOpenNow(openTime, closeTime);
      }

      return {
        ...item,
        'distance_km': distanceKm,
        'is_open_now': isOpenNow,
      };
    }).toList();

    mapped.sort((a, b) {
      final aDistance = a['distance_km'] as double?;
      final bDistance = b['distance_km'] as double?;

      if (aDistance == null && bDistance == null) {
        final aName = (a['name'] ?? a['point_name'] ?? '')
            .toString()
            .toLowerCase()
            .trim();
        final bName = (b['name'] ?? b['point_name'] ?? '')
            .toString()
            .toLowerCase()
            .trim();
        return aName.compareTo(bName);
      }

      if (aDistance == null) return 1;
      if (bDistance == null) return -1;

      final distanceCompare = aDistance.compareTo(bDistance);
      if (distanceCompare != 0) return distanceCompare;

      final aName = (a['name'] ?? a['point_name'] ?? '')
          .toString()
          .toLowerCase()
          .trim();
      final bName = (b['name'] ?? b['point_name'] ?? '')
          .toString()
          .toLowerCase()
          .trim();
      return aName.compareTo(bName);
    });

    final filtered = mapped.where((item) {
      final isOpen = item['is_open_now'] == true;

      final accessType = (item['access_type'] ?? item['accessibility'] ?? 'public')
          .toString()
          .toLowerCase()
          .trim();

      final isPublic = accessType != 'private';

      if (_showOpenOnly && !_showPublicOnly) {
        return isOpen;
      }

      if (!_showOpenOnly && _showPublicOnly) {
        return isPublic;
      }

      if (_showOpenOnly && _showPublicOnly) {
        return isOpen && isPublic;
      }

      return true;
    }).toList();

    setState(() {
      _locations = filtered;
    });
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

    return [];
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

  Future<void> _openGoogleMaps(double? lat, double? lng) async {
    if (lat == null || lng == null) return;

    final googleMapsUrl =
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng';
    final uri = Uri.parse(googleMapsUrl);

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch Google Maps';
    }
  }

  Future<void> _openWaze(double? lat, double? lng) async {
    if (lat == null || lng == null) return;

    final wazeUrl = 'https://waze.com/ul?ll=$lat,$lng&navigate=yes';
    final uri = Uri.parse(wazeUrl);

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch Waze';
    }
  }

  Future<void> _showMapOptionsSheet(Map<String, dynamic> item) async {
    final lat = _getLatitude(item);
    final lng = _getLongitude(item);

    if (lat == null || lng == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location coordinate not available'),
        ),
      );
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
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(28),
            ),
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
                    fontSize: 18,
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
                        fontSize: 16,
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

  String _getTypeTopLabel(String type) {
    switch (type.toLowerCase()) {
      case 'recycle_bin':
      case 'bin':
        return 'BIN';
      case 'station':
        return 'STATION';
      default:
        return 'POINT';
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F8FA),
        elevation: 0,
        centerTitle: false,
        titleSpacing: 8,
        leadingWidth: rw(48),
        leading: IconButton(
          padding: EdgeInsets.only(left: rw(8)),
          icon: Container(
            width: rw(38),
            height: rw(38),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: rw(18),
              color: const Color(0xFF111827),
            ),
          ),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Text(
          'Recycle Points',
          style: TextStyle(
            color: const Color(0xFF111827),
            fontWeight: FontWeight.w800,
            fontSize: rf(22),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _prepareLocations,
        child: _buildBody(scale),
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_showScrollToTopButton) ...[
            FloatingActionButton(
              heroTag: 'scrollToTopBtn',
              mini: true,
              backgroundColor: Colors.white,
              elevation: 2,
              onPressed: _scrollToTop,
              child: const Icon(
                Icons.keyboard_arrow_up_rounded,
                color: Color(0xFF0E9F6E),
                size: 28,
              ),
            ),
            const SizedBox(height: 12),
          ],
          FloatingActionButton(
            heroTag: 'addRecyclePointBtn',
            backgroundColor: const Color(0xFF0E9F6E),
            elevation: 2,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NewRecyclePointPage(),
                ),
              );
            },
            child: const Icon(
              Icons.add,
              color: Colors.white,
              size: 34,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(rw(24)),
        children: [
          SizedBox(height: rw(80)),
          const Icon(
            Icons.error_outline,
            size: 52,
            color: Colors.redAccent,
          ),
          SizedBox(height: rw(16)),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: rf(15),
              color: const Color(0xFF4B5563),
            ),
          ),
          SizedBox(height: rw(20)),
          Center(
            child: ElevatedButton(
              onPressed: _prepareLocations,
              child: const Text('Try Again'),
            ),
          ),
        ],
      );
    }

    if (_locations.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(rw(24)),
        children: [
          SizedBox(height: rw(8)),
          Text(
            'Nearby in $_areaName',
            style: TextStyle(
              fontSize: rf(19),
              fontWeight: FontWeight.w800,
              color: const Color(0xFF111827),
            ),
          ),
          SizedBox(height: rw(12)),
          _buildFilterRow(scale),
          SizedBox(height: rw(14)),
          Text(
            '0 Result Found',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0E9F6E),
            ),
          ),
          SizedBox(height: rw(80)),
          const Icon(
            Icons.location_off_outlined,
            size: 52,
            color: Color(0xFF9CA3AF),
          ),
          SizedBox(height: rw(16)),
          Text(
            'No recycling centers found.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: rf(15),
              color: const Color(0xFF4B5563),
            ),
          ),
        ],
      );
    }

    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(rw(16), rw(8), rw(16), rw(24)),
      children: [
        Text(
          'Nearby in $_areaName',
          style: TextStyle(
            fontSize: rf(19),
            fontWeight: FontWeight.w800,
            color: const Color(0xFF111827),
            height: 1.2,
          ),
        ),
        SizedBox(height: rw(12)),
        _buildFilterRow(scale),
        SizedBox(height: rw(14)),
        Text(
          '${_locations.length} Result Found',
          style: TextStyle(
            fontSize: rf(15),
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0E9F6E),
          ),
        ),
        SizedBox(height: rw(14)),
        ..._locations.map(
              (item) => Padding(
            padding: EdgeInsets.only(bottom: rw(14)),
            child: _buildLocationCard(item, scale),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterRow(double scale) {
    double rw(double value) => value * scale;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildFilterChip(
            label: 'All',
            selected: !_showOpenOnly && !_showPublicOnly,
            onTap: () {
              setState(() {
                _showOpenOnly = false;
                _showPublicOnly = false;
              });
              _applyFiltersAndSort();
            },
            scale: scale,
          ),
          SizedBox(width: rw(10)),
          _buildFilterChip(
            label: 'Open Now',
            selected: _showOpenOnly,
            icon: Icons.access_time_rounded,
            onTap: () {
              setState(() {
                _showOpenOnly = !_showOpenOnly;
              });
              _applyFiltersAndSort();
            },
            scale: scale,
          ),
          SizedBox(width: rw(10)),
          _buildFilterChip(
            label: 'Public',
            selected: _showPublicOnly,
            icon: Icons.public,
            onTap: () {
              setState(() {
                _showPublicOnly = !_showPublicOnly;
              });
              _applyFiltersAndSort();
            },
            scale: scale,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required double scale,
    IconData? icon,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: EdgeInsets.symmetric(horizontal: rw(16), vertical: rw(11)),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE8F7F0) : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? const Color(0xFF0E9F6E)
                  : const Color(0xFFE5E7EB),
              width: 1.2,
            ),
            boxShadow: selected
                ? const [
              BoxShadow(
                color: Color(0x140E9F6E),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ]
                : [],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: rw(16),
                  color: selected
                      ? const Color(0xFF0E9F6E)
                      : const Color(0xFF6B7280),
                ),
                SizedBox(width: rw(6)),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: rf(14),
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? const Color(0xFF0E8A61)
                      : const Color(0xFF4B5563),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationCard(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final name =
    (item['name'] ?? item['point_name'] ?? 'Unknown Location').toString();

    final address =
    (item['address'] ?? item['location_name'] ?? 'No address available')
        .toString();

    final type =
    (item['type'] ?? item['point_type'] ?? 'station').toString().toLowerCase();

    final imageUrl = (item['image_url'] ?? '').toString();

    final distanceKm = item['distance_km'] as double?;
    final isOpenNow = item['is_open_now'] == true;

    final materials = _toStringList(item['materials'] ?? item['categories']);
    final visibleMaterials = materials.take(3).toList();
    final hasMoreMaterials = materials.length > 3;

    final accessType = (item['access_type'] ?? item['accessibility'] ?? '')
        .toString()
        .toLowerCase()
        .trim();

    final isBin = type == 'recycle_bin' || type == 'bin';

    return InkWell(
      borderRadius: BorderRadius.circular(rw(24)),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LocationDetailsPage(location: item),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(24)),
          border: Border.all(color: const Color(0xFFDDE5E1)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(rw(24)),
                  ),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                    imageUrl,
                    height: rw(215),
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _imageFallback(scale),
                  )
                      : _imageFallback(scale),
                ),
                Positioned(
                  top: rw(14),
                  right: rw(14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTopBadge(
                        label: _getTypeTopLabel(type),
                        color: const Color(0xFF21E84F),
                        icon: isBin
                            ? Icons.delete_outline
                            : Icons.storefront_outlined,
                        scale: scale,
                      ),
                      SizedBox(width: rw(8)),
                      _buildTopBadge(
                        label: accessType == 'private' ? 'PRIVATE' : 'PUBLIC',
                        color: accessType == 'private'
                            ? const Color(0xFFE74C3C)
                            : const Color(0xFF12733F),
                        scale: scale,
                      ),
                      SizedBox(width: rw(8)),
                      isOpenNow
                          ? _buildTopBadge(
                        label: 'OPEN',
                        color: const Color(0xFF21E84F),
                        isOpen: true,
                        scale: scale,
                      )
                          : _buildTopBadge(
                        label: 'CLOSED',
                        color: const Color(0xFFE74C3C),
                        isClosed: true,
                        scale: scale,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(rw(18), rw(18), rw(18), rw(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: rf(17),
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                            height: 1.35,
                          ),
                        ),
                      ),
                      SizedBox(width: rw(10)),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: rw(18),
                            color: const Color(0xFF0F8B57),
                          ),
                          SizedBox(width: rw(2)),
                          Text(
                            distanceKm == null
                                ? '-- km'
                                : '${distanceKm.toStringAsFixed(2)} km',
                            style: TextStyle(
                              fontSize: rf(14),
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F8B57),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: rw(10)),
                  Text(
                    address,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(13),
                      color: const Color(0xFF667085),
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: rw(16)),
                  Wrap(
                    spacing: rw(8),
                    runSpacing: rw(8),
                    children: [
                      ...visibleMaterials.map((material) {
                        return _buildMaterialChip(material, scale);
                      }),
                      if (hasMoreMaterials)
                        _buildGreyChip('View more', scale),
                    ],
                  ),
                  SizedBox(height: rw(20)),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: rw(52),
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      LocationDetailsPage(location: item),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              elevation: 0,
                              backgroundColor: const Color(0xFF0E9F6E),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(rw(28)),
                              ),
                            ),
                            child: Text(
                              'More Details',
                              style: TextStyle(
                                fontSize: rf(17),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: rw(12)),
                      GestureDetector(
                        onTap: () {
                          _showMapOptionsSheet(item);
                        },
                        child: Container(
                          width: rw(52),
                          height: rw(52),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5EE),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFB7D8C3),
                            ),
                          ),
                          child: Icon(
                            Icons.navigation_outlined,
                            color: const Color(0xFF138A5E),
                            size: rw(26),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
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
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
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

  Widget _buildTopBadge({
    required String label,
    required Color color,
    required double scale,
    IconData? icon,
    bool isOpen = false,
    bool isClosed = false,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    double horizontal = rw(13);
    double vertical = rw(7);
    double fontSize = rf(12);

    if (isOpen) {
      horizontal = rw(16);
      vertical = rw(8);
      fontSize = rf(12);
    }

    if (isClosed) {
      horizontal = rw(11);
      vertical = rw(6);
      fontSize = rf(11);
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isOpen) ...[
            Container(
              width: rw(9),
              height: rw(9),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: rw(6)),
          ] else if (icon != null) ...[
            Icon(
              icon,
              size: rw(14),
              color: Colors.white,
            ),
            SizedBox(width: rw(4)),
          ],
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaterialChip(String material, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    IconData icon;

    switch (material.toLowerCase()) {
      case 'plastic':
        icon = Icons.recycling;
        break;
      case 'paper':
        icon = Icons.description_outlined;
        break;
      case 'glass':
        icon = Icons.wine_bar_outlined;
        break;
      case 'metal':
        icon = Icons.precision_manufacturing_outlined;
        break;
      default:
        icon = Icons.category_outlined;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(12), vertical: rw(9)),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(rw(20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: rw(18), color: const Color(0xFF4B5563)),
          SizedBox(width: rw(5)),
          Text(
            material,
            style: TextStyle(
              fontSize: rf(14),
              color: const Color(0xFF475467),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGreyChip(String label, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(14), vertical: rw(9)),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(rw(20)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: rf(14),
          color: const Color(0xFF475467),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _imageFallback(double scale) {
    double rw(double value) => value * scale;

    return Container(
      height: rw(215),
      width: double.infinity,
      color: const Color(0xFFE5E7EB),
      child: Icon(
        Icons.image_not_supported_outlined,
        size: rw(40),
        color: const Color(0xFF6B7280),
      ),
    );
  }
}