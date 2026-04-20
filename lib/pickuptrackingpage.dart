import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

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

  List<LatLng> routePoints = [];
  double? routeDurationMinutes;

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
          routePoints = [];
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

      await fetchRoutePolyline();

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

  Future<void> fetchRoutePolyline() async {
    if (collectorPoint == null || pickupPoint == null) {
      if (!mounted) return;
      setState(() {
        routePoints = [];
      });
      return;
    }

    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
            '${collectorPoint!.longitude},${collectorPoint!.latitude};'
            '${pickupPoint!.longitude},${pickupPoint!.latitude}'
            '?overview=full&geometries=geojson',
      );

      final response = await http.get(url);

      if (response.statusCode != 200) {
        throw Exception('Route API failed with ${response.statusCode}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>?;

      if (routes == null || routes.isEmpty) {
        if (!mounted) return;
        setState(() {
          routePoints = [];
        });
        return;
      }

      final firstRoute = routes.first as Map<String, dynamic>;
      final geometry = firstRoute['geometry'] as Map<String, dynamic>?;
      final coordinates = geometry?['coordinates'] as List<dynamic>?;
      final durationSeconds = (firstRoute['duration'] as num?)?.toDouble();

      if (coordinates == null || coordinates.isEmpty) {
        if (!mounted) return;
        setState(() {
          routePoints = [];
        });
        return;
      }

      final points = coordinates.map<LatLng>((coord) {
        final pair = coord as List<dynamic>;
        final lon = (pair[0] as num).toDouble();
        final lat = (pair[1] as num).toDouble();
        return LatLng(lat, lon);
      }).toList();

      if (!mounted) return;
      setState(() {
        routePoints = points;
        routeDurationMinutes = durationSeconds == null
            ? null
            : (durationSeconds / 60);
      });
    } catch (e) {
      debugPrint('Failed to fetch route polyline: $e');

      if (!mounted) return;
      setState(() {
        routePoints = [];
        routeDurationMinutes = null;
      });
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

  String formatStatusTime(dynamic rawDate) {
    if (rawDate == null) return 'Pending';

    final parsed = DateTime.tryParse(rawDate.toString());
    if (parsed == null) return 'Pending';

    final malaysiaTime = parsed.toUtc().add(const Duration(hours: 8));
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(malaysiaTime);
  }

  String getStatusChangedTime(String status) {
    if (pickup == null) return 'Pending';

    switch (status) {
      case 'Scheduled':
        return formatStatusTime(pickup?['created_at']);
      case 'Assigned':
        return formatStatusTime(pickup?['assigned_at']);
      case 'On The Way':
        return formatStatusTime(pickup?['on_the_way_at']);
      case 'Arrived':
        return formatStatusTime(pickup?['arrived_at']);
      case 'Completed':
        return formatStatusTime(pickup?['completed_at']);
      default:
        return 'Pending';
    }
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

  LatLng? get pickupPoint {
    if (pickupLatitude == null || pickupLongitude == null) return null;
    return LatLng(pickupLatitude!, pickupLongitude!);
  }

  LatLng? get collectorPoint {
    if (collectorLatitude == null || collectorLongitude == null) return null;
    return LatLng(collectorLatitude!, collectorLongitude!);
  }

  double _degToRad(double deg) {
    return deg * (math.pi / 180);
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
    if (pickupStatus == 'Arrived') return 'Arrived';
    if (pickupStatus == 'Completed') return 'Completed';
    if (routeDurationMinutes == null) return 'Calculating...';

    final mins = routeDurationMinutes!.ceil();

    if (mins < 60) {
      return '$mins min away';
    }

    final hours = mins ~/ 60;
    final remainingMins = mins % 60;

    if (remainingMins == 0) {
      return '$hours hr away';
    }

    return '$hours hr $remainingMins min away';
  }

  void _fitMapToPoints() {
    final points = routePoints.isNotEmpty
        ? routePoints
        : <LatLng>[
      if (pickupPoint != null) pickupPoint!,
      if (collectorPoint != null) collectorPoint!,
    ];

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
        padding: const EdgeInsets.all(36),
      ),
    );

    _didFitMapOnce = true;
  }

  Color getStatusColor(String status) {
    switch (status) {
      case 'Scheduled':
        return const Color(0xFF64748B);
      case 'Assigned':
        return const Color(0xFF0F9D77);
      case 'On The Way':
        return const Color(0xFF0F9D77);
      case 'Arrived':
        return const Color(0xFF0F9D77);
      case 'Completed':
        return const Color(0xFF0B8A63);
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
    final statusColor = getStatusColor(pickupStatus);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: rw(10),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(rw(18)),
            child: SizedBox(
              height: rw(210),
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
                    userAgentPackageName:
                    'com.example.recycling_assistant_app',
                  ),
                  if (routePoints.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: routePoints,
                          strokeWidth: rw(3.2),
                          color: AppColors.primaryGreen,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (pickupPoint != null)
                        Marker(
                          point: pickupPoint!,
                          width: rw(58),
                          height: rw(66),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: EdgeInsets.all(rw(5)),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.12),
                                      blurRadius: rw(8),
                                      offset: Offset(0, rw(3)),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.location_on,
                                  color: Colors.redAccent,
                                  size: rw(22),
                                ),
                              ),
                              SizedBox(height: rw(3)),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: rw(7),
                                  vertical: rw(3),
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius:
                                  BorderRadius.circular(rw(9)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.05),
                                      blurRadius: rw(4),
                                      offset: Offset(0, rw(1)),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  'Pickup',
                                  style: TextStyle(
                                    fontSize: rw(8.8),
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF111827),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (collectorPoint != null)
                        Marker(
                          point: collectorPoint!,
                          width: rw(28),
                          height: rw(28),
                          child: Transform.rotate(
                            angle: ((collectorHeading ?? 0) * math.pi / 180),
                            child: Icon(
                              Icons.local_shipping_rounded,
                              color: AppColors.primaryGreen,
                              size: rw(24),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: rw(10),
            right: rw(10),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: rw(8),
                vertical: rw(5),
              ),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.95),
                borderRadius: BorderRadius.circular(rw(10)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: rw(6),
                    offset: Offset(0, rw(2)),
                  ),
                ],
              ),
              child: Text(
                pickupStatus,
                style: TextStyle(
                  fontSize: rw(9.5),
                  fontWeight: FontWeight.w800,
                  color: statusColor,
                ),
              ),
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
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: rw(10),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: rw(22),
                backgroundColor: const Color(0xFFE5E7EB),
                backgroundImage: profileImageUrl.isNotEmpty
                    ? NetworkImage(profileImageUrl)
                    : null,
                child: profileImageUrl.isEmpty
                    ? Icon(
                  Icons.person,
                  size: rw(22),
                  color: const Color(0xFF6B7280),
                )
                    : null,
              ),
              SizedBox(width: rw(10)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      collectorName,
                      style: TextStyle(
                        fontSize: rf(14),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1F2937),
                      ),
                    ),
                    SizedBox(height: rw(3)),
                    Text(
                      collectorRoleText,
                      style: TextStyle(
                        fontSize: rf(11.2),
                        color: const Color(0xFF7B8794),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: rw(14)),
          Builder(
            builder: (_) {
              final double itemHeight = rw(92);
              final double dotSize = rw(25);
              final double lineWidth = rw(3);
              final double dotTop = rw(12);
              final double lineLeft = rw(13);

              final double totalHeight = itemHeight * trackingSteps.length;
              final double greenEnd =
                  (currentStageIndex * itemHeight) + dotTop + (dotSize / 2);

              return SizedBox(
                height: totalHeight,
                child: Stack(
                  children: [
                    Positioned(
                      left: lineLeft,
                      top: dotTop + (dotSize / 2),
                      bottom: dotTop + (dotSize / 2),
                      child: Container(
                        width: lineWidth,
                        color: const Color(0xFFE2E8F0),
                      ),
                    ),
                    Positioned(
                      left: lineLeft,
                      top: dotTop + (dotSize / 2),
                      height: greenEnd - (dotTop + (dotSize / 2)),
                      child: Container(
                        width: lineWidth,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                    ...List.generate(trackingSteps.length, (index) {
                      final step = trackingSteps[index];
                      final isCompleted = index <= currentStageIndex;
                      final isCurrent = index == currentStageIndex;

                      return Positioned(
                        top: itemHeight * index,
                        left: 0,
                        right: 0,
                        child: SizedBox(
                          height: itemHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: rw(28),
                                child: Stack(
                                  children: [
                                    Positioned(
                                      top: dotTop,
                                      left: rw(1),
                                      child: Container(
                                        width: dotSize,
                                        height: dotSize,
                                        decoration: BoxDecoration(
                                          color: isCompleted
                                              ? AppColors.primaryGreen
                                              : Colors.white,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isCompleted
                                                ? AppColors.primaryGreen
                                                : const Color(0xFFCBD5E1),
                                            width: 2.2,
                                          ),
                                          boxShadow: isCompleted
                                              ? [
                                            BoxShadow(
                                              color: AppColors.primaryGreen
                                                  .withOpacity(0.20),
                                              blurRadius: rw(6),
                                              offset: Offset(0, rw(1)),
                                            ),
                                          ]
                                              : null,
                                        ),
                                        child: isCurrent
                                            ? Icon(
                                          Icons.directions_car_rounded,
                                          size: rw(10),
                                          color: Colors.white,
                                        )
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: rw(10)),
                              Expanded(
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: rw(10),
                                    vertical: rw(8),
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? const Color(0xFFF1FBF6)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(rw(14)),
                                    border: isCurrent
                                        ? Border.all(
                                      color:
                                      AppColors.primaryGreen.withOpacity(0.12),
                                      width: 1,
                                    )
                                        : null,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        step['title']!,
                                        style: TextStyle(
                                          fontSize: rf(13),
                                          fontWeight: FontWeight.w800,
                                          color: isCompleted
                                              ? const Color(0xFF1F2937)
                                              : const Color(0xFF9AA5B1),
                                        ),
                                      ),
                                      SizedBox(height: rw(2)),
                                      Text(
                                        step['subtitle']!,
                                        style: TextStyle(
                                          fontSize: rf(10.6),
                                          color: isCompleted
                                              ? const Color(0xFF7B8794)
                                              : const Color(0xFFB8C2CC),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      SizedBox(height: rw(2)),
                                      Text(
                                        getStatusChangedTime(step['status']!),
                                        style: TextStyle(
                                          fontSize: rf(10.2),
                                          color: isCompleted
                                              ? const Color(0xFF475569)
                                              : const Color(0xFFCBD5E1),
                                          fontWeight: FontWeight.w700,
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
                    }),
                  ],
                ),
              );
            },
          ),
          SizedBox(height: rw(4)),
          Divider(height: rw(18), thickness: 0.8),
          SizedBox(height: rw(2)),
          Row(
            children: [
              Expanded(
                child: Text(
                  'PICKUP ID',
                  style: TextStyle(
                    fontSize: rf(9),
                    color: const Color(0xFF94A3B8),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: rw(9),
                  vertical: rw(5),
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(rw(10)),
                ),
                child: Text(
                  pickupStatus,
                  style: TextStyle(
                    fontSize: rf(9.5),
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(6)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '#PCK-${pickup?['id'] ?? ''}',
              style: TextStyle(
                fontSize: rf(17),
                fontWeight: FontWeight.w800,
                color: const Color(0xFF111827),
              ),
            ),
          ),
          SizedBox(height: rw(14)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'PICKUP ADDRESS',
              style: TextStyle(
                fontSize: rf(9),
                color: const Color(0xFF94A3B8),
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
          SizedBox(height: rw(6)),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              (pickup?['address'] ?? '').toString(),
              style: TextStyle(
                fontSize: rf(11.5),
                height: 1.35,
                color: const Color(0xFF374151),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (distanceKm != null || routeDurationMinutes != null) ...[
            SizedBox(height: rw(12)),
            Row(
              children: [
                if (distanceKm != null) ...[
                  Icon(
                    Icons.route_outlined,
                    size: rw(13),
                    color: AppColors.primaryGreen,
                  ),
                  SizedBox(width: rw(5)),
                  Text(
                    '${distanceKm!.toStringAsFixed(2)} km away',
                    style: TextStyle(
                      fontSize: rf(10.6),
                      color: const Color(0xFF475569),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (distanceKm != null && routeDurationMinutes != null)
                  SizedBox(width: rw(10)),
                if (routeDurationMinutes != null) ...[
                  Icon(
                    Icons.access_time_rounded,
                    size: rw(13),
                    color: AppColors.primaryGreen,
                  ),
                  SizedBox(width: rw(5)),
                  Text(
                    etaText,
                    style: TextStyle(
                      fontSize: rf(10.6),
                      color: const Color(0xFF475569),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.74, 0.92);

    double rw(double v) => v * scale;
    double rf(double v) => v * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8F7),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : pickup == null
            ? const Center(child: Text('Pickup not found'))
            : RefreshIndicator(
          onRefresh: () =>
              fetchTrackingData(showLoader: false, fitMap: true),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              rw(14),
              rw(12),
              rw(14),
              rw(18),
            ),
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(rw(16)),
                    child: Container(
                      width: rw(34),
                      height: rw(34),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(rw(16)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: rw(6),
                            offset: Offset(0, rw(2)),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: rw(14),
                        color: const Color(0xFF111827),
                      ),
                    ),
                  ),
                  SizedBox(width: rw(10)),
                  Expanded(
                    child: Text(
                      'Pickup Tracking',
                      style: TextStyle(
                        fontSize: rf(18),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF111827),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: rw(14)),
              buildMapSection(scale),
              SizedBox(height: rw(14)),
              buildCollectorCard(scale),
            ],
          ),
        ),
      ),
    );
  }
}