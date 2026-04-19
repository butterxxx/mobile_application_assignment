import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'leaderboard_detailspage.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  final supabase = Supabase.instance.client;

  String selectedTab = 'All Time';
  bool isLoading = true;
  String? errorMessage;

  List<Map<String, dynamic>> leaderboardUsers = [];
  Map<String, dynamic>? currentUser;

  @override
  void initState() {
    super.initState();
    loadLeaderboard();
  }

  Future<void> loadLeaderboard() async {
    try {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });

      final authUser = supabase.auth.currentUser;

      String period;
      switch (selectedTab) {
        case 'Weekly':
          period = 'weekly';
          break;
        case 'Monthly':
          period = 'monthly';
          break;
        default:
          period = 'all_time';
      }

      final response = await supabase.rpc(
        'get_leaderboard',
        params: {'period': period},
      );

      final data = (response as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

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

      final rankedUsers = data.map((row) {
        final userId = (row['user_id'] ?? '').toString();

        return {
          'id': userId,
          'name': (row['full_name'] ?? 'Unknown User').toString(),
          'email': '',
          'co2': parseDouble(row['total_co2']),
          'items': parseInt(row['total_items']),
          'profileImageUrl': (row['profile_image_url'] ?? '').toString(),
          'role': '',
          'rank': parseInt(row['rank']),
          'isCurrentUser': authUser != null && userId == authUser.id,
        };
      }).toList();

      Map<String, dynamic>? loggedInUser;
      for (final user in rankedUsers) {
        if (user['isCurrentUser'] == true) {
          loggedInUser = user;
          break;
        }
      }

      if (!mounted) return;
      setState(() {
        leaderboardUsers = rankedUsers;
        currentUser = loggedInUser;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'Failed to load leaderboard: $e';
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color green = const Color(0xFF7ED957);
    final Color darkGreen = const Color(0xFF19C37D);
    final Color lightBg = const Color(0xFFF7FAF8);
    final Color cardBorder = const Color(0xFFE7EFEA);
    final Color textDark = const Color(0xFF1F2A24);
    final Color textSoft = const Color(0xFF7B8B84);

    final topThree = leaderboardUsers.take(3).toList();
    final remainingUsers = leaderboardUsers.length > 3
        ? leaderboardUsers.sublist(3)
        : <Map<String, dynamic>>[];

    return Scaffold(
      backgroundColor: lightBg,
      appBar: AppBar(
        backgroundColor: lightBg,
        elevation: 0,
        centerTitle: false,
        leadingWidth: 42,
        leading: IconButton(
          padding: const EdgeInsets.only(left: 10),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: Color(0xFF1F2A24),
          ),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        titleSpacing: 2,
        title: Text(
          'Leaderboard',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _LeaderboardTabBar(
                selectedTab: selectedTab,
                onChanged: (value) async {
                  setState(() {
                    selectedTab = value;
                  });
                  await loadLeaderboard();
                },
              ),
            ),
            const SizedBox(height: 18),
            if (isLoading)
              const Expanded(
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (errorMessage != null)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              )
            else if (leaderboardUsers.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      'No leaderboard data yet',
                      style: TextStyle(
                        color: textSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: loadLeaderboard,
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: [
                        if (currentUser != null) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _CurrentUserCard(
                              user: currentUser!,
                              green: green,
                              darkGreen: darkGreen,
                              textDark: textDark,
                              textSoft: textSoft,
                              cardBorder: cardBorder,
                              showHint: selectedTab != 'All Time',
                              canViewStats: selectedTab == 'All Time',
                              onViewStats: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                    const LeaderboardDetailsPage(),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],
                        if (topThree.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _TopThreeSectionFlexible(
                              users: topThree,
                              darkGreen: darkGreen,
                              textDark: textDark,
                              textSoft: textSoft,
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                          child: Column(
                            children: remainingUsers.map((user) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _LeaderboardListTile(
                                  user: user,
                                  textDark: textDark,
                                  textSoft: textSoft,
                                  cardBorder: cardBorder,
                                ),
                              );
                            }).toList(),
                          ),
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

class _LeaderboardTabBar extends StatelessWidget {
  final String selectedTab;
  final ValueChanged<String> onChanged;

  const _LeaderboardTabBar({
    required this.selectedTab,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = ['Weekly', 'Monthly', 'All Time'];

    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE4ECE8),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: tabs.map((tab) {
          final bool isSelected = selectedTab == tab;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(tab),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                alignment: Alignment.center,
                child: Text(
                  tab,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? const Color(0xFF1F2A24)
                        : const Color(0xFF7B8B84),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CurrentUserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final Color green;
  final Color darkGreen;
  final Color textDark;
  final Color textSoft;
  final Color cardBorder;
  final bool showHint;
  final bool canViewStats;
  final VoidCallback onViewStats;

  const _CurrentUserCard({
    required this.user,
    required this.green,
    required this.darkGreen,
    required this.textDark,
    required this.textSoft,
    required this.cardBorder,
    required this.showHint,
    required this.canViewStats,
    required this.onViewStats,
  });

  @override
  Widget build(BuildContext context) {
    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: cardBorder),
        gradient: const LinearGradient(
          colors: [
            Colors.white,
            Color(0xFFF3FBF7),
            Color(0xFFE8F8EF),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: darkGreen, width: 2),
                  color: const Color(0xFFF7F7F7),
                ),
                child: ClipOval(
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _InitialAvatar(
                      name: user['name'],
                      size: 58,
                      fontSize: 20,
                    ),
                  )
                      : _InitialAvatar(
                    name: user['name'],
                    size: 58,
                    fontSize: 20,
                  ),
                ),
              ),
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: darkGreen,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '#${user['rank']}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR RANK',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textSoft,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  user['name'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.eco_rounded, size: 16, color: darkGreen),
                        const SizedBox(width: 4),
                        Text(
                          '${(user['co2'] as double).toStringAsFixed(2)} kg CO2',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: darkGreen,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '•',
                      style: TextStyle(color: textSoft),
                    ),
                    Text(
                      '${user['items']} items',
                      style: TextStyle(
                        fontSize: 13,
                        color: textSoft,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (showHint) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Detailed stats available in All Time view',
                    style: TextStyle(
                      fontSize: 11,
                      color: textSoft.withOpacity(0.7),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (canViewStats) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onViewStats,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF8F0),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 18,
                  color: darkGreen,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopThreeSectionFlexible extends StatelessWidget {
  final List<Map<String, dynamic>> users;
  final Color darkGreen;
  final Color textDark;
  final Color textSoft;

  const _TopThreeSectionFlexible({
    required this.users,
    required this.darkGreen,
    required this.textDark,
    required this.textSoft,
  });

  @override
  Widget build(BuildContext context) {
    if (users.length == 1) {
      return Row(
        children: [
          Expanded(
            child: _TopRankCard(
              user: users[0],
              height: 132,
              bgColor: const Color(0xFFE7F8EE),
              ringColor: darkGreen,
              textDark: textDark,
              textSoft: textSoft,
              isChampion: true,
            ),
          ),
        ],
      );
    }

    if (users.length == 2) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: _TopRankCard(
              user: users[1],
              height: 108,
              bgColor: const Color(0xFFEFF2F6),
              ringColor: const Color(0xFFC0C8D4),
              textDark: textDark,
              textSoft: textSoft,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _TopRankCard(
              user: users[0],
              height: 132,
              bgColor: const Color(0xFFE7F8EE),
              ringColor: darkGreen,
              textDark: textDark,
              textSoft: textSoft,
              isChampion: true,
            ),
          ),
        ],
      );
    }

    final second = users[1];
    final first = users[0];
    final third = users[2];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: _TopRankCard(
            user: second,
            height: 108,
            bgColor: const Color(0xFFEFF2F6),
            ringColor: const Color(0xFFC0C8D4),
            textDark: textDark,
            textSoft: textSoft,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _TopRankCard(
            user: first,
            height: 132,
            bgColor: const Color(0xFFE7F8EE),
            ringColor: darkGreen,
            textDark: textDark,
            textSoft: textSoft,
            isChampion: true,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _TopRankCard(
            user: third,
            height: 100,
            bgColor: const Color(0xFFF8F0E7),
            ringColor: const Color(0xFFE49A4A),
            textDark: textDark,
            textSoft: textSoft,
          ),
        ),
      ],
    );
  }
}

class _TopRankCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final double height;
  final Color bgColor;
  final Color ringColor;
  final Color textDark;
  final Color textSoft;
  final bool isChampion;

  const _TopRankCard({
    required this.user,
    required this.height,
    required this.bgColor,
    required this.ringColor,
    required this.textDark,
    required this.textSoft,
    this.isChampion = false,
  });

  Color _getTrophyColor(int rank) {
    if (rank == 1) return const Color(0xFFFFD700);
    if (rank == 2) return const Color(0xFFC0C0C0);
    return const Color(0xFFCD7F32);
  }

  @override
  Widget build(BuildContext context) {
    final rank = user['rank'] as int;
    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: isChampion ? 70 : 60,
              height: isChampion ? 70 : 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(
                  color: ringColor,
                  width: isChampion ? 4 : 3,
                ),
              ),
              child: ClipOval(
                child: imageUrl.isNotEmpty
                    ? Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _InitialAvatar(
                    name: user['name'],
                    size: isChampion ? 70 : 60,
                    fontSize: 20,
                  ),
                )
                    : _InitialAvatar(
                  name: user['name'],
                  size: isChampion ? 70 : 60,
                  fontSize: 20,
                ),
              ),
            ),
            Positioned(
              top: -16,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: 16,
                  color: _getTrophyColor(rank),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: height,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                user['name'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isChampion ? 13 : 12,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: isChampion ? ringColor : textDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${(user['co2'] as double).toStringAsFixed(2)} kg CO2',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isChampion ? 12.5 : 11.5,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${user['items']} items',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: textSoft,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LeaderboardListTile extends StatelessWidget {
  final Map<String, dynamic> user;
  final Color textDark;
  final Color textSoft;
  final Color cardBorder;

  const _LeaderboardListTile({
    required this.user,
    required this.textDark,
    required this.textSoft,
    required this.cardBorder,
  });

  @override
  Widget build(BuildContext context) {
    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${user['rank']}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textSoft,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFF6F6F6),
            ),
            child: ClipOval(
              child: imageUrl.isNotEmpty
                  ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _InitialAvatar(
                  name: user['name'],
                  size: 46,
                  fontSize: 16,
                ),
              )
                  : _InitialAvatar(
                name: user['name'],
                size: 46,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user['name'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${user['items']} items',
                  style: TextStyle(
                    fontSize: 12,
                    color: textSoft,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(user['co2'] as double).toStringAsFixed(2)}kg',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'CO2 saved',
                style: TextStyle(
                  fontSize: 11,
                  color: textSoft,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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