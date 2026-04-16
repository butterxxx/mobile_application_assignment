import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NewRecyclePointPage extends StatefulWidget {
  final String detectedLocationName;
  final double? latitude;
  final double? longitude;
  final String? area;

  const NewRecyclePointPage({
    super.key,
    this.detectedLocationName = 'New World Park',
    this.latitude,
    this.longitude,
    this.area,
  });

  @override
  State<NewRecyclePointPage> createState() => _NewRecyclePointPageState();
}

class _NewRecyclePointPageState extends State<NewRecyclePointPage> {
  final _formKey = GlobalKey<FormState>();
  final _supabase = Supabase.instance.client;

  final TextEditingController _pointNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  bool _isSubmitting = false;

  final List<String> _allMaterials = [
    'Paper',
    'Glass',
    'Plastic',
    'Metal',
  ];

  final Set<String> _selectedMaterials = {'Paper'};

  @override
  void dispose() {
    _pointNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submitRecyclePoint() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedMaterials.isEmpty) {
      _showSnackBar('Please select at least one material.');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final user = _supabase.auth.currentUser;

      await _supabase.from('recycling_centers').insert({
        'name': _pointNameController.text.trim(),
        'address': widget.detectedLocationName,
        'latitude': widget.latitude,
        'longitude': widget.longitude,
        'lat': widget.latitude,
        'lng': widget.longitude,
        'area': widget.area ?? 'Unknown Area',
        'materials': _selectedMaterials.toList(),
        'notes': _notesController.text.trim(),
        'hours': _notesController.text.trim().isEmpty
            ? 'Pending admin verification'
            : _notesController.text.trim(),
        'phone': _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        'contact': _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        'email': _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        'status': 'pending',
        'is_active': false,
        'type': 'station',
        'image_url': null,
        'open_time': null,
        'close_time': null,
        'closed_days': <String>[],
        'operating_hours': null,
        'submitted_by': user?.id,
      });

      if (!mounted) return;

      _showSuccessDialog();
      _clearForm();
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Failed to submit recycle point: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _clearForm() {
    _pointNameController.clear();
    _phoneController.clear();
    _emailController.clear();
    _notesController.clear();

    setState(() {
      _selectedMaterials
        ..clear()
        ..add('Paper');
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _showSuccessDialog() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submitted'),
        content: const Text(
          'Your recycle point has been submitted successfully and is now pending admin approval.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).maybePop();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: const BorderSide(color: Colors.red),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Color(0xFF1F2937),
        ),
      ),
    );
  }

  Widget _buildMaterialChip(String material) {
    final isSelected = _selectedMaterials.contains(material);

    return GestureDetector(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selectedMaterials.remove(material);
          } else {
            _selectedMaterials.add(material);
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE8F8EF) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF16A34A)
                : Colors.grey.shade300,
          ),
        ),
        child: Text(
          material,
          style: TextStyle(
            color: isSelected
                ? const Color(0xFF15803D)
                : const Color(0xFF6B7280),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const mainGreen = Color(0xFF0FA66A);
    const bgColor = Color(0xFFF6F7F9);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'New Recycle Point',
          style: TextStyle(
            color: Color(0xFF1F2937),
            fontWeight: FontWeight.w700,
            fontSize: 22,
          ),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 175,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    image: const DecorationImage(
                      image: NetworkImage(
                        'https://images.unsplash.com/photo-1532996122724-e3c354a0b15b?auto=format&fit=crop&w=1200&q=80',
                      ),
                      fit: BoxFit.cover,
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      color: Colors.black.withOpacity(0.20),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            color: Colors.white,
                            size: 34,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Verify point with a photo',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _showSnackBar('Camera upload can be connected next.');
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: mainGreen,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text(
                      'Take Photo',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF2F5),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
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
                              'Current Location (Detected)',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.detectedLocationName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1F2937),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF6B7280),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Automatically detected based on your current location.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Point Name'),
                TextFormField(
                  controller: _pointNameController,
                  decoration: _inputDecoration('e.g. New Work Park Recycling Hub'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter point name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Phone Number'),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: _inputDecoration('+60-XXXXXX XXX'),
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Email Address'),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _inputDecoration('contact@hub.com'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+$');
                    if (!emailRegex.hasMatch(value.trim())) {
                      return 'Please enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Accepted Materials'),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _allMaterials
                      .map((material) => _buildMaterialChip(material))
                      .toList(),
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Location Notes & Hours'),
                TextFormField(
                  controller: _notesController,
                  maxLines: 4,
                  decoration: _inputDecoration(
                    'e.g. Open 24/7, located behind the main gate....',
                  ).copyWith(
                    hintStyle: TextStyle(color: Colors.grey.shade500),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitRecyclePoint,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: mainGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: mainGreen.withOpacity(0.6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                        : const Text(
                      'Submit',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9EDF2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline,
                          size: 18,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'All suggestion points are verified by our community admins. Once approved, your point will appear in the recycle center list.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}