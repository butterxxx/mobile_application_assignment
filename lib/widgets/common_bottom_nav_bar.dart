import 'package:flutter/material.dart';
import '../utils/app_colors.dart';


enum BottomNavType {
  home,
  stations,
  scan,
  pickups,
  history,
}

class CommonBottomNavBar extends StatelessWidget {
  final BottomNavType currentTab;
  final VoidCallback? onHomeTap;
  final VoidCallback? onStationsTap;
  final VoidCallback? onScanTap;
  final VoidCallback? onPickupsTap;
  final VoidCallback? onHistoryTap;

  const CommonBottomNavBar({
    super.key,
    required this.currentTab,
    this.onHomeTap,
    this.onStationsTap,
    this.onScanTap,
    this.onPickupsTap,
    this.onHistoryTap,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(14), vertical: rw(10)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(rw(24)),
        ),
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
              isSelected: currentTab == BottomNavType.home,
              scale: scale,
              onTap: onHomeTap,
            ),
            _buildNavItem(
              icon: Icons.location_on_outlined,
              label: "Stations",
              isSelected: currentTab == BottomNavType.stations,
              scale: scale,
              onTap: onStationsTap,
            ),
            GestureDetector(
              onTap: onScanTap,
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
                  Icons.camera_alt,
                  color: Colors.white,
                  size: rw(28),
                ),
              ),
            ),
            _buildNavItem(
              icon: Icons.local_shipping_outlined,
              label: "Pickups",
              isSelected: currentTab == BottomNavType.pickups,
              scale: scale,
              onTap: onPickupsTap,
            ),
            _buildNavItem(
              icon: Icons.history,
              label: "History",
              isSelected: currentTab == BottomNavType.history,
              scale: scale,
              onTap: onHistoryTap,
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
}