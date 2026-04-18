import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';

class CollectorTrackingPage extends StatefulWidget {
  final int pickupId;

  const CollectorTrackingPage({
    super.key,
    required this.pickupId,
  });

  @override
  State<CollectorTrackingPage> createState() => _CollectorTrackingPageState();
}

class _CollectorTrackingPageState extends State<CollectorTrackingPage> {
  final supabase = Supabase.instance.client;

  StreamSubscription<Position>? _positionSubscription;

  bool isTracking = false;
  bool isLoading = true;
  bool isStarting = false;
  bool isStopping = false;

  Map<String, dynamic>? pickup;

  double? currentLatitude;
  double? currentLongitude;
  double? currentSpeed;
  double? currentHeading;

  @override
  void initState() {
    super.initState();
    initializePage();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<void> initializePage() async {
    try {
      setState(() {
        isLoading = true;
      });

      await fetchPickupInfo();
      await loadLatestLiveLocation();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load tracking page: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> fetchPickupInfo() async {
    final response = await supabase
        .from('pickup')
        .select()
        .eq('id', widget.pickupId)
        .maybeSingle();

    if (!mounted) return;

    if (response != null) {
      setState(() {
        pickup = Map<String, dynamic>.from(response);
        final status = (pickup?['status'] ?? '').toString();
        isTracking = status == 'On The Way';
      });
    }
  }

  Future<void> loadLatestLiveLocation() async {
    final response = await supabase
        .from('pickup_live_location')
        .select()
        .eq('pickup_id', widget.pickupId)
        .maybeSingle();

    if (!mounted || response == null) return;

    setState(() {
      currentLatitude = (response['latitude'] as num?)?.toDouble();
      currentLongitude = (response['longitude'] as num?)?.toDouble();
      currentHeading = (response['heading'] as num?)?.toDouble();
      currentSpeed = (response['speed'] as num?)?.toDouble();
    });
  }

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enable location service')),
      );
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location permission denied')),
      );
      return false;
    }

