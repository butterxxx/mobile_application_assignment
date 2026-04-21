import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_colors.dart';
import '../widgets/common_bottom_nav_bar.dart';
import 'activityhistorypage.dart';
import 'addtocartpage.dart';
import 'leaderboardpage.dart';
import 'locationdetailspage.dart';
import 'nearby_recycle_map_page.dart';
import 'pickupcenterpage.dart';
import 'profilepage.dart';
import 'scanrecyclepage.dart';

class HomePage extends StatefulWidget {
  final String fullName;
  final String email;

  const HomePage({
    super.key,
    required this.fullName,
    required this.email,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final supabase = Supabase.instance.client;

  String profileImageUrl = '';
  bool isProfileLoading = true;
  bool isPageLoading = true;

  int cartItemCount = 0;
  int activePickupCount = 0;
  int completedPickupCount = 0;
  int userRank = 0;

  double totalCo2Reduction = 0;

  int completedActivityCount = 0;

  Position? _currentPosition;

  List<Map<String, dynamic>> nearbyStations = [];
  List<Map<String, dynamic>> recentActivities = [];

  @override
  void initState() {
    super.initState();
    fetchHomeData();
  }

  Future<void> fetchHomeData() async {
    try {
      if (mounted) {
        setState(() {
          isPageLoading = true;
        });
      }

      await Future.wait([
        loadProfileData(),
        loadCartItemCount(),
        loadPickupSummary(),
        loadUserRank(),
        loadCurrentLocation(),
        loadNearbyStations(),
        loadRecentActivities(),
      ]);
    } catch (e) {
      debugPrint('Failed to load homepage data: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load homepage: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isPageLoading = false;
      });
    }
  }

  Future<void> loadProfileData() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        if (!mounted) return;
        setState(() {
          isProfileLoading = false;
        });
        return;
      }

      final profile = await supabase
          .from('profiles')
          .select('profile_image_url, co2reduction')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;

      if (profile != null) {
        setState(() {
          profileImageUrl = (profile['profile_image_url'] ?? '').toString();
          totalCo2Reduction =
              ((profile['co2reduction'] ?? 0) as num).toDouble();
        });
      }
    } catch (e) {
      debugPrint('Failed to load profile data: $e');
    } finally {
      if (!mounted) return;
      setState(() {
        isProfileLoading = false;
      });
    }
  }

  Future<void> loadCartItemCount() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final response = await supabase
          .from('cart')
          .select('cart_id')
          .eq('user_id', user.id)
          .eq('status', 0);

      if (!mounted) return;

      setState(() {
        cartItemCount = List<Map<String, dynamic>>.from(response).length;
      });
    } catch (e) {
      debugPrint('Failed to load cart item count: $e');
    }
  }

  Future<void> loadPickupSummary() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final pickupResponse = await supabase
          .from('pickup')
          .select('id, status')
          .eq('user_id', user.id);

      final dropoffResponse = await supabase
          .from('dropoff')
          .select('id, status')
          .eq('user_id', user.id);

      final pickups = List<Map<String, dynamic>>.from(pickupResponse);
      final dropoffs = List<Map<String, dynamic>>.from(dropoffResponse);

      if (!mounted) return;

      final activePickupTotal = pickups.where((item) {
        final status = (item['status'] ?? '').toString().trim();
        return [
          'Scheduled',
          'Assigned',
          'On The Way',
          'Arrived',
        ].contains(status);
      }).length;

      final completedPickupTotal = pickups.where((item) {
        final status = (item['status'] ?? '').toString().trim().toLowerCase();
        return status == 'completed';
      }).length;

      final completedDropoffTotal = dropoffs.where((item) {
        final status = (item['status'] ?? '').toString().trim().toLowerCase();
        return status == 'completed';
      }).length;

      setState(() {
        activePickupCount = activePickupTotal;
        completedActivityCount = completedPickupTotal + completedDropoffTotal;
      });
    } catch (e) {
      debugPrint('Failed to load pickup/dropoff summary: $e');
    }
  }

  Future<void> loadUserRank() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final response = await supabase.rpc(
        'get_leaderboard',
        params: {'period': 'all_time'},
      );

      final rows = List<Map<String, dynamic>>.from(
        (response as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );

      int rank = 0;
      for (final row in rows) {
        final rowUserId = (row['user_id'] ?? '').toString();
        if (rowUserId == user.id) {
          final rawRank = row['rank'];
          if (rawRank is int) {
            rank = rawRank;
          } else if (rawRank is num) {
            rank = rawRank.toInt();
          } else {
            rank = int.tryParse(rawRank.toString()) ?? 0;
          }
          break;
        }
      }

      if (!mounted) return;
      setState(() {
        userRank = rank;
      });
    } catch (e) {
      debugPrint('Failed to load user rank: $e');
    }
  }

  Future<void> loadCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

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
    } catch (e) {
      debugPrint('Failed to load current location: $e');
    }
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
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

  Future<void> loadNearbyStations() async {
    try {
      final response = await supabase
          .from('recycling_centers')
          .select()
          .eq('is_active', true)
          .eq('status', 'approved');

      final all = List<Map<String, dynamic>>.from(response);

      final mapped = all.map((item) {
        final lat = _toDouble(item['latitude'] ?? item['lat']);
        final lng = _toDouble(item['longitude'] ?? item['lng']);
        final distance = _calculateDistanceKm(lat, lng);

        return {
          ...item,
          'latitude': lat,
          'longitude': lng,
          'distance_km': distance,
        };
      }).where((item) {
        return item['latitude'] != null && item['longitude'] != null;
      }).toList();

      mapped.sort((a, b) {
        final aDistance = (a['distance_km'] as double?) ?? 999999;
        final bDistance = (b['distance_km'] as double?) ?? 999999;
        return aDistance.compareTo(bDistance);
      });

      if (!mounted) return;
      setState(() {
        nearbyStations = mapped.take(2).toList();
      });
    } catch (e) {
      debugPrint('Failed to load nearby stations: $e');
    }
  }

  Future<void> loadRecentActivities() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final pickupResponse = await supabase
          .from('pickup')
          .select('id, status, pickup_date, created_at, total_co2_reduction')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final dropoffResponse = await supabase
          .from('dropoff')
          .select('id, status, dropoff_date, created_at, total_co2_reduction')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final pickups =
      List<Map<String, dynamic>>.from(pickupResponse).map((item) {
        return {
          ...item,
          'activity_type': 'pickup',
          'activity_date': item['created_at'],
        };
      }).toList();

      final dropoffs =
      List<Map<String, dynamic>>.from(dropoffResponse).map((item) {
        return {
          ...item,
          'activity_type': 'dropoff',
          'activity_date': item['created_at'],
        };
      }).toList();

      final allActivities = [...pickups, ...dropoffs];

      allActivities.sort((a, b) {
        final aDate =
            DateTime.tryParse((a['activity_date'] ?? '').toString()) ??
                DateTime(2000);
        final bDate =
            DateTime.tryParse((b['activity_date'] ?? '').toString()) ??
                DateTime(2000);
        return bDate.compareTo(aDate);
      });

      if (!mounted) return;
      setState(() {
        recentActivities = allActivities.take(4).toList();
      });
    } catch (e) {
      debugPrint('Failed to load recent activities: $e');
    }
  }

  Future<void> openProfilePage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePage(
          fullName: widget.fullName,
          email: widget.email,
        ),
      ),
    );

    await fetchHomeData();
  }

  Future<void> openCartPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const AddToCartPage(),
      ),
    );

    await fetchHomeData();
  }

  Future<void> openScanPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ScanRecyclePage(),
      ),
    );

    await fetchHomeData();
  }

  Future<void> openPickupPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PickupCenterPage(),
      ),
    );

    await fetchHomeData();
  }

  Future<void> openActivityHistoryPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ActivityHistoryPage(),
      ),
    );

    await fetchHomeData();
  }

  void openStationsPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NearbyRecycleMapPage(),
      ),
    );
  }

  void openLeaderboardPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const LeaderboardPage(),
      ),
    );
  }

  void _openStationDetails(Map<String, dynamic> station) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LocationDetailsPage(location: station),
      ),
    );
  }

  Widget buildProfileAvatar(double scale) {
    final size = 40.0 * scale;

    if (isProfileLoading) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(size / 2),
        ),
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(size / 2),
        border: Border.all(color: Colors.white, width: 2),
        image: profileImageUrl.isNotEmpty
            ? DecorationImage(
          image: NetworkImage(profileImageUrl),
          fit: BoxFit.cover,
        )
            : null,
      ),
      child: profileImageUrl.isEmpty
          ? Icon(
        Icons.person_outline,
        size: 20 * scale,
        color: const Color(0xFF475569),
      )
          : null,
    );
  }

  Widget buildCartIcon(double scale) {
    final size = 40.0 * scale;

    return GestureDetector(
      onTap: openCartPage,
      child: Stack(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size / 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8 * scale,
                  offset: Offset(0, 3 * scale),
                ),
              ],
            ),
            child: Icon(
              Icons.shopping_bag_outlined,
              size: 20 * scale,
              color: const Color(0xFF1E293B),
            ),
          ),
          if (cartItemCount > 0)
            Positioned(
              right: 2,
              top: 2,
              child: Container(
                width: 16 * scale,
                height: 16 * scale,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    cartItemCount > 9 ? '9+' : '$cartItemCount',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 8 * scale,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopBar(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: rw(34),
                    height: rw(34),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(rw(11)),
                    ),
                    child: Icon(
                      Icons.eco,
                      color: AppColors.darkGreen,
                      size: rw(20),
                    ),
                  ),
                  SizedBox(width: rw(8)),
                  Text(
                    "EcoScan",
                    style: TextStyle(
                      fontSize: rf(24),
                      fontWeight: FontWeight.w900,
                      color: AppColors.darkGreen,
                    ),
                  ),
                ],
              ),
              SizedBox(height: rw(8)),
              Text(
                "Welcome, ${widget.fullName}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: rf(14),
                  color: const Color(0xFF334155),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: rw(10)),
        Row(
          children: [
            buildCartIcon(scale),
            SizedBox(width: rw(10)),
            GestureDetector(
              onTap: openProfilePage,
              child: buildProfileAvatar(scale),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompactImpactCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return GestureDetector(
      onTap: openLeaderboardPage,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(rw(18)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(rw(24)),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A7A53),
              Color(0xFF0F9D7A),
              Color(0xFF34D399),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withOpacity(0.22),
              blurRadius: rw(16),
              offset: Offset(0, rw(8)),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: rw(44),
                  height: rw(44),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(rw(14)),
                  ),
                  child: Icon(
                    Icons.eco_outlined,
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
                        'Total CO₂ Reduction',
                        style: TextStyle(
                          fontSize: rf(11),
                          color: const Color(0xFFD1FAE5),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: rw(2)),
                      Text(
                        '${totalCo2Reduction.toStringAsFixed(2)} kg',
                        style: TextStyle(
                          fontSize: rf(22),
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(10),
                    vertical: rw(7),
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(rw(12)),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.14),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events,
                        size: rw(14),
                        color: Colors.amber[300],
                      ),
                      SizedBox(width: rw(4)),
                      Text(
                        userRank > 0 ? '#$userRank' : 'Rank',
                        style: TextStyle(
                          fontSize: rf(10.5),
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(16)),
            Row(
              children: [
                Expanded(
                  child: _buildHeroMiniStat(
                    label: 'Cart',
                    value: '$cartItemCount',
                    scale: scale,
                  ),
                ),
                SizedBox(width: rw(10)),
                Expanded(
                  child: _buildHeroMiniStat(
                    label: 'Pickups',
                    value: '$activePickupCount',
                    scale: scale,
                  ),
                ),
                SizedBox(width: rw(10)),
                Expanded(
                  child: _buildHeroMiniStat(
                    label: 'Done',
                    value: '$completedActivityCount',
                    scale: scale,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroMiniStat({
    required String label,
    required String value,
    required double scale,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: rw(10),
        vertical: rw(12),
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(rw(14)),
        border: Border.all(
          color: Colors.white.withOpacity(0.10),
        ),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: rf(16),
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          SizedBox(height: rw(2)),
          Text(
            label,
            style: TextStyle(
              fontSize: rf(10),
              color: const Color(0xFFD1FAE5),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(
      String title,
      String actionText,
      double scale, {
        VoidCallback? onTap,
      }) {
    double rf(double value) => value * scale;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: rf(18),
              fontWeight: FontWeight.w900,
              color: const Color(0xFF1E293B),
            ),
          ),
        ),
        if (actionText.isNotEmpty)
          GestureDetector(
            onTap: onTap,
            child: Text(
              actionText,
              style: TextStyle(
                fontSize: rf(12),
                fontWeight: FontWeight.w800,
                color: AppColors.primaryGreen,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildNearbyStationCard(Map<String, dynamic> station, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final title =
    (station['name'] ?? station['point_name'] ?? 'Recycle Station')
        .toString();

    final subtitle =
    (station['address'] ?? station['full_address'] ?? 'No address')
        .toString();

    final imageUrl = (station['image_url'] ?? '').toString().trim();

    final distance = station['distance_km'] as double?;
    final distanceText =
    distance == null ? 'Nearby' : '${distance.toStringAsFixed(1)} km';

    final List<Color> topColors = [
      const Color(0xFF22C55E),
      const Color(0xFF0EA5E9),
      const Color(0xFFF59E0B),
      const Color(0xFF8B5CF6),
    ];

    final coverColor =
    topColors[(station['id'] ?? 0).hashCode.abs() % topColors.length];

    return GestureDetector(
      onTap: () => _openStationDetails(station),
      child: Container(
        width: rw(235),
        margin: EdgeInsets.only(right: rw(12)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: rw(10),
              offset: Offset(0, rw(4)),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: rw(118),
              decoration: BoxDecoration(
                color: coverColor,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(rw(20)),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(rw(20)),
                      ),
                      child: imageUrl.isNotEmpty
                          ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: coverColor,
                            child: Center(
                              child: Icon(
                                Icons.recycling,
                                size: rw(34),
                                color: Colors.white,
                              ),
                            ),
                          );
                        },
                      )
                          : Container(
                        color: coverColor,
                        child: Center(
                          child: Icon(
                            Icons.recycling,
                            size: rw(34),
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: rw(10),
                    left: rw(10),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: rw(8),
                        vertical: rw(5),
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(rw(12)),
                      ),
                      child: Text(
                        distanceText,
                        style: TextStyle(
                          fontSize: rf(11),
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: rw(10),
                    bottom: rw(10),
                    child: Container(
                      width: rw(42),
                      height: rw(42),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(rw(14)),
                      ),
                      child: Icon(
                        Icons.location_on_outlined,
                        size: rw(22),
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(rw(12), rw(12), rw(12), rw(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: rf(15),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E293B),
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: rw(6)),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: rf(11),
                        color: AppColors.textGrey,
                        height: 1.35,
                      ),
                    ),
                    SizedBox(height: rw(10)),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: rw(14),
                          color: AppColors.primaryGreen,
                        ),
                        SizedBox(width: rw(4)),
                        Expanded(
                          child: Text(
                            'View details',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(10.5),
                              color: AppColors.primaryGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentActivityCard(Map<String, dynamic> activity, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final type = (activity['activity_type'] ?? '').toString();
    final status = (activity['status'] ?? '').toString();
    final totalCo2 = ((activity['total_co2_reduction'] ?? 0) as num).toDouble();

    final bool isPickup = type == 'pickup';
    final String title = isPickup ? 'Pickup' : 'Drop-off';
    final String subtitle = isPickup
        ? '$status • ${(activity['pickup_date'] ?? '-').toString()}'
        : '$status • ${(activity['dropoff_date'] ?? '-').toString()}';

    final IconData icon = isPickup
        ? Icons.local_shipping_outlined
        : Icons.store_mall_directory_outlined;

    final Color accentColor =
    isPickup ? const Color(0xFF2563EB) : const Color(0xFF10B981);

    return Container(
      margin: EdgeInsets.only(bottom: rw(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: rw(8),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: rw(5),
            height: rw(88),
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(rw(18)),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(rw(14)),
              child: Row(
                children: [
                  Container(
                    width: rw(42),
                    height: rw(42),
                    decoration: BoxDecoration(
                      color: isPickup
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(rw(21)),
                    ),
                    child: Icon(
                      icon,
                      color: accentColor,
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
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: rf(14),
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: rw(8),
                                vertical: rw(4),
                              ),
                              decoration: BoxDecoration(
                                color: isPickup
                                    ? const Color(0xFFEFF6FF)
                                    : const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(rw(10)),
                              ),
                              child: Text(
                                isPickup ? 'PICKUP' : 'DROP-OFF',
                                style: TextStyle(
                                  fontSize: rf(9.5),
                                  color: accentColor,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: rw(4)),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: rf(12),
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: rw(8)),
                  Text(
                    '+${totalCo2.toStringAsFixed(1)} kg',
                    style: TextStyle(
                      fontSize: rf(11),
                      color: AppColors.primaryGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanBanner(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return GestureDetector(
      onTap: openScanPage,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(rw(16)),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(rw(20)),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: [
            Container(
              width: rw(46),
              height: rw(46),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B),
                borderRadius: BorderRadius.circular(rw(14)),
              ),
              child: Icon(
                Icons.camera_alt,
                color: Colors.white,
                size: rw(22),
              ),
            ),
            SizedBox(width: rw(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Scan item instantly',
                    style: TextStyle(
                      fontSize: rf(14),
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF92400E),
                    ),
                  ),
                  SizedBox(height: rw(3)),
                  Text(
                    'Use camera to identify recyclable items faster.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11),
                      color: const Color(0xFFB45309),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: rw(16),
              color: const Color(0xFFB45309),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: const Color(0xFFF3F8F4),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFDFF6E8),
              Color(0xFFF3F8F4),
              Color(0xFFF7F9F8),
            ],
            stops: [0.0, 0.22, 0.45],
          ),
        ),
        child: SafeArea(
          child: isPageLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
            onRefresh: fetchHomeData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                rw(16),
                rw(14),
                rw(16),
                rw(110),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTopBar(scale),
                  SizedBox(height: rw(18)),
                  _buildCompactImpactCard(scale),
                  SizedBox(height: rw(16)),
                  _buildScanBanner(scale),
                  SizedBox(height: rw(22)),
                  _buildSectionTitle(
                    "Nearby Stations",
                    "View Map",
                    scale,
                    onTap: openStationsPage,
                  ),
                  SizedBox(height: rw(12)),
                  if (nearbyStations.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(rw(18)),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(rw(18)),
                      ),
                      child: Text(
                        'No nearby stations available',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13 * scale,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: rw(270),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: nearbyStations.length,
                        itemBuilder: (context, index) {
                          return _buildNearbyStationCard(
                            nearbyStations[index],
                            scale,
                          );
                        },
                      ),
                    ),
                  SizedBox(height: rw(20)),
                  _buildSectionTitle(
                    "Recent Activity",
                    recentActivities.isEmpty ? "" : "See All",
                    scale,
                    onTap: openActivityHistoryPage,
                  ),
                  SizedBox(height: rw(12)),
                  if (recentActivities.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(rw(18)),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(rw(18)),
                      ),
                      child: Text(
                        'No recent activity yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13 * scale,
                          color: const Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    ...recentActivities.map(
                          (activity) =>
                          _buildRecentActivityCard(activity, scale),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: CommonBottomNavBar(
        currentTab: BottomNavType.home,
        onHomeTap: () {},
        onStationsTap: openStationsPage,
        onScanTap: openScanPage,
        onPickupsTap: openPickupPage,
        onHistoryTap: openActivityHistoryPage,
      ),
    );
  }
}