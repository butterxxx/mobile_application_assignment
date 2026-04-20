import 'package:flutter/material.dart';
import 'utils/app_colors.dart';

class DropOffDetailsPage extends StatelessWidget {
  final Map<String, dynamic> record;

  const DropOffDetailsPage({
    super.key,
    required this.record,
  });

  double _toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  String _formatDate(dynamic value) {
    if (value == null) return '-';
    try {
      final dt = DateTime.parse(value.toString()).toLocal();
      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final year = dt.year.toString();
      return '$day/$month/$year';
    } catch (_) {
      return value.toString();
    }
  }

  String _formatDateTimeRange(dynamic dropoffDate, dynamic createdAt) {
    try {
      final dateValue = dropoffDate ?? createdAt;
      if (dateValue == null) return '-';

      final date = DateTime.parse(dateValue.toString()).toLocal();
      final recorded = createdAt != null
          ? DateTime.parse(createdAt.toString()).toLocal()
          : date;

      final dateText =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      final timeText =
          '${recorded.hour.toString().padLeft(2, '0')}:${recorded.minute.toString().padLeft(2, '0')}';

      return '$dateText  $timeText';
    } catch (_) {
      return '-';
    }
  }

  String _formatCoordinate(dynamic value) {
    final parsed = _toDouble(value);
    if (parsed == 0) return '-';
    return parsed.toStringAsFixed(6);
  }

  IconData _getItemIcon(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) return Icons.local_drink_outlined;
    if (lower.contains('glass')) return Icons.wine_bar_outlined;
    if (lower.contains('paper') || lower.contains('cardboard')) {
      return Icons.description_outlined;
    }
    if (lower.contains('metal')) return Icons.inventory_2_outlined;

    return Icons.recycling;
  }

  Color _getItemIconColor(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) return Colors.blue;
    if (lower.contains('glass')) return Colors.green;
    if (lower.contains('paper') || lower.contains('cardboard')) {
      return Colors.orange;
    }
    if (lower.contains('metal')) return Colors.grey;

    return AppColors.primaryGreen;
  }

  void _showFullScreenImage(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (_) {
        return Dialog(
          insetPadding: EdgeInsets.zero,
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) {
                        return const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white,
                            size: 60,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 18,
                right: 18,
                child: SafeArea(
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummaryItem({
    required String value,
    required String label,
    Color valueColor = AppColors.primaryGreen,
  }) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textGrey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(BuildContext context, Map<String, dynamic> item) {
    final itemName = (item['item_name'] ?? 'Recycle Item').toString();
    final category = (item['category'] ?? 'General').toString();
    final quantity = _toInt(item['quantity']);
    final weight = _toDouble(item['weight']);
    final co2 = _toDouble(item['co2_reduction']);

    final cartData = item['cart'];
    final imageUrl = cartData is Map<String, dynamic>
        ? (cartData['image_url'] ?? '').toString()
        : (cartData is Map ? (cartData['image_url'] ?? '').toString() : '');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: imageUrl.isNotEmpty
                ? () => _showFullScreenImage(context, imageUrl)
                : null,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: imageUrl.isNotEmpty
                  ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return Icon(
                    _getItemIcon(category),
                    color: _getItemIconColor(category),
                    size: 22,
                  );
                },
              )
                  : Icon(
                _getItemIcon(category),
                color: _getItemIconColor(category),
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  itemName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'x$quantity',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${weight.toStringAsFixed(1)} kg',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textGrey,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '+${co2.toStringAsFixed(2)} CO₂',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locationName =
    (record['location_name'] ?? 'Drop-Off Location').toString();
    final locationAddress = (record['location_address'] ?? '').toString();
    final status = (record['status'] ?? 'Completed').toString();
    final totalWeight = _toDouble(record['total_weight']);
    final totalCo2 = _toDouble(record['total_co2_reduction']);
    final proofPhotoUrl = (record['proof_photo_url'] ?? '').toString();
    final dropoffDate = record['dropoff_date'] ?? record['created_at'];
    final createdAt = record['created_at'];
    final latitude = _formatCoordinate(record['latitude']);
    final longitude = _formatCoordinate(record['longitude']);
    final items =
    List<Map<String, dynamic>>.from(record['dropoff_items'] ?? const []);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: const SizedBox(
                      width: 36,
                      height: 36,
                      child: Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Drop-Off Details',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF0F8F66),
                      Color(0xFF11B981),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      locationName,
                      style: const TextStyle(
                        fontSize: 19,
                        height: 1.2,
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'ID: #DO-${(record['id'] ?? '').toString()}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Drop-Off Information',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      locationAddress.isEmpty ? locationName : locationAddress,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: Color(0xFF374151),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _formatDateTimeRange(dropoffDate, createdAt),
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF374151),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (latitude != '-' && longitude != '-') ...[
                      const SizedBox(height: 14),
                      Text(
                        'Lat: $latitude, Lng: $longitude',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF94A3B8),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 18),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Recycle Items',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (items.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                          'No item details found for this drop-off record.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      ...items.map((item) => _buildItemCard(context, item)),
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Color(0xFFE5E7EB)),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _buildSummaryItem(
                          value: '${totalWeight.toStringAsFixed(1)} kg',
                          label: 'Weight',
                        ),
                        _buildSummaryItem(
                          value: '+${totalCo2.toStringAsFixed(2)} CO₂',
                          label: 'CO2 Saved',
                        ),
                        _buildSummaryItem(
                          value: '${items.length}',
                          label: 'Items',
                          valueColor: const Color(0xFF1F2937),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              if (proofPhotoUrl.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Proof Photo',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => _showFullScreenImage(context, proofPhotoUrl),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.network(
                          proofPhotoUrl,
                          width: double.infinity,
                          height: 210,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) {
                            return Container(
                              width: double.infinity,
                              height: 210,
                              color: const Color(0xFFF1F5F9),
                              child: const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 46,
                                  color: AppColors.textGrey,
                                ),
                              ),
                            );
                          },
                        ),
                        Container(
                          width: double.infinity,
                          height: 210,
                          color: Colors.black.withOpacity(0.10),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.zoom_in,
                                color: Colors.white,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Tap to view',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}