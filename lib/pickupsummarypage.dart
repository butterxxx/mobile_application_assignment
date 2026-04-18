import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'pickupdetailspage.dart';
import '../utils/app_colors.dart';

class PickupSummaryPage extends StatefulWidget {
  final List<Map<String, dynamic>> selectedItems;
  final String address;
  final DateTime pickupDate;
  final String timeSlot;
  final String proofPhotoUrl;
  final double totalWeight;
  final double totalCo2Reduction;
  final double latitude;
  final double longitude;

  const PickupSummaryPage({
    super.key,
    required this.selectedItems,
    required this.address,
    required this.pickupDate,
    required this.timeSlot,
    required this.proofPhotoUrl,
    required this.totalWeight,
    required this.totalCo2Reduction,
    required this.latitude,
    required this.longitude,
  });

  @override
  State<PickupSummaryPage> createState() => _PickupSummaryPageState();
}

class _PickupSummaryPageState extends State<PickupSummaryPage> {
  final supabase = Supabase.instance.client;
  bool isLoading = false;

  Future<void> confirmPickupRequest() async {
    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login first')),
        );
        return;
      }

      if (widget.selectedItems.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No selected items found')),
        );
        return;
      }

      final pickupInsert = await supabase
          .from('pickup')
          .insert({
        'user_id': user.id,
        'address': widget.address,
        'pickup_date': widget.pickupDate.toIso8601String().split('T').first,
        'time_slot': widget.timeSlot,
        'status': 'Scheduled',
        'proof_photo_url':
        widget.proofPhotoUrl.trim().isEmpty ? null : widget.proofPhotoUrl,
        'total_weight': widget.totalWeight,
        'total_co2_reduction': widget.totalCo2Reduction,
        'latitude': widget.latitude,
        'longitude': widget.longitude,
      })
          .select()
          .single();

      final pickupId = pickupInsert['id'];

      final itemsToInsert = widget.selectedItems.map((item) {
        return {
          'pickup_id': pickupId,
          'cart_id': item['cart_id'],
          'item_name': item['item_name'],
          'category': item['category'],
          'quantity': item['quantity'] ?? 1,
          'weight': item['weight'] ?? 0,
          'co2_reduction': item['co2_reduction'] ?? 0,
        };
      }).toList();

      await supabase.from('pickup_items').insert(itemsToInsert);

      final selectedCartIds = widget.selectedItems
          .map((item) => item['cart_id'])
          .where((id) => id != null)
          .toList();

      if (selectedCartIds.isNotEmpty) {
        await supabase
            .from('cart')
            .update({'status': 1})
            .inFilter('cart_id', selectedCartIds);
      }

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => PickupDetailsPage(
            pickupId: pickupId,
          ),
        ),
            (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to confirm pickup request: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  int get categoryCount {
    final categories = widget.selectedItems
        .map((e) => (e['category'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    return categories.length;
  }

  String get formattedDateText {
    return '${DateFormat('EEEE, MMM d').format(widget.pickupDate)} · ${widget.timeSlot}';
  }

  IconData getItemIcon(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) {
      return Icons.local_drink_outlined;
    } else if (lower.contains('glass')) {
      return Icons.wine_bar_outlined;
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return Icons.description_outlined;
    } else if (lower.contains('metal')) {
      return Icons.inventory_2_outlined;
    }

    return Icons.recycling;
  }

  Color getItemIconColor(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) {
      return const Color(0xFF3B82F6);
    } else if (lower.contains('glass')) {
      return const Color(0xFF10B981);
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return const Color(0xFFF97316);
    } else if (lower.contains('metal')) {
      return const Color(0xFF6B7280);
    }

    return AppColors.primaryGreen;
  }

  Color getItemBgColor(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) {
      return const Color(0xFFEFF6FF);
    } else if (lower.contains('glass')) {
      return const Color(0xFFECFDF5);
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return const Color(0xFFFFF7ED);
    } else if (lower.contains('metal')) {
      return const Color(0xFFF3F4F6);
    }

    return const Color(0xFFF0FDF4);
  }

  Widget buildItemLeading(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;

    final String category = (item['category'] ?? '').toString();
    final String imageUrl = (item['image_url'] ?? '').toString().trim();

    return Container(
      width: rw(44),
      height: rw(44),
      decoration: BoxDecoration(
        color: getItemBgColor(category),
        borderRadius: BorderRadius.circular(rw(14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl.isNotEmpty
          ? Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          return Center(
            child: Icon(
              getItemIcon(category),
              color: getItemIconColor(category),
              size: rw(22),
            ),
          );
        },
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Center(
            child: SizedBox(
              width: rw(16),
              height: rw(16),
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
      )
          : Center(
        child: Icon(
          getItemIcon(category),
          color: getItemIconColor(category),
          size: rw(22),
        ),
      ),
    );
  }

  Widget buildItem(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final category = (item['category'] ?? '').toString();
    final quantity = (item['quantity'] ?? 1).toInt();
    final weight = (item['weight'] ?? 0).toDouble() * quantity;
    final itemCo2 =
        (item['co2_reduction'] ?? 0).toDouble() * quantity;

    return Padding(
      padding: EdgeInsets.only(bottom: rw(14)),
      child: Row(
        children: [
          buildItemLeading(item, scale),
          SizedBox(width: rw(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (item['item_name'] ?? '').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(14),
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1F2937),
                  ),
                ),
                SizedBox(height: rw(3)),
                Text(
                  'approx. ${weight.toStringAsFixed(1)} kg',
                  style: TextStyle(
                    fontSize: rf(11),
                    color: const Color(0xFF9CA3AF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: rw(3)),
                Text(
                  '+${itemCo2.toStringAsFixed(2)} CO₂',
                  style: TextStyle(
                    fontSize: rf(11),
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Text(
            'x$quantity',
            style: TextStyle(
              fontSize: rf(13),
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSelectedItemsCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: rw(14),
            offset: Offset(0, rw(5)),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(rw(16), rw(16), rw(16), rw(6)),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.hub_outlined,
                      color: const Color(0xFF22C55E),
                      size: rw(18),
                    ),
                    SizedBox(width: rw(8)),
                    Expanded(
                      child: Text(
                        'Selected Items',
                        style: TextStyle(
                          fontSize: rf(14),
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                    ),
                    Text(
                      '$categoryCount CATEGORIES',
                      style: TextStyle(
                        fontSize: rf(9.5),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFB6BEC9),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: rw(14)),
                ...widget.selectedItems.map((item) => buildItem(item, scale)),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: rw(16),
              vertical: rw(14),
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F7F7),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(rw(22)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TOTAL WEIGHT',
                        style: TextStyle(
                          fontSize: rf(9.5),
                          color: const Color(0xFFB6BEC9),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                      SizedBox(height: rw(5)),
                      Text(
                        '${widget.totalWeight.toStringAsFixed(1)} kg',
                        style: TextStyle(
                          fontSize: rf(14),
                          color: const Color(0xFF16A34A),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'CO2 REDUCTION',
                        style: TextStyle(
                          fontSize: rf(9.5),
                          color: const Color(0xFFB6BEC9),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                      SizedBox(height: rw(5)),
                      Text(
                        '+${widget.totalCo2Reduction.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: rf(14),
                          color: const Color(0xFF16A34A),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildInfoRow({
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
        Icon(
          icon,
          size: rw(18),
          color: const Color(0xFF98A2B3),
        ),
        SizedBox(width: rw(10)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: rf(9.5),
                  color: const Color(0xFFB6BEC9),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(height: rw(4)),
              Text(
                value,
                style: TextStyle(
                  fontSize: rf(13.5),
                  height: 1.3,
                  color: const Color(0xFF4B5563),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget buildPickupDetailsCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(22)),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                color: const Color(0xFF22C55E),
                size: rw(18),
              ),
              SizedBox(width: rw(8)),
              Text(
                'Pickup Details',
                style: TextStyle(
                  fontSize: rf(14),
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1F2937),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(16)),
          buildInfoRow(
            icon: Icons.location_on_outlined,
            label: 'Address',
            value: widget.address,
            scale: scale,
          ),
          SizedBox(height: rw(16)),
          buildInfoRow(
            icon: Icons.access_time_outlined,
            label: 'Scheduled For',
            value: formattedDateText,
            scale: scale,
          ),
          SizedBox(height: rw(16)),
          buildInfoRow(
            icon: Icons.my_location_outlined,
            label: 'Coordinates',
            value:
            '${widget.latitude.toStringAsFixed(6)}, ${widget.longitude.toStringAsFixed(6)}',
            scale: scale,
          ),
        ],
      ),
    );
  }

  Widget buildProofSection(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final hasProof = widget.proofPhotoUrl.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(22)),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.image_outlined,
                color: const Color(0xFF22C55E),
                size: rw(18),
              ),
              SizedBox(width: rw(8)),
              Text(
                'Uploaded Proof',
                style: TextStyle(
                  fontSize: rf(14),
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1F2937),
                ),
              ),
            ],
          ),
          SizedBox(height: rw(12)),
          if (hasProof)
            ClipRRect(
              borderRadius: BorderRadius.circular(rw(18)),
              child: Image.network(
                widget.proofPhotoUrl,
                height: rw(150),
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return Container(
                    height: rw(100),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(rw(16)),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Failed to load proof image',
                      style: TextStyle(
                        color: const Color(0xFF64748B),
                        fontSize: rf(12),
                      ),
                    ),
                  );
                },
              ),
            )
          else
            Container(
              height: rw(95),
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(rw(16)),
              ),
              alignment: Alignment.center,
              child: Text(
                'No proof photo uploaded',
                style: TextStyle(
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                  fontSize: rf(12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F7),
      body: Stack(
        children: [
          Column(
            children: [
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(rw(18), rw(50), rw(18), rw(110)),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF0B7A56),
                      Color(0xFF045A42),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: rw(36),
                            height: rw(36),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.arrow_back_ios_new,
                              size: rw(16),
                              color: const Color(0xFF374151),
                            ),
                          ),
                        ),
                        SizedBox(width: rw(10)),
                        Expanded(
                          child: Text(
                            'Pickup Summary',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(20),
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: rw(18)),
                    Text(
                      'Confirm Pickup Details',
                      style: TextStyle(
                        fontSize: rf(16),
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: rw(4)),
                    Text(
                      'Review your recycling request details below',
                      style: TextStyle(
                        color: const Color(0xFFA7F3D0),
                        fontSize: rf(11.5),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned.fill(
            top: rw(170),
            child: SafeArea(
              top: false,
              child: ListView(
                padding: EdgeInsets.fromLTRB(rw(16), 0, rw(16), rw(120)),
                children: [
                  buildSelectedItemsCard(scale),
                  SizedBox(height: rw(14)),
                  buildPickupDetailsCard(scale),
                  SizedBox(height: rw(14)),
                  buildProofSection(scale),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: EdgeInsets.fromLTRB(rw(18), 0, rw(18), rw(18)),
        child: Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withOpacity(0.24),
                blurRadius: rw(20),
                offset: Offset(0, rw(8)),
              ),
            ],
          ),
          child: SizedBox(
            width: double.infinity,
            height: rw(52),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0FA36B),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(rw(28)),
                ),
              ),
              onPressed: isLoading ? null : confirmPickupRequest,
              icon: isLoading
                  ? SizedBox(
                width: rw(18),
                height: rw(18),
                child: const CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
                  : Icon(Icons.check_circle_outline, size: rw(20)),
              label: Text(
                isLoading ? 'Processing...' : 'Confirm Pickup Request',
                style: TextStyle(
                  fontSize: rf(15),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}