    if (permission == LocationPermission.deniedForever) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location permission permanently denied'),
        ),
      );
      return false;
    }

    return true;
  }

  Future<void> _upsertCollectorLocation(Position position) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    await supabase.from('pickup_live_location').upsert(
      {
        'pickup_id': widget.pickupId,
        'collector_user_id': user.id,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'heading': position.heading,
        'speed': position.speed,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'pickup_id',
    );
  }

  Future<void> _updatePickupStatus(String status) async {
    await supabase
        .from('pickup')
        .update({'status': status})
        .eq('id', widget.pickupId);

    if (!mounted) return;
    setState(() {
      pickup?['status'] = status;
    });
  }

  Future<void> startTracking() async {
    final allowed = await _ensureLocationPermission();
    if (!allowed) return;

    setState(() {
      isStarting = true;
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login first')),
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (!mounted) return;

      setState(() {
        currentLatitude = position.latitude;
        currentLongitude = position.longitude;
        currentHeading = position.heading;
        currentSpeed = position.speed;
      });

      await _upsertCollectorLocation(position);
      await _updatePickupStatus('On The Way');

      await _positionSubscription?.cancel();

      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen((Position position) async {
        if (!mounted) return;

        setState(() {
          currentLatitude = position.latitude;
          currentLongitude = position.longitude;
          currentHeading = position.heading;
          currentSpeed = position.speed;
        });

        try {
          await _upsertCollectorLocation(position);
        } catch (e) {
          debugPrint('Failed to upload live location: $e');
        }
      });

      if (!mounted) return;
      setState(() {
        isTracking = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tracking started')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start tracking: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isStarting = false;
      });
    }
  }

  Future<void> stopTracking() async {
    setState(() {
      isStopping = true;
    });

    try {
      await _positionSubscription?.cancel();
      _positionSubscription = null;

      await _updatePickupStatus('Arrived');

      if (!mounted) return;
      setState(() {
        isTracking = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tracking stopped')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to stop tracking: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isStopping = false;
      });
    }
  }

  String formatSpeed(double? speedInMeterPerSecond) {
    if (speedInMeterPerSecond == null) return '-';
    final kmh = speedInMeterPerSecond * 3.6;
    return '${kmh.toStringAsFixed(1)} km/h';
  }

  String currentStatusText() {
    return (pickup?['status'] ?? 'Unknown').toString();
  }

  Color statusColor(String status) {
    switch (status) {
      case 'Assigned':
        return const Color(0xFF8B5CF6);
      case 'On The Way':
        return const Color(0xFF2563EB);
      case 'Arrived':
        return const Color(0xFF10B981);
      case 'Completed':
        return const Color(0xFF059669);
      default:
        return AppColors.primaryGreen;
    }
  }

  Widget buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required double scale,
  }) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: rw(16), color: const Color(0xFF64748B)),
        SizedBox(width: rw(8)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: rf(9.5),
                  color: const Color(0xFF94A3B8),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(height: rw(4)),
              Text(
                value,
                style: TextStyle(
                  fontSize: rf(12.5),
                  height: 1.3,
                  color: const Color(0xFF334155),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget buildPickupCard(double scale) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    final status = currentStatusText();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: rw(12),
            offset: Offset(0, rw(5)),
          ),
        ],
      ),
      child: pickup == null
          ? Text(
        'Pickup not found.',
        style: TextStyle(
          fontSize: rf(13),
          fontWeight: FontWeight.w600,
          color: const Color(0xFF64748B),
        ),
      )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tracking Pickup',
                  style: TextStyle(
                    fontSize: rf(15),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: rw(8),
                  vertical: rw(4),
                ),
                decoration: BoxDecoration(
                  color: statusColor(status).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(rw(10)),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: rf(10.5),
                    fontWeight: FontWeight.w800,
                    color: statusColor(status),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(12)),
          buildInfoRow(
            icon: Icons.confirmation_number_outlined,
            label: 'Pickup ID',
            value: '#PCK-${pickup?['id']}',
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          buildInfoRow(
            icon: Icons.location_city_outlined,
            label: 'Address',
            value: (pickup?['address'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          buildInfoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Pickup Date',
            value: (pickup?['pickup_date'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          buildInfoRow(
            icon: Icons.access_time_outlined,
            label: 'Time Slot',
            value: (pickup?['time_slot'] ?? '-').toString(),
            scale: scale,
          ),
        ],
      ),
    );
  }

  Widget buildLiveLocationCard(double scale) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: rw(12),
            offset: Offset(0, rw(5)),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Live GPS',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          buildInfoRow(
            icon: Icons.location_on_outlined,
            label: 'Latitude',
            value: currentLatitude?.toStringAsFixed(6) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          buildInfoRow(
            icon: Icons.place_outlined,
            label: 'Longitude',
            value: currentLongitude?.toStringAsFixed(6) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          buildInfoRow(
            icon: Icons.explore_outlined,
            label: 'Heading',
            value: currentHeading?.toStringAsFixed(1) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          buildInfoRow(
            icon: Icons.speed_outlined,
            label: 'Speed',
            value: formatSpeed(currentSpeed),
            scale: scale,
          ),
          SizedBox(height: rw(14)),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: rw(44),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(rw(16)),
                      ),
                    ),
                    onPressed: (pickup == null || isTracking || isStarting)
                        ? null
                        : startTracking,
                    icon: isStarting
                        ? SizedBox(
                      width: rw(16),
                      height: rw(16),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : Icon(Icons.play_arrow_rounded, size: rw(18)),
                    label: Text(
                      isStarting ? 'Starting...' : 'Start',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: rf(12.5),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: rw(10)),
              Expanded(
                child: SizedBox(
                  height: rw(44),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(rw(16)),
                      ),
                    ),
                    onPressed: (isTracking && !isStopping) ? stopTracking : null,
                    icon: isStopping
                        ? SizedBox(
                      width: rw(16),
                      height: rw(16),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                        : Icon(Icons.stop_circle_outlined, size: rw(17)),
                    label: Text(
                      isStopping ? 'Stopping...' : 'Stop',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: rf(12.5),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(10)),
          Text(
            'This page tracks one selected pickup only and uploads location to Supabase continuously.',
            style: TextStyle(
              fontSize: rf(10.5),
              color: const Color(0xFF64748B),
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      appBar: AppBar(
        title: const Text('Collector Tracking'),
      ),
      body: RefreshIndicator(
        onRefresh: initializePage,
        child: ListView(
          padding: EdgeInsets.all(rw(16)),
          children: [
            Text(
              'Pickup Tracking',
              style: TextStyle(
                fontSize: rf(22),
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: rw(14)),
            buildPickupCard(scale),
            SizedBox(height: rw(14)),
            buildLiveLocationCard(scale),
          ],
        ),
      ),
    );
  }
}