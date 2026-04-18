import 'package:flutter/material.dart';

class ValueControlCard extends StatelessWidget {
  final String title;
  final Widget child;

  const ValueControlCard({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    const Color mutedText = Color(0xFF94A3B8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: mutedText,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(width: 4),
            if (title.contains('WEIGHT'))
              const Icon(
                Icons.help_outline_rounded,
                size: 14,
                color: mutedText,
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: child,
        ),
      ],
    );
  }
}