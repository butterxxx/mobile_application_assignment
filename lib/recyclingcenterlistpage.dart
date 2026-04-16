import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_colors.dart';
import 'locationdetailspage.dart';

class RecyclingCenterListPage extends StatefulWidget {
  final String? area;

  const RecyclingCenterListPage({
    super.key,
    this.area,
  });

  @override
  State<RecyclingCenterListPage> createState() =>
      _RecyclingCenterListPageState();
}

class _RecyclingCenterListPageState extends State<RecyclingCenterListPage> {
  final _supabase = Supabase.instance.client;

  bool _isLoading = true;
  bool _isRefreshingLocation = false;

  String? _errorMessage;
  Position? _currentPosition;

  List<Map<String, dynamic>> _locations = [];

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  Future<void> _loadPage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _loadCurrentLocation();
      await _fetchLocations();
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
      _sortLocationsByDistance();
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
      debugPrint('Location service disabled');
      _currentPosition = null;
      return;
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      debugPrint('Location permission denied');
      _currentPosition = null;
      return;
    }

    _currentPosition = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  Future<void> _fetchLocations() async {
    dynamic query = _supabase
        .from('recycling_centers')
        .select()
        .eq('is_active', true)
        .eq('status', 'approved');

    if (widget.area != null && widget.area!.trim().isNotEmpty) {
      query = query.eq('area', widget.area!.trim());
    }

    final response = await query;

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

    _locations = mapped;
    _sortLocationsByDistance();
  }

  void _sortLocationsByDistance() {
    _locations.sort((a, b) {
      final aDistance = (a['distance_km'] as double?);
      final bDistance = (b['distance_km'] as double?);

      if (aDistance == null && bDistance == null) return 0;
      if (aDistance == null) return 1;
      if (bDistance == null) return -1;

      return aDistance.compareTo(bDistance);
    });

    if (mounted) {
      setState(() {});
    }
  }

  double? _getLatitude(Map<String, dynamic> item) {
    return _toDouble(item['latitude'] ?? item['lat']);
  }

  double? _getLongitude(Map<String, dynamic> item) {
    return _toDouble(item['longitude'] ?? item['lng']);
  }

  double? _calculateDistanceKm(double? latitude, double? longitude) {
    if (_currentPosition == null || latitude == null || longitude == null) {
      return null;
    }

    final distanceInMeters = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      latitude,
      longitude,
    );

    return distanceInMeters / 1000;
  }

  List<String> _toStringList(dynamic value) {
    if (value == null) return [];

    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    return [];
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return double.tryParse(value.toString());
  }

  bool _isTodayClosed(List<String> closedDays) {
    final todayName = _getTodayName();
    final normalized = closedDays.map((e) => e.toLowerCase().trim()).toList();
    return normalized.contains(todayName);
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

  String _formatDistance(double? distanceKm) {
    if (distanceKm == null) return 'Distance unavailable';

    if (distanceKm < 1) {
      return '${(distanceKm * 1000).round()} m away';
    }

    return '${distanceKm.toStringAsFixed(1)} km away';
  }

  String _formatOperatingText(Map<String, dynamic> item) {
    final openTime = (item['open_time'] ?? '').toString();
    final closeTime = (item['close_time'] ?? '').toString();
    final closedDays = _toStringList(item['closed_days']);

    if (_isTodayClosed(closedDays)) {
      return 'Closed today';
    }

    if (openTime.isEmpty || closeTime.isEmpty) {
      return 'Hours unavailable';
    }

    if (openTime == '00:00' && (closeTime == '23:59' || closeTime == '24:00')) {
      return 'Open 24 hours';
    }

    return '$openTime - $closeTime';
  }

  String _getTypeLabel(String type) {
    switch (type.toLowerCase()) {
      case 'recycle_bin':
        return 'Recycle Bin';
      case 'station':
        return 'Recycling Station';
      default:
        return 'Recycling Point';
    }
  }

  IconData _getTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'recycle_bin':
        return Icons.delete_outline;
      case 'station':
        return Icons.recycling;
      default:
        return Icons.location_on_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pageTitle = widget.area == null || widget.area!.trim().isEmpty
        ? 'Recycling Centers'
        : widget.area!.trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        centerTitle: true,
        title: Text(
          pageTitle,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _isRefreshingLocation ? null : _refreshLocationAndResort,
            icon: _isRefreshingLocation
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.my_location_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadPage,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(
            Icons.error_outline,
            size: 52,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 16),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              color: Color(0xFF4B5563),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: ElevatedButton(
              onPressed: _loadPage,
              child: const Text('Try Again'),
            ),
          ),
        ],
      );
    }

    if (_locations.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          SizedBox(height: 80),
          Icon(
            Icons.location_off_outlined,
            size: 52,
            color: Color(0xFF9CA3AF),
          ),
          SizedBox(height: 16),
          Text(
            'No recycling centers found.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: Color(0xFF4B5563),
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      itemCount: _locations.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final item = _locations[index];
        return _buildLocationCard(item);
      },
    );
  }

  Widget _buildLocationCard(Map<String, dynamic> item) {
    final name = (item['name'] ?? 'Unknown Location').toString();
    final address = (item['address'] ?? 'No address available').toString();
    final type = (item['type'] ?? 'station').toString().toLowerCase();
    final imageUrl = (item['image_url'] ?? '').toString();
    final distanceKm = item['distance_km'] as double?;
    final isOpenNow = item['is_open_now'] == true;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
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
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: imageUrl.isNotEmpty
                  ? Image.network(
                imageUrl,
                height: 170,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _imageFallback(),
              )
                  : _imageFallback(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF111827),
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isOpenNow
                              ? const Color(0xFFE7F6EE)
                              : const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isOpenNow ? 'OPEN' : 'CLOSED',
                          style: TextStyle(
                            color: isOpenNow
                                ? const Color(0xFF178A57)
                                : const Color(0xFFDC2626),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        _getTypeIcon(type),
                        size: 16,
                        color: AppColors.primaryGreen,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _getTypeLabel(type),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.primaryGreen,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        '•',
                        style: TextStyle(color: Color(0xFF9CA3AF)),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _formatDistance(distanceKm),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF4B5563),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.access_time_outlined,
                        size: 16,
                        color: Color(0xFF6B7280),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _formatOperatingText(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w600,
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

  Widget _imageFallback() {
    return Container(
      height: 170,
      width: double.infinity,
      color: const Color(0xFFE5E7EB),
      child: const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          size: 38,
          color: Color(0xFF6B7280),
        ),
      ),
    );
  }
}