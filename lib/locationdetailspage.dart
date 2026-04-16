import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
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
    final email = (widget.location['email'] ?? 'recyclehub@gmail.com').toString();
    final phone = (widget.location['phone'] ?? '012-3456789').toString();
    final materials = _toStringList(widget.location['materials']);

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

    debugPrint('device now: ${DateTime.now()}');
    debugPrint('name: ${widget.location['name']}');
    debugPrint('open_time: ${widget.location['open_time']}');
    debugPrint('close_time: ${widget.location['close_time']}');
    debugPrint('closed_days: ${widget.location['closed_days']}');
    debugPrint('isOpenNow: $isOpenNow');

    return Scaffold(
      backgroundColor: Colors.white,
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
            onPressed: () => _openMaps(latitude, longitude, address),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new,
                  size: 18,
                  color: Colors.black87,
                ),
              ),
            ),
          ),
          const Text(
            'Location Details',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1F2937),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: isOpenNow
                      ? const Color(0xFFE7F6EE)
                      : const Color(0xFFFDECEC),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isOpenNow ? 'OPEN' : 'CLOSED',
                  style: TextStyle(
                    color: isOpenNow
                        ? const Color(0xFF178A57)
                        : const Color(0xFFDC2626),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 16,
                color: AppColors.primaryGreen,
              ),
              const SizedBox(width: 4),
              Text(
                _getDistanceText(),
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6B7280),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                '•',
                style: TextStyle(color: Color(0xFF9CA3AF)),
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
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _actionButton(
                  icon: Icons.call_outlined,
                  label: 'Call',
                  onTap: () => _callPhone(phone),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _actionButton(
                  icon: Icons.email_outlined,
                  label: 'Email',
                  onTap: () => _sendEmail(email),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _actionButton(
                  icon: Icons.share_outlined,
                  label: 'Share',
                  onTap: () => _shareLocation(address, latitude, longitude),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _contactRow(Icons.alternate_email, email),
          const SizedBox(height: 10),
          _contactRow(Icons.call_outlined, phone),
          const SizedBox(height: 22),
          const Text(
            'Recycle Categories',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: materials.isEmpty
                ? [_categoryItem('General', Icons.recycling)]
                : materials
                .map((m) => _categoryItem(m, _getMaterialIcon(m)))
                .toList(),
          ),
          const SizedBox(height: 26),
          const Text(
            'Operating Hours',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 14),
          ..._buildOperatingHours(
            openTime: openTime,
            closeTime: closeTime,
            closedDays: closedDays,
          ),
          const SizedBox(height: 26),
          const Text(
            'Location',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111827),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F6F8),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: AppColors.primaryGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    address,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF4B5563),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () => _openMaps(latitude, longitude, address),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 150,
                width: double.infinity,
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
          ),
          const SizedBox(height: 24),
        ],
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

  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        height: 74,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F5F7),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.darkGreen),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF374151),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactRow(IconData icon, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF6B7280)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF4B5563),
            ),
          ),
        ),
      ],
    );
  }

  Widget _categoryItem(String text, IconData icon) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: const BoxDecoration(
            color: Color(0xFFE8F5EE),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppColors.primaryGreen),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF374151),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildOperatingHours({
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
      String day,
      String time, {
        bool isHighlight = false,
        bool isClosed = false,
      }) {
    final Color color;

    if (isHighlight) {
      color = isClosed
          ? const Color(0xFFDC2626) // today + closed
          : AppColors.primaryGreen; // today + open
    } else {
      color = const Color(0xFF374151); // not today = always black
    }

    return Row(
      children: [
        Expanded(
          child: Text(
            day,
            style: TextStyle(
              fontSize: 15,
              fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
        Text(
          time,
          style: TextStyle(
            fontSize: 15,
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
    if (lower.contains('paper')) return Icons.description_outlined;
    if (lower.contains('glass')) return Icons.wine_bar_outlined;
    if (lower.contains('metal')) return Icons.hardware_outlined;
    if (lower.contains('ewaste') || lower.contains('e-waste')) {
      return Icons.devices_other_outlined;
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

  Future<void> _openMaps(double? lat, double? lng, String address) async {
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