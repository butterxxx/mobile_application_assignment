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

      print('leaderboard rpc response: $response');

      if (response == null) {
        if (!mounted) return;
        setState(() {
          leaderboardUsers = [];
          currentUser = null;
          isLoading = false;
          errorMessage = 'Leaderboard returned no data.';
        });
        return;
      }

      if (response is! List) {
        if (!mounted) return;
        setState(() {
          leaderboardUsers = [];
          currentUser = null;
          isLoading = false;
          errorMessage = 'Unexpected leaderboard response format.';
        });
        return;
      }

      final data = response
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      print('leaderboard parsed count: ${data.length}');
      if (data.isNotEmpty) {
        print('leaderboard first row: ${data.first}');
      }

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

      print('leaderboard users count: ${rankedUsers.length}');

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
      print('loadLeaderboard error: $e');
      if (!mounted) return;
      setState(() {
        errorMessage = 'Failed to load leaderboard: $e';
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final Color green = const Color(0xFF7ED957);
    final Color darkGreen = const Color(0xFF19C37D);
    final Color lightBg = const Color(0xFFF7FAF8);
    final Color cardBorder = const Color(0xFFE7EFEA);
    final Color textDark = const Color(0xFF1F2A24);
    final Color textSoft = const Color(0xFF7B8B84);

    //Check if there is any real activity data (not all zeros)
    bool hasRealData = leaderboardUsers.any(
          (u) => (u['co2'] as double) > 0 || (u['items'] as int) > 0,
    );

    //Hide podium when all users have zero activity
    final topThree = hasRealData
        ? leaderboardUsers.take(3).toList()
        : <Map<String, dynamic>>[];

    // If podium is hidden, show full list starting from rank 1
    final remainingUsers = hasRealData
        ? (leaderboardUsers.length > 3
        ? leaderboardUsers.sublist(3)
        : <Map<String, dynamic>>[])
        : leaderboardUsers;

    return Scaffold(
      backgroundColor: lightBg,
      appBar: AppBar(
        backgroundColor: lightBg,
        elevation: 0,
        centerTitle: false,
        leadingWidth: rw(42),
        leading: IconButton(
          padding: EdgeInsets.only(left: rw(10)),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: rw(18),
            color: const Color(0xFF1F2A24),
          ),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        titleSpacing: rw(2),
        title: Text(
          'Leaderboard',
          style: TextStyle(
            fontSize: rf(22),
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(height: rw(6)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: rw(16)),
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
            SizedBox(height: rw(10)),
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
                    padding: EdgeInsets.symmetric(horizontal: rw(24)),
                    child: Text(
                      errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textSoft,
                        fontSize: rf(13),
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
                        fontSize: rf(13),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: loadLeaderboard,
                    child: ListView(
                      padding: EdgeInsets.only(bottom: rw(24)),
                      children: [
                        if (currentUser != null) ...[
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: rw(16)),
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
                          SizedBox(height: rw(16)),
                        ],
                        if (topThree.isNotEmpty) ...[
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: rw(16)),
                            child: _TopThreeSectionFlexible(
                              users: topThree,
                              darkGreen: darkGreen,
                              textDark: textDark,
                              textSoft: textSoft,
                            ),
                          ),
                          SizedBox(height: rw(18)),
                        ],
                        Padding(
                          padding: EdgeInsets.fromLTRB(rw(16), 0, rw(16), 0),
                          child: Column(
                            children: remainingUsers.map((user) {
                              return Padding(
                                padding: EdgeInsets.only(bottom: rw(12)),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    Alignment _getThumbAlignment() {
      switch (selectedTab) {
        case 'Monthly':
          return Alignment.center;
        case 'All Time':
          return Alignment.centerRight;
        case 'Weekly':
        default:
          return Alignment.centerLeft;
      }
    }

    return Container(
      height: rw(52),
      padding: EdgeInsets.all(rw(5)),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F1),
        borderRadius: BorderRadius.circular(rw(18)),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            alignment: _getThumbAlignment(),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: rw(1)),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(rw(14)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: rw(6),
                      offset: Offset(0, rw(2)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: tabs.map((tab) {
              final bool isSelected = selectedTab == tab;

              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(rw(14)),
                  onTap: () {
                    if (selectedTab == tab) return;
                    onChanged(tab);
                  },
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeInOut,
                      style: TextStyle(
                        fontSize: rf(12),
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? const Color(0xFF1E293B)
                            : const Color(0xFF64748B),
                      ),
                      child: Text(tab),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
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
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Container(
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(rw(22)),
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
            blurRadius: rw(14),
            offset: Offset(0, rw(6)),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: rw(58),
                height: rw(58),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: darkGreen, width: rw(2)),
                  color: const Color(0xFFF7F7F7),
                ),
                child: ClipOval(
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _InitialAvatar(
                      name: user['name'],
                      size: rw(58),
                      fontSize: rf(18),
                    ),
                  )
                      : _InitialAvatar(
                    name: user['name'],
                    size: rw(58),
                    fontSize: rf(18),
                  ),
                ),
              ),
              Positioned(
                right: -rw(4),
                bottom: -rw(4),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rw(7),
                    vertical: rw(3),
                  ),
                  decoration: BoxDecoration(
                    color: darkGreen,
                    borderRadius: BorderRadius.circular(rw(12)),
                  ),
                  child: Text(
                    '#${user['rank']}',
                    style: TextStyle(
                      fontSize: rf(10.5),
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(width: rw(14)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR RANK',
                  style: TextStyle(
                    fontSize: rf(10.5),
                    fontWeight: FontWeight.w700,
                    color: textSoft,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: rw(4)),
                Text(
                  user['name'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(18),
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                ),
                SizedBox(height: rw(6)),
                Wrap(
                  spacing: rw(10),
                  runSpacing: rw(4),
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.eco_rounded, size: rw(16), color: darkGreen),
                        SizedBox(width: rw(4)),
                        Text(
                          '${(user['co2'] as double).toStringAsFixed(2)} kg CO2',
                          style: TextStyle(
                            fontSize: rf(12.5),
                            fontWeight: FontWeight.w600,
                            color: darkGreen,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '•',
                      style: TextStyle(
                        color: textSoft,
                        fontSize: rf(11),
                      ),
                    ),
                    Text(
                      '${user['items']} items',
                      style: TextStyle(
                        fontSize: rf(12),
                        color: textSoft,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (showHint) ...[
                  SizedBox(height: rw(6)),
                  Text(
                    'Detailed stats available in All Time view',
                    style: TextStyle(
                      fontSize: rf(10.5),
                      color: textSoft.withOpacity(0.7),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (canViewStats) ...[
            SizedBox(width: rw(8)),
            GestureDetector(
              onTap: onViewStats,
              child: Container(
                width: rw(42),
                height: rw(42),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF8F0),
                  borderRadius: BorderRadius.circular(rw(14)),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: rw(18),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);
    double rw(double value) => value * scale;

    if (users.length == 1) {
      return Row(
        children: [
          Expanded(
            child: _TopRankCard(
              user: users[0],
              height: rw(132),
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
              height: rw(108),
              bgColor: const Color(0xFFEFF2F6),
              ringColor: const Color(0xFFC0C8D4),
              textDark: textDark,
              textSoft: textSoft,
            ),
          ),
          SizedBox(width: rw(10)),
          Expanded(
            child: _TopRankCard(
              user: users[0],
              height: rw(132),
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
            height: rw(108),
            bgColor: const Color(0xFFEFF2F6),
            ringColor: const Color(0xFFC0C8D4),
            textDark: textDark,
            textSoft: textSoft,
          ),
        ),
        SizedBox(width: rw(10)),
        Expanded(
          child: _TopRankCard(
            user: first,
            height: rw(132),
            bgColor: const Color(0xFFE7F8EE),
            ringColor: darkGreen,
            textDark: textDark,
            textSoft: textSoft,
            isChampion: true,
          ),
        ),
        SizedBox(width: rw(10)),
        Expanded(
          child: _TopRankCard(
            user: third,
            height: rw(100),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final rank = user['rank'] as int;
    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: isChampion ? rw(70) : rw(60),
              height: isChampion ? rw(70) : rw(60),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(
                  color: ringColor,
                  width: isChampion ? rw(4) : rw(3),
                ),
              ),
              child: ClipOval(
                child: imageUrl.isNotEmpty
                    ? Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _InitialAvatar(
                    name: user['name'],
                    size: isChampion ? rw(70) : rw(60),
                    fontSize: rf(18),
                  ),
                )
                    : _InitialAvatar(
                  name: user['name'],
                  size: isChampion ? rw(70) : rw(60),
                  fontSize: rf(18),
                ),
              ),
            ),
            Positioned(
              top: -rw(16),
              child: Container(
                width: rw(30),
                height: rw(30),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: rw(4),
                      offset: Offset(0, rw(2)),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: rw(16),
                  color: _getTrophyColor(rank),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: rw(8)),
        Container(
          height: height,
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: rw(8),
            vertical: rw(10),
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(rw(20)),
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
                  fontSize: isChampion ? rf(12.5) : rf(11.5),
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: isChampion ? ringColor : textDark,
                ),
              ),
              SizedBox(height: rw(6)),
              Text(
                '${(user['co2'] as double).toStringAsFixed(2)} kg CO2',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isChampion ? rf(12) : rf(11),
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                ),
              ),
              SizedBox(height: rw(4)),
              Text(
                '${user['items']} items',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: rf(10),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final scale = (screenWidth / 390).clamp(0.82, 1.0);

    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final String imageUrl = (user['profileImageUrl'] ?? '').toString();

    return Container(
      padding: EdgeInsets.symmetric(horizontal: rw(14), vertical: rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
        border: Border.all(color: cardBorder),
      ),
      child: Row(
        children: [
          SizedBox(
            width: rw(24),
            child: Text(
              '${user['rank']}',
              style: TextStyle(
                fontSize: rf(18),
                fontWeight: FontWeight.w700,
                color: textSoft,
              ),
            ),
          ),
          SizedBox(width: rw(12)),
          Container(
            width: rw(46),
            height: rw(46),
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
                  size: rw(46),
                  fontSize: rf(15),
                ),
              )
                  : _InitialAvatar(
                name: user['name'],
                size: rw(46),
                fontSize: rf(15),
              ),
            ),
          ),
          SizedBox(width: rw(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user['name'],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(14),
                    fontWeight: FontWeight.w700,
                    color: textDark,
                  ),
                ),
                SizedBox(height: rw(4)),
                Text(
                  '${user['items']} items',
                  style: TextStyle(
                    fontSize: rf(11.5),
                    color: textSoft,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: rw(8)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(user['co2'] as double).toStringAsFixed(2)}kg',
                style: TextStyle(
                  fontSize: rf(16),
                  fontWeight: FontWeight.w800,
                  color: textDark,
                ),
              ),
              SizedBox(height: rw(4)),
              Text(
                'CO2 saved',
                style: TextStyle(
                  fontSize: rf(10.5),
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