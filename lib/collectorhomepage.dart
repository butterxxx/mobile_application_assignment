import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';
import 'loginpage.dart';

class CollectorHomePage extends StatefulWidget {
  final String fullName;
  final String email;

  const CollectorHomePage({
    super.key,
    required this.fullName,
    required this.email,
  });

  @override
  State<CollectorHomePage> createState() => _CollectorHomePageState();
}

class _CollectorHomePageState extends State<CollectorHomePage> {
  final supabase = Supabase.instance.client;

  bool isPageLoading = true;
  bool isTracking = false;
  bool isUpdatingStatus = false;
  bool isAssigningPickup = false;
  bool isLoggingOut = false;

  Map<String, dynamic>? pickup;
  Timer? _trackingTimer;

  double? currentLatitude;
  double? currentLongitude;
  double? currentHeading;
  double? currentSpeed;

  String selectedStatus = 'Assigned';

  final List<String> statusOptions = const [
    'Assigned',
    'On The Way',
    'Arrived',
    'Completed',
  ];

  int? get pickupId {
    final id = pickup?['id'];
    if (id is int) return id;
    if (id is num) return id.toInt();
    return null;
  }

  @override
  void initState() {
    super.initState();
    initializePage();
  }

  @override
  void dispose() {
    _trackingTimer?.cancel();
    super.dispose();
  }

  Future<void> initializePage() async {
    try {
      setState(() {
        isPageLoading = true;
      });

      await verifyCollectorRole();
      await loadCollectorCurrentLocationPreview();
      await loadOrAssignPickup();
      await loadInitialLiveLocation();
    } catch (e) {
      debugPrint('Collector page error: $e');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load collector page: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isPageLoading = false;
      });
    }
  }

  Future<void> verifyCollectorRole() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      throw Exception('Please login first');
    }

    final profile = await supabase
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle();

    final role = (profile?['role'] ?? 'user').toString().trim().toLowerCase();

    if (role != 'collector') {
      throw Exception('Access denied. Collector only.');
    }
  }

  Future<void> loadCollectorCurrentLocationPreview() async {
    final allowed = await ensureLocationPermission();
    if (!allowed) return;

    try {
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
    } catch (e) {
      debugPrint('Preview current location failed: $e');
    }
  }

  Future<void> loadOrAssignPickup() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      debugPrint('AUTO ASSIGN: currentUser is null');
      return;
    }

    setState(() {
      isAssigningPickup = true;
    });

    try {
      debugPrint('AUTO ASSIGN: collector user id = ${user.id}');

      // 1. existing active pickup
      final existingPickup = await supabase
          .from('pickup')
          .select()
          .eq('collector_user_id', user.id)
          .inFilter('status', ['Assigned', 'On The Way', 'Arrived'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      debugPrint('AUTO ASSIGN: existingPickup = $existingPickup');

      if (existingPickup != null) {
        if (!mounted) return;
        setState(() {
          pickup = Map<String, dynamic>.from(existingPickup);
          selectedStatus = (pickup?['status'] ?? 'Assigned').toString();
        });
        debugPrint('AUTO ASSIGN: using existing assigned pickup');
        return;
      }

      // 2. find one unassigned scheduled pickup
      final availablePickup = await supabase
          .from('pickup')
          .select()
          .isFilter('collector_user_id', null)
          .eq('status', 'Scheduled')
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      debugPrint('AUTO ASSIGN: availablePickup = $availablePickup');

      if (availablePickup == null) {
        if (!mounted) return;
        setState(() {
          pickup = null;
        });
        debugPrint('AUTO ASSIGN: no available pickup found');
        return;
      }

      // 3. assign it
      final assignedPickup = await supabase
          .from('pickup')
          .update({
        'collector_user_id': user.id,
        'status': 'Assigned',
      })
          .eq('id', availablePickup['id'])
          .isFilter('collector_user_id', null)
          .eq('status', 'Scheduled')
          .select()
          .maybeSingle();

      debugPrint('AUTO ASSIGN: assignedPickup = $assignedPickup');

      if (!mounted) return;

      if (assignedPickup != null) {
        setState(() {
          pickup = Map<String, dynamic>.from(assignedPickup);
          selectedStatus = (pickup?['status'] ?? 'Assigned').toString();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pickup #${assignedPickup['id']} assigned to you'),
          ),
        );
      } else {
        setState(() {
          pickup = null;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Auto assign failed. Usually this means RLS/update permission blocked it.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('AUTO ASSIGN ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auto assign error: $e')),
        );
      }
    } finally {
      if (!mounted) return;
      setState(() {
        isAssigningPickup = false;
      });
    }
  }

  Future<void> refreshPickup() async {
    if (pickupId == null) {
      await loadOrAssignPickup();
      return;
    }

    try {
      final refreshed = await supabase
          .from('pickup')
          .select()
          .eq('id', pickupId!)
          .maybeSingle();

      if (!mounted) return;

      if (refreshed != null) {
        setState(() {
          pickup = Map<String, dynamic>.from(refreshed);
          selectedStatus = (pickup?['status'] ?? selectedStatus).toString();
        });
      }
    } catch (e) {
      debugPrint('Refresh pickup failed: $e');
    }
  }

  Future<void> loadInitialLiveLocation() async {
    if (pickupId == null) return;

    final response = await supabase
        .from('pickup_live_location')
        .select()
        .eq('pickup_id', pickupId!)
        .maybeSingle();

    if (response == null || !mounted) return;

    setState(() {
      currentLatitude = (response['latitude'] as num?)?.toDouble();
      currentLongitude = (response['longitude'] as num?)?.toDouble();
      currentHeading = (response['heading'] as num?)?.toDouble();
      currentSpeed = (response['speed'] as num?)?.toDouble();
    });
  }

  Future<bool> ensureLocationPermission() async {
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

  Future<void> captureAndUploadLocation() async {
    final user = supabase.auth.currentUser;
    if (user == null || pickupId == null) return;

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

    await supabase.from('pickup_live_location').upsert(
      {
        'pickup_id': pickupId,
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

  Future<void> startLiveTracking() async {
    if (pickupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pickup available')),
      );
      return;
    }

    final allowed = await ensureLocationPermission();
    if (!allowed) return;

    try {
      await updatePickupStatus('On The Way', showSnackBar: false);

      await captureAndUploadLocation();

      _trackingTimer?.cancel();
      _trackingTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
        try {
          await captureAndUploadLocation();
        } catch (e) {
          debugPrint('Live location update failed: $e');
        }
      });

      if (!mounted) return;
      setState(() {
        isTracking = true;
        selectedStatus = 'On The Way';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Live tracking started')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start live tracking: $e')),
      );
    }
  }

  Future<void> stopLiveTracking() async {
    _trackingTimer?.cancel();
    _trackingTimer = null;

    if (!mounted) return;
    setState(() {
      isTracking = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Live tracking stopped')),
    );
  }

  Future<void> updatePickupStatus(
      String newStatus, {
        bool showSnackBar = true,
      }) async {
    if (pickupId == null) return;

    try {
      setState(() {
        isUpdatingStatus = true;
      });

      await supabase
          .from('pickup')
          .update({'status': newStatus})
          .eq('id', pickupId!);

      if (!mounted) return;

      setState(() {
        selectedStatus = newStatus;
        pickup?['status'] = newStatus;
      });

      if (showSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status updated to $newStatus')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update status: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isUpdatingStatus = false;
      });
    }
  }

  Future<void> logout() async {
    try {
      setState(() {
        isLoggingOut = true;
      });

      _trackingTimer?.cancel();
      _trackingTimer = null;

      await supabase.auth.signOut();

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
            (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoggingOut = false;
      });
    }
  }

  String formatSpeed(double? speedInMeterPerSecond) {
    if (speedInMeterPerSecond == null) return '-';
    final kmh = speedInMeterPerSecond * 3.6;
    return '${kmh.toStringAsFixed(1)} km/h';
  }

  Color getStatusColor(String status) {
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

  Widget buildHeader(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(rw(16), rw(18), rw(16), rw(18)),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B7A56), Color(0xFF045A42)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(rw(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: rw(22),
                backgroundColor: Colors.white24,
                child: Icon(
                  Icons.local_shipping_outlined,
                  color: Colors.white,
                  size: rw(22),
                ),
              ),
              SizedBox(width: rw(10)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: rf(16),
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: rw(2)),
                    Text(
                      widget.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFFA7F3D0),
                        fontWeight: FontWeight.w600,
                        fontSize: rf(11),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: rw(8)),
              InkWell(
                onTap: isAssigningPickup
                    ? null
                    : () async {
                  await loadCollectorCurrentLocationPreview();
                  await loadOrAssignPickup();
                  await loadInitialLiveLocation();
                },
                borderRadius: BorderRadius.circular(rw(18)),
                child: Container(
                  width: rw(34),
                  height: rw(34),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    shape: BoxShape.circle,
                  ),
                  child: isAssigningPickup
                      ? Padding(
                    padding: EdgeInsets.all(rw(8)),
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : Icon(
                    Icons.refresh,
                    color: Colors.white,
                    size: rw(18),
                  ),
                ),
              ),
              SizedBox(width: rw(8)),
              InkWell(
                onTap: isLoggingOut ? null : logout,
                borderRadius: BorderRadius.circular(rw(18)),
                child: Container(
                  width: rw(34),
                  height: rw(34),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    shape: BoxShape.circle,
                  ),
                  child: isLoggingOut
                      ? Padding(
                    padding: EdgeInsets.all(rw(8)),
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : Icon(
                    Icons.logout,
                    color: Colors.white,
                    size: rw(18),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(14)),
          Container(
            padding: EdgeInsets.symmetric(horizontal: rw(10), vertical: rw(8)),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(rw(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.assignment_outlined, color: Colors.white, size: rw(16)),
                SizedBox(width: rw(6)),
                Expanded(
                  child: Text(
                    pickupId == null
                        ? 'No active pickup'
                        : 'Current Pickup: #PCK-$pickupId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: rf(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildActionCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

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
            'Pickup Action',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          SizedBox(
            width: double.infinity,
            height: rw(44),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(rw(16)),
                ),
              ),
              onPressed: isAssigningPickup
                  ? null
                  : () async {
                await loadOrAssignPickup();
                await loadInitialLiveLocation();
              },
              icon: isAssigningPickup
                  ? SizedBox(
                width: rw(16),
                height: rw(16),
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : Icon(Icons.assignment_turned_in_outlined, size: rw(16)),
              label: Text(
                isAssigningPickup ? 'Assigning...' : 'Assign Pickup Now',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: rf(12.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildStatusCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final currentStatus = (pickup?['status'] ?? selectedStatus).toString();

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
        'No pickup available right now.',
        style: TextStyle(
          fontSize: rf(13),
          fontWeight: FontWeight.w600,
          color: const Color(0xFF64748B),
        ),
      )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pickup Status',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: rw(10),
                  vertical: rw(6),
                ),
                decoration: BoxDecoration(
                  color: getStatusColor(currentStatus).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(rw(12)),
                ),
                child: Text(
                  currentStatus,
                  style: TextStyle(
                    color: getStatusColor(currentStatus),
                    fontWeight: FontWeight.w800,
                    fontSize: rf(11.5),
                  ),
                ),
              ),
              const Spacer(),
              if (isTracking)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(8),
                    vertical: rw(5),
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(rw(12)),
                  ),
                  child: Text(
                    'Tracking ON',
                    style: TextStyle(
                      color: AppColors.primaryGreen,
                      fontSize: rf(10.5),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: rw(12)),
          DropdownButtonFormField<String>(
            value: selectedStatus,
            isDense: true,
            decoration: InputDecoration(
              labelText: 'Update Status',
              labelStyle: TextStyle(fontSize: rf(12)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(rw(14)),
              ),
              contentPadding: EdgeInsets.symmetric(
                horizontal: rw(12),
                vertical: rw(12),
              ),
            ),
            items: statusOptions.map((status) {
              return DropdownMenuItem(
                value: status,
                child: Text(
                  status,
                  style: TextStyle(fontSize: rf(12)),
                ),
              );
            }).toList(),
            onChanged: isUpdatingStatus
                ? null
                : (value) {
              if (value != null) {
                setState(() {
                  selectedStatus = value;
                });
              }
            },
          ),
          SizedBox(height: rw(12)),
          SizedBox(
            width: double.infinity,
            height: rw(44),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(rw(16)),
                ),
              ),
              onPressed: isUpdatingStatus
                  ? null
                  : () => updatePickupStatus(selectedStatus),
              icon: isUpdatingStatus
                  ? SizedBox(
                width: rw(16),
                height: rw(16),
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : Icon(Icons.sync_alt, size: rw(16)),
              label: Text(
                isUpdatingStatus ? 'Updating...' : 'Save Status',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: rf(12.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildLocationCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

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
            'Live Location',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          _infoRow(
            icon: Icons.location_on_outlined,
            label: 'Latitude',
            value: currentLatitude?.toStringAsFixed(6) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          _infoRow(
            icon: Icons.place_outlined,
            label: 'Longitude',
            value: currentLongitude?.toStringAsFixed(6) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          _infoRow(
            icon: Icons.explore_outlined,
            label: 'Heading',
            value: currentHeading?.toStringAsFixed(1) ?? '-',
            scale: scale,
          ),
          SizedBox(height: rw(8)),
          _infoRow(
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
                    onPressed: (pickup == null || isTracking)
                        ? null
                        : startLiveTracking,
                    icon: Icon(Icons.play_arrow_rounded, size: rw(18)),
                    label: Text(
                      'Start',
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
                    onPressed: isTracking ? stopLiveTracking : null,
                    icon: Icon(Icons.stop_circle_outlined, size: rw(17)),
                    label: Text(
                      'Stop',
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
            'When tracking is ON, current GPS will be captured every 5 seconds and uploaded to Supabase.',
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

  Widget buildPickupInfoCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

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
        'No pickup found.',
        style: TextStyle(
          fontSize: rf(13),
          fontWeight: FontWeight.w600,
          color: const Color(0xFF64748B),
        ),
      )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pickup Info',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          _infoRow(
            icon: Icons.confirmation_number_outlined,
            label: 'Pickup ID',
            value: '#PCK-${pickup?['id']}',
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.location_city_outlined,
            label: 'Address',
            value: (pickup?['address'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Pickup Date',
            value: (pickup?['pickup_date'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.access_time_outlined,
            label: 'Time Slot',
            value: (pickup?['time_slot'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.scale_outlined,
            label: 'Total Weight',
            value: '${pickup?['total_weight'] ?? 0} kg',
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.eco_outlined,
            label: 'CO2 Reduction',
            value: '+${pickup?['total_co2_reduction'] ?? 0}',
            scale: scale,
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    required double scale,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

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

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: isPageLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
          onRefresh: () async {
            await loadCollectorCurrentLocationPreview();
            await loadOrAssignPickup();
            await refreshPickup();
            await loadInitialLiveLocation();
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(rw(16), rw(16), rw(16), rw(22)),
            children: [
              buildHeader(scale),
              SizedBox(height: rw(14)),
              buildActionCard(scale),
              SizedBox(height: rw(14)),
              buildStatusCard(scale),
              SizedBox(height: rw(14)),
              buildLocationCard(scale),
              SizedBox(height: rw(14)),
              buildPickupInfoCard(scale),
            ],
          ),
        ),
      ),
    );
  }
}