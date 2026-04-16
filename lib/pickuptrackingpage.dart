import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';

class PickupTrackingPage extends StatefulWidget {
  final int pickupId;

  const PickupTrackingPage({
    super.key,
    required this.pickupId,
  });

  @override
  State<PickupTrackingPage> createState() => _PickupTrackingPageState();
}

class _PickupTrackingPageState extends State<PickupTrackingPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  Map<String, dynamic>? pickup;

  final List<Map<String, String>> trackingSteps = const [
    {
      'title': 'Request Submitted',
      'time': 'Pickup request created',
      'stage': 'Request Submitted',
    },
    {
      'title': 'Collector Assigned',
      'time': 'Collector is assigned',
      'stage': 'Collector Assigned',
    },
    {
      'title': 'Out for Pickup',
      'time': 'Collector is on the way',
      'stage': 'Out for Pickup',
    },
    {
      'title': 'Collected',
      'time': 'Items collected successfully',
      'stage': 'Collected',
    },
    {
      'title': 'Completed',
      'time': 'Pickup completed',
      'stage': 'Completed',
    },
  ];

  @override
  void initState() {
    super.initState();
    fetchPickup();
  }

  Future<void> fetchPickup() async {
    try {
      setState(() {
        isLoading = true;
      });

      final response = await supabase
          .from('pickup')
          .select()
          .eq('id', widget.pickupId)
          .single();

      if (!mounted) return;

      setState(() {
        pickup = Map<String, dynamic>.from(response);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to fetch tracking info: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  int get currentStageIndex {
    final currentStage = (pickup?['tracking_stage'] ?? 'Request Submitted').toString();

    final index = trackingSteps.indexWhere(
          (step) => step['stage'] == currentStage,
    );

    return index == -1 ? 0 : index;
  }

  String get pickupStatus {
    return (pickup?['status'] ?? 'Scheduled').toString();
  }

  Widget buildMapSection() {
    return Container(
      height: 220,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F6),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Container(
                color: const Color(0xFFE9EEF3),
                child: const Center(
                  child: Icon(
                    Icons.map_outlined,
                    size: 64,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 46,
            top: 44,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF93C5FD), width: 4),
              ),
            ),
          ),
          Positioned(
            left: 70,
            bottom: 54,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Text(
                '1 mins to arrival',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Positioned(
            left: 92,
            bottom: 24,
            child: Icon(
              Icons.local_shipping,
              size: 42,
              color: AppColors.primaryGreen,
            ),
          ),
          Positioned(
            left: 126,
            bottom: 40,
            child: Container(
              width: 130,
              height: 6,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          Positioned(
            right: 64,
            bottom: 40,
            child: Container(
              width: 6,
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildCollectorCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0xFFE5E7EB),
                child: Icon(Icons.person, size: 30, color: Color(0xFF6B7280)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Adam',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            '⭐ 5.0',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Recycle Collector',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...List.generate(trackingSteps.length, (index) {
            final step = trackingSteps[index];
            final isCompleted = index <= currentStageIndex;
            final isCurrent = index == currentStageIndex;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? AppColors.primaryGreen
                            : const Color(0xFFE5E7EB),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCompleted
                              ? AppColors.primaryGreen
                              : const Color(0xFFCBD5E1),
                          width: 2,
                        ),
                      ),
                      child: isCurrent
                          ? const Icon(
                        Icons.local_shipping,
                        size: 8,
                        color: Colors.white,
                      )
                          : null,
                    ),
                    if (index != trackingSteps.length - 1)
                      Container(
                        width: 2,
                        height: 46,
                        color: isCompleted
                            ? const Color(0xFFBBF7D0)
                            : const Color(0xFFE5E7EB),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step['title']!,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: isCompleted
                                ? const Color(0xFF1F2937)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          step['time']!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
          const Divider(height: 28),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'PICKUP ID',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Mixed Waste',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '#PCK-${pickup?['id'] ?? ''}',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111827),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'PICKUP ADDRESS',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              (pickup?['address'] ?? '').toString(),
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                color: Color(0xFF374151),
                fontWeight: FontWeight.w700,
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
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : pickup == null
            ? const Center(child: Text('Pickup not found'))
            : ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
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
                  'Pickup Tracking',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            buildMapSection(),
            const SizedBox(height: 18),
            buildCollectorCard(),
          ],
        ),
      ),
    );
  }
}