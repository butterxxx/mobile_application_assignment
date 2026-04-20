import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'loginpage.dart';
import 'admin_recyclepoint_detailspage.dart';

class AdminRecyclePointsPage extends StatefulWidget {
  const AdminRecyclePointsPage({super.key});

  @override
  State<AdminRecyclePointsPage> createState() =>
      _AdminRecyclePointsPageState();
}

class _AdminRecyclePointsPageState extends State<AdminRecyclePointsPage> {
  final supabase = Supabase.instance.client;

  String _selectedFilter = 'all';
  bool _isLoading = true;
  String _searchQuery = '';
  bool _showBackToTop = false;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Map<String, dynamic>> _points = [];

  @override
  void initState() {
    super.initState();
    fetchPoints();

    _scrollController.addListener(() {
      final show = _scrollController.offset > 350;
      if (show != _showBackToTop && mounted) {
        setState(() => _showBackToTop = show);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> fetchPoints() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final baseQuery = supabase
          .from('recycling_centers')
          .select()
          .inFilter('type', ['station', 'recycle_bin']);

      final data = await (_selectedFilter == 'all'
          ? baseQuery
          : baseQuery.eq('status', _selectedFilter));

      final points = List<Map<String, dynamic>>.from(data);

      points.sort((a, b) {
        final aName = (a['name'] ?? '').toString().toLowerCase().trim();
        final bName = (b['name'] ?? '').toString().toLowerCase().trim();
        return aName.compareTo(bName);
      });

      if (mounted) {
        setState(() => _points = points);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load recycle points')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<Map<String, dynamic>> get _filteredPoints {
    final query = _searchQuery.toLowerCase().trim();

    return _points.where((item) {
      final name = (item['name'] ?? '').toString().toLowerCase();
      return name.contains(query);
    }).toList();
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.18),
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 26),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.10),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5F5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFE25555),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Log out?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'You will be signed out of your account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF475467),
                            side: const BorderSide(
                              color: Color(0xFFE5E7EB),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE25555),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Text(
                            'Logout',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirm != true) return;

    await supabase.auth.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
    );
  }

  void openDetails(Map<String, dynamic> point) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminRecyclePointDetailsPage(location: point),
      ),
    ).then((_) => fetchPoints());
  }

  Widget _chip(String value, String label) {
    final selected = _selectedFilter == value;

    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = value);
        fetchPoints();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE8F7F0) : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? const Color(0xFF0E9F6E)
                : const Color(0xFFE5E7EB),
            width: 1.2,
          ),
          boxShadow: selected
              ? const [
            BoxShadow(
              color: Color(0x140E9F6E),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: selected
                ? const Color(0xFF0E8A61)
                : const Color(0xFF4B5563),
          ),
        ),
      ),
    );
  }

  Widget _searchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Color(0xFF111827),
        ),
        decoration: InputDecoration(
          hintText: 'Search recycle point name',
          hintStyle: const TextStyle(
            fontSize: 14,
            color: Color(0xFF98A2B3),
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFF98A2B3),
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
            icon: const Icon(Icons.close_rounded),
            color: const Color(0xFF98A2B3),
            onPressed: () {
              _searchController.clear();
              setState(() => _searchQuery = '');
            },
          )
              : null,
          border: InputBorder.none,
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        ),
      ),
    );
  }

  Widget _buildTopBadge({
    required String label,
    required Gradient gradient,
    IconData? icon,
    bool showDot = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 9,
              height: 9,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: Colors.white,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadges(String type, String access, String status) {
    final isBin = type == 'recycle_bin';
    final isApproved = status == 'approved';

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        _buildTopBadge(
          label: isBin ? 'BIN' : 'STATION',
          gradient: const LinearGradient(
            colors: [
              Color(0xFF1EF14A),
              Color(0xFF16C83C),
            ],
          ),
          icon: isBin ? Icons.delete_outline_rounded : Icons.storefront_outlined,
        ),
        _buildTopBadge(
          label: access == 'private' ? 'PRIVATE' : 'PUBLIC',
          gradient: access == 'private'
              ? const LinearGradient(
            colors: [
              Color(0xFFFF5A4E),
              Color(0xFFE53E31),
            ],
          )
              : const LinearGradient(
            colors: [
              Color(0xFF167A43),
              Color(0xFF116836),
            ],
          ),
        ),
        _buildTopBadge(
          label: isApproved ? 'APPROVED' : 'PENDING',
          gradient: isApproved
              ? const LinearGradient(
            colors: [
              Color(0xFF1EF14A),
              Color(0xFF16C83C),
            ],
          )
              : const LinearGradient(
            colors: [
              Color(0xFFF6B400),
              Color(0xFFE59E00),
            ],
          ),
          showDot: true,
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final name = (item['name'] ?? 'Unknown').toString();
    final address = (item['address'] ?? '').toString();
    final image = (item['image_url'] ?? '').toString();
    final type = (item['type'] ?? '').toString().toLowerCase();
    final access = (item['access_type'] ?? 'public').toString().toLowerCase();
    final status = (item['status'] ?? 'pending').toString().toLowerCase();

    return GestureDetector(
      onTap: () => openDetails(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFDDE5E1)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
                  child: image.isNotEmpty
                      ? Image.network(
                    image,
                    height: 190,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      height: 190,
                      width: double.infinity,
                      color: const Color(0xFFE5E7EB),
                      child: const Icon(
                        Icons.image_not_supported_outlined,
                        size: 42,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  )
                      : Container(
                    height: 190,
                    width: double.infinity,
                    color: const Color(0xFFE5E7EB),
                    child: const Icon(
                      Icons.image_not_supported_outlined,
                      size: 42,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: _buildStatusBadges(type, access, status),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    address,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF667085),
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: const LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Color(0xFF0B6B45),
                            Color(0xFF0E9F6E),
                            Color(0xFF15B98A),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0E9F6E).withOpacity(0.18),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: ElevatedButton(
                        onPressed: () => openDetails(item),
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        child: const Text(
                          'More Details',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _filteredPoints;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFFFFF),
        surfaceTintColor: const Color(0xFFFFFFFF),
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 8,
        title: const Text(
          'Recycle Points',
          style: TextStyle(
            color: Color(0xFF111827),
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton(
              onPressed: _confirmLogout,
              child: const Text(
                'Logout',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFE25555),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: _showBackToTop
          ? FloatingActionButton(
        backgroundColor: Colors.white,
        elevation: 2,
        onPressed: () => _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
        ),
        child: const Icon(
          Icons.keyboard_arrow_up_rounded,
          color: Color(0xFF0E9F6E),
          size: 28,
        ),
      )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
        onRefresh: fetchPoints,
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('all', 'All'),
                  const SizedBox(width: 8),
                  _chip('pending', 'Pending'),
                  const SizedBox(width: 8),
                  _chip('approved', 'Approved'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _searchBar(),
            const SizedBox(height: 14),
            Text(
              '${list.length} Result Found',
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFF0E9F6E),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 30,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.search_off_rounded,
                      size: 34,
                      color: Color(0xFF98A2B3),
                    ),
                    SizedBox(height: 10),
                    Text(
                      'No recycle point found',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344054),
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Try searching with another recycle point name.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF667085),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...list.map(_card).toList(),
          ],
        ),
      ),
    );
  }
}