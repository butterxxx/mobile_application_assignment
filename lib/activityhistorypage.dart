import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_colors.dart';
import '../widgets/common_bottom_nav_bar.dart';
import 'homepage.dart';
import 'nearby_recycle_map_page.dart';
import 'pickupcenterpage.dart';
import 'pickupdetailspage.dart';
import 'scanrecyclepage.dart';
import 'dropoffhistorypage.dart';

class ActivityHistoryPage extends StatefulWidget {
  const ActivityHistoryPage({super.key});

  @override
  State<ActivityHistoryPage> createState() => _ActivityHistoryPageState();
}

class _ActivityHistoryPageState extends State<ActivityHistoryPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  List<Map<String, dynamic>> activities = [];
  String selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    fetchActivities();
  }

  Future<void> fetchActivities() async {
    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        setState(() {
          activities = [];
          isLoading = false;
        });
        return;
      }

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

      final all = [...pickups, ...dropoffs];

      all.sort((a, b) {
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
        activities = all;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load activity history: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get filteredActivities {
    if (selectedFilter == 'Pickup') {
      return activities
          .where((item) => (item['activity_type'] ?? '') == 'pickup')
          .toList();
    }
    if (selectedFilter == 'Drop-off') {
      return activities
          .where((item) => (item['activity_type'] ?? '') == 'dropoff')
          .toList();
    }
    return activities;
  }

  String formatDateTime(dynamic rawDate) {
    if (rawDate == null) return '-';

    final parsed = DateTime.tryParse(rawDate.toString());
    if (parsed == null) return rawDate.toString();

    final local = parsed.toLocal();
    return DateFormat('dd MMM yyyy, hh:mm a').format(local);
  }

  String formatShortDate(dynamic rawDate) {
    if (rawDate == null) return '-';

    final parsed = DateTime.tryParse(rawDate.toString());
    if (parsed == null) return rawDate.toString();

    return DateFormat('dd MMM yyyy').format(parsed.toLocal());
  }

  Future<void> _openActivityDetails(Map<String, dynamic> activity) async {
    final type = (activity['activity_type'] ?? '').toString();

    if (type == 'pickup') {
      final rawId = activity['id'];
      final pickupId = rawId is num ? rawId.toInt() : int.tryParse('$rawId');

      if (pickupId == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid pickup id')),
        );
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PickupDetailsPage(
            pickupId: pickupId,
          ),
        ),
      );

      await fetchActivities();
      return;
    }

    if (type == 'dropoff') {
      try {
        final rawId = activity['id'];

        final response = await supabase
            .from('dropoff')
            .select('''
            id,
            location_name,
            location_address,
            dropoff_date,
            status,
            proof_photo_url,
            total_weight,
            total_co2_reduction,
            created_at,
            latitude,
            longitude,
            dropoff_items (
                id,
                cart_id,
                item_name,
                category,
                quantity,
                weight,
                co2_reduction,
                created_at,
                cart:cart_id (
                  image_url
                )
              )
          ''')
            .eq('id', rawId)
            .maybeSingle();

        if (!mounted) return;

        if (response == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Drop-off record not found')),
          );
          return;
        }

        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DropOffDetailsPage(
              record: Map<String, dynamic>.from(response),
            ),
          ),
        );

        await fetchActivities();
        return;
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to open drop-off details: $e')),
        );
        return;
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unknown activity type')),
    );
  }

  Widget _buildFilterTabs(double scale) {
    final filters = ['All', 'Pickup', 'Drop-off'];

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    Alignment _getThumbAlignment() {
      switch (selectedFilter) {
        case 'Pickup':
          return Alignment.center;
        case 'Drop-off':
          return Alignment.centerRight;
        case 'All':
        default:
          return Alignment.centerLeft;
      }
    }

    return Container(
      height: rw(52),
      padding: EdgeInsets.all(rw(5)),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F1),
        borderRadius: BorderRadius.circular(rw(18)),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            alignment: _getThumbAlignment(),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: rw(1)),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(rw(14)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: rw(6),
                      offset: Offset(0, rw(2)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: filters.map((filter) {
              final isSelected = selectedFilter == filter;

              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(rw(14)),
                  onTap: () {
                    if (selectedFilter == filter) return;
                    setState(() {
                      selectedFilter = filter;
                    });
                  },
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeInOut,
                      style: TextStyle(
                        fontSize: rf(12),
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? const Color(0xFF1E293B)
                            : const Color(0xFF64748B),
                      ),
                      child: Text(filter),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget buildActivityCard(Map<String, dynamic> activity, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final type = (activity['activity_type'] ?? '').toString();
    final status = (activity['status'] ?? '').toString();
    final totalCo2 = ((activity['total_co2_reduction'] ?? 0) as num).toDouble();

    final bool isPickup = type == 'pickup';

    final String title = isPickup ? 'Pickup' : 'Drop-off';
    final String secondaryDate = isPickup
        ? formatShortDate(activity['pickup_date'])
        : formatShortDate(activity['dropoff_date']);

    final String exactDateTime = formatDateTime(activity['created_at']);

    final IconData icon = isPickup
        ? Icons.local_shipping_outlined
        : Icons.store_mall_directory_outlined;

    final Color accentColor =
    isPickup ? const Color(0xFF2563EB) : const Color(0xFF10B981);

    final Color softBg =
    isPickup ? const Color(0xFFEFF6FF) : const Color(0xFFECFDF5);

    final String badgeText = isPickup ? 'PICKUP' : 'DROP-OFF';

    return InkWell(
      borderRadius: BorderRadius.circular(rw(20)),
      onTap: () => _openActivityDetails(activity),
      child: Container(
        margin: EdgeInsets.only(bottom: rw(12)),
        padding: EdgeInsets.all(rw(14)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: rw(8),
              offset: Offset(0, rw(4)),
            ),
          ],
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: rw(46),
              height: rw(46),
              decoration: BoxDecoration(
                color: softBg,
                borderRadius: BorderRadius.circular(rw(16)),
              ),
              child: Icon(
                icon,
                color: accentColor,
                size: rw(22),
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
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      SizedBox(width: rw(8)),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: rw(8),
                          vertical: rw(4),
                        ),
                        decoration: BoxDecoration(
                          color: softBg,
                          borderRadius: BorderRadius.circular(rw(10)),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontSize: rf(9.5),
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: rw(5)),
                  Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: rw(5)),
                  Text(
                    secondaryDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11),
                      color: const Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: rw(3)),
                  Text(
                    exactDateTime,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(10.5),
                      color: const Color(0xFF94A3B8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: rw(8)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(8),
                    vertical: rw(5),
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(rw(10)),
                  ),
                  child: Text(
                    '+${totalCo2.toStringAsFixed(2)} kg',
                    style: TextStyle(
                      fontSize: rf(10),
                      color: AppColors.primaryGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SizedBox(height: rw(8)),
                Icon(
                  Icons.chevron_right,
                  color: const Color(0xFF94A3B8),
                  size: rw(18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _goHome() async {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => const HomePage(
          fullName: 'User',
          email: '',
        ),
      ),
          (route) => false,
    );
  }

  void _goStations() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NearbyRecycleMapPage(),
      ),
    );
  }

  void _goScan() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ScanRecyclePage(),
      ),
    );
  }

  void _goPickups() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PickupCenterPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(rw(16), rw(14), rw(16), rw(10)),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(rw(20)),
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
                      'Activity History',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: rf(22),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(rw(16), rw(4), rw(16), rw(10)),
              child: _buildFilterTabs(scale),
            ),
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                onRefresh: fetchActivities,
                child: filteredActivities.isEmpty
                    ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: rw(16)),
                  children: [
                    SizedBox(height: rw(120)),
                    Center(
                      child: Text(
                        'No activity history yet',
                        style: TextStyle(
                          fontSize: rf(14),
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                )
                    : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    rw(16),
                    rw(8),
                    rw(16),
                    rw(18),
                  ),
                  children: [
                    Text(
                      '${filteredActivities.length} record(s)',
                      style: TextStyle(
                        fontSize: rf(12),
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                    SizedBox(height: rw(12)),
                    ...filteredActivities.map(
                          (activity) =>
                          buildActivityCard(activity, scale),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: CommonBottomNavBar(
        currentTab: BottomNavType.history,
        onHomeTap: _goHome,
        onStationsTap: _goStations,
        onScanTap: _goScan,
        onPickupsTap: _goPickups,
        onHistoryTap: () {},
      ),
    );
  }
}