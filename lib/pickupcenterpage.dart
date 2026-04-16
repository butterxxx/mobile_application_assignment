import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'pickupdetailspage.dart';
import 'addtocartpage.dart';
import '../utils/app_colors.dart';

class PickupCenterPage extends StatefulWidget {
  const PickupCenterPage({super.key});

  @override
  State<PickupCenterPage> createState() => _PickupCenterPageState();
}

class _PickupCenterPageState extends State<PickupCenterPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  List<Map<String, dynamic>> activePickups = [];
  List<Map<String, dynamic>> pickupHistory = [];

  @override
  void initState() {
    super.initState();
    fetchPickups();
  }

  Future<void> fetchPickups() async {
    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        setState(() {
          activePickups = [];
          pickupHistory = [];
          isLoading = false;
        });
        return;
      }

      final response = await supabase
          .from('pickup')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final List<Map<String, dynamic>> allPickups =
      List<Map<String, dynamic>>.from(response);

      if (!mounted) return;

      setState(() {
        activePickups = allPickups.where((item) {
          final status = (item['status'] ?? '').toString();
          return status == 'Scheduled' || status == 'In Progress';
        }).toList();

        pickupHistory = allPickups.where((item) {
          final status = (item['status'] ?? '').toString();
          return status == 'Completed' || status == 'Cancelled';
        }).toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to fetch pickups: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  String formatPickupDateTime(Map<String, dynamic> pickup) {
    final date = pickup['pickup_date']?.toString() ?? '';
    final timeSlot = pickup['time_slot']?.toString() ?? '';
    return '$date $timeSlot';
  }

  Color getStatusColor(String status) {
    switch (status) {
      case 'Scheduled':
        return Colors.orange;
      case 'In Progress':
        return Colors.blue;
      case 'Completed':
        return AppColors.primaryGreen;
      case 'Cancelled':
        return Colors.redAccent;
      default:
        return AppColors.textGrey;
    }
  }

  IconData getStatusIcon(String status) {
    switch (status) {
      case 'Completed':
        return Icons.check_circle_outline;
      case 'Cancelled':
        return Icons.cancel_outlined;
      case 'In Progress':
        return Icons.local_shipping_outlined;
      case 'Scheduled':
        return Icons.schedule_outlined;
      default:
        return Icons.info_outline;
    }
  }

  Widget buildTopCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0A7A53),
            Color(0xFF005E46),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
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
          const Text(
            'Ready for Collection?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Review your items before scheduling.',
            style: TextStyle(
              color: Color(0xFFBDE8D0),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AddToCartPage(),
                ),
              );
              fetchPickups();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.shopping_bag_outlined,
                    color: AppColors.darkGreen,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Go to Recycle Cart',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkGreen,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F8EE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Items',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.primaryGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildPickupCard(Map<String, dynamic> pickup) {
    final status = (pickup['status'] ?? 'Scheduled').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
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
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F8EE),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.local_shipping_outlined,
                  color: AppColors.primaryGreen,
                  size: 36,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mixed Recycle Items',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Scheduled: ${formatPickupDateTime(pickup)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '#PCK-${pickup['id']}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: getStatusColor(status).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: getStatusColor(status),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF1F5F9),
                  foregroundColor: Colors.black87,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PickupDetailsPage(
                        pickupId: pickup['id'],
                      ),
                    ),
                  );
                  fetchPickups();
                },
                child: const Text('Track'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildHistoryCard(Map<String, dynamic> pickup) {
    final status = (pickup['status'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PickupDetailsPage(
                pickupId: pickup['id'],
              ),
            ),
          );
          fetchPickups();
        },
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: getStatusColor(status).withOpacity(0.12),
                borderRadius: BorderRadius.circular(23),
              ),
              child: Icon(
                getStatusIcon(status),
                color: getStatusColor(status),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Pickup #PCK-${pickup['id']} - $status',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${pickup['pickup_date']}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildEmptyState(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.textGrey,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: fetchPickups,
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
                  const Text(
                    'Pickup Center',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              buildTopCard(),
              const SizedBox(height: 24),
              const Text(
                'Active Pickups',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              if (isLoading)
                const Center(child: CircularProgressIndicator())
              else if (activePickups.isEmpty)
                buildEmptyState('No active pickups')
              else
                ...activePickups.map(buildPickupCard),
              const SizedBox(height: 20),
              const Text(
                'Pickup History',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              if (isLoading)
                const SizedBox.shrink()
              else if (pickupHistory.isEmpty)
                buildEmptyState('No pickup history')
              else
                ...pickupHistory.map(buildHistoryCard),
            ],
          ),
        ),
      ),
    );
  }
}