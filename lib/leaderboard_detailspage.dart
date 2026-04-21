import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LeaderboardDetailsPage extends StatefulWidget {
  const LeaderboardDetailsPage({super.key});

  @override
  State<LeaderboardDetailsPage> createState() =>
      _LeaderboardDetailsPageState();
}

class _LeaderboardDetailsPageState extends State<LeaderboardDetailsPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  String? errorMessage;
  _DetailsData? data;
  int? selectedMonthIndex;
  int? selectedWeeklyIndex;
  int? selectedCategoryIndex;

  @override
  void initState() {
    super.initState();
    loadDetails();
  }

  Future<void> loadDetails() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      final user = supabase.auth.currentUser;
      if (user == null) {
        throw Exception('No logged in user');
      }

      final now = DateTime.now();

      double parseDouble(dynamic value) {
        if (value == null) return 0;
        if (value is num) return value.toDouble();
        return double.tryParse(value.toString()) ?? 0;
      }

      int parseInt(dynamic value) {
        if (value == null) return 0;
        if (value is int) return value;
        if (value is num) return value.toInt();
        return int.tryParse(value.toString()) ?? 0;
      }

      DateTime? parseDate(dynamic value) {
        if (value == null) return null;
        return DateTime.tryParse(value.toString())?.toLocal();
      }

      bool isCompletedStatus(dynamic value) {
        return value.toString().toLowerCase() == 'completed';
      }

      DateTime startOfToday(DateTime d) => DateTime(d.year, d.month, d.day);

      DateTime startOfWeek(DateTime d) {
        final today = startOfToday(d);
        return today.subtract(Duration(days: today.weekday - 1));
      }

      DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

      final previousMonthStart = DateTime(now.year, now.month - 1, 1);
      final currentMonthStart = startOfMonth(now);
      final currentWeekStart = startOfWeek(now);
      final previousWeekStart =
      currentWeekStart.subtract(const Duration(days: 7));

      final profileResponse = await supabase
          .from('profiles')
          .select('id, full_name, email, profile_image_url, role')
          .eq('id', user.id)
          .maybeSingle();

      final leaderboardResponse = await supabase.rpc(
        'get_leaderboard',
        params: {'period': 'all_time'},
      );

      final pickupResponse = await supabase
          .from('pickup')
          .select(
        'id, user_id, status, total_co2_reduction, total_weight, created_at, pickup_date',
      )
          .eq('user_id', user.id);

      final dropoffResponse = await supabase
          .from('dropoff')
          .select(
        'id, user_id, status, total_co2_reduction, total_weight, created_at, dropoff_date',
      )
          .eq('user_id', user.id);

      final profile = Map<String, dynamic>.from(profileResponse ?? {});

      final leaderboardRows = (leaderboardResponse as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final pickups = (pickupResponse as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final dropoffs = (dropoffResponse as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      final completedPickupIds = <int>[];
      final completedDropoffIds = <int>[];
      final completedEvents = <Map<String, dynamic>>[];

      for (final pickup in pickups) {
        if (!isCompletedStatus(pickup['status'])) continue;
        final id = parseInt(pickup['id']);
        completedPickupIds.add(id);

        completedEvents.add({
          'date': parseDate(pickup['created_at']),
          'co2': parseDouble(pickup['total_co2_reduction']),
          'weight': parseDouble(pickup['total_weight']),
          'type': 'pickup',
        });
      }

      for (final dropoff in dropoffs) {
        if (!isCompletedStatus(dropoff['status'])) continue;
        final id = parseInt(dropoff['id']);
        completedDropoffIds.add(id);

        completedEvents.add({
          'date': parseDate(dropoff['created_at']),
          'co2': parseDouble(dropoff['total_co2_reduction']),
          'weight': parseDouble(dropoff['total_weight']),
          'type': 'dropoff',
        });
      }

      List<Map<String, dynamic>> pickupItems = [];
      List<Map<String, dynamic>> dropoffItems = [];

      if (completedPickupIds.isNotEmpty) {
        final pickupItemsResponse = await supabase
            .from('pickup_items')
            .select(
          'id, pickup_id, item_name, category, quantity, weight, co2_reduction, created_at',
        )
            .inFilter('pickup_id', completedPickupIds);

        pickupItems = (pickupItemsResponse as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }

      if (completedDropoffIds.isNotEmpty) {
        final dropoffItemsResponse = await supabase
            .from('dropoff_items')
            .select(
          'id, dropoff_id, item_name, category, quantity, weight, co2_reduction, created_at',
        )
            .inFilter('dropoff_id', completedDropoffIds);

        dropoffItems = (dropoffItemsResponse as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }

      final allCompletedItems = [
        ...pickupItems.map((e) => {...e, 'source': 'pickup'}),
        ...dropoffItems.map((e) => {...e, 'source': 'dropoff'}),
      ];

      double sumCo2Between(DateTime start, DateTime end) {
        double total = 0;
        for (final event in completedEvents) {
          final DateTime? d = event['date'] as DateTime?;
          if (d == null) continue;
          if (!d.isBefore(start) && d.isBefore(end)) {
            total += parseDouble(event['co2']);
          }
        }
        return total;
      }

      final totalCo2 = completedEvents.fold<double>(
        0,
            (sum, event) => sum + parseDouble(event['co2']),
      );

      final totalItems = allCompletedItems.fold<int>(
        0,
            (sum, item) => sum + parseInt(item['quantity']),
      );

      final weeklyCo2 =
      sumCo2Between(currentWeekStart, now.add(const Duration(days: 1)));
      final previousWeeklyCo2 =
      sumCo2Between(previousWeekStart, currentWeekStart);

      final monthlyCo2 =
      sumCo2Between(currentMonthStart, now.add(const Duration(days: 1)));
      final previousMonthlyCo2 =
      sumCo2Between(previousMonthStart, currentMonthStart);

      final monthlyCo2Diff = monthlyCo2 - previousMonthlyCo2;

      final monthlyGrowth = previousMonthlyCo2 <= 0
          ? (monthlyCo2 > 0 ? 100.0 : 0.0)
          : ((monthlyCo2 - previousMonthlyCo2) / previousMonthlyCo2) * 100;

      final weeklyGrowth = previousWeeklyCo2 <= 0
          ? (weeklyCo2 > 0 ? 100.0 : 0.0)
          : ((weeklyCo2 - previousWeeklyCo2) / previousWeeklyCo2) * 100;

      final monthlyInsightTitle = _buildMonthlyInsightTitle(
        currentValue: monthlyCo2,
        previousValue: previousMonthlyCo2,
        difference: monthlyCo2Diff,
      );

      final monthlyInsight = _buildComparisonInsight(
        currentValue: monthlyCo2,
        previousValue: previousMonthlyCo2,
        difference: monthlyCo2Diff,
        growthPercent: monthlyGrowth,
        periodLabel: 'this month',
        previousPeriodLabel: 'last month',
      );

      final weeklyImpact = _buildImpactResult(
        currentValue: weeklyCo2,
        previousValue: previousWeeklyCo2,
        growthPercent: weeklyGrowth,
      );

      int rank = 0;
      for (final row in leaderboardRows) {
        final rowUserId = (row['user_id'] ?? '').toString();
        if (rowUserId == user.id) {
          rank = parseInt(row['rank']);
          break;
        }
      }

      final categoryMap = <String, int>{};
      for (final item in allCompletedItems) {
        final category = (item['category'] ?? 'Other').toString();
        categoryMap[category] =
            (categoryMap[category] ?? 0) + parseInt(item['quantity']);
      }

      final totalCategoryItems =
      categoryMap.values.fold<int>(0, (a, b) => a + b);

      IconData iconForCategory(String category) {
        final c = category.toLowerCase();
        if (c.contains('plastic')) return Icons.local_drink_rounded;
        if (c.contains('paper')) return Icons.description_rounded;
        if (c.contains('glass')) return Icons.wine_bar_rounded;
        if (c.contains('metal')) return Icons.hardware_rounded;
        if (c.contains('e-waste')) return Icons.memory_rounded;
        if (c.contains('clothing')) return Icons.checkroom_rounded;
        return Icons.recycling_rounded;
      }

      final categoryPalette = <Color>[
        const Color(0xFF19C37D), // Plastic
        const Color(0xFF7ED957), // Paper
        const Color(0xFF7DD3C7), // Glass
        const Color(0xFF6B7280), // Metal
        const Color(0xFF83D5B0), // Clothing
        const Color(0xFFA3E4C2), // E-waste
      ];

      final categoryEntries = categoryMap.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final chartCategories = <_CategoryData>[];
      for (int i = 0; i < categoryEntries.length; i++) {
        final entry = categoryEntries[i];
        final percent = totalCategoryItems == 0
            ? 0.0
            : (entry.value / totalCategoryItems) * 100;

        chartCategories.add(
          _CategoryData(
            label: entry.key,
            value: percent,
            count: entry.value,
            color: categoryPalette[i % categoryPalette.length],
            icon: iconForCategory(entry.key),
          ),
        );
      }

      final last7Months = List.generate(7, (index) {
        return DateTime(now.year, now.month - (6 - index), 1);
      });

      final monthlyCo2Trend = <double>[];
      final monthlyLabels = <String>[];

      for (final monthStart in last7Months) {
        final nextMonth = DateTime(monthStart.year, monthStart.month + 1, 1);
        monthlyCo2Trend.add(sumCo2Between(monthStart, nextMonth));
        monthlyLabels.add(_monthShort(monthStart.month));
      }

      int bestMonthIndex = -1;
      double bestMonthValue = 0;
      for (int i = 0; i < monthlyCo2Trend.length; i++) {
        if (monthlyCo2Trend[i] > bestMonthValue) {
          bestMonthValue = monthlyCo2Trend[i];
          bestMonthIndex = i;
        }
      }

      final String bestMonthLabel =
      bestMonthValue > 0 && bestMonthIndex >= 0
          ? monthlyLabels[bestMonthIndex]
          : 'No data';

      final last7Days = List.generate(7, (index) {
        return startOfToday(now).subtract(Duration(days: 6 - index));
      });

      final weeklyTrend = <double>[];
      final weeklyLabels = <String>[];

      for (final dayStart in last7Days) {
        final nextDay = dayStart.add(const Duration(days: 1));
        weeklyTrend.add(sumCo2Between(dayStart, nextDay));
        weeklyLabels.add(_weekdayShort(dayStart.weekday));
      }

      final completedDays = completedEvents
          .map((e) => e['date'] as DateTime?)
          .whereType<DateTime>()
          .map((d) => DateTime(d.year, d.month, d.day))
          .toSet()
          .toList()
        ..sort((a, b) => b.compareTo(a));

      int streak = 0;
      DateTime cursor = startOfToday(now);
      final completedSet = completedDays.toSet();

      while (completedSet.contains(cursor)) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      }

      int avgItemsPerWeek = 0;
      if (allCompletedItems.isNotEmpty && completedEvents.isNotEmpty) {
        final datedEvents = completedEvents
            .map((e) => e['date'] as DateTime?)
            .whereType<DateTime>()
            .toList()
          ..sort();

        final firstDate = startOfToday(datedEvents.first);
        final daysActive = now.difference(firstDate).inDays + 1;
        final weeksActive = math.max(1, (daysActive / 7).ceil());
        avgItemsPerWeek = (totalItems / weeksActive).round();
      }

      if (!mounted) return;
      setState(() {
        data = _DetailsData(
          streak: streak,
          name: (profile['full_name'] ?? 'User').toString(),
          imageUrl: (profile['profile_image_url'] ?? '').toString(),
          rank: rank,
          totalCo2: totalCo2,
          totalItems: totalItems,
          monthlyCo2: monthlyCo2,
          avgItemsPerWeek: avgItemsPerWeek,
          bestMonthLabel: bestMonthLabel,
          bestMonthValue: bestMonthValue,
          monthlyInsightTitle: monthlyInsightTitle,
          monthlyGrowthInsight: monthlyInsight,
          weeklyImpact: weeklyImpact,
          weeklyTrend: weeklyTrend,
          weeklyLabels: weeklyLabels,
          monthlyCo2Trend: monthlyCo2Trend,
          monthlyLabels: monthlyLabels,
          categoryData: chartCategories.isEmpty
              ? [
            const _CategoryData(
              label: 'No data',
              value: 100,
              count: 0,
              color: Color(0xFFEAF4EE),
              icon: Icons.recycling_rounded,
            )
          ]
              : chartCategories,
        );
        selectedMonthIndex = _highestIndex(monthlyCo2Trend);
        selectedWeeklyIndex = weeklyTrend.isNotEmpty ? weeklyTrend.length - 1 : 0;
        selectedCategoryIndex = null;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'Failed to load stats: $e';
        isLoading = false;
      });
    }
  }

  String _buildMonthlyInsightTitle({
    required double currentValue,
    required double previousValue,
    required double difference,
  }) {
    if (previousValue <= 0 && currentValue <= 0) {
      return 'No activity this month';
    }

    if (previousValue <= 0 && currentValue > 0) {
      return 'First activity this month';
    }

    if (difference > 0) {
      return 'Activity increased this month';
    }

    if (difference < 0) {
      return 'Activity decreased this month';
    }

    return 'No change this month';
  }

  String _buildComparisonInsight({
    required double currentValue,
    required double previousValue,
    required double difference,
    required double growthPercent,
    required String periodLabel,
    required String previousPeriodLabel,
  }) {
    if (previousValue <= 0 && currentValue <= 0) {
      return 'No completed recycling was recorded in $periodLabel.';
    }

    if (previousValue <= 0 && currentValue > 0) {
      return 'You started recycling in $periodLabel and reduced ${currentValue.toStringAsFixed(2)} kg CO2.';
    }

    if (difference > 0) {
      return 'You reduced ${difference.toStringAsFixed(2)} kg more CO2 in $periodLabel than in $previousPeriodLabel.';
    }

    if (difference < 0) {
      return 'You reduced ${difference.abs().toStringAsFixed(2)} kg less CO2 in $periodLabel than in $previousPeriodLabel.';
    }

    return 'You reduced the same amount of CO2 in $periodLabel as in $previousPeriodLabel.';
  }

  _ImpactResult _buildImpactResult({
    required double currentValue,
    required double previousValue,
    required double growthPercent,
  }) {
    if (previousValue <= 0 && currentValue <= 0) {
      return const _ImpactResult(
        text: 'No activity',
        color: Color(0xFF7B8B84),
        icon: Icons.remove_rounded,
      );
    }

    if (previousValue <= 0 && currentValue > 0) {
      return const _ImpactResult(
        text: 'New this week',
        color: Color(0xFF0891B2),
        icon: Icons.north_east_rounded,
      );
    }

    final double cappedPercent =
    growthPercent.abs().clamp(0.0, 100.0).toDouble();

    if (growthPercent > 0) {
      return _ImpactResult(
        text: '+${cappedPercent.toStringAsFixed(0)}%',
        color: const Color(0xFF0F9D7A),
        icon: Icons.north_rounded,
      );
    }

    if (growthPercent < 0) {
      return _ImpactResult(
        text: '-${cappedPercent.toStringAsFixed(0)}%',
        color: const Color(0xFF1F2A24),
        icon: Icons.south_rounded,
      );
    }

    return const _ImpactResult(
      text: 'No change',
      color: Color(0xFF7B8B84),
      icon: Icons.remove_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    const Color darkGreen = Color(0xFF19C37D);
    const Color lightBg = Color(0xFFF7FAF8);
    const Color textDark = Color(0xFF1F2A24);
    const Color textSoft = Color(0xFF7B8B84);
    const Color borderColor = Color(0xFFE7EFEA);

    final _CategoryData? selectedCategory =
    data != null &&
        selectedCategoryIndex != null &&
        selectedCategoryIndex! >= 0 &&
        selectedCategoryIndex! < data!.categoryData.length
        ? data!.categoryData[selectedCategoryIndex!]
        : null;

    return Scaffold(
      backgroundColor: lightBg,
      appBar: AppBar(
        backgroundColor: lightBg,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 0,
        leadingWidth: rw(40),
        title: Text(
          'My Recycling Stats',
          style: TextStyle(
            fontSize: rf(21),
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : errorMessage != null
            ? Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: rw(24)),
            child: Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rf(12.5),
                color: textSoft,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        )
            : data == null
            ? Center(
          child: Text(
            'No stats found',
            style: TextStyle(
              fontSize: rf(12.5),
              color: textSoft,
              fontWeight: FontWeight.w500,
            ),
          ),
        )
            : ListView(
          padding: EdgeInsets.fromLTRB(
            rw(16),
            rw(8),
            rw(16),
            rw(28),
          ),
          children: [
            Container(
              padding: EdgeInsets.all(rw(18)),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(rw(30)),
                gradient: const LinearGradient(
                  colors: [
                    Colors.white,
                    Color(0xFFF2FBF6),
                    Color(0xFFE7F8EE),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: rw(16),
                    offset: Offset(0, rw(8)),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: rw(60),
                        height: rw(60),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: darkGreen,
                            width: rw(2.5),
                          ),
                          color: const Color(0xFFF7F7F7),
                        ),
                        child: ClipOval(
                          child: data!.imageUrl.isNotEmpty
                              ? Image.network(
                            data!.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _InitialAvatar(
                                  name: data!.name,
                                  size: rw(60),
                                  fontSize: rf(20),
                                ),
                          )
                              : _InitialAvatar(
                            name: data!.name,
                            size: rw(60),
                            fontSize: rf(20),
                          ),
                        ),
                      ),
                      SizedBox(width: rw(14)),
                      Expanded(
                        child: Text(
                          data!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: rf(18),
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: rw(12)),
                  Container(
                    padding: EdgeInsets.all(rw(12)),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.92),
                      borderRadius:
                      BorderRadius.circular(rw(24)),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _HeroStat(
                            title: 'This Month',
                            value:
                            '${data!.monthlyCo2.toStringAsFixed(2)} kg',
                            subtitle: 'CO2 reduced',
                          ),
                        ),
                        SizedBox(width: rw(12)),
                        Expanded(
                          child: _HeroStat(
                            title: 'Ranking',
                            value: '#${data!.rank}',
                            subtitle: 'All time',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(18)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'Total CO2 Reduced',
                    value:
                    '${data!.totalCo2.toStringAsFixed(2)} kg',
                    subtitle: 'All time total',
                    icon: Icons.eco_rounded,
                  ),
                ),
                SizedBox(width: rw(12)),
                Expanded(
                  child: _SummaryCard(
                    title: 'Recycled Items',
                    value: '${data!.totalItems}',
                    subtitle: 'Completed only',
                    icon: Icons.recycling_rounded,
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(12)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SummaryCard(
                    title: 'Average / Week',
                    value: '${data!.avgItemsPerWeek} items',
                    subtitle: 'Completed average',
                    icon: Icons.trending_up_rounded,
                  ),
                ),
                SizedBox(width: rw(12)),
                Expanded(
                  child: _SummaryCard(
                    title: 'Best Month',
                    value: data!.bestMonthLabel,
                    subtitle: data!.bestMonthValue > 0
                        ? '${data!.bestMonthValue.toStringAsFixed(2)} kg CO2 reduced'
                        : 'No CO2 reduction record yet',
                    icon: Icons.star_rounded,
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(18)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    height: rw(160),
                    padding: EdgeInsets.all(rw(18)),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                      BorderRadius.circular(rw(28)),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.local_fire_department_rounded,
                              color: const Color(0xFF19C37D),
                              size: rw(22),
                            ),
                            SizedBox(width: rw(8)),
                            Text(
                              'Streak',
                              style: TextStyle(
                                fontSize: rf(16),
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: rw(14)),
                        SizedBox(
                          height: rw(32),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${data!.streak} Days',
                                style: TextStyle(
                                  fontSize: rf(18),
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        SizedBox(
                          height: rw(32),
                          child: Text(
                            'You have recycled consistently in consecutive days.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(11),
                              height: 1.45,
                              color: textSoft,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: rw(12)),
                Expanded(
                  child: Container(
                    height: rw(160),
                    padding: EdgeInsets.all(rw(18)),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                      BorderRadius.circular(rw(28)),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              color: const Color(0xFF19C37D),
                              size: rw(22),
                            ),
                            SizedBox(width: rw(8)),
                            Expanded(
                              child: Text(
                                'Weekly Trend',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: rf(16),
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: rw(14)),
                        Row(
                          children: [
                            Icon(
                              data!.weeklyImpact.icon,
                              size: rw(20),
                              color: data!.weeklyImpact.color,
                            ),
                            SizedBox(width: rw(8)),
                            Expanded(
                              child: Text(
                                data!.weeklyImpact.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: rf(18),
                                  fontWeight: FontWeight.w800,
                                  color: data!.weeklyImpact.color,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        SizedBox(
                          height: rw(32),
                          child: Text(
                            'Compared to the previous week.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: rf(11),
                              height: 1.45,
                              color: textSoft,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(18)),
            Container(
              padding: EdgeInsets.all(rw(18)),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(28)),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Category Breakdown',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                      ),
                      _SmallPillLabel(label: 'Top Materials'),
                    ],
                  ),
                  SizedBox(height: rw(8)),
                  Text(
                    'Tap a material to view its item count in the chart.',
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: rw(18)),
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: SizedBox(
                          height: rw(180),
                          child: _DonutChart(
                            data: data!.categoryData,
                            centerTitle: selectedCategory != null
                                ? selectedCategory.label
                                : '${data!.totalItems}',
                            centerSubtitle:
                            selectedCategory != null
                                ? '${selectedCategory.count} items'
                                : 'items',
                            selectedIndex:
                            selectedCategoryIndex,
                          ),
                        ),
                      ),
                      SizedBox(width: rw(12)),
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: List.generate(
                            data!.categoryData.length,
                                (index) {
                              final item =
                              data!.categoryData[index];
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: rw(10),
                                ),
                                child: _CategoryLegendTile(
                                  data: item,
                                  isSelected:
                                  selectedCategoryIndex ==
                                      index,
                                  onTap: () {
                                    setState(() {
                                      selectedCategoryIndex =
                                      selectedCategoryIndex ==
                                          index
                                          ? null
                                          : index;
                                    });
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(18)),
            Container(
              padding: EdgeInsets.all(rw(18)),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(28)),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Monthly CO2 Reduction',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                      ),
                      _SmallPillLabel(label: 'Last 7 Months'),
                    ],
                  ),
                  SizedBox(height: rw(8)),
                  Text(
                    '${data!.monthlyLabels[selectedMonthIndex ?? _highestIndex(data!.monthlyCo2Trend)]} total CO2 reduced',
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: rw(18)),
                  SizedBox(
                    height: rw(228),
                    child: _BarChart(
                      values: data!.monthlyCo2Trend,
                      labels: data!.monthlyLabels,
                      highlightIndex: selectedMonthIndex ??
                          _highestIndex(data!.monthlyCo2Trend),
                      onBarTap: (index) {
                        setState(() {
                          selectedMonthIndex = index;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(18)),
            Container(
              padding: EdgeInsets.all(rw(18)),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(28)),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Weekly Activity',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                      ),
                      _SmallPillLabel(label: 'Last 7 Days'),
                    ],
                  ),
                  SizedBox(height: rw(8)),
                  Text(
                    '${data!.weeklyLabels[selectedWeeklyIndex ?? _highestIndex(data!.weeklyTrend)]} impact overview',
                    style: TextStyle(
                      fontSize: rf(11.5),
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: rw(18)),
                  SizedBox(
                    height: rw(220),
                    child: _LineChart(
                      values: data!.weeklyTrend,
                      labels: data!.weeklyLabels,
                      highlightIndex: selectedWeeklyIndex ??
                          _highestIndex(data!.weeklyTrend),
                      onPointChanged: (index) {
                        setState(() {
                          selectedWeeklyIndex = index;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: rw(18)),
            Container(
              padding: EdgeInsets.all(rw(18)),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(28)),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Smart Insights',
                    style: TextStyle(
                      fontSize: rf(17),
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  SizedBox(height: rw(14)),
                  _InsightTile(
                    icon: Icons.trending_up_rounded,
                    title: data!.monthlyInsightTitle,
                    subtitle: data!.monthlyGrowthInsight,
                  ),
                  SizedBox(height: rw(12)),
                  _InsightTile(
                    icon: Icons.category_rounded,
                    title:
                    'Top category: ${data!.categoryData.first.label}',
                    subtitle:
                    'This category contributes the most to your completed recycling activity.',
                  ),
                  SizedBox(height: rw(12)),
                  _InsightTile(
                    icon: Icons.eco_rounded,
                    title: 'Overall CO2 impact',
                    subtitle:
                    'You have prevented a total of ${data!.totalCo2.toStringAsFixed(2)} kg of CO2 emissions through your recycling.',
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

class _DetailsData {
  final String name;
  final String imageUrl;
  final int rank;
  final double totalCo2;
  final int totalItems;
  final double monthlyCo2;
  final int avgItemsPerWeek;
  final String bestMonthLabel;
  final double bestMonthValue;
  final int streak;
  final String monthlyInsightTitle;
  final String monthlyGrowthInsight;
  final _ImpactResult weeklyImpact;
  final List<double> weeklyTrend;
  final List<String> weeklyLabels;
  final List<double> monthlyCo2Trend;
  final List<String> monthlyLabels;
  final List<_CategoryData> categoryData;

  const _DetailsData({
    required this.name,
    required this.imageUrl,
    required this.rank,
    required this.totalCo2,
    required this.totalItems,
    required this.monthlyCo2,
    required this.avgItemsPerWeek,
    required this.bestMonthLabel,
    required this.bestMonthValue,
    required this.streak,
    required this.monthlyInsightTitle,
    required this.monthlyGrowthInsight,
    required this.weeklyImpact,
    required this.weeklyTrend,
    required this.weeklyLabels,
    required this.monthlyCo2Trend,
    required this.monthlyLabels,
    required this.categoryData,
  });
}

class _ImpactResult {
  final String text;
  final Color color;
  final IconData icon;

  const _ImpactResult({
    required this.text,
    required this.color,
    required this.icon,
  });
}

String _monthShort(int month) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return months[month - 1];
}

String _weekdayShort(int weekday) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return days[weekday - 1];
}

int _highestIndex(List<double> values) {
  if (values.isEmpty) return 0;
  double best = values.first;
  int index = 0;
  for (int i = 1; i < values.length; i++) {
    if (values[i] > best) {
      best = values[i];
      index = i;
    }
  }
  return index;
}

class _HeroStat extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;

  const _HeroStat({
    required this.title,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return SizedBox(
      height: rw(86),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: rf(10.5),
              color: const Color(0xFF7B8B84),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: rw(6)),
          SizedBox(
            height: rw(30),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: rf(17),
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1F2A24),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: rf(10),
              height: 1.25,
              color: const Color(0xFF7B8B84),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      height: rw(182),
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(24)),
        border: Border.all(color: const Color(0xFFE7EFEA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: rw(40),
            height: rw(40),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8F0),
              borderRadius: BorderRadius.circular(rw(13)),
            ),
            child: Icon(
              icon,
              size: rw(20),
              color: const Color(0xFF19C37D),
            ),
          ),
          SizedBox(height: rw(12)),
          SizedBox(
            height: rw(32),
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: rf(11.5),
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF7B8B84),
              ),
            ),
          ),
          SizedBox(height: rw(8)),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: rf(20),
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1F2A24),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: rw(6)),
          SizedBox(
            height: rw(28),
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: rf(10.5),
                height: 1.25,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF7B8B84),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallPillLabel extends StatelessWidget {
  final String label;

  const _SmallPillLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(10), vertical: rw(7)),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF8F0),
        borderRadius: BorderRadius.circular(rw(20)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: rf(10.5),
          fontWeight: FontWeight.w700,
          color: const Color(0xFF19C37D),
        ),
      ),
    );
  }
}

class _CategoryData {
  final String label;
  final double value;
  final int count;
  final Color color;
  final IconData icon;

  const _CategoryData({
    required this.label,
    required this.value,
    required this.count,
    required this.color,
    required this.icon,
  });
}

class _CategoryLegendTile extends StatelessWidget {
  final _CategoryData data;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryLegendTile({
    required this.data,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(rw(18)),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(horizontal: rw(12), vertical: rw(11)),
          decoration: BoxDecoration(
            color: isSelected
                ? data.color.withOpacity(0.08)
                : const Color(0xFFF9FCFA),
            borderRadius: BorderRadius.circular(rw(18)),
            border: Border.all(
              color: isSelected ? data.color : const Color(0xFFE7EFEA),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: rw(34),
                height: rw(34),
                decoration: BoxDecoration(
                  color: data.color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(rw(12)),
                ),
                child: Icon(
                  data.icon,
                  color: data.color,
                  size: rw(18),
                ),
              ),
              SizedBox(width: rw(10)),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(11.5),
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1F2A24),
                  ),
                ),
              ),
              SizedBox(width: rw(8)),
              Text(
                '${data.value.toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: rf(11.5),
                  fontWeight: FontWeight.w700,
                  color: data.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutChart extends StatelessWidget {
  final List<_CategoryData> data;
  final String centerTitle;
  final String centerSubtitle;
  final int? selectedIndex;

  const _DonutChart({
    required this.data,
    required this.centerTitle,
    required this.centerSubtitle,
    this.selectedIndex,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return CustomPaint(
      painter: _DonutChartPainter(
        data: data,
        selectedIndex: selectedIndex,
      ),
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: rw(18)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  centerTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: rf(18),
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1F2A24),
                  ),
                ),
              ),
              SizedBox(height: rw(2)),
              Text(
                centerSubtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: rf(10.5),
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF7B8B84),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<_CategoryData> data;
  final int? selectedIndex;

  _DonutChartPainter({
    required this.data,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = data.fold<double>(0, (sum, item) => sum + item.value);
    final strokeWidth = math.min(size.width, size.height) * 0.16;
    final radius = (math.min(size.width, size.height) / 2) - strokeWidth / 2;
    final center = Offset(size.width / 2, size.height / 2);

    final basePaint = Paint()
      ..color = const Color(0xFFEFF5F1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, basePaint);

    if (total <= 0) return;

    double startAngle = -math.pi / 2;

    for (int i = 0; i < data.length; i++) {
      final item = data[i];
      final sweepAngle = (item.value / total) * (math.pi * 2);

      if (sweepAngle <= 0 || sweepAngle.isNaN || sweepAngle.isInfinite) {
        continue;
      }

      final bool isSelected = selectedIndex == null || selectedIndex == i;

      final paint = Paint()
        ..color = isSelected ? item.color : item.color.withOpacity(0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );

      startAngle += sweepAngle + 0.03;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) => true;
}

class _InsightTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _InsightTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FCFA),
        borderRadius: BorderRadius.circular(rw(20)),
        border: Border.all(color: const Color(0xFFE7EFEA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: rw(42),
            height: rw(42),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8F0),
              borderRadius: BorderRadius.circular(rw(14)),
            ),
            child: Icon(
              icon,
              color: const Color(0xFF19C37D),
            ),
          ),
          SizedBox(width: rw(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(12.5),
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1F2A24),
                  ),
                ),
                SizedBox(height: rw(5)),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: rf(11.5),
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF7B8B84),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final int highlightIndex;
  final ValueChanged<int> onBarTap;

  const _BarChart({
    required this.values,
    required this.labels,
    required this.highlightIndex,
    required this.onBarTap,
  });

  @override
  Widget build(BuildContext context) {
    final safeValues = values.isEmpty ? [0.0] : values;
    final maxValue = safeValues.reduce(math.max);

    return LayoutBuilder(
      builder: (context, constraints) {
        const double tooltipSpace = 40;
        const double labelSpace = 24;
        const double gapAboveLabel = 8;
        const double minBarHeight = 24;

        final double availableBarArea =
            constraints.maxHeight - tooltipSpace - labelSpace - gapAboveLabel;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(values.length, (index) {
            final value = values[index];
            final factor = maxValue == 0 ? 0.0 : value / maxValue;
            final adjustedFactor = math.sqrt(factor);
            final bool isHighlight = index == highlightIndex;

            final double barHeight =
                (availableBarArea - minBarHeight) * adjustedFactor + minBarHeight;

            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onBarTap(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: tooltipSpace,
                      child: isHighlight
                          ? Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111827),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${value.toStringAsFixed(1)} kg',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      )
                          : const SizedBox.shrink(),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOut,
                      width: 22,
                      height: barHeight,
                      decoration: BoxDecoration(
                        color: isHighlight
                            ? const Color(0xFF19C37D)
                            : const Color(0xFFEAF8F0),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(height: gapAboveLabel),
                    SizedBox(
                      height: labelSpace,
                      child: Center(
                        child: Text(
                          labels[index],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                            isHighlight ? FontWeight.w700 : FontWeight.w500,
                            color: isHighlight
                                ? const Color(0xFF1F2A24)
                                : const Color(0xFF7B8B84),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _LineChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final int highlightIndex;
  final ValueChanged<int> onPointChanged;

  const _LineChart({
    required this.values,
    required this.labels,
    required this.highlightIndex,
    required this.onPointChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              void updateFromDx(double dx) {
                if (values.isEmpty) return;

                final clampedDx = dx.clamp(0.0, constraints.maxWidth);
                final step = values.length == 1
                    ? constraints.maxWidth
                    : constraints.maxWidth / (values.length - 1);

                final index = values.length == 1
                    ? 0
                    : (clampedDx / step).round().clamp(0, values.length - 1);

                onPointChanged(index);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => updateFromDx(details.localPosition.dx),
                onHorizontalDragUpdate: (details) =>
                    updateFromDx(details.localPosition.dx),
                child: CustomPaint(
                  painter: _LineChartPainter(
                    values: values,
                    highlightIndex: highlightIndex,
                  ),
                  size: Size.infinite,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: labels
              .map(
                (e) => Expanded(
              child: Text(
                e,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF7B8B84),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          )
              .toList(),
        ),
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<double> values;
  final int highlightIndex;

  _LineChartPainter({
    required this.values,
    required this.highlightIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFEAEFED)
      ..strokeWidth = 1;

    final linePaint = Paint()
      ..color = const Color(0xFF19C37D)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0x3319C37D),
          Color(0x0619C37D),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final pointPaint = Paint()
      ..color = const Color(0xFF111827)
      ..style = PaintingStyle.fill;

    const int horizontalLines = 4;
    for (int i = 0; i <= horizontalLines; i++) {
      final y = size.height * i / horizontalLines;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (values.isEmpty) return;

    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final range = (maxValue - minValue) == 0 ? 1 : (maxValue - minValue);

    final points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : (size.width / (values.length - 1)) * i;
      final normalized = (values[i] - minValue) / range;
      final y = size.height - (normalized * (size.height - 20)) - 10;
      points.add(Offset(x, y));
    }

    final path = Path();
    final fillPath = Path();

    path.moveTo(points.first.dx, points.first.dy);
    fillPath.moveTo(points.first.dx, size.height);
    fillPath.lineTo(points.first.dx, points.first.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p1 = points[i];
      final p2 = points[i + 1];
      final controlX = (p1.dx + p2.dx) / 2;

      path.cubicTo(controlX, p1.dy, controlX, p2.dy, p2.dx, p2.dy);
      fillPath.cubicTo(controlX, p1.dy, controlX, p2.dy, p2.dx, p2.dy);
    }

    fillPath.lineTo(points.last.dx, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, linePaint);

    if (points.isEmpty) return;
    final safeHighlightIndex = highlightIndex.clamp(0, points.length - 1);
    final highlightPoint = points[safeHighlightIndex];

    canvas.drawLine(
      Offset(highlightPoint.dx, highlightPoint.dy),
      Offset(highlightPoint.dx, size.height),
      Paint()
        ..color = const Color(0xFF111827)
        ..strokeWidth = 1.2,
    );

    canvas.drawCircle(highlightPoint, 5, pointPaint);

    final bubbleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(highlightPoint.dx, highlightPoint.dy - 34),
        width: 64,
        height: 32,
      ),
      const Radius.circular(10),
    );

    canvas.drawRRect(
      bubbleRect,
      Paint()..color = const Color(0xFF111827),
    );

    final textPainter = TextPainter(
      text: TextSpan(
        text: '${values[safeHighlightIndex].toStringAsFixed(1)} kg',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(
        highlightPoint.dx - textPainter.width / 2,
        highlightPoint.dy - 40,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _InitialAvatar extends StatelessWidget {
  final String name;
  final double size;
  final double fontSize;

  const _InitialAvatar({
    required this.name,
    required this.size,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final String initial =
    name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';

    return Container(
      width: size,
      height: size,
      color: const Color(0xFFEAF4EE),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF1F7A53),
        ),
      ),
    );
  }
}