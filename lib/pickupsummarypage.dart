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
  final int totalCo2Reduction;

  const PickupSummaryPage({
    super.key,
    required this.selectedItems,
    required this.address,
    required this.pickupDate,
    required this.timeSlot,
    required this.proofPhotoUrl,
    required this.totalWeight,
    required this.totalCo2Reduction,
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
      })
          .select()
          .single();

      final pickupId = pickupInsert['id'];

      final itemsToInsert = widget.selectedItems.map((item) {
        return {
          'pickup_id': pickupId,
          'cart_id': item['id'],
          'item_name': item['item_name'],
          'category': item['category'],
          'quantity': item['quantity'] ?? 1,
          'weight': item['weight'] ?? 0,
          'co2_reduction': item['co2_reduction'] ?? 0,
        };
      }).toList();

      await supabase.from('pickup_items').insert(itemsToInsert);

      final selectedCartIds = widget.selectedItems
          .map((item) => item['id'])
          .where((id) => id != null)
          .toList();

      if (selectedCartIds.isNotEmpty) {
        await supabase
            .from('cart')
            .update({'status': 1})
            .inFilter('id', selectedCartIds);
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

  Widget buildItem(Map<String, dynamic> item) {
    final category = (item['category'] ?? '').toString();
    final quantity = (item['quantity'] ?? 1).toInt();
    final weight = (item['weight'] ?? 0).toDouble() * quantity;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: getItemBgColor(category),
              shape: BoxShape.circle,
            ),
            child: Icon(
              getItemIcon(category),
              color: getItemIconColor(category),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['item_name'] ?? '',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'approx. ${weight.toStringAsFixed(1)}kg',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Text(
            'x$quantity',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSelectedItemsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.hub_outlined,
                      color: Color(0xFF22C55E),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Selected Items',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                    ),
                    Text(
                      '$categoryCount CATEGORIES',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB6BEC9),
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ...widget.selectedItems.map(buildItem),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F7F7),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL WEIGHT',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFB6BEC9),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${widget.totalWeight.toStringAsFixed(1)} kg',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Color(0xFF16A34A),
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
                      const Text(
                        'CO2 REDUCTION',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFB6BEC9),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '+${widget.totalCo2Reduction}',
                        style: const TextStyle(
                          fontSize: 16,
                          color: Color(0xFF16A34A),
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
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 19,
          color: const Color(0xFF98A2B3),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFFB6BEC9),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.25,
                  color: Color(0xFF4B5563),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget buildPickupDetailsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(
                Icons.calendar_today_outlined,
                color: Color(0xFF22C55E),
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Pickup Details',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F2937),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          buildInfoRow(
            icon: Icons.location_on_outlined,
            label: 'Address',
            value: widget.address,
          ),
          const SizedBox(height: 18),
          buildInfoRow(
            icon: Icons.access_time_outlined,
            label: 'Scheduled For',
            value: formattedDateText,
          ),
        ],
      ),
    );
  }

  Widget buildProofSection() {
    final hasProof = widget.proofPhotoUrl.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(
                Icons.image_outlined,
                color: Color(0xFF22C55E),
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Uploaded Proof',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F2937),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (hasProof)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.network(
                widget.proofPhotoUrl,
                height: 190,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Failed to load proof image',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  );
                },
              ),
            )
          else
            Container(
              height: 110,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(18),
              ),
              alignment: Alignment.center,
              child: const Text(
                'No proof photo uploaded',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F7),
      body: Stack(
        children: [
          Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 54, 20, 120),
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
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new,
                              size: 18,
                              color: Color(0xFF374151),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Pickup Summary',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Confirm Pickup Details',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Review your recycling request details below',
                      style: TextStyle(
                        color: Color(0xFFA7F3D0),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          Positioned.fill(
            top: 185,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 130),
                      children: [
                        buildSelectedItemsCard(),
                        const SizedBox(height: 16),
                        buildPickupDetailsCard(),
                        const SizedBox(height: 16),
                        buildProofSection(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Container(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withOpacity(0.28),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0FA36B),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              onPressed: isLoading ? null : confirmPickupRequest,
              icon: isLoading
                  ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
                  : const Icon(Icons.check_circle_outline, size: 22),
              label: Text(
                isLoading ? 'Processing...' : 'Confirm Pickup Request',
                style: const TextStyle(
                  fontSize: 17,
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