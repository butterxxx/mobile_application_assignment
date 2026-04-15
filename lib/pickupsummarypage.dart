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
      if (user == null) return;

      final pickupInsert = await supabase
          .from('pickup_requests')
          .insert({
        'user_id': user.id,
        'address': widget.address,
        'pickup_date': widget.pickupDate.toIso8601String().split('T').first,
        'time_slot': widget.timeSlot,
        'status': 'Scheduled',
        'proof_photo_url': widget.proofPhotoUrl,
        'total_weight': widget.totalWeight,
        'total_co2_reduction': widget.totalCo2Reduction,
      })
          .select()
          .single();

      final pickupRequestId = pickupInsert['id'];

      final itemsToInsert = widget.selectedItems.map((item) {
        return {
          'pickup_request_id': pickupRequestId,
          'item_name': item['item_name'],
          'category': item['category'],
          'quantity': item['quantity'],
          'weight': item['weight'],
          'co2_reduction': item['co2_reduction'],
        };
      }).toList();

      await supabase.from('pickup_request_items').insert(itemsToInsert);

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => PickupDetailsPage(
            pickupRequestId: pickupRequestId,
          ),
        ),
            (route) => route.isFirst,
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to confirm pickup request: $e')),
      );
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  Widget buildItem(Map<String, dynamic> item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF2FBF6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.recycling, color: AppColors.primaryGreen),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item['item_name'] ?? '',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            'x${item['quantity']}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: ListView(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF0A7A53),
                    Color(0xFF005E46),
                  ],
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
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(Icons.arrow_back_ios_new, size: 18),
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
                  const SizedBox(height: 18),
                  const Text(
                    'Confirm Pickup Details',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Review your recycling request details below',
                    style: TextStyle(
                      color: Color(0xFFBDE8D0),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Selected Items',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ...widget.selectedItems.map(buildItem),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${widget.totalWeight.toStringAsFixed(1)} kg',
                              style: const TextStyle(
                                color: AppColors.primaryGreen,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${widget.totalCo2Reduction} CO2',
                              style: const TextStyle(
                                color: AppColors.primaryGreen,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pickup Details',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 12),
                        Text(widget.address),
                        const SizedBox(height: 10),
                        Text(
                          'Scheduled for ${DateFormat('EEEE, MMM d').format(widget.pickupDate)} ${widget.timeSlot}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Text(
                      'Uploaded Proof',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      onPressed: isLoading ? null : confirmPickupRequest,
                      child: isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                        'Confirm Pickup Request',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}