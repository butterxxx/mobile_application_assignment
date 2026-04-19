import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'pickupdetailspage.dart';
import '../utils/app_colors.dart';

class PickupHistoryPage extends StatefulWidget {
  const PickupHistoryPage({super.key});

  @override
  State<PickupHistoryPage> createState() => _PickupHistoryPageState();
}

class _PickupHistoryPageState extends State<PickupHistoryPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  List<Map<String, dynamic>> pickupHistory = [];

  static const List<String> historyStatuses = [
    'Completed',
    'Cancelled',
  ];

  @override
  void initState() {
    super.initState();
    fetchPickupHistory();
  }

  Future<void> fetchPickupHistory() async {
    try {
      setState(() {
        isLoading = true;
      });

      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        setState(() {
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

      final allPickups = List<Map<String, dynamic>>.from(response);

      final history = allPickups.where((item) {
        final status = (item['status'] ?? '').toString().trim();
        return historyStatuses.contains(status);
      }).toList();

      if (!mounted) return;

      setState(() {
        pickupHistory = history;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load pickup history: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> openPickupDetailsPage(int pickupId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupDetailsPage(
          pickupId: pickupId,
        ),
      ),
    );
    await fetchPickupHistory();
  }

  Widget buildHistoryCard(Map<String, dynamic> pickup, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final status = (pickup['status'] ?? '').toString();
    final totalCo2 = (pickup['total_co2_reduction'] ?? 0).toDouble();
    final pickupDate = (pickup['pickup_date'] ?? '-').toString();
    final timeSlot = (pickup['time_slot'] ?? '').toString();

    return InkWell(
      borderRadius: BorderRadius.circular(rw(18)),
      onTap: () => openPickupDetailsPage((pickup['id'] as num).toInt()),
      child: Container(
        margin: EdgeInsets.only(bottom: rw(12)),
        padding: EdgeInsets.all(rw(14)),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(rw(18)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: rw(8),
              offset: Offset(0, rw(4)),
            ),
          ],
          border: Border.all(color: const Color(0xFFF1F5F9)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: rw(46),
              height: rw(46),
              decoration: BoxDecoration(
                color: status == 'Completed'
                    ? const Color(0xFFECFDF5)
                    : const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                status == 'Completed'
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                size: rw(20),
                color: status == 'Completed'
                    ? AppColors.primaryGreen
                    : Colors.redAccent,
              ),
            ),
            SizedBox(width: rw(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status == 'Completed'
                        ? 'Completed Pickup'
                        : 'Pickup Cancelled',
                    style: TextStyle(
                      fontSize: rf(14),
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1F2937),
                    ),
                  ),
                  SizedBox(height: rw(5)),
                  Text(
                    '$pickupDate ${timeSlot.isEmpty ? '' : '• $timeSlot'}'.trim(),
                    style: TextStyle(
                      fontSize: rf(11),
                      color: const Color(0xFF94A3B8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: rw(4)),
                  Text(
                    '#PCK-${pickup['id']}',
                    style: TextStyle(
                      fontSize: rf(10.5),
                      color: AppColors.textGrey,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: rw(8)),
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: rw(8),
                          vertical: rw(4),
                        ),
                        decoration: BoxDecoration(
                          color: status == 'Completed'
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(rw(10)),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: rf(10),
                            fontWeight: FontWeight.w700,
                            color: status == 'Completed'
                                ? AppColors.primaryGreen
                                : Colors.redAccent,
                          ),
                        ),
                      ),
                      if (status == 'Completed') ...[
                        SizedBox(width: rw(8)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: rw(8),
                            vertical: rw(4),
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(rw(10)),
                          ),
                          child: Text(
                            '+${totalCo2.toStringAsFixed(2)} CO₂',
                            style: TextStyle(
                              fontSize: rf(10),
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(width: rw(8)),
            Icon(
              Icons.chevron_right,
              color: const Color(0xFF94A3B8),
              size: rw(20),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F8),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(rw(16), rw(14), rw(16), rw(10)),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(rw(20)),
                    child: Container(
                      width: rw(40),
                      height: rw(40),
                      decoration: BoxDecoration(
                        color: Colors.white,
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
                      'Pickup History',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: rf(22),
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                onRefresh: fetchPickupHistory,
                child: pickupHistory.isEmpty
                    ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: rw(16)),
                  children: [
                    SizedBox(height: rw(120)),
                    Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.history,
                            size: rw(48),
                            color: const Color(0xFFCBD5E1),
                          ),
                          SizedBox(height: rw(12)),
                          Text(
                            'No pickup history yet',
                            style: TextStyle(
                              fontSize: rf(14),
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
                    : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    rw(16),
                    rw(8),
                    rw(16),
                    rw(18),
                  ),
                  children: [
                    Text(
                      '${pickupHistory.length} record(s)',
                      style: TextStyle(
                        fontSize: rf(12),
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                    SizedBox(height: rw(12)),
                    ...pickupHistory.map(
                          (pickup) => buildHistoryCard(pickup, scale),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}