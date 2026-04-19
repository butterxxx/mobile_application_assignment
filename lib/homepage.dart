import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';
import 'profilepage.dart';
import 'scanrecyclepage.dart';
import 'addtocartpage.dart';
import 'pickupcenterpage.dart';
import 'nearby_recycle_map_page.dart';
import 'leaderboardpage.dart';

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
  int cartItemCount = 0;

  @override
  void initState() {
    super.initState();
    loadProfileImage();
    loadCartItemCount();
  }

  Future<void> loadProfileImage() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        setState(() {
          isProfileLoading = false;
        });
        return;
      }

      final profile = await supabase
          .from('profiles')
          .select('profile_image_url')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null) {
        setState(() {
          profileImageUrl = profile['profile_image_url'] ?? '';
        });
      }
    } catch (e) {
      debugPrint('Failed to load profile image: $e');
    } finally {
      if (mounted) {
        setState(() {
          isProfileLoading = false;
        });
      }
    }
  }

  Future<void> loadCartItemCount() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final response =
      await supabase.from('cart').select('id').eq('user_id', user.id);

      if (mounted) {
        setState(() {
          cartItemCount = (response as List).length;
        });
      }
    } catch (e) {
      debugPrint('Failed to load cart item count: $e');
    }
  }

  void openProfilePage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePage(
          fullName: widget.fullName,
          email: widget.email,
        ),
      ),
    );

    loadProfileImage();
  }

  void openCartPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const ScanRecyclePage(),
      ),
    );

    loadCartItemCount();
  }

  void openPickupPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PickupCenterPage(),
      ),
    );
  }

  void openHistoryPage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('History page coming soon'),
      ),
    );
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
        image: profileImageUrl.isNotEmpty
            ? DecorationImage(
          image: NetworkImage(profileImageUrl),
          fit: BoxFit.cover,
        )
            : null,
      ),
      child: profileImageUrl.isEmpty
          ? Icon(Icons.person_outline, size: 20 * scale)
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
                  Icon(
                    Icons.eco,
                    color: AppColors.darkGreen,
                    size: rw(24),
                  ),
                  SizedBox(width: rw(4)),
                  Text(
                    "EcoScan",
                    style: TextStyle(
                      fontSize: rf(22),
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkGreen,
                    ),
                  ),
                ],
              ),
              SizedBox(height: rw(6)),
              Text(
                "Welcome back, ${widget.fullName}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: rf(13),
                  color: AppColors.textGrey,
                  fontWeight: FontWeight.w600,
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

  Widget _buildLevelCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return GestureDetector(
      onTap: openLeaderboardPage,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(rw(16)),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(rw(24)),
          gradient: const LinearGradient(
            colors: [
              Color(0xFF0A7A53),
              Color(0xFF005E46),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.green.withOpacity(0.25),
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
                Text(
                  "SUSTAINABILITY\nSTATUS",
                  style: TextStyle(
                    color: const Color(0xFF98D7B9),
                    fontSize: rf(9),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(8),
                    vertical: rw(5),
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(rw(14)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events,
                        color: Colors.amber,
                        size: rw(14),
                      ),
                      SizedBox(width: rw(4)),
                      Text(
                        "#12 RANK",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: rf(10),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(10)),
            Text(
              "Level 12",
              style: TextStyle(
                color: Colors.white,
                fontSize: rf(30),
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: rw(4)),
            Text(
              "850 / 1000 CO2 kg\nsaved",
              style: TextStyle(
                color: const Color(0xFFBDE8D0),
                fontSize: rf(12),
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
            SizedBox(height: rw(12)),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(rw(10))),
                    child: LinearProgressIndicator(
                      value: 0.85,
                      minHeight: rw(8),
                      backgroundColor: const Color(0xFF145A48),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFFD4E157),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: rw(8)),
                Text(
                  "85%",
                  style: TextStyle(
                    color: const Color(0xFFD4E157),
                    fontSize: rf(12),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(16)),
            Row(
              children: [
                CircleAvatar(
                  radius: rw(12),
                  backgroundColor: const Color(0xFFE2E8F0),
                ),
                Transform.translate(
                  offset: Offset(-rw(6), 0),
                  child: CircleAvatar(
                    radius: rw(12),
                    backgroundColor: const Color(0xFFCBD5E1),
                  ),
                ),
                Transform.translate(
                  offset: Offset(-rw(12), 0),
                  child: Container(
                    width: rw(24),
                    height: rw(24),
                    decoration: const BoxDecoration(
                      color: Color(0xFF22C55E),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        "+42",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: rf(8),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: openCartPage,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: rw(14),
                      vertical: rw(10),
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF084C3A),
                      borderRadius: BorderRadius.circular(rw(20)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.document_scanner,
                          color: Colors.greenAccent,
                          size: rw(18),
                        ),
                        SizedBox(width: rw(6)),
                        Text(
                          "SCAN ITEM",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: rf(12),
                            fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildSectionTitle(
      String title,
      String actionText,
      double scale,
      ) {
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
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
            ),
          ),
        ),
        if (actionText.isNotEmpty)
          Text(
            actionText,
            style: TextStyle(
              fontSize: rf(12),
              fontWeight: FontWeight.w700,
              color: AppColors.primaryGreen,
            ),
          ),
      ],
    );
  }

  Widget _buildStationCard({
    required String title,
    required String subtitle,
    required String distance,
    required Color color,
    required double scale,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      width: rw(230),
      margin: EdgeInsets.only(right: rw(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: rw(8),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: rw(105),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(rw(18)),
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: rw(10),
                  left: rw(10),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: rw(8),
                      vertical: rw(5),
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(rw(12)),
                    ),
                    child: Text(
                      distance,
                      style: TextStyle(
                        fontSize: rf(11),
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkGreen,
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Icon(
                    Icons.recycling,
                    size: rw(40),
                    color: Colors.white,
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
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(15),
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1E293B),
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: rw(5)),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(11),
                      color: AppColors.textGrey,
                      height: 1.3,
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

  Widget _buildActivityCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String trailing,
    required double scale,
  }) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      margin: EdgeInsets.only(bottom: rw(12)),
      padding: EdgeInsets.all(rw(14)),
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
            width: rw(42),
            height: rw(42),
            decoration: BoxDecoration(
              color: const Color(0xFFE9F8F0),
              borderRadius: BorderRadius.circular(rw(21)),
            ),
            child: Icon(
              icon,
              color: AppColors.primaryGreen,
              size: rw(20),
            ),
          ),
          SizedBox(width: rw(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(14),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: rw(3)),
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
            trailing,
            style: TextStyle(
              fontSize: rf(11),
              color: const Color(0xFF94A3B8),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
              isSelected: true,
              scale: scale,
            ),
            _buildNavItem(
              icon: Icons.location_on_outlined,
              label: "Stations",
              isSelected: false,
              onTap: openStationsPage,
              scale: scale,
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
              isSelected: false,
              onTap: openPickupPage,
              scale: scale,
            ),
            _buildNavItem(
              icon: Icons.history,
              label: "History",
              isSelected: false,
              onTap: openHistoryPage,
              scale: scale,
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
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(rw(16), rw(14), rw(16), rw(110)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopBar(scale),
              SizedBox(height: rw(18)),
              _buildLevelCard(scale),
              SizedBox(height: rw(22)),
              _buildSectionTitle("Nearby Stations", "View Map", scale),
              SizedBox(height: rw(12)),
              SizedBox(
                height: rw(225),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _buildStationCard(
                      title: "Karpal Singh Drive Recycling Station",
                      subtitle: "Bandar Sri Pinang, George Town, Penang",
                      distance: "0.5 km",
                      color: const Color(0xFF7BC47F),
                      scale: scale,
                    ),
                    _buildStationCard(
                      title: "Tanjong Bunga Recycling Point",
                      subtitle: "Tanjung Bungah, Penang",
                      distance: "1.2 km",
                      color: const Color(0xFF71A7D8),
                      scale: scale,
                    ),
                  ],
                ),
              ),
              SizedBox(height: rw(20)),
              _buildSectionTitle("Recent Activity", "", scale),
              SizedBox(height: rw(12)),
              _buildActivityCard(
                icon: Icons.recycling,
                title: "Scanned: Plastic Bottle",
                subtitle: "+10 Eco Points",
                trailing: "2h ago",
                scale: scale,
              ),
              _buildActivityCard(
                icon: Icons.shopping_cart_outlined,
                title: "Added items to cart",
                subtitle: "Ready for pickup scheduling",
                trailing: "5h ago",
                scale: scale,
              ),
              _buildActivityCard(
                icon: Icons.access_time,
                title: "Pickup scheduled",
                subtitle: "Tomorrow 3:00 PM",
                trailing: ">",
                scale: scale,
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNav(scale),
    );
  }
}