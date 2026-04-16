import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';
import 'profilepage.dart';
import 'scanrecyclepage.dart';
import 'addtocartpage.dart';
import 'pickupcenterpage.dart';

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
      setState(() {
        isProfileLoading = false;
      });
    }
  }

  Future<void> loadCartItemCount() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        return;
      }

      final response =
      await supabase.from('cart').select('id').eq('user_id', user.id);

      setState(() {
        cartItemCount = (response as List).length;
      });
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

  Widget buildProfileAvatar() {
    if (isProfileLoading) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(22),
        ),
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(22),
        image: profileImageUrl.isNotEmpty
            ? DecorationImage(
          image: NetworkImage(profileImageUrl),
          fit: BoxFit.cover,
        )
            : null,
      ),
      child: profileImageUrl.isEmpty
          ? const Icon(Icons.person_outline)
          : null,
    );
  }

  Widget buildCartIcon() {
    return GestureDetector(
      onTap: openCartPage,
      child: Stack(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(Icons.shopping_bag_outlined),
          ),
          if (cartItemCount > 0)
            Positioned(
              right: 4,
              top: 2,
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    cartItemCount > 9 ? '9+' : '$cartItemCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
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

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.eco, color: AppColors.darkGreen, size: 28),
                SizedBox(width: 4),
                Text(
                  "EcoScan",
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "Welcome back, ${widget.fullName}",
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Row(
          children: [
            buildCartIcon(),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: openProfilePage,
              child: buildProfileAvatar(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLevelCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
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
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                "SUSTAINABILITY\nSTATUS",
                style: TextStyle(
                  color: Color(0xFF98D7B9),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.emoji_events, color: Colors.amber, size: 16),
                    SizedBox(width: 4),
                    Text(
                      "#12 RANK",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            "Level 12",
            style: TextStyle(
              color: Colors.white,
              fontSize: 38,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            "850 / 1000 CO2 kg\nsaved",
            style: TextStyle(
              color: Color(0xFFBDE8D0),
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: const [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                  child: LinearProgressIndicator(
                    value: 0.85,
                    minHeight: 8,
                    backgroundColor: Color(0xFF145A48),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Color(0xFFD4E157),
                    ),
                  ),
                ),
              ),
              SizedBox(width: 10),
              Text(
                "85%",
                style: TextStyle(
                  color: Color(0xFFD4E157),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const CircleAvatar(
                radius: 14,
                backgroundColor: Color(0xFFE2E8F0),
              ),
              Transform.translate(
                offset: const Offset(-8, 0),
                child: const CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFFCBD5E1),
                ),
              ),
              Transform.translate(
                offset: const Offset(-16, 0),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22C55E),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text(
                      "+42",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF084C3A),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: const [
                      Icon(Icons.document_scanner, color: Colors.greenAccent),
                      SizedBox(width: 8),
                      Text(
                        "SCAN ITEM",
                        style: TextStyle(
                          color: Colors.white,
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
    );
  }

  Widget _buildSectionTitle(String title, String actionText) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: Color(0xFF1E293B),
          ),
        ),
        Text(
          actionText,
          style: const TextStyle(
            fontSize: 15,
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
  }) {
    return Container(
      width: 185,
      margin: const EdgeInsets.only(right: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 130,
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.85),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      distance,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkGreen,
                      ),
                    ),
                  ),
                ),
                const Center(
                  child: Icon(
                    Icons.recycling,
                    size: 48,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textGrey,
                    height: 1.4,
                  ),
                ),
              ],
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
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFE9F8F0),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(icon, color: AppColors.primaryGreen),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Text(
            trailing,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF94A3B8),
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
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isSelected
                ? AppColors.primaryGreen
                : const Color(0xFF94A3B8),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isSelected
                  ? AppColors.primaryGreen
                  : const Color(0xFF94A3B8),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            icon: Icons.home,
            label: "Home",
            isSelected: true,
          ),
          _buildNavItem(
            icon: Icons.location_on_outlined,
            label: "Stations",
            isSelected: false,
          ),
          GestureDetector(
            onTap: openCartPage,
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryGreen.withOpacity(0.4),
                    blurRadius: 10,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.qr_code_scanner,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
          _buildNavItem(
            icon: Icons.local_shipping_outlined,
            label: "Pickups",
            isSelected: false,
            onTap: openPickupPage,
          ),
          _buildNavItem(
            icon: Icons.history,
            label: "History",
            isSelected: false,
            onTap: openHistoryPage,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopBar(),
              const SizedBox(height: 22),
              _buildLevelCard(),
              const SizedBox(height: 28),
              _buildSectionTitle("Nearby Stations", "View Map"),
              const SizedBox(height: 16),
              SizedBox(
                height: 245,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _buildStationCard(
                      title: "Karpal Singh Drive Recycling Station",
                      subtitle: "Bandar Sri Pinang, George Town, Penang",
                      distance: "0.5 km",
                      color: const Color(0xFF7BC47F),
                    ),
                    _buildStationCard(
                      title: "Tanjong Bunga Recycling Point",
                      subtitle: "Tanjung Bungah, Penang",
                      distance: "1.2 km",
                      color: const Color(0xFF71A7D8),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _buildSectionTitle("Recent Activity", ""),
              const SizedBox(height: 16),
              _buildActivityCard(
                icon: Icons.recycling,
                title: "Scanned: Plastic Bottle",
                subtitle: "+10 Eco Points",
                trailing: "2h ago",
              ),
              _buildActivityCard(
                icon: Icons.shopping_cart_outlined,
                title: "Added items to cart",
                subtitle: "Ready for pickup scheduling",
                trailing: "5h ago",
              ),
              _buildActivityCard(
                icon: Icons.access_time,
                title: "Pickup scheduled",
                subtitle: "Tomorrow 3:00 PM",
                trailing: ">",
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }
}