import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../utils/app_colors.dart';

import 'pickuptrackingpage.dart';
import 'location_picker_page.dart';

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

      List<Map<String, dynamic>> mergedItems =
      List<Map<String, dynamic>>.from(itemsResponse);

      final cartIds = mergedItems
          .map((e) => e['cart_id'])
          .where((e) => e != null)
          .toList();

      if (cartIds.isNotEmpty) {
        final cartResponse = await supabase
            .from('cart')
            .select('cart_id, image_url')
            .inFilter('cart_id', cartIds);

        final cartMap = {
          for (final row in List<Map<String, dynamic>>.from(cartResponse))
            row['cart_id']: row['image_url']
        };

        mergedItems = mergedItems.map((item) {
          return {
            ...item,
            'image_url': cartMap[item['cart_id']],
          };
        }).toList();
      }

      if (!mounted) return;

      setState(() {
        pickup = Map<String, dynamic>.from(pickupResponse);
        pickupItems = mergedItems;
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

  bool get canTrack {
    final status = (pickup?['status'] ?? '').toString().trim().toLowerCase();
    return status == 'scheduled' ||
        status == 'assigned' ||
        status == 'on the way' ||
        status == 'arrived';
  }

  Future<void> updatePickupSchedule({
    required DateTime newDate,
    required String newTimeSlot,
    required String newAddress,
    double? newLatitude,
    double? newLongitude,
  }) async {
    try {
      setState(() {
        isUpdating = true;
      });

      await supabase.from('pickup').update({
        'pickup_date': DateFormat('yyyy-MM-dd').format(newDate),
        'time_slot': newTimeSlot,
        'address': newAddress.trim(),
        'latitude': newLatitude,
        'longitude': newLongitude,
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

    String tempAddress = (pickup?['address'] ?? '').toString();
    double? tempLatitude = pickup?['latitude'] != null
        ? (pickup!['latitude'] as num).toDouble()
        : null;
    double? tempLongitude = pickup?['longitude'] != null
        ? (pickup!['longitude'] as num).toDouble()
        : null;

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
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const LocationPickerPage(),
                          ),
                        );

                        if (result != null && result is Map<String, dynamic>) {
                          setModalState(() {
                            tempAddress = (result['address'] ?? '').toString();
                            tempLatitude = (result['latitude'] as num?)?.toDouble();
                            tempLongitude = (result['longitude'] as num?)?.toDouble();
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(Icons.location_on_outlined, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                tempAddress.isEmpty
                                    ? 'Choose pickup address'
                                    : tempAddress,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tempAddress.isEmpty
                                      ? const Color(0xFF94A3B8)
                                      : Colors.black87,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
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
                  onPressed: () {
                    if (tempAddress.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please choose pickup address'),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(context, true);
                  },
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
        newAddress: tempAddress.trim(),
        newLatitude: tempLatitude,
        newLongitude: tempLongitude,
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

  Widget buildItemLeading(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;

    final category = (item['category'] ?? '').toString();
    final imageUrl = (item['image_url'] ?? '').toString().trim();

    return Container(
      width: rw(46),
      height: rw(46),
      decoration: BoxDecoration(
        color: const Color(0xFFF2FBF6),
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
    final weight = (item['weight'] ?? 0).toDouble();
    final co2 = (item['co2_reduction'] ?? 0).toDouble();

    return Container(
      margin: EdgeInsets.only(bottom: rw(12)),
      padding: EdgeInsets.all(rw(12)),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(rw(18)),
      ),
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
                    fontWeight: FontWeight.w700,
                    fontSize: rf(14),
                  ),
                ),
                SizedBox(height: rw(4)),
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(11),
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
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: rf(12),
                ),
              ),
              SizedBox(height: rw(4)),
              Text(
                '${weight.toStringAsFixed(1)} kg',
                style: TextStyle(
                  fontSize: rf(11),
                  color: const Color(0xFF64748B),
                ),
              ),
              Text(
                '+${co2.toStringAsFixed(2)} CO₂',
                style: TextStyle(
                  fontSize: rf(11),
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

  Widget buildInfoCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pickup Information',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: rf(14),
            ),
          ),
          SizedBox(height: rw(12)),
          Text(
            (pickup!['address'] ?? '').toString(),
            style: TextStyle(
              fontSize: rf(13),
              height: 1.35,
            ),
          ),
          SizedBox(height: rw(10)),
          Text(
            '${pickup!['pickup_date']}  ${pickup!['time_slot']}',
            style: TextStyle(fontSize: rf(13)),
          ),
          if (pickup?['latitude'] != null && pickup?['longitude'] != null) ...[
            SizedBox(height: rw(10)),
            Text(
              'Lat: ${(pickup!['latitude'] as num).toDouble().toStringAsFixed(6)}, '
                  'Lng: ${(pickup!['longitude'] as num).toDouble().toStringAsFixed(6)}',
              style: TextStyle(
                fontSize: rf(12),
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget buildItemsCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recycle Items',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: rf(14),
            ),
          ),
          SizedBox(height: rw(12)),
          if (pickupItems.isEmpty)
            const Text(
              'No items found',
              style: TextStyle(color: Color(0xFF64748B)),
            )
          else
            ...pickupItems.map((item) => buildItem(item, scale)),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${(pickup!['total_weight'] ?? 0).toDouble().toStringAsFixed(1)} kg',
                style: TextStyle(
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.w800,
                  fontSize: rf(13),
                ),
              ),
              Text(
                '+${(pickup!['total_co2_reduction'] ?? 0).toDouble().toStringAsFixed(2)} CO₂',
                style: TextStyle(
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.w800,
                  fontSize: rf(13),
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

    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.84, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: EdgeInsets.all(rw(16)),
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: rw(40),
                        height: rw(40),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F8FA),
                          borderRadius: BorderRadius.circular(rw(20)),
                        ),
                        child: Icon(
                          Icons.arrow_back_ios_new,
                          size: rw(18),
                        ),
                      ),
                    ),
                    SizedBox(width: rw(12)),
                    Expanded(
                      child: Text(
                        'Pickup Details',
                        style: TextStyle(
                          fontSize: rf(22),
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
                      onPressed: canTrack
                          ? () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PickupTrackingPage(
                              pickupId: widget.pickupId,
                            ),
                          ),
                        );

                        await fetchPickupDetails();
                      }
                          : null,
                      child: const Text('Track'),
                    ),
                  ],
                ),
                SizedBox(height: rw(16)),
                Container(
                  padding: EdgeInsets.all(rw(16)),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF0A7A53),
                        Color(0xFF00A67A),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(rw(22)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatStatus(pickup!['status']),
                        style: TextStyle(
                          color: const Color(0xFFBDE8D0),
                          fontSize: rf(11),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: rw(8)),
                      Text(
                        'Mixed Recycle Items',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: rf(21),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: rw(6)),
                      Text(
                        'ID: #PCK-${pickup!['id']}',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: rf(12),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: rw(16)),
                buildInfoCard(scale),
                SizedBox(height: rw(16)),
                buildItemsCard(scale),
                SizedBox(height: rw(18)),
                SizedBox(
                  width: double.infinity,
                  height: rw(50),
                  child: OutlinedButton(
                    onPressed:
                    (canReschedule && !isUpdating) ? showRescheduleDialog : null,
                    child: Text(
                      'Reschedule Pickup',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: rf(13),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: rw(12)),
                SizedBox(
                  width: double.infinity,
                  height: rw(50),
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
                    child: Text(
                      'Cancel Pickup',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: rf(13),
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