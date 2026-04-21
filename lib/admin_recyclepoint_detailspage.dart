import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRecyclePointDetailsPage extends StatefulWidget {
  final Map<String, dynamic> location;

  const AdminRecyclePointDetailsPage({
    super.key,
    required this.location,
  });

  @override
  State<AdminRecyclePointDetailsPage> createState() =>
      _AdminRecyclePointDetailsPageState();
}

class _AdminRecyclePointDetailsPageState
    extends State<AdminRecyclePointDetailsPage> {
  final _supabase = Supabase.instance.client;

  bool _isSaving = false;
  bool _isApproving = false;
  bool _isDeleting = false;
  bool _hasSavedAdminEdit = false;

  late Map<String, dynamic> _location;

  late final TextEditingController _pointNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _notesController;
  late final TextEditingController _addressController;
  late final TextEditingController _openTimeController;
  late final TextEditingController _closeTimeController;

  late String _selectedType;
  late String _selectedAccessType;

  final List<String> _allMaterials = const [
    'Plastic',
    'Glass',
    'Metal',
    'Paper and Cardboards',
    'Food Waste',
    'Clothing',
    'E-Waste',
  ];

  final List<String> _allDays = const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late Set<String> _selectedMaterials;
  late Set<String> _closedDays;

  final ScrollController _scrollController = ScrollController();

  final GlobalKey _pointNameKey = GlobalKey();
  final GlobalKey _addressKey = GlobalKey();
  final GlobalKey _openTimeKey = GlobalKey();
  final GlobalKey _closeTimeKey = GlobalKey();
  final GlobalKey _closedDaysKey = GlobalKey();

  final FocusNode _pointNameFocus = FocusNode();
  final FocusNode _addressFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _location = Map<String, dynamic>.from(widget.location);

    _pointNameController =
        TextEditingController(text: (_location['name'] ?? '').toString());
    _phoneController =
        TextEditingController(text: (_location['phone'] ?? '').toString());
    _emailController =
        TextEditingController(text: (_location['email'] ?? '').toString());
    _notesController =
        TextEditingController(text: (_location['notes'] ?? '').toString());
    _addressController =
        TextEditingController(text: (_location['address'] ?? '').toString());
    _openTimeController =
        TextEditingController(text: (_location['open_time'] ?? '').toString());
    _closeTimeController =
        TextEditingController(text: (_location['close_time'] ?? '').toString());

    _selectedType = (_location['type'] ?? 'station').toString();
    _selectedAccessType = (_location['access_type'] ?? 'public').toString();

    _selectedMaterials = _toStringList(_location['materials']).toSet();
    _closedDays = _toStringList(_location['closed_days'])
        .map((e) => _normalizeDay(e))
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _pointNameFocus.dispose();
    _addressFocus.dispose();

    _pointNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    _addressController.dispose();
    _openTimeController.dispose();
    _closeTimeController.dispose();
    super.dispose();
  }

  Future<void> _scrollToField(GlobalKey key, {FocusNode? focusNode}) async {
    final ctx = key.currentContext;
    if (ctx == null) return;

    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      alignment: 0.18,
    );

    if (focusNode != null) {
      await Future.delayed(const Duration(milliseconds: 120));
      focusNode.requestFocus();
    }
  }

  List<String> _toStringList(dynamic value) {
    if (value == null) return [];
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    return [];
  }

  String _normalizeDay(String value) {
    final lower = value.trim().toLowerCase();
    if (lower.isEmpty) return '';
    return lower[0].toUpperCase() + lower.substring(1);
  }

  bool _isValidTime(String value) {
    final text = value.trim();
    return RegExp(r'^\d{2}:\d{2}$').hasMatch(text);
  }

  int _timeToMinutes(String value) {
    final parts = value.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    return hour * 60 + minute;
  }

  bool _isCloseTimeAfterOpenTime(String openTime, String closeTime) {
    if (!_isValidTime(openTime) || !_isValidTime(closeTime)) return false;
    return _timeToMinutes(closeTime) > _timeToMinutes(openTime);
  }

  bool get _canApprove {
    final status = (_location['status'] ?? '').toString().toLowerCase();
    final openTime = _openTimeController.text.trim();
    final closeTime = _closeTimeController.text.trim();

    return status != 'approved' &&
        _hasSavedAdminEdit &&
        openTime.isNotEmpty &&
        closeTime.isNotEmpty &&
        _isValidTime(openTime) &&
        _isValidTime(closeTime) &&
        _isCloseTimeAfterOpenTime(openTime, closeTime) &&
        _closedDays.length != _allDays.length;
  }

  Future<void> _pickTime(TextEditingController controller) async {
    TimeOfDay initialTime = const TimeOfDay(hour: 9, minute: 0);

    final current = controller.text.trim();
    if (_isValidTime(current)) {
      final parts = current.split(':');
      final hour = int.tryParse(parts[0]) ?? 9;
      final minute = int.tryParse(parts[1]) ?? 0;
      initialTime = TimeOfDay(hour: hour, minute: minute);
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );

    if (picked == null) return;

    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');

    setState(() {
      controller.text = '$hh:$mm';
      _hasSavedAdminEdit = false;
    });
  }

  Future<void> _saveAdminEdits() async {
    final pointName = _pointNameController.text.trim();
    final address = _addressController.text.trim();
    final openTime = _openTimeController.text.trim();
    final closeTime = _closeTimeController.text.trim();

    if (pointName.isEmpty) {
      _showSnackBar('Point name cannot be empty.');
      await _scrollToField(_pointNameKey, focusNode: _pointNameFocus);
      return;
    }

    if (address.isEmpty) {
      _showSnackBar('Address cannot be empty.');
      await _scrollToField(_addressKey, focusNode: _addressFocus);
      return;
    }

    if (!_isValidTime(openTime)) {
      _showSnackBar('Please select a valid open time.');
      await _scrollToField(_openTimeKey);
      return;
    }

    if (!_isValidTime(closeTime)) {
      _showSnackBar('Please select a valid close time.');
      await _scrollToField(_closeTimeKey);
      return;
    }

    if (!_isCloseTimeAfterOpenTime(openTime, closeTime)) {
      _showSnackBar('Close time must be later than open time.');
      await _scrollToField(_closeTimeKey);
      return;
    }

    if (_closedDays.length == _allDays.length) {
      _showSnackBar('Closed days cannot be all 7 days.');
      await _scrollToField(_closedDaysKey);
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final closedDaysList =
      _allDays.where((d) => _closedDays.contains(d)).toList();

      await _supabase.from('recycling_centers').update({
        'name': pointName,
        'address': address,
        'phone': _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        'email': _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        'notes': _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        'type': _selectedType,
        'access_type': _selectedAccessType,
        'materials': _selectedMaterials.toList(),
        'open_time': openTime,
        'close_time': closeTime,
        'closed_days': closedDaysList,
      }).eq('id', _location['id']);

      _location = {
        ..._location,
        'name': pointName,
        'address': address,
        'phone': _phoneController.text.trim(),
        'email': _emailController.text.trim(),
        'notes': _notesController.text.trim(),
        'type': _selectedType,
        'access_type': _selectedAccessType,
        'materials': _selectedMaterials.toList(),
        'open_time': openTime,
        'close_time': closeTime,
        'closed_days': closedDaysList,
      };

      if (!mounted) return;

      setState(() {
        _hasSavedAdminEdit = true;
      });

      _showSnackBar('Admin edits saved.', isError: false);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Failed to save edits: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _approvePoint() async {
    if (!_canApprove) {
      final openTime = _openTimeController.text.trim();
      final closeTime = _closeTimeController.text.trim();

      if (!_isValidTime(openTime)) {
        _showSnackBar('Please enter a valid open time first.');
        await _scrollToField(_openTimeKey);
        return;
      }

      if (!_isValidTime(closeTime)) {
        _showSnackBar('Please enter a valid close time first.');
        await _scrollToField(_closeTimeKey);
        return;
      }

      if (!_isCloseTimeAfterOpenTime(openTime, closeTime)) {
        _showSnackBar('Close time must be later than open time.');
        await _scrollToField(_closeTimeKey);
        return;
      }

      if (_closedDays.length == _allDays.length) {
        _showSnackBar('Closed days cannot be all 7 days.');
        await _scrollToField(_closedDaysKey);
        return;
      }

      if (!_hasSavedAdminEdit) {
        _showSnackBar('Please save admin edit before approving.');
        await _scrollToField(_openTimeKey);
        return;
      }

      _showSnackBar('Please complete the required operating hours info.');
      await _scrollToField(_openTimeKey);
      return;
    }

    setState(() {
      _isApproving = true;
    });

    try {
      final response = await _supabase
          .from('recycling_centers')
          .update({
        'status': 'approved',
        'is_active': true,
      })
          .eq('id', _location['id'])
          .select();

      if (!mounted) return;

      if (response.isEmpty) {
        _showSnackBar(
          'Approve failed. No row was updated. Please check admin policy or point id.',
        );
        return;
      }

      setState(() {
        _location['status'] = 'approved';
        _location['is_active'] = true;
      });

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Failed to approve point: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isApproving = false;
        });
      }
    }
  }

  Future<void> _deletePoint() async {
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
              color: const Color(0xFFFDFDF8),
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
                    color: const Color(0xFFFFEFEF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFE25555),
                    size: 24,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Delete recycle point?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'This point will be permanently removed from the system.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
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
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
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
                            elevation: 0,
                            backgroundColor: const Color(0xFFE25555),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: const Text(
                            'Delete',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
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

    setState(() {
      _isDeleting = true;
    });

    try {
      await _supabase
          .from('recycling_centers')
          .delete()
          .eq('id', _location['id']);

      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recycle point deleted successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Failed to delete point: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
      }
    }
  }

  void _showSnackBar(String message, {bool isError = true}) {
    final messenger = ScaffoldMessenger.of(context);

    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: Colors.transparent,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        duration: const Duration(seconds: 2),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isError ? const Color(0xFFFFF7F7) : const Color(0xFFF4FBF7),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isError
                  ? const Color(0xFFFFD6D6)
                  : const Color(0xFFCFEEDD),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: isError
                      ? const Color(0xFFFFEFEF)
                      : const Color(0xFFEAF7F0),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isError
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 18,
                  color: isError
                      ? const Color(0xFFE25555)
                      : const Color(0xFF15803D),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: isError
                        ? const Color(0xFFB42318)
                        : const Color(0xFF166534),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPhotoPreview(String imageUrl) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.88),
      builder: (_) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: InkWell(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  InputDecoration _inputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontSize: 12,
        color: Color(0xFF94A3B8),
        fontWeight: FontWeight.w500,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.4),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: Color(0xFF1E293B),
        ),
      ),
    );
  }

  Widget _buildTypeCard({
    required String label,
    required IconData icon,
    required String value,
  }) {
    final isSelected = _selectedType == value;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        setState(() {
          _selectedType = value;
          _hasSavedAdminEdit = false;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE8F8EF) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF16A34A)
                : Colors.grey.shade300,
            width: 1.2,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSelected
                  ? const Color(0xFF15803D)
                  : const Color(0xFF6B7280),
              size: 24,
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isSelected
                    ? const Color(0xFF15803D)
                    : const Color(0xFF374151),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessPill({
    required String label,
    required IconData icon,
    required String value,
  }) {
    final isSelected = _selectedAccessType == value;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        setState(() {
          _selectedAccessType = value;
          _hasSavedAdminEdit = false;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFEAF7F0) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF23A565)
                : const Color(0xFFE2E8F0),
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? const Color(0xFF15803D)
                  : const Color(0xFF6B7280),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected
                    ? const Color(0xFF15803D)
                    : const Color(0xFF4B5563),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMaterialChip(String material) {
    final isSelected = _selectedMaterials.contains(material);

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedMaterials.remove(material);
          } else {
            _selectedMaterials.add(material);
          }
          _hasSavedAdminEdit = false;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFEAF7F0) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF23A565)
                : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(
                Icons.check_circle_rounded,
                size: 15,
                color: Color(0xFF15803D),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              material,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? const Color(0xFF15803D)
                    : const Color(0xFF4B5563),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClosedDayChip(String day) {
    final isSelected = _closedDays.contains(day);

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() {
          if (isSelected) {
            _closedDays.remove(day);
          } else {
            _closedDays.add(day);
          }
          _hasSavedAdminEdit = false;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFFEFEF) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? const Color(0xFFE25555)
                : const Color(0xFFE5E7EB),
          ),
        ),
        child: Text(
          day,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isSelected
                ? const Color(0xFFE25555)
                : const Color(0xFF4B5563),
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPreview() {
    final imageUrl = (_location['image_url'] ?? '').toString();
    final hasImage = imageUrl.isNotEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: hasImage ? () => _openPhotoPreview(imageUrl) : null,
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            height: 190,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: const Color(0xFFEFF2F5),
              image: hasImage
                  ? DecorationImage(
                image: NetworkImage(imageUrl),
                fit: BoxFit.cover,
              )
                  : null,
            ),
          ),

          if (!hasImage)
            Container(
              height: 190,
              alignment: Alignment.center,
              child: const Text(
                'No photo uploaded',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

          if (hasImage)
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Tap to view',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF6F7F9);
    final status = (_location['status'] ?? 'pending').toString().toLowerCase();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        centerTitle: false,
        leadingWidth: 48,
        leading: IconButton(
          padding: const EdgeInsets.only(left: 8),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 8,
        title: const Text(
          'Recycle Point Details',
          style: TextStyle(
            color: Color(0xFF1E293B),
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: status == 'approved'
                      ? const Color(0xFFEAF7F0)
                      : const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status == 'approved' ? 'APPROVED' : 'PENDING',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: status == 'approved'
                        ? const Color(0xFF15803D)
                        : const Color(0xFFDD8A00),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPhotoPreview(),
              const SizedBox(height: 18),
              _buildSectionLabel('Point Type'),
              Row(
                children: [
                  Expanded(
                    child: _buildTypeCard(
                      label: 'Station',
                      icon: Icons.storefront_outlined,
                      value: 'station',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildTypeCard(
                      label: 'Recycle Bin',
                      icon: Icons.delete_outline,
                      value: 'recycle_bin',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Access Type'),
              Row(
                children: [
                  Expanded(
                    child: _buildAccessPill(
                      label: 'Public',
                      icon: Icons.public_rounded,
                      value: 'public',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildAccessPill(
                      label: 'Private',
                      icon: Icons.lock_outline_rounded,
                      value: 'private',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF2F5),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: Color(0xFFDDF5E8),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        color: Color(0xFF0FA66A),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Submitted Location',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (_location['address'] ?? '').toString(),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1F2937),
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Lat: ${(_location['latitude'] ?? _location['lat'] ?? '-').toString()}, Lng: ${(_location['longitude'] ?? _location['lng'] ?? '-').toString()}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _buildSectionLabel('Address'),
              Container(
                key: _addressKey,
                child: TextField(
                  focusNode: _addressFocus,
                  controller: _addressController,
                  onChanged: (_) {
                    setState(() {
                      _hasSavedAdminEdit = false;
                    });
                  },
                  maxLines: 3,
                  decoration: _inputDecoration('Address'),
                ),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Point Name'),
              Container(
                key: _pointNameKey,
                child: TextField(
                  focusNode: _pointNameFocus,
                  controller: _pointNameController,
                  onChanged: (_) {
                    setState(() {
                      _hasSavedAdminEdit = false;
                    });
                  },
                  decoration: _inputDecoration('Point name'),
                ),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Phone Number'),
              TextField(
                controller: _phoneController,
                onChanged: (_) {
                  setState(() {
                    _hasSavedAdminEdit = false;
                  });
                },
                decoration: _inputDecoration('Phone number'),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Email Address'),
              TextField(
                controller: _emailController,
                onChanged: (_) {
                  setState(() {
                    _hasSavedAdminEdit = false;
                  });
                },
                decoration: _inputDecoration('Email address'),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Accepted Materials'),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _allMaterials.map(_buildMaterialChip).toList(),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Notes'),
              TextField(
                controller: _notesController,
                onChanged: (_) {
                  setState(() {
                    _hasSavedAdminEdit = false;
                  });
                },
                maxLines: 4,
                decoration: _inputDecoration('Notes'),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Open Time'),
              Container(
                key: _openTimeKey,
                child: InkWell(
                  onTap: () => _pickTime(_openTimeController),
                  borderRadius: BorderRadius.circular(28),
                  child: IgnorePointer(
                    child: TextField(
                      controller: _openTimeController,
                      decoration: _inputDecoration('Select open time'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Close Time'),
              Container(
                key: _closeTimeKey,
                child: InkWell(
                  onTap: () => _pickTime(_closeTimeController),
                  borderRadius: BorderRadius.circular(28),
                  child: IgnorePointer(
                    child: TextField(
                      controller: _closeTimeController,
                      decoration: _inputDecoration('Select close time'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _buildSectionLabel('Closed Days'),
              Container(
                key: _closedDaysKey,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _allDays.map(_buildClosedDayChip).toList(),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Admin must save operating hours before approving this recycle point.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveAdminEdits,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0FA66A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                      : const Text(
                    'Save Admin Edit',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: (_isApproving || !_canApprove)
                      ? null
                      : _approvePoint,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _canApprove
                        ? const Color(0xFF15803D)
                        : const Color(0xFF9CA3AF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  child: _isApproving
                      ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                      : const Text(
                    'Approve',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton(
                  onPressed: _isDeleting ? null : _deletePoint,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE25555),
                    side: const BorderSide(color: Color(0xFFE25555)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  child: _isDeleting
                      ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                      : const Text(
                    'Delete Point',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}