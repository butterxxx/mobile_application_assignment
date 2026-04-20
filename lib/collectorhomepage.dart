import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_colors.dart';
import 'loginpage.dart';
import 'pickupdetailspage.dart';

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

  List<Map<String, dynamic>> assignedPickups = [];
  Map<String, dynamic>? selectedPickup;

  Timer? _trackingTimer;

  double? currentLatitude;
  double? currentLongitude;
  double? currentHeading;
  double? currentSpeed;

  String selectedStatus = 'Assigned';

  int? get pickupId {
    final id = selectedPickup?['id'];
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

  List<String> getAllowedNextStatuses(String currentStatus) {
    switch (currentStatus) {
      case 'Assigned':
        return ['On The Way'];
      case 'On The Way':
        return ['Arrived'];
      case 'Arrived':
        return ['Completed'];
      case 'Completed':
        return [];
      default:
        return [];
    }
  }

  Future<void> initializePage() async {
    try {
      setState(() {
        isPageLoading = true;
      });

      await verifyCollectorRole();
      await loadCollectorCurrentLocationPreview();
      await loadAssignedPickups();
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

  Future<void> loadAssignedPickups() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final response = await supabase
          .from('pickup')
          .select()
          .eq('collector_user_id', user.id)
          .inFilter('status', ['Assigned', 'On The Way', 'Arrived'])
          .order('created_at', ascending: false);

      final pickups = List<Map<String, dynamic>>.from(response);

      if (!mounted) return;

      Map<String, dynamic>? newSelected;

      if (pickups.isEmpty) {
        newSelected = null;
      } else {
        if (selectedPickup != null) {
          final currentId = selectedPickup!['id'];
          for (final p in pickups) {
            if (p['id'] == currentId) {
              newSelected = p;
              break;
            }
          }
        }
        newSelected ??= pickups.first;
      }

      final currentStatus =
      (newSelected?['status'] ?? 'Assigned').toString();
      final nextStatuses = getAllowedNextStatuses(currentStatus);

      setState(() {
        assignedPickups = pickups;
        selectedPickup = newSelected;
        selectedStatus =
        nextStatuses.isNotEmpty ? nextStatuses.first : currentStatus;
      });
    } catch (e) {
      debugPrint('Load assigned pickups failed: $e');
      rethrow;
    }
  }

  Future<void> assignPickupNow() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    setState(() {
      isAssigningPickup = true;
    });

    try {
      final availablePickup = await supabase
          .from('pickup')
          .select()
          .isFilter('collector_user_id', null)
          .eq('status', 'Scheduled')
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      if (availablePickup == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No available pickup found')),
        );
        return;
      }

      final assigned = await supabase
          .from('pickup')
          .update({
        'collector_user_id': user.id,
        'status': 'Assigned',
        'assigned_at': DateTime.now().toIso8601String(),
      })
          .eq('id', availablePickup['id'])
          .isFilter('collector_user_id', null)
          .eq('status', 'Scheduled')
          .select()
          .maybeSingle();

      if (!mounted) return;

      if (assigned == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Assign failed. Usually this means RLS/update permission blocked it.',
            ),
          ),
        );
        return;
      }

      await loadAssignedPickups();

      final assignedMap = Map<String, dynamic>.from(assigned);
      final currentStatus = (assignedMap['status'] ?? 'Assigned').toString();
      final nextStatuses = getAllowedNextStatuses(currentStatus);

      setState(() {
        selectedPickup = assignedMap;
        selectedStatus =
        nextStatuses.isNotEmpty ? nextStatuses.first : currentStatus;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pickup #${assigned['id']} assigned to you')),
      );
    } catch (e) {
      debugPrint('ASSIGN PICKUP ERROR: $e');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Assign pickup error: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isAssigningPickup = false;
      });
    }
  }

  Future<void> refreshSelectedPickup() async {
    if (pickupId == null) {
      await loadAssignedPickups();
      return;
    }

    try {
      final refreshed = await supabase
          .from('pickup')
          .select()
          .eq('id', pickupId!)
          .maybeSingle();

      if (!mounted) return;

      if (refreshed == null) {
        await loadAssignedPickups();
        return;
      }

      final refreshedMap = Map<String, dynamic>.from(refreshed);
      final currentStatus = (refreshedMap['status'] ?? 'Assigned').toString();
      final nextStatuses = getAllowedNextStatuses(currentStatus);

      setState(() {
        selectedPickup = refreshedMap;
        selectedStatus =
        nextStatuses.isNotEmpty ? nextStatuses.first : currentStatus;
      });

      await loadAssignedPickups();
    } catch (e) {
      debugPrint('Refresh selected pickup failed: $e');
    }
  }

  Future<void> loadInitialLiveLocation() async {
    if (pickupId == null) return;

    try {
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
    } catch (e) {
      debugPrint('Load live location failed: $e');
    }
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
        const SnackBar(content: Text('Please select a pickup first')),
      );
      return;
    }

    final allowed = await ensureLocationPermission();
    if (!allowed) return;

    try {
      final currentStatus =
      (selectedPickup?['status'] ?? 'Assigned').toString();

      if (currentStatus == 'Assigned') {
        await updatePickupStatus('On The Way', showSnackBar: false);
      }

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
    if (pickupId == null || selectedPickup == null) return;

    try {
      setState(() {
        isUpdatingStatus = true;
      });

      final currentStatus = (selectedPickup?['status'] ?? 'Assigned').toString();
      final allowedStatuses = getAllowedNextStatuses(currentStatus);

      if (!allowedStatuses.contains(newStatus)) {
        throw Exception('Invalid status transition: $currentStatus -> $newStatus');
      }

      final Map<String, dynamic> updateData = {
        'status': newStatus,
      };

      final now = DateTime.now().toIso8601String();

      if (newStatus == 'On The Way') {
        updateData['on_the_way_at'] = now;
      } else if (newStatus == 'Arrived') {
        updateData['arrived_at'] = now;
      } else if (newStatus == 'Completed') {
        updateData['completed_at'] = now;
      }

      if (newStatus == 'Completed') {
        final pickupData = await supabase
            .from('pickup')
            .select('user_id, total_co2_reduction, co2_released')
            .eq('id', pickupId!)
            .maybeSingle();

        if (pickupData == null) {
          throw Exception('Pickup not found');
        }

        if (pickupData['co2_released'] == true) {
          throw Exception('CO₂ already released for this pickup');
        }

        await supabase
            .from('pickup')
            .update(updateData)
            .eq('id', pickupId!);

        final userId = pickupData['user_id'];
        final pickupCo2 = ((pickupData['total_co2_reduction'] ?? 0) as num)
            .toDouble();

        if (userId != null && pickupCo2 > 0) {
          await supabase.rpc(
            'add_profile_co2',
            params: {
              'p_user_id': userId,
              'p_amount': pickupCo2,
            },
          );

          await supabase
              .from('pickup')
              .update({'co2_released': true})
              .eq('id', pickupId!);
        }

        _trackingTimer?.cancel();
        _trackingTimer = null;
      } else {
        await supabase
            .from('pickup')
            .update(updateData)
            .eq('id', pickupId!);
      }

      if (!mounted) return;

      await refreshSelectedPickup();
      await loadAssignedPickups();

      if (newStatus == 'Completed') {
        setState(() {
          isTracking = false;
        });
      }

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

  Future<void> openPickupDetails() async {
    if (pickupId == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDetailsPage(
          pickupId: pickupId!,
        ),
      ),
    );

    await loadAssignedPickups();
    await refreshSelectedPickup();
    await loadInitialLiveLocation();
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

  void selectPickup(Map<String, dynamic> pickup) async {
    final currentStatus = (pickup['status'] ?? 'Assigned').toString();
    final nextStatuses = getAllowedNextStatuses(currentStatus);

    setState(() {
      selectedPickup = pickup;
      selectedStatus = nextStatuses.isNotEmpty ? nextStatuses.first : currentStatus;
      isTracking = false;
    });

    await loadInitialLiveLocation();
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
                  await loadAssignedPickups();
                  await refreshSelectedPickup();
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
                    selectedPickup == null
                        ? 'No pickup selected'
                        : 'Selected Pickup: #PCK-${selectedPickup!['id']}',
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

  Widget buildAssignedPickupCard(Map<String, dynamic> pickup, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final bool isSelected = selectedPickup?['id'] == pickup['id'];
    final status = (pickup['status'] ?? 'Assigned').toString();
    final address = (pickup['address'] ?? '-').toString();
    final date = (pickup['pickup_date'] ?? '-').toString();
    final timeSlot = (pickup['time_slot'] ?? '-').toString();

    return InkWell(
      borderRadius: BorderRadius.circular(rw(18)),
      onTap: () => selectPickup(pickup),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: EdgeInsets.only(bottom: rw(10)),
        padding: EdgeInsets.all(rw(14)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(18)),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryGreen
                : const Color(0xFFF1F5F9),
            width: isSelected ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: rw(10),
              offset: Offset(0, rw(4)),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: rw(42),
              height: rw(42),
              decoration: BoxDecoration(
                color: getStatusColor(status).withOpacity(0.12),
                borderRadius: BorderRadius.circular(rw(14)),
              ),
              child: Icon(
                Icons.local_shipping_outlined,
                color: getStatusColor(status),
                size: rw(20),
              ),
            ),
            SizedBox(width: rw(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '#PCK-${pickup['id']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: rf(13),
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1F2937),
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: rw(8),
                          vertical: rw(4),
                        ),
                        decoration: BoxDecoration(
                          color: getStatusColor(status).withOpacity(0.10),
                          borderRadius: BorderRadius.circular(rw(10)),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: rf(10),
                            fontWeight: FontWeight.w800,
                            color: getStatusColor(status),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: rw(6)),
                  Text(
                    address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: const Color(0xFF64748B),
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: rw(6)),
                  Text(
                    '$date • $timeSlot',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(10.5),
                      color: const Color(0xFF94A3B8),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildAssignedPickupsSection(double scale) {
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Assigned Pickups',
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
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(rw(10)),
                ),
                child: Text(
                  '${assignedPickups.length}',
                  style: TextStyle(
                    fontSize: rf(10.5),
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryGreen,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(12)),
          if (assignedPickups.isEmpty)
            Text(
              'No assigned pickups yet.',
              style: TextStyle(
                fontSize: rf(13),
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            )
          else
            ...assignedPickups.map(
                  (pickup) => buildAssignedPickupCard(pickup, scale),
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
              onPressed: isAssigningPickup ? null : assignPickupNow,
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
          SizedBox(height: rw(10)),
          SizedBox(
            width: double.infinity,
            height: rw(42),
            child: OutlinedButton.icon(
              onPressed: pickupId == null ? null : openPickupDetails,
              icon: Icon(Icons.open_in_new, size: rw(16)),
              label: Text(
                'View Selected Pickup Details',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: rf(12),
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

    final currentStatus = (selectedPickup?['status'] ?? selectedStatus).toString();
    final allowedStatuses = getAllowedNextStatuses(currentStatus);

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
      child: selectedPickup == null
          ? Text(
        'Please assign or select a pickup first.',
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
            'Selected Pickup Status',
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
          if (allowedStatuses.isEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: rw(12),
                vertical: rw(12),
              ),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(rw(14)),
                color: const Color(0xFFF8FAFC),
              ),
              child: Text(
                currentStatus == 'Completed'
                    ? 'This pickup is already completed'
                    : 'No next status available',
                style: TextStyle(
                  fontSize: rf(12),
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            DropdownButtonFormField<String>(
              value: allowedStatuses.contains(selectedStatus)
                  ? selectedStatus
                  : allowedStatuses.first,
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
              items: allowedStatuses.map((status) {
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
              onPressed: (isUpdatingStatus || allowedStatuses.isEmpty)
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
                    onPressed: (selectedPickup == null || isTracking)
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
            'Tracking works for the currently selected pickup only.',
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
      child: selectedPickup == null
          ? Text(
        'No pickup selected.',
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
            'Selected Pickup Info',
            style: TextStyle(
              fontSize: rf(15),
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: rw(12)),
          _infoRow(
            icon: Icons.confirmation_number_outlined,
            label: 'Pickup ID',
            value: '#PCK-${selectedPickup?['id']}',
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.location_city_outlined,
            label: 'Address',
            value: (selectedPickup?['address'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Pickup Date',
            value: (selectedPickup?['pickup_date'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.access_time_outlined,
            label: 'Time Slot',
            value: (selectedPickup?['time_slot'] ?? '-').toString(),
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.scale_outlined,
            label: 'Total Weight',
            value:
            '${((selectedPickup?['total_weight'] ?? 0) as num).toDouble().toStringAsFixed(2)} kg',
            scale: scale,
          ),
          SizedBox(height: rw(10)),
          _infoRow(
            icon: Icons.eco_outlined,
            label: 'CO2 Reduction',
            value:
            '+${((selectedPickup?['total_co2_reduction'] ?? 0) as num).toDouble().toStringAsFixed(2)}',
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
    double rw(double value2) => value2 * scale;
    double rf(double value2) => value2 * scale;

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
            await loadAssignedPickups();
            await refreshSelectedPickup();
            await loadInitialLiveLocation();
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(rw(16), rw(16), rw(16), rw(22)),
            children: [
              buildHeader(scale),
              SizedBox(height: rw(14)),
              buildAssignedPickupsSection(scale),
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