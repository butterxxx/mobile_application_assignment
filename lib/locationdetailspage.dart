import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../utils/app_colors.dart';

class LocationDetailsPage extends StatefulWidget {
  final Map<String, dynamic> location;

  const LocationDetailsPage({
    super.key,
    required this.location,
  });

  @override
  State<LocationDetailsPage> createState() => _LocationDetailsPageState();
}

class _LocationDetailsPageState extends State<LocationDetailsPage> {
  double? _distanceKm;
  bool _isLoadingDistance = true;

  @override
  void initState() {
    super.initState();
    _loadDistance();
  }

  Future<void> _loadDistance() async {
    try {
      final latitude = _toDouble(
        widget.location['latitude'] ?? widget.location['lat'],
      );
      final longitude = _toDouble(
        widget.location['longitude'] ?? widget.location['lng'],
      );

      if (latitude == null || longitude == null) {
        if (!mounted) return;
        setState(() {
          _distanceKm = null;
          _isLoadingDistance = false;
        });
        return;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _distanceKm = null;
          _isLoadingDistance = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _distanceKm = null;
          _isLoadingDistance = false;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final distanceInMeters = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        latitude,
        longitude,
      );

      if (!mounted) return;
      setState(() {
        _distanceKm = distanceInMeters / 1000;
        _isLoadingDistance = false;
      });
    } catch (e) {
      debugPrint('Error loading distance: $e');

      if (!mounted) return;
      setState(() {
        _distanceKm = null;
        _isLoadingDistance = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = (widget.location['type'] ?? 'station')
        .toString()
        .toLowerCase();
    final name = (widget.location['name'] ?? 'Unknown Location').toString();
    final imageUrl = (widget.location['image_url'] ?? '').toString();
    final address =
    (widget.location['address'] ?? 'No address available').toString();
    final email =
    (widget.location['email'] ?? 'recyclehub@gmail.com').toString();
    final phone = (widget.location['phone'] ?? '012-3456789').toString();
    final materials = _toStringList(widget.location['materials']);
    final accessType = (widget.location['access_type'] ?? '')
        .toString()
        .toLowerCase()
        .trim();

    final latitude = _toDouble(
      widget.location['latitude'] ?? widget.location['lat'],
    );
    final longitude = _toDouble(
      widget.location['longitude'] ?? widget.location['lng'],
    );

    final openTime = (widget.location['open_time'] ?? '').toString();
    final closeTime = (widget.location['close_time'] ?? '').toString();
    final closedDays = _toStringList(widget.location['closed_days']);

    final isClosedToday = _isTodayClosed(closedDays);
    final isOpenNow = !isClosedToday && _isOpenNow(openTime, closeTime);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildTopBar(context),
              _buildImageSection(imageUrl: imageUrl),
              _buildContentCard(
                context,
                name: name,
                type: type,
                accessType: accessType,
                email: email,
                phone: phone,
                materials: materials,
                address: address,
                latitude: latitude,
                longitude: longitude,
                openTime: openTime,
                closeTime: closeTime,
                closedDays: closedDays,
                isOpenNow: isOpenNow,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          height: 54,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            onPressed: () =>
                _showMapOptionsSheet(latitude, longitude, address),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.near_me_outlined),
                SizedBox(width: 8),
                Text(
                  'Get Directions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Padding(
      padding: EdgeInsets.fromLTRB(rw(16), rw(8), rw(16), rw(10)),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(rw(24)),
            onTap: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
            child: Container(
              width: rw(42),
              height: rw(42),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Icon(
                Icons.arrow_back_ios_new,
                size: rw(18),
                color: Colors.black87,
              ),
            ),
          ),
          SizedBox(width: rw(12)),
          Expanded(
            child: Text(
              'Location Details',
              style: TextStyle(
                fontSize: rf(20),
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageSection({
    required String imageUrl,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: imageUrl.isNotEmpty
            ? Image.network(
          imageUrl,
          height: 190,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _imageFallback(),
        )
            : _imageFallback(),
      ),
    );
  }

  Widget _buildContentCard(
      BuildContext context, {
        required String name,
        required String type,
        required String accessType,
        required String email,
        required String phone,
        required List<String> materials,
        required String address,
        required double? latitude,
        required double? longitude,
        required String openTime,
        required String closeTime,
        required List<String> closedDays,
        required bool isOpenNow,
      }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final isPrivate = accessType == 'private';

    return Padding(
      padding: EdgeInsets.fromLTRB(rw(16), rw(16), rw(16), 0),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(rw(18)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.035),
              blurRadius: rw(12),
              offset: Offset(0, rw(4)),
            ),
          ],
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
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
                      fontSize: rf(16),
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1E293B),
                      height: 1.2,
                    ),
                  ),
                ),
                SizedBox(width: rw(12)),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(12),
                    vertical: rw(6),
                  ),
                  decoration: BoxDecoration(
                    color: isOpenNow
                        ? const Color(0xFFE7F6EE)
                        : const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(rw(18)),
                  ),
                  child: Text(
                    isOpenNow ? 'OPEN' : 'CLOSED',
                    style: TextStyle(
                      color: isOpenNow
                          ? const Color(0xFF178A57)
                          : const Color(0xFFDC2626),
                      fontSize: rf(10.5),
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(10)),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.primaryGreen,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _getDistanceText(),
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: const Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: rw(6)),
                  const Text(
                    '•',
                    style: TextStyle(color: Color(0xFF9CA3AF)),
                  ),
                  SizedBox(width: rw(6)),
                  Text(
                    _getTypeLabel(type),
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: AppColors.primaryGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: rw(6)),
                  const Text(
                    '•',
                    style: TextStyle(color: Color(0xFF9CA3AF)),
                  ),
                  SizedBox(width: rw(6)),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: rw(8),
                      vertical: rw(3),
                    ),
                    decoration: BoxDecoration(
                      color: isPrivate
                          ? const Color(0xFFFDECEC)
                          : const Color(0xFFE7F6EE),
                      borderRadius: BorderRadius.circular(rw(12)),
                    ),
                    child: Text(
                      isPrivate ? 'PRIVATE' : 'PUBLIC',
                      style: TextStyle(
                        fontSize: rf(10),
                        fontWeight: FontWeight.w800,
                        color: isPrivate
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF178A57),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(18)),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    context,
                    icon: Icons.call_outlined,
                    label: 'Call',
                    onTap: () => _callPhone(phone),
                  ),
                ),
                SizedBox(width: rw(12)),
                Expanded(
                  child: _actionButton(
                    context,
                    icon: Icons.email_outlined,
                    label: 'Email',
                    onTap: () => _sendEmail(email),
                  ),
                ),
                SizedBox(width: rw(12)),
                Expanded(
                  child: _actionButton(
                    context,
                    icon: Icons.share_outlined,
                    label: 'Share',
                    onTap: () => _shareLocation(address, latitude, longitude),
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(18)),
            _infoSectionTitle(context, 'Contact Info'),
            SizedBox(height: rw(12)),
            _contactRow(context, Icons.alternate_email, email),
            SizedBox(height: rw(10)),
            _contactRow(context, Icons.call_outlined, phone),
            SizedBox(height: rw(22)),
            _infoSectionTitle(context, 'Recycle Categories'),
            SizedBox(height: rw(14)),
            Wrap(
              spacing: rw(14),
              runSpacing: rw(14),
              children: materials.isEmpty
                  ? [_categoryItem(context, 'General', Icons.recycling)]
                  : materials
                  .map((m) => _categoryItem(context, m, _getMaterialIcon(m)))
                  .toList(),
            ),
            SizedBox(height: rw(26)),
            _infoSectionTitle(context, 'Operating Hours'),
            SizedBox(height: rw(14)),
            ..._buildOperatingHours(
              context,
              openTime: openTime,
              closeTime: closeTime,
              closedDays: closedDays,
            ),
            SizedBox(height: rw(26)),
            _infoSectionTitle(context, 'Location'),
            SizedBox(height: rw(14)),
            Container(
              padding: EdgeInsets.all(rw(14)),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F6F8),
                borderRadius: BorderRadius.circular(rw(18)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: AppColors.primaryGreen,
                  ),
                  SizedBox(width: rw(8)),
                  Expanded(
                    child: Text(
                      address,
                      style: TextStyle(
                        fontSize: rf(12),
                        color: const Color(0xFF4B5563),
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(16)),
            ClipRRect(
              borderRadius: BorderRadius.circular(rw(18)),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _showMapOptionsSheet(latitude, longitude, address),
                  child: Stack(
                    children: [
                      SizedBox(
                        height: rw(150),
                        width: double.infinity,
                        child: (latitude != null && longitude != null)
                            ? IgnorePointer(
                          child: FlutterMap(
                            options: MapOptions(
                              initialCenter: LatLng(latitude, longitude),
                              initialZoom: 16,
                            ),
                            children: [
                              TileLayer(
                                urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName:
                                'com.example.recyclehub',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(latitude, longitude),
                                    width: rw(34),
                                    height: rw(34),
                                    child: Icon(
                                      Icons.location_pin,
                                      size: rw(34),
                                      color: isPrivate
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFF0E9F6E),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        )
                            : Container(
                          color: const Color(0xFFE5E7EB),
                          child: const Center(
                            child: Icon(
                              Icons.map_outlined,
                              size: 42,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: rw(10),
                        right: rw(10),
                        child: IgnorePointer(
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: rw(10),
                              vertical: rw(6),
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(rw(14)),
                            ),
                            child: Text(
                              'Tap to open',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: rf(10.5),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          color: Colors.transparent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: rw(6)),
          ],
        ),
      ),
    );
  }

  Widget _imageFallback() {
    return Container(
      height: 190,
      width: double.infinity,
      color: const Color(0xFFE5E7EB),
      child: const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          size: 40,
          color: Color(0xFF6B7280),
        ),
      ),
    );
  }

  Widget _infoSectionTitle(BuildContext context, String text) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);
    double rf(double value) => value * scale;

    return Text(
      text,
      style: TextStyle(
        fontSize: rf(14),
        fontWeight: FontWeight.w800,
        color: const Color(0xFF1E293B),
      ),
    );
  }

  Widget _actionButton(
      BuildContext context, {
        required IconData icon,
        required String label,
        required VoidCallback onTap,
      }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return InkWell(
      borderRadius: BorderRadius.circular(rw(18)),
      onTap: onTap,
      child: Container(
        height: rw(72),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F5F7),
          borderRadius: BorderRadius.circular(rw(18)),
          border: Border.all(color: const Color(0xFFEAEFF4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.darkGreen, size: rw(20)),
            SizedBox(height: rw(6)),
            Text(
              label,
              style: TextStyle(
                fontSize: rf(12),
                color: const Color(0xFF374151),
                fontWeight: FontWeight.w600,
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

  Widget _contactRow(BuildContext context, IconData icon, String value) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Row(
      children: [
        Icon(icon, size: rw(17), color: const Color(0xFF6B7280)),
        SizedBox(width: rw(10)),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: rf(12),
              color: const Color(0xFF4B5563),
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _categoryItem(BuildContext context, String text, IconData icon) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return SizedBox(
      width: rw(78),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: rw(54),
            height: rw(54),
            decoration: const BoxDecoration(
              color: Color(0xFFE8F5EE),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: AppColors.primaryGreen,
              size: rw(24),
            ),
          ),
          SizedBox(height: rw(8)),
          Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: rf(11),
              color: const Color(0xFF374151),
              fontWeight: FontWeight.w500,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildOperatingHours(
      BuildContext context, {
        required String openTime,
        required String closeTime,
        required List<String> closedDays,
      }) {
    final todayName = _getTodayName();
    final normalizedClosedDays =
    closedDays.map((e) => e.toLowerCase().trim()).toList();

    final days = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];

    final widgets = <Widget>[];

    for (int i = 0; i < days.length; i++) {
      final day = days[i];
      final isClosed = normalizedClosedDays.contains(day);
      final isToday = day == todayName;

      widgets.add(
        _hoursRow(
          context,
          _capitalize(day),
          isClosed
              ? 'Closed'
              : (openTime.isNotEmpty && closeTime.isNotEmpty
              ? _formatTimeRange(openTime, closeTime)
              : 'Unavailable'),
          isHighlight: isToday,
          isClosed: isClosed,
        ),
      );

      if (i != days.length - 1) {
        widgets.add(const SizedBox(height: 10));
      }
    }

    return widgets;
  }

  Widget _hoursRow(
      BuildContext context,
      String day,
      String time, {
        bool isHighlight = false,
        bool isClosed = false,
      }) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);
    double rf(double value) => value * scale;

    final Color color;

    if (isHighlight) {
      color = isClosed ? const Color(0xFFDC2626) : AppColors.primaryGreen;
    } else {
      color = const Color(0xFF374151);
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            day,
            style: TextStyle(
              fontSize: rf(12.5),
              fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
        Text(
          time,
          style: TextStyle(
            fontSize: rf(12.5),
            fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  IconData _getMaterialIcon(String text) {
    final lower = text.toLowerCase();

      if (lower.contains('plastic')) return Icons.recycling;
      if (lower.contains('paper and cardboards')) return Icons.description_outlined;
      if (lower.contains('glass')) return Icons.wine_bar_outlined;
      if (lower.contains('metal')) return Icons.hardware_outlined;

      if (lower.contains('ewaste') || lower.contains('e-waste')) {
        return Icons.devices_other_outlined;
      }

      if (lower.contains('food')) {
        return Icons.restaurant_outlined;
      }

      if (lower.contains('clothing') || lower.contains('cloth')) {
        return Icons.checkroom_outlined;
      }

      return Icons.eco_outlined;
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

  String _getDistanceText() {
    if (_isLoadingDistance) return 'Calculating distance...';
    if (_distanceKm == null) return 'Distance unavailable';

    if (_distanceKm! < 1) {
      return '${(_distanceKm! * 1000).round()} m away';
    }

    return '${_distanceKm!.toStringAsFixed(1)} km away';
  }

  bool _isOpenNow(String openTime, String closeTime) {
    final now = DateTime.now();

    final open = _parseTimeToMinutes(openTime);
    final close = _parseTimeToMinutes(closeTime);

    if (open == null || close == null) return false;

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

  bool _isTodayClosed(List<String> closedDays) {
    final todayName = _getTodayName();
    return closedDays.map((e) => e.toLowerCase().trim()).contains(todayName);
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

  String _capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }

  String _formatTimeRange(String openTime, String closeTime) {
    if (openTime == '00:00' && (closeTime == '23:59' || closeTime == '24:00')) {
      return '24 Hours';
    }
    return '$openTime - $closeTime';
  }

  Future<void> _openGoogleMaps(double? lat, double? lng, String address) async {
    Uri uri;

    if (lat != null && lng != null) {
      uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
      );
    } else {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}',
      );
    }

    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openWaze(double? lat, double? lng, String address) async {
    Uri uri;

    if (lat != null && lng != null) {
      uri = Uri.parse('https://waze.com/ul?ll=$lat,$lng&navigate=yes');
    } else {
      uri = Uri.parse(
        'https://waze.com/ul?q=${Uri.encodeComponent(address)}&navigate=yes',
      );
    }

    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _showMapOptionsSheet(
      double? lat,
      double? lng,
      String address,
      ) async {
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
                    await _openGoogleMaps(lat, lng, address);
                  },
                ),
                const SizedBox(height: 12),
                _buildMapOptionTile(
                  icon: Icons.navigation_outlined,
                  title: 'Waze',
                  subtitle: 'Open route in Waze',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    await _openWaze(lat, lng, address);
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

  Future<void> _callPhone(String phone) async {
    final uri = Uri.parse('tel:$phone');
    await launchUrl(uri);
  }

  Future<void> _sendEmail(String email) async {
    final uri = Uri.parse('mailto:$email');
    await launchUrl(uri);
  }

  Future<void> _shareLocation(String address, double? lat, double? lng) async {
    Uri uri;

    if (lat != null && lng != null) {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
      );
    } else {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}',
      );
    }

    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}