import 'package:flutter/material.dart';

class RoundSmallButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool isGreen;

  const RoundSmallButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.isGreen = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg =
    isGreen ? const Color(0xFF0AA36C) : const Color(0xFFF3F5F7);
    final Color fg = isGreen ? Colors.white : const Color(0xFF6B7280);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
        ),
        child: Icon(icon, size: 18, color: fg),
      ),
    );
  }
}