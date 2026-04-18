import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';

class PickupTrackingPage extends StatefulWidget {
  final int pickupId;

  const PickupTrackingPage({
    super.key,
    required this.pickupId,
  });

  @override
  State<PickupTrackingPage> createState() => _PickupTrackingPageState();
}

class _PickupTrackingPageState extends State<PickupTrackingPage> {
  final supabase = Supabase.instance.client;
  final MapController _mapController = MapController();

  bool isLoading = true;

  Map<String, dynamic>? pickup;
  Map<String, dynamic>? liveLocation;
  Map<String, dynamic>? collectorProfile;

  Timer? _refreshTimer;
  bool _didFitMapOnce = false;

  final List<Map<String, String>> trackingSteps = const [
    {
      'title': 'Request Submitted',
      'subtitle': 'Pickup request created',
      'status': 'Scheduled',
    },
    {
      'title': 'Collector Assigned',
      'subtitle': 'Collector has accepted your pickup',
      'status': 'Assigned',
    },
    {
      'title': 'On The Way',
      'subtitle': 'Collector is heading to your location',
      'status': 'On The Way',
    },
    {
      'title': 'Arrived',
      'subtitle': 'Collector has arrived',
      'status': 'Arrived',
    },
    {
      'title': 'Completed',
      'subtitle': 'Pickup completed successfully',
      'status': 'Completed',
    },
  ];

  @override
  void initState() {
    super.initState();
    initializePage();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> initializePage() async {
    await fetchTrackingData(showLoader: true, fitMap: true);

    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      await fetchTrackingData(showLoader: false, fitMap: true);
    });
  }

  Future<void> fetchTrackingData({
    bool showLoader = false,
    bool fitMap = false,
  }) async {
    try {
      if (showLoader) {
        setState(() {
          isLoading = true;
        });
      }

      final pickupResponse = await supabase
          .from('pickup')
          .select()
          .eq('id', widget.pickupId)
          .maybeSingle();

      if (pickupResponse == null) {
        if (!mounted) return;
        setState(() {
          pickup = null;
          liveLocation = null;
          collectorProfile = null;
        });
        return;
      }

      final pickupMap = Map<String, dynamic>.from(pickupResponse);

      Map<String, dynamic>? liveLocationMap;
      Map<String, dynamic>? collectorMap;

      final liveLocationResponse = await supabase
          .from('pickup_live_location')
          .select()
          .eq('pickup_id', widget.pickupId)
          .maybeSingle();

      if (liveLocationResponse != null) {
        liveLocationMap = Map<String, dynamic>.from(liveLocationResponse);
      }

      final collectorUserId = pickupMap['collector_user_id'];
      if (collectorUserId != null) {
        final profileResponse = await supabase
            .from('profiles')
            .select('id, full_name, email, phone, profile_image_url')
            .eq('id', collectorUserId)
            .maybeSingle();

        if (profileResponse != null) {
          collectorMap = Map<String, dynamic>.from(profileResponse);
        }
      }

      if (!mounted) return;

      setState(() {
        pickup = pickupMap;
        liveLocation = liveLocationMap;
        collectorProfile = collectorMap;
      });

      if (fitMap) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _fitMapToPoints();
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to fetch tracking info: $e')),
      );
    } finally {
      if (!mounted) return;
      if (showLoader) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  String get pickupStatus {
    return (pickup?['status'] ?? 'Scheduled').toString();
  }

  int get currentStageIndex {
    final status = pickupStatus;

    final index = trackingSteps.indexWhere(
          (step) => step['status'] == status,
    );

    if (index != -1) return index;
    if (status == 'Cancelled') return 0;
    return 0;
  }

  double? get pickupLatitude {
    final value = pickup?['latitude'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  double? get pickupLongitude {
    final value = pickup?['longitude'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  double? get collectorLatitude {
    final value = liveLocation?['latitude'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  double? get collectorLongitude {
    final value = liveLocation?['longitude'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  double? get collectorHeading {
    final value = liveLocation?['heading'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  double? get collectorSpeed {
    final value = liveLocation?['speed'];
    if (value == null) return null;
    return (value as num).toDouble();
  }

  LatLng? get pickupPoint {
    if (pickupLatitude == null || pickupLongitude == null) return null;
    return LatLng(pickupLatitude!, pickupLongitude!);
  }

  LatLng? get collectorPoint {
    if (collectorLatitude == null || collectorLongitude == null) return null;
    return LatLng(collectorLatitude!, collectorLongitude!);
  }

  List<LatLng> get routePoints {
    final points = <LatLng>[];
    if (collectorPoint != null) points.add(collectorPoint!);
    if (pickupPoint != null) points.add(pickupPoint!);
    return points;
  }

  double? get distanceKm {
    if (pickupLatitude == null ||
        pickupLongitude == null ||
        collectorLatitude == null ||
        collectorLongitude == null) {
      return null;
    }

    return _calculateDistanceKm(
      pickupLatitude!,
      pickupLongitude!,
      collectorLatitude!,
      collectorLongitude!,
    );
  }

  String get etaText {
    final distance = distanceKm;
    final speed = collectorSpeed;

    if (pickupStatus == 'Completed') return 'Pickup completed';
    if (pickupStatus == 'Arrived') return 'Collector has arrived';
    if (pickupStatus == 'Assigned') return 'Collector assigned';
    if (pickupStatus == 'Scheduled') return 'Waiting for collector';
    if (distance == null) return 'Live location unavailable';

    final speedKmh = (speed ?? 0) * 3.6;

    if (speedKmh < 3) {
      if (distance < 0.2) return 'Nearby';
      return '${distance.toStringAsFixed(2)} km away';
    }

    final etaMinutes = (distance / speedKmh) * 60;

    if (etaMinutes < 1) return 'Less than 1 min away';
    if (etaMinutes < 60) return '${etaMinutes.ceil()} mins to arrival';

    final etaHours = etaMinutes / 60;
    return '${etaHours.toStringAsFixed(1)} hrs to arrival';
  }

  double _calculateDistanceKm(
      double lat1,
      double lon1,
      double lat2,
      double lon2,
      ) {
    const earthRadiusKm = 6371.0;

    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));

    return earthRadiusKm * c;
  }

  double _degToRad(double deg) {
    return deg * (math.pi / 180);
  }

  void _fitMapToPoints() {
    final points = <LatLng>[];
    if (pickupPoint != null) points.add(pickupPoint!);
    if (collectorPoint != null) points.add(collectorPoint!);

    if (points.isEmpty) return;

    if (points.length == 1) {
      _mapController.move(points.first, 16);
      _didFitMapOnce = true;
      return;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    final bounds = LatLngBounds(
      LatLng(minLat, minLng),
      LatLng(maxLat, maxLng),
    );

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(48),
      ),
    );

    _didFitMapOnce = true;
  }

  String formatSpeed(double? speedInMeterPerSecond) {
    if (speedInMeterPerSecond == null) return '-';
    final kmh = speedInMeterPerSecond * 3.6;
    return '${kmh.toStringAsFixed(1)} km/h';
  }

  Color getStatusColor(String status) {
    switch (status) {
      case 'Scheduled':
        return const Color(0xFF64748B);
      case 'Assigned':
        return const Color(0xFF8B5CF6);
      case 'On The Way':
        return const Color(0xFF2563EB);
      case 'Arrived':
        return const Color(0xFF10B981);
      case 'Completed':
        return const Color(0xFF059669);
      case 'Cancelled':
        return Colors.redAccent;
      default:
        return AppColors.primaryGreen;
    }
  }

  String get collectorName {
    final name = (collectorProfile?['full_name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
    return 'Collector';
  }

  String get collectorRoleText {
    if (pickupStatus == 'Completed') return 'Pickup completed';
    if (pickupStatus == 'Arrived') return 'Collector has arrived';
    if (pickupStatus == 'On The Way') return 'Recycle Collector • On the way';
    if (pickupStatus == 'Assigned') return 'Recycle Collector • Assigned';
    return 'Awaiting collector';
  }

  Widget buildMapSection(double scale) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    final statusColor = getStatusColor(pickupStatus);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: rw(12),
            offset: Offset(0, rw(5)),
          ),
        ],
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(rw(24)),
            ),
            child: SizedBox(
              height: rw(250),
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: pickupPoint ??
                      collectorPoint ??
                      const LatLng(3.1390, 101.6869),
                  initialZoom: 15,
                  onMapReady: () {
                    if (!_didFitMapOnce) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _fitMapToPoints();
                      });
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                    'https://a.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.example.recycling_assistant_app',
                  ),
                  if (routePoints.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: routePoints,
                          strokeWidth: 4,
                          color: AppColors.primaryGreen,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (pickupPoint != null)
                        Marker(
                          point: pickupPoint!,
                          width: rw(80),
                          height: rw(80),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: EdgeInsets.all(rw(6)),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.15),
                                      blurRadius: rw(8),
                                      offset: Offset(0, rw(3)),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.location_on,
                                  color: Colors.redAccent,
                                  size: rw(30),
                                ),
                              ),
                              SizedBox(height: rw(4)),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: rw(8),
                                  vertical: rw(4),
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(rw(10)),
                                ),
                                child: Text(
                                  'Pickup',
                                  style: TextStyle(
                                    fontSize: rf(10),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (collectorPoint != null)
                        Marker(
                          point: collectorPoint!,
                          width: rw(90),
                          height: rw(90),
                          child: Transform.rotate(
                            angle: ((collectorHeading ?? 0) * math.pi / 180),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.navigation,
                                  color: AppColors.primaryGreen,
                                  size: rw(34),
                                ),
                                SizedBox(height: rw(4)),
                                Transform.rotate(
                                  angle: -((collectorHeading ?? 0) * math.pi / 180),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: rw(8),
                                      vertical: rw(4),
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(rw(10)),
                                    ),
                                    child: Text(
                                      'Collector',
                                      style: TextStyle(
                                        fontSize: rf(10),
                                        fontWeight: FontWeight.w700,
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
                ],
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(rw(16)),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  statusColor.withOpacity(0.10),
                  Colors.white,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(rw(24)),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.route_outlined,
                      color: statusColor,
                      size: rw(20),
                    ),
                    SizedBox(width: rw(8)),
                    Expanded(
                      child: Text(
                        'Live Tracking Overview',
                        style: TextStyle(
                          fontSize: rf(15),
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: rw(10),
                        vertical: rw(5),
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(rw(12)),
                      ),
                      child: Text(
                        pickupStatus,
                        style: TextStyle(
                          fontSize: rf(10.5),
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: rw(14)),
                Row(
                  children: [
                    Expanded(
                      child: _metricBox(
                        icon: Icons.location_pin,
                        label: 'Distance',
                        value: distanceKm == null
                            ? '-'
                            : '${distanceKm!.toStringAsFixed(2)} km',
                        scale: scale,
                      ),
                    ),
                    SizedBox(width: rw(10)),
                    Expanded(
                      child: _metricBox(
                        icon: Icons.access_time,
                        label: 'ETA',
                        value: etaText,
                        scale: scale,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: rw(10)),
                Row(
                  children: [
                    Expanded(
                      child: _metricBox(
                        icon: Icons.speed,
                        label: 'Speed',
                        value: formatSpeed(collectorSpeed),
                        scale: scale,
                      ),
                    ),
                    SizedBox(width: rw(10)),
                    Expanded(
                      child: _metricBox(
                        icon: Icons.explore_outlined,
                        label: 'Heading',
                        value: collectorHeading == null
                            ? '-'
                            : '${collectorHeading!.toStringAsFixed(1)}°',
                        scale: scale,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricBox({
    required IconData icon,
    required String label,
    required String value,
    required double scale,
  }) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    return Container(
      padding: EdgeInsets.all(rw(12)),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(rw(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: rw(18),
            color: AppColors.primaryGreen,
          ),
          SizedBox(height: rw(8)),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: rf(9.5),
              color: const Color(0xFF94A3B8),
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          SizedBox(height: rw(4)),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: rf(12),
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1F2937),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildCollectorCard(double scale) {
    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    final profileImageUrl =
    (collectorProfile?['profile_image_url'] ?? '').toString().trim();

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(18)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: rw(12),
            offset: Offset(0, rw(5)),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: rw(28),
                backgroundColor: const Color(0xFFE5E7EB),
                backgroundImage:
                profileImageUrl.isNotEmpty ? NetworkImage(profileImageUrl) : null,
                child: profileImageUrl.isEmpty
                    ? Icon(
                  Icons.person,
                  size: rw(30),
                  color: const Color(0xFF6B7280),
                )
                    : null,
              ),
              SizedBox(width: rw(14)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      collectorName,
                      style: TextStyle(
                        fontSize: rf(16),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1F2937),
                      ),
                    ),
                    SizedBox(height: rw(6)),
                    Text(
                      collectorRoleText,
                      style: TextStyle(
                        fontSize: rf(13),
                        color: const Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: rw(20)),
          ...List.generate(trackingSteps.length, (index) {
            final step = trackingSteps[index];
            final isCompleted = index <= currentStageIndex;
            final isCurrent = index == currentStageIndex;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: rw(14),
                      height: rw(14),
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? AppColors.primaryGreen
                            : const Color(0xFFE5E7EB),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCompleted
                              ? AppColors.primaryGreen
                              : const Color(0xFFCBD5E1),
                          width: 2,
                        ),
                      ),
                      child: isCurrent
                          ? Icon(
                        Icons.local_shipping,
                        size: rw(8),
                        color: Colors.white,
                      )
                          : null,
                    ),
                    if (index != trackingSteps.length - 1)
                      Container(
                        width: 2,
                        height: rw(46),
                        color: isCompleted
                            ? const Color(0xFFBBF7D0)
                            : const Color(0xFFE5E7EB),
                      ),
                  ],
                ),
                SizedBox(width: rw(14)),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: rw(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step['title']!,
                          style: TextStyle(
                            fontSize: rf(14),
                            fontWeight: FontWeight.w800,
                            color: isCompleted
                                ? const Color(0xFF1F2937)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        SizedBox(height: rw(4)),
                        Text(
                          step['subtitle']!,
                          style: TextStyle(
                            fontSize: rf(11.5),
                            color: const Color(0xFF94A3B8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
          Divider(height: rw(28)),
          Row(
            children: [
              Expanded(
                child: Text(
                  'PICKUP ID',
                  style: TextStyle(
                    fontSize: rf(10.5),
                    color: const Color(0xFF94A3B8),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: rw(12),
                  vertical: rw(6),
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(rw(12)),
                ),
                child: Text(
                  pickupStatus,
                  style: TextStyle(
                    fontSize: rf(11),
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(8)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '#PCK-${pickup?['id'] ?? ''}',
              style: TextStyle(
                fontSize: rf(22),
                fontWeight: FontWeight.w800,
                color: const Color(0xFF111827),
              ),
            ),
          ),
          SizedBox(height: rw(18)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'PICKUP ADDRESS',
              style: TextStyle(
                fontSize: rf(10.5),
                color: const Color(0xFF94A3B8),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(height: rw(8)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              (pickup?['address'] ?? '').toString(),
              style: TextStyle(
                fontSize: rf(15),
                height: 1.35,
                color: const Color(0xFF374151),
                fontWeight: FontWeight.w700,
              ),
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

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : pickup == null
            ? const Center(child: Text('Pickup not found'))
            : RefreshIndicator(
          onRefresh: () => fetchTrackingData(showLoader: false, fitMap: true),
          child: ListView(
            padding: EdgeInsets.fromLTRB(rw(18), rw(18), rw(18), rw(24)),
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: rw(40),
                      height: rw(40),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(rw(20)),
                      ),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: rw(18),
                      ),
                    ),
                  ),
                  SizedBox(width: rw(12)),
                  Expanded(
                    child: Text(
                      'Pickup Tracking',
                      style: TextStyle(
                        fontSize: rf(22),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: rw(18)),
              buildMapSection(scale),
              SizedBox(height: rw(18)),
              buildCollectorCard(scale),
            ],
          ),
        ),
      ),
    );
  }
}