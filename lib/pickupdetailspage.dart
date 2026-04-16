import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../utils/app_colors.dart';

class PickupDetailsPage extends StatefulWidget {
  final int pickupId;

  const PickupDetailsPage({
    super.key,
    required this.pickupId,
  });

  @override
  State<PickupDetailsPage> createState() => _PickupDetailsPageState();
}

class _PickupDetailsPageState extends State<PickupDetailsPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  bool isUpdating = false;

  Map<String, dynamic>? pickup;
  List<Map<String, dynamic>> pickupItems = [];

  final List<String> timeSlots = [
    '09:00 - 11:00',
    '11:00 - 01:00',
    '02:00 - 04:00',
    '04:00 - 06:00',
  ];

  @override
  void initState() {
    super.initState();
    fetchPickupDetails();
  }

  Future<void> fetchPickupDetails() async {
    try {
      setState(() {
        isLoading = true;
      });

      final pickupResponse = await supabase
          .from('pickup')
          .select()
          .eq('id', widget.pickupId)
          .single();

      final itemsResponse = await supabase
          .from('pickup_items')
          .select()
          .eq('pickup_id', widget.pickupId)
          .order('created_at', ascending: true);

      if (!mounted) return;

      setState(() {
        pickup = Map<String, dynamic>.from(pickupResponse);
        pickupItems = List<Map<String, dynamic>>.from(itemsResponse);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to fetch pickup details: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  String formatStatus(String? status) {
    if (status == null || status.trim().isEmpty) return 'Scheduled';
    return status;
  }

  bool get canCancel {
    final status = (pickup?['status'] ?? '').toString().toLowerCase();
    return status == 'scheduled';
  }

  bool get canReschedule {
    final status = (pickup?['status'] ?? '').toString().toLowerCase();
    return status == 'scheduled';
  }

  Future<void> updatePickupSchedule({
    required DateTime newDate,
    required String newTimeSlot,
  }) async {
    try {
      setState(() {
        isUpdating = true;
      });

      await supabase.from('pickup').update({
        'pickup_date': DateFormat('yyyy-MM-dd').format(newDate),
        'time_slot': newTimeSlot,
      }).eq('id', widget.pickupId);

      await fetchPickupDetails();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pickup rescheduled successfully')),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      String message = 'Failed to reschedule pickup';
      if (e.code == '42501') {
        message = 'Permission denied. Please check pickup update policy.';
      } else if (e.message.isNotEmpty) {
        message = e.message;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reschedule pickup: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isUpdating = false;
      });
    }
  }

  Future<void> cancelPickup() async {
    try {
      setState(() {
        isUpdating = true;
      });

      await supabase
          .from('pickup')
          .update({'status': 'Cancelled'})
          .eq('id', widget.pickupId);

      await fetchPickupDetails();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pickup cancelled')),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      String message = 'Failed to cancel pickup';
      if (e.code == '42501') {
        message = 'Permission denied. Please check pickup update policy.';
      } else if (e.message.isNotEmpty) {
        message = e.message;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to cancel pickup: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isUpdating = false;
      });
    }
  }

  Future<void> showCancelPickupDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Text(
            'Cancel Pickup',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: const Text(
            'Are you sure you want to cancel this pickup request?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes, Cancel'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await cancelPickup();
    }
  }

  Future<void> showRescheduleDialog() async {
    DateTime tempDate = pickup?['pickup_date'] != null
        ? DateTime.parse(pickup!['pickup_date'])
        : DateTime.now().add(const Duration(days: 1));

    String tempTimeSlot =
    (pickup?['time_slot'] ?? '09:00 - 11:00').toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: const Text(
                'Reschedule Pickup',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: tempDate,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                      );

                      if (picked != null) {
                        setModalState(() {
                          tempDate = picked;
                        });
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 18),
                          const SizedBox(width: 10),
                          Text(DateFormat('MMM d, yyyy').format(tempDate)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: tempTimeSlot,
                        isExpanded: true,
                        items: timeSlots.map((slot) {
                          return DropdownMenuItem(
                            value: slot,
                            child: Text(slot),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setModalState(() {
                            tempTimeSlot = value;
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      await updatePickupSchedule(
        newDate: tempDate,
        newTimeSlot: tempTimeSlot,
      );
    }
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
      return Colors.blue;
    } else if (lower.contains('glass')) {
      return Colors.green;
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return Colors.orange;
    } else if (lower.contains('metal')) {
      return Colors.grey;
    }

    return AppColors.primaryGreen;
  }

  Widget buildItem(Map<String, dynamic> item) {
    final category = (item['category'] ?? '').toString();
    final quantity = item['quantity'] ?? 1;
    final weight = (item['weight'] ?? 0).toDouble();
    final co2 = item['co2_reduction'] ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFF2FBF6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              getItemIcon(category),
              color: getItemIconColor(category),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['item_name'] ?? '',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  category,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'x$quantity',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${weight.toStringAsFixed(1)} kg',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              Text(
                '+$co2 CO₂',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.w700,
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
    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (pickup == null) {
      return const Scaffold(
        body: Center(child: Text('Pickup details not found')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F8FA),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new, size: 18),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Pickup Details',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF1F5F9),
                        foregroundColor: Colors.black87,
                        elevation: 0,
                      ),
                      onPressed: () {},
                      child: const Text('Track'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF0A7A53),
                        Color(0xFF00A67A),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatStatus(pickup!['status']),
                        style: const TextStyle(
                          color: Color(0xFFBDE8D0),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Mixed Recycle Items',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'ID: #PCK-${pickup!['id']}',
                        style: const TextStyle(
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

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
                        'Pickup Information',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(pickup!['address'] ?? ''),
                      const SizedBox(height: 10),
                      Text(
                        '${pickup!['pickup_date']}  ${pickup!['time_slot']}',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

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
                        'Recycle Items',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (pickupItems.isEmpty)
                        const Text(
                          'No items found',
                          style: TextStyle(color: Color(0xFF64748B)),
                        )
                      else
                        ...pickupItems.map(buildItem),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${(pickup!['total_weight'] ?? 0).toDouble().toStringAsFixed(1)} kg',
                            style: const TextStyle(
                              color: AppColors.primaryGreen,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${pickup!['total_co2_reduction'] ?? 0} CO₂',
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

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    onPressed:
                    (canReschedule && !isUpdating) ? showRescheduleDialog : null,
                    child: const Text(
                      'Reschedule Pickup',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                      canCancel ? Colors.redAccent : Colors.grey,
                      side: BorderSide(
                        color: canCancel ? Colors.redAccent : Colors.grey,
                      ),
                    ),
                    onPressed:
                    (canCancel && !isUpdating) ? showCancelPickupDialog : null,
                    child: const Text(
                      'Cancel Pickup',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isUpdating)
            Container(
              color: Colors.black.withOpacity(0.15),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
    );
  }
}