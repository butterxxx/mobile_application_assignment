import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LeaderboardDetailsPage extends StatefulWidget {
  const LeaderboardDetailsPage({super.key});

  @override
  State<LeaderboardDetailsPage> createState() => _LeaderboardDetailsPageState();
}

class _LeaderboardDetailsPageState extends State<LeaderboardDetailsPage> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  String? errorMessage;
  _DetailsData? data;
  int? selectedMonthIndex;
  int? selectedWeeklyIndex;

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

      double sumWeightBetween(DateTime start, DateTime end) {
        double total = 0;
        for (final event in completedEvents) {
          final DateTime? d = event['date'] as DateTime?;
          if (d == null) continue;
          if (!d.isBefore(start) && d.isBefore(end)) {
            total += parseDouble(event['weight']);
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

      final weeklyImpactLabel = _buildImpactLabel(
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
        const Color(0xFF19C37D),
        const Color(0xFF7ED957),
        const Color(0xFFB6EFCF),
        const Color(0xFFDDF6E7),
        const Color(0xFF83D5B0),
        const Color(0xFFA3E4C2),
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
            color: categoryPalette[i % categoryPalette.length],
            icon: iconForCategory(entry.key),
          ),
        );
      }

      final last7Months = List.generate(7, (index) {
        return DateTime(now.year, now.month - (6 - index), 1);
      });

      final monthlyKg = <double>[];
      final monthlyLabels = <String>[];

      for (final monthStart in last7Months) {
        final nextMonth = DateTime(monthStart.year, monthStart.month + 1, 1);
        monthlyKg.add(sumWeightBetween(monthStart, nextMonth));
        monthlyLabels.add(_monthShort(monthStart.month));
      }

      int bestMonthIndex = 0;
      double bestMonthValue = 0;
      for (int i = 0; i < monthlyKg.length; i++) {
        if (monthlyKg[i] > bestMonthValue) {
          bestMonthValue = monthlyKg[i];
          bestMonthIndex = i;
        }
      }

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
          bestMonthLabel: monthlyLabels[bestMonthIndex],
          bestMonthValue: bestMonthValue,
          monthlyInsightTitle: monthlyInsightTitle,
          monthlyGrowthInsight: monthlyInsight,
          weeklyImpactLabel: weeklyImpactLabel,
          weeklyTrend: weeklyTrend,
          weeklyLabels: weeklyLabels,
          monthlyKg: monthlyKg,
          monthlyLabels: monthlyLabels,
          categoryData: chartCategories.isEmpty
              ? [
            const _CategoryData(
              label: 'No data',
              value: 100,
              color: Color(0xFFEAF4EE),
              icon: Icons.recycling_rounded,
            )
          ]
              : chartCategories,
        );
        selectedMonthIndex = _highestIndex(monthlyKg);
        selectedWeeklyIndex = _highestIndex(weeklyTrend);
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
      return 'Activity is improving';
    }

    if (difference < 0) {
      return 'Activity decreased';
    }

    return 'No change in activity';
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
      return 'You reduced ${currentValue.toStringAsFixed(2)} kg CO2 in $periodLabel, compared to no completed recycling in $previousPeriodLabel.';
    }

    if (difference > 0) {
      return 'You recycled ${difference.toStringAsFixed(2)} kg (+${growthPercent.toStringAsFixed(0)}%) more CO2 this month compared to last month.';
    }

    if (difference < 0) {
      return 'You recycled ${difference.abs().toStringAsFixed(2)} kg (${growthPercent.toStringAsFixed(0)}%) less CO2 this month compared to last month.';
    }

    return 'You recycled the same amount of CO2 this month as last month.';
  }

  String _buildImpactLabel({
    required double currentValue,
    required double previousValue,
    required double growthPercent,
  }) {
    if (previousValue <= 0 && currentValue <= 0) {
      return '0%';
    }
    if (previousValue <= 0 && currentValue > 0) {
      return 'No activity last week';
    }
    final sign = growthPercent > 0 ? '+' : '';
    return '$sign${growthPercent.toStringAsFixed(0)}%';
  }

  @override
  Widget build(BuildContext context) {
    const Color darkGreen = Color(0xFF19C37D);
    const Color lightBg = Color(0xFFF7FAF8);
    const Color textDark = Color(0xFF1F2A24);
    const Color textSoft = Color(0xFF7B8B84);
    const Color borderColor = Color(0xFFE7EFEA);

    return Scaffold(
      backgroundColor: lightBg,
      appBar: AppBar(
        backgroundColor: lightBg,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 0,
        leadingWidth: 40,
        title: const Text(
          'My Recycling Stats',
          style: TextStyle(
            fontSize: 22,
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
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: textSoft,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        )
            : data == null
            ? const Center(
          child: Text(
            'No stats found',
            style: TextStyle(
              fontSize: 13,
              color: textSoft,
              fontWeight: FontWeight.w500,
            ),
          ),
        )
            : ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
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
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: darkGreen,
                            width: 2.5,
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
                                  size: 60,
                                  fontSize: 22,
                                ),
                          )
                              : _InitialAvatar(
                            name: data!.name,
                            size: 60,
                            fontSize: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          data!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.92),
                      borderRadius: BorderRadius.circular(24),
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
                        const SizedBox(width: 12),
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
            const SizedBox(height: 18),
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
                const SizedBox(width: 12),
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
            const SizedBox(height: 12),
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
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryCard(
                    title: 'Best Month',
                    value: data!.bestMonthLabel,
                    subtitle:
                    '${data!.bestMonthValue.toStringAsFixed(2)} kg recycled',
                    icon: Icons.star_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    height: 160,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.local_fire_department_rounded,
                              color: Color(0xFF19C37D),
                              size: 22,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Streak',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 32,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${data!.streak} Days',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(
                          height: 32,
                          child: Text(
                            'You have recycled consistently in consecutive days.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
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
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 160,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              color: Color(0xFF19C37D),
                              size: 22,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Impact',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 32,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                data!.weeklyImpactLabel,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: textDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(
                          height: 32,
                          child: Text(
                            'Compared to the previous week.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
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
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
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
                  const SizedBox(height: 8),
                  const Text(
                    'See which material types contribute most to your impact.',
                    style: TextStyle(
                      fontSize: 12,
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: SizedBox(
                          height: 180,
                          child: _DonutChart(
                            data: data!.categoryData,
                            centerTitle: '${data!.totalItems}',
                            centerSubtitle: 'items',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: data!.categoryData
                              .map(
                                (item) => Padding(
                              padding: const EdgeInsets.only(
                                bottom: 10,
                              ),
                              child:
                              _CategoryLegendTile(data: item),
                            ),
                          )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Monthly Recycling Weight',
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
                  const SizedBox(height: 8),
                  Text(
                    '${data!.monthlyLabels[selectedMonthIndex ?? _highestIndex(data!.monthlyKg)]} total recycled weight',
                    style: const TextStyle(
                      fontSize: 12,
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 228,
                    child: _BarChart(
                      values: data!.monthlyKg,
                      labels: data!.monthlyLabels,
                      highlightIndex: selectedMonthIndex ?? _highestIndex(data!.monthlyKg),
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
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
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
                  const SizedBox(height: 8),
                  Text(
                    '${data!.weeklyLabels[selectedWeeklyIndex ?? _highestIndex(data!.weeklyTrend)]} impact overview',
                    style: const TextStyle(
                      fontSize: 12,
                      color: textSoft,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 220,
                    child: _LineChart(
                      values: data!.weeklyTrend,
                      labels: data!.weeklyLabels,
                      highlightIndex: selectedWeeklyIndex ?? _highestIndex(data!.weeklyTrend),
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
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Smart Insights',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _InsightTile(
                    icon: Icons.trending_up_rounded,
                    title: data!.monthlyInsightTitle,
                    subtitle: data!.monthlyGrowthInsight,
                  ),
                  const SizedBox(height: 12),
                  _InsightTile(
                    icon: Icons.category_rounded,
                    title:
                    'Top category: ${data!.categoryData.first.label}',
                    subtitle:
                    'This category contributes the most to your completed recycling activity.',
                  ),
                  const SizedBox(height: 12),
                  _InsightTile(
                    icon: Icons.eco_rounded,
                    title: 'Impact is growing',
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
  final String weeklyImpactLabel;
  final List<double> weeklyTrend;
  final List<String> weeklyLabels;
  final List<double> monthlyKg;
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
    required this.weeklyImpactLabel,
    required this.weeklyTrend,
    required this.weeklyLabels,
    required this.monthlyKg,
    required this.monthlyLabels,
    required this.categoryData,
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
    return SizedBox(
      height: 86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF7B8B84),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2A24),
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
            style: const TextStyle(
              fontSize: 10,
              height: 1.25,
              color: Color(0xFF7B8B84),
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
    return Container(
      height: 182,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE7EFEA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8F0),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              icon,
              size: 20,
              color: const Color(0xFF19C37D),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 32,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: Color(0xFF7B8B84),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1F2A24),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 28,
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                height: 1.25,
                fontWeight: FontWeight.w500,
                color: Color(0xFF7B8B84),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF8F0),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFF19C37D),
        ),
      ),
    );
  }
}

class _CategoryData {
  final String label;
  final double value;
  final Color color;
  final IconData icon;

  const _CategoryData({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });
}

class _CategoryLegendTile extends StatelessWidget {
  final _CategoryData data;

  const _CategoryLegendTile({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FCFA),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7EFEA)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: data.color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              data.icon,
              color: data.color,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              data.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1F2A24),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${data.value.toStringAsFixed(0)}%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: data.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutChart extends StatelessWidget {
  final List<_CategoryData> data;
  final String centerTitle;
  final String centerSubtitle;

  const _DonutChart({
    required this.data,
    required this.centerTitle,
    required this.centerSubtitle,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DonutChartPainter(data: data),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                centerTitle,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1F2A24),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              centerSubtitle,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF7B8B84),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<_CategoryData> data;

  _DonutChartPainter({required this.data});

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

    for (final item in data) {
      final sweepAngle = (item.value / total) * (math.pi * 2);

      if (sweepAngle <= 0 || sweepAngle.isNaN || sweepAngle.isInfinite) {
        continue;
      }

      final paint = Paint()
        ..color = item.color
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FCFA),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7EFEA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8F0),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              icon,
              color: const Color(0xFF19C37D),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1F2A24),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF7B8B84),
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
            final factor = maxValue == 0 ? 0 : value / maxValue;
            final bool isHighlight = index == highlightIndex;

            final double barHeight =
                (availableBarArea - minBarHeight) * factor + minBarHeight;

            //HERE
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