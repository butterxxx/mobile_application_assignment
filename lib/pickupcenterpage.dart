import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'addtocartpage.dart';
import 'pickuptrackingpage.dart';
import 'pickupdetailspage.dart';
import 'homepage.dart';
import '../utils/app_colors.dart';

class PickupCenterPage extends StatefulWidget {
  const PickupCenterPage({super.key});

  @override
  State<PickupCenterPage> createState() => _PickupCenterPageState();
}

class _PickupCenterPageState extends State<PickupCenterPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  List<Map<String, dynamic>> activePickups = [];
  List<Map<String, dynamic>> pickupHistory = [];
  int cartItemCount = 0;

  static const List<String> activeStatuses = [
    'Scheduled',
    'Assigned',
    'On The Way',
    'Arrived',
  ];

  static const List<String> historyStatuses = [
    'Completed',
    'Cancelled',
  ];

  @override
  void initState() {
    super.initState();
    fetchPageData();
  }

  Future<void> fetchPageData() async {
    try {
      setState(() {
        isLoading = true;
      });

      await Future.wait([
        fetchPickups(),
        fetchCartItemCount(),
      ]);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load pickup center: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> fetchPickups() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        activePickups = [];
        pickupHistory = [];
      });
      return;
    }

    final response = await supabase
        .from('pickup')
        .select()
        .eq('user_id', user.id)
        .order('created_at', ascending: false);

    final allPickups = List<Map<String, dynamic>>.from(response);

    if (!mounted) return;

    setState(() {
      activePickups = allPickups.where((item) {
        final status = (item['status'] ?? '').toString().trim();
        return activeStatuses.contains(status);
      }).toList();

      pickupHistory = allPickups.where((item) {
        final status = (item['status'] ?? '').toString().trim();
        return historyStatuses.contains(status);
      }).toList();
    });
  }

  Future<void> fetchCartItemCount() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        cartItemCount = 0;
      });
      return;
    }

    final response = await supabase
        .from('cart')
        .select('cart_id')
        .eq('user_id', user.id)
        .eq('status', 0);

    if (!mounted) return;

    setState(() {
      cartItemCount = List<Map<String, dynamic>>.from(response).length;
    });
  }

  Future<void> openCartPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const AddToCartPage(),
      ),
    );
    await fetchPageData();
  }

  void openHomePage() {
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

  void openStationsPage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Stations page coming soon')),
    );
  }

  void openHistoryPage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('History page coming soon')),
    );
  }

  Future<void> openPickupDetailsPage(int pickupId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDetailsPage(
          pickupId: pickupId,
        ),
      ),
    );
    await fetchPageData();
  }

  String get cartCountText {
    if (cartItemCount == 1) return '1 item';
    return '$cartItemCount items';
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

  String buildCardSubtitle(Map<String, dynamic> pickup) {
    final date = (pickup['pickup_date'] ?? '-').toString();
    final timeSlot = (pickup['time_slot'] ?? '').toString();
    return '$date ${timeSlot.isEmpty ? '' : '• $timeSlot'}'.trim();
  }

  Widget buildTopCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0A7A53),
            Color(0xFF0F9D7A),
          ],
        ),
        borderRadius: BorderRadius.circular(rw(24)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withOpacity(0.18),
            blurRadius: rw(12),
            offset: Offset(0, rw(6)),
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
                  'Ready for Collection?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: rf(16),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                width: rw(40),
                height: rw(40),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.local_shipping_outlined,
                  color: Colors.white,
                  size: rw(18),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(6)),
          Text(
            'Review your items before scheduling.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: const Color(0xFFD1FAE5),
              fontSize: rf(11),
            ),
          ),
          SizedBox(height: rw(14)),
          InkWell(
            borderRadius: BorderRadius.circular(rw(20)),
            onTap: openCartPage,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: rw(14),
                vertical: rw(12),
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(18)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.shopping_bag_outlined,
                    color: AppColors.darkGreen,
                    size: rw(18),
                  ),
                  SizedBox(width: rw(8)),
                  Expanded(
                    child: Text(
                      'Go to Recycle Cart',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.darkGreen,
                        fontSize: rf(13),
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: rw(10),
                      vertical: rw(5),
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F8EE),
                      borderRadius: BorderRadius.circular(rw(12)),
                    ),
                    child: Text(
                      cartCountText,
                      style: TextStyle(
                        fontSize: rf(10),
                        color: AppColors.primaryGreen,
                        fontWeight: FontWeight.w700,
                      ),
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

  Widget _buildPickupPhoto(String? photoUrl, double scale) {
    double rw(double value) => value * scale;

    if (photoUrl == null || photoUrl.trim().isEmpty) {
      return Container(
        decoration: const BoxDecoration(
          color: Color(0xFFE8EEF0),
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(22),
          ),
        ),
        child: Center(
          child: Icon(
            Icons.image_outlined,
            color: const Color(0xFF94A3B8),
            size: rw(26),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(rw(22)),
      ),
      child: Image.network(
        photoUrl,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            color: const Color(0xFFE8EEF0),
            child: Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: const Color(0xFF94A3B8),
                size: rw(26),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget buildActivePickupCard(Map<String, dynamic> pickup, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final status = (pickup['status'] ?? 'Scheduled').toString();
    final dateText = buildCardSubtitle(pickup);
    final photoUrl = (pickup['proof_photo_url'] ?? '').toString();

    return InkWell(
      borderRadius: BorderRadius.circular(rw(22)),
      onTap: () => openPickupDetailsPage((pickup['id'] as num).toInt()),
      child: Container(
        width: rw(285),
        margin: EdgeInsets.only(right: rw(12)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: rw(8),
              offset: Offset(0, rw(4)),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: rw(88),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(rw(22)),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _buildPickupPhoto(photoUrl, scale),
                  ),
                  Positioned(
                    left: rw(12),
                    top: rw(10),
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
                        status.toUpperCase(),
                        style: TextStyle(
                          fontSize: rf(9.5),
                          fontWeight: FontWeight.w800,
                          color: getStatusColor(status),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: rw(12),
                    top: rw(10),
                    child: SizedBox(
                      height: rw(32),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1F2937),
                          elevation: 0,
                          padding: EdgeInsets.symmetric(horizontal: rw(12)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(rw(18)),
                            side: const BorderSide(color: Color(0xFFE5E7EB)),
                          ),
                        ),
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PickupTrackingPage(
                                pickupId: pickup['id'],
                              ),
                            ),
                          );
                          await fetchPageData();
                        },
                        child: Text(
                          'Track →',
                          style: TextStyle(
                            fontSize: rf(11),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(rw(14), rw(10), rw(14), rw(12)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Mixed Recycle Items',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(14),
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1F2937),
                    ),
                  ),
                  SizedBox(height: rw(4)),
                  Text(
                    dateText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(10),
                      color: const Color(0xFF94A3B8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: rw(4)),
                  Text(
                    '#PCK-${pickup['id']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(10),
                      color: AppColors.textGrey,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: rw(8)),
                  Row(
                    children: [
                      Icon(
                        Icons.open_in_new,
                        size: rw(14),
                        color: AppColors.primaryGreen,
                      ),
                      SizedBox(width: rw(4)),
                      Text(
                        'View Details',
                        style: TextStyle(
                          fontSize: rf(10.5),
                          color: AppColors.primaryGreen,
                          fontWeight: FontWeight.w700,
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

  Widget buildHistoryCard(Map<String, dynamic> pickup, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final status = (pickup['status'] ?? '').toString();
    final totalCo2 = (pickup['total_co2_reduction'] ?? 0).toDouble();

    return InkWell(
      borderRadius: BorderRadius.circular(rw(18)),
      onTap: () => openPickupDetailsPage((pickup['id'] as num).toInt()),
      child: Container(
        margin: EdgeInsets.only(bottom: rw(12)),
        padding: EdgeInsets.all(rw(14)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(18)),
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Row(
          children: [
            Container(
              width: rw(42),
              height: rw(42),
              decoration: BoxDecoration(
                color: status == 'Completed'
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                status == 'Completed'
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                size: rw(18),
                color: status == 'Completed'
                    ? AppColors.primaryGreen
                    : Colors.redAccent,
              ),
            ),
            SizedBox(width: rw(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status == 'Completed'
                        ? 'Completed Pickup'
                        : 'Pickup Cancelled',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(13),
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1F2937),
                    ),
                  ),
                  SizedBox(height: rw(4)),
                  Text(
                    '$status • ${(pickup['pickup_date'] ?? '').toString()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11),
                      color: const Color(0xFF94A3B8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (status == 'Completed')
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
                  '+${totalCo2.toStringAsFixed(2)} CO₂',
                  style: TextStyle(
                    fontSize: rf(10),
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required double scale,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 22 * scale,
            color: isSelected
                ? AppColors.primaryGreen
                : const Color(0xFF94A3B8),
          ),
          SizedBox(height: 3 * scale),
          Text(
            label,
            style: TextStyle(
              color: isSelected
                  ? AppColors.primaryGreen
                  : const Color(0xFF94A3B8),
              fontSize: 10 * scale,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav(double scale) {
    double rw(double value) => value * scale;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(14), vertical: rw(10)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(rw(24))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: rw(12),
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(
              icon: Icons.home,
              label: "Home",
              isSelected: false,
              scale: scale,
              onTap: openHomePage,
            ),
            _buildNavItem(
              icon: Icons.location_on_outlined,
              label: "Stations",
              isSelected: false,
              scale: scale,
              onTap: openStationsPage,
            ),
            GestureDetector(
              onTap: openCartPage,
              child: Container(
                width: rw(58),
                height: rw(58),
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryGreen.withOpacity(0.4),
                      blurRadius: rw(8),
                      offset: Offset(0, rw(5)),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.qr_code_scanner,
                  color: Colors.white,
                  size: rw(28),
                ),
              ),
            ),
            _buildNavItem(
              icon: Icons.local_shipping_outlined,
              label: "Pickups",
              isSelected: true,
              scale: scale,
            ),
            _buildNavItem(
              icon: Icons.history,
              label: "History",
              isSelected: false,
              scale: scale,
              onTap: openHistoryPage,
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
    double rf(double value) => value * scale;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: fetchPageData,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    rw(16),
                    rw(14),
                    rw(16),
                    rw(18),
                  ),
                  children: [
                    Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.pop(context),
                          borderRadius: BorderRadius.circular(rw(20)),
                          child: Container(
                            width: rw(40),
                            height: rw(40),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius:
                              BorderRadius.circular(rw(20)),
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
                            'Pickup Center',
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
                    SizedBox(height: rw(16)),
                    buildTopCard(scale),
                    SizedBox(height: rw(18)),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Active Pickups',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(17),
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
                            color: const Color(0xFFDCFCE7),
                            borderRadius:
                            BorderRadius.circular(rw(10)),
                          ),
                          child: Text(
                            'LIVE TRACKING',
                            style: TextStyle(
                              fontSize: rf(8.5),
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: rw(12)),
                    SizedBox(
                      height: rw(225),
                      child: activePickups.isEmpty
                          ? Center(
                        child: Text(
                          'No active pickups',
                          style: TextStyle(
                            fontSize: rf(13),
                            color: const Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                          : ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: activePickups.length,
                        itemBuilder: (context, index) {
                          return buildActivePickupCard(
                            activePickups[index],
                            scale,
                          );
                        },
                      ),
                    ),
                    SizedBox(height: rw(18)),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Pickup History',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(17),
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        Text(
                          'SEE ALL',
                          style: TextStyle(
                            fontSize: rf(10.5),
                            color: const Color(0xFF94A3B8),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: rw(12)),
                    if (pickupHistory.isEmpty)
                      Center(
                        child: Text(
                          'No pickup history',
                          style: TextStyle(
                            fontSize: rf(13),
                            color: const Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      ...pickupHistory.map(
                            (pickup) => buildHistoryCard(pickup, scale),
                      ),
                  ],
                ),
              ),
            ),
            _buildBottomNav(scale),
          ],
        ),
      ),
    );
  }
}