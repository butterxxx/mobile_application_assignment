import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NewRecyclePointPage extends StatefulWidget {
  final String? area;

  const NewRecyclePointPage({
    super.key,
    this.area,
  });

  @override
  State<NewRecyclePointPage> createState() => _NewRecyclePointPageState();
}

class _NewRecyclePointPageState extends State<NewRecyclePointPage> {
  final _formKey = GlobalKey<FormState>();
  final _supabase = Supabase.instance.client;
  final _imagePicker = ImagePicker();

  final TextEditingController _pointNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _privateRestrictionController =
  TextEditingController();

  bool _isSubmitting = false;
  bool _isDetectingLocation = true;

  String _selectedType = 'station';
  String _selectedAccessType = 'public';
  String _detectedLocationName = 'Detecting current location...';

  double? _latitude;
  double? _longitude;
  XFile? _selectedImage;

  final List<String> _allMaterials = [
    'Paper',
    'Glass',
    'Plastic',
    'Metal',
  ];

  final Set<String> _selectedMaterials = {'Paper'};

  @override
  void initState() {
    super.initState();
    _detectCurrentLocation();
  }

  @override
  void dispose() {
    _pointNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    _privateRestrictionController.dispose();
    super.dispose();
  }

  Future<void> _detectCurrentLocation() async {
    setState(() {
      _isDetectingLocation = true;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _detectedLocationName = 'Location service is disabled';
          _isDetectingLocation = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          _detectedLocationName = 'Location permission not granted';
          _isDetectingLocation = false;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      String detectedName = 'Current device location';

      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );

        if (placemarks.isNotEmpty) {
          final p = placemarks.first;

          final primaryParts = <String>[
            if ((p.name ?? '').trim().isNotEmpty &&
                !_looksLikeGenericName(p.name!))
              p.name!.trim(),
            if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
            if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
            if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
          ];

          final fallbackParts = <String>[
            if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
            if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
            if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
            if ((p.administrativeArea ?? '').trim().isNotEmpty)
              p.administrativeArea!.trim(),
          ];

          if (primaryParts.isNotEmpty) {
            detectedName = _joinUniqueParts(primaryParts);
          } else if (fallbackParts.isNotEmpty) {
            detectedName = _joinUniqueParts(fallbackParts);
          }
        }
      } catch (_) {
        detectedName = 'Current device location';
      }

      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _detectedLocationName = detectedName;
        _isDetectingLocation = false;
      });
    } catch (e) {
      setState(() {
        _detectedLocationName = 'Unable to detect location';
        _isDetectingLocation = false;
      });
      _showSnackBar('Failed to detect current location: $e');
    }
  }

  bool _looksLikeGenericName(String text) {
    final value = text.trim().toLowerCase();
    return value == 'current location' ||
        value == 'unnamed road' ||
        value == 'plus code';
  }

  String _joinUniqueParts(List<String> parts) {
    final seen = <String>{};
    final result = <String>[];

    for (final part in parts) {
      final clean = part.trim();
      final normalized = clean.toLowerCase();

      if (clean.isEmpty || seen.contains(normalized)) continue;

      seen.add(normalized);
      result.add(clean);
    }

    return result.join(', ');
  }

  Future<void> _pickImage() async {
    if (_selectedImage != null) {
      _showSnackBar('Only one photo can be uploaded.');
      return;
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(28),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Add Photo',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 18),
                _buildImageOptionTile(
                  icon: Icons.camera_alt_outlined,
                  title: 'Take Photo',
                  subtitle: 'Use device camera',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    final image = await _imagePicker.pickImage(
                      source: ImageSource.camera,
                      imageQuality: 80,
                    );
                    if (image != null && mounted) {
                      setState(() {
                        _selectedImage = image;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                _buildImageOptionTile(
                  icon: Icons.photo_library_outlined,
                  title: 'Choose from Gallery',
                  subtitle: 'Select one image',
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    final image = await _imagePicker.pickImage(
                      source: ImageSource.gallery,
                      imageQuality: 80,
                    );
                    if (image != null && mounted) {
                      setState(() {
                        _selectedImage = image;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFE5E7EB)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF374151),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<String?> _uploadImageIfNeeded() async {
    if (_selectedImage == null) return null;

    final file = File(_selectedImage!.path);
    final fileExt = _selectedImage!.path.split('.').last.toLowerCase();
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExt';
    final filePath = 'recycle-point-submissions/$fileName';

    await _supabase.storage
        .from('recycling-center-images')
        .upload(filePath, file);

    final publicUrl = _supabase.storage
        .from('recycling-center-images')
        .getPublicUrl(filePath);

    return publicUrl;
  }

  Future<void> _submitRecyclePoint() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (_selectedMaterials.isEmpty) {
      _showSnackBar('Please select at least one material.');
      return;
    }

    if (_selectedImage == null) {
      _showSnackBar('Please upload one photo.');
      return;
    }

    if (_latitude == null || _longitude == null) {
      _showSnackBar(
        'Current location is required. Please detect location first.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final user = _supabase.auth.currentUser;
      final imageUrl = await _uploadImageIfNeeded();

      final pointName = _pointNameController.text.trim();
      final privateRestriction = _privateRestrictionController.text.trim();

      final finalName = _selectedAccessType == 'private'
          ? '$pointName ($privateRestriction)'
          : pointName;

      await _supabase.from('recycling_centers').insert({
        'name': finalName,
        'address': _detectedLocationName,
        'latitude': _latitude,
        'longitude': _longitude,
        'lat': _latitude,
        'lng': _longitude,
        'area': widget.area ?? 'Unknown Area',
        'materials': _selectedMaterials.toList(),
        'notes': _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        'hours': 'Pending admin verification',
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
        'type': _selectedType,
        'image_url': imageUrl,
        'open_time': null,
        'close_time': null,
        'closed_days': <String>[],
        'operating_hours': null,
        'submitted_by': user?.id,
        'access_type': _selectedAccessType,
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
    _privateRestrictionController.clear();

    setState(() {
      _selectedType = 'station';
      _selectedAccessType = 'public';
      _selectedImage = null;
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

  Widget _buildTypeSelector() {
    return Row(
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
              size: 28,
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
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

  Widget _buildAccessSelector() {
    return Row(
      children: [
        Expanded(
          child: _buildAccessCard(
            label: 'Public',
            icon: Icons.public,
            value: 'public',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildAccessCard(
            label: 'Private',
            icon: Icons.lock_outline,
            value: 'private',
          ),
        ),
      ],
    );
  }

  Widget _buildAccessCard({
    required String label,
    required IconData icon,
    required String value,
  }) {
    final isSelected = _selectedAccessType == value;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        setState(() {
          _selectedAccessType = value;
          if (_selectedAccessType != 'private') {
            _privateRestrictionController.clear();
          }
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
              size: 28,
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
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

  Widget _buildImageOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5EE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: const Color(0xFF138A5E),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF9CA3AF),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoPreview() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        width: double.infinity,
        height: 190,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: const Color(0xFFEFF2F5),
          image: _selectedImage != null
              ? DecorationImage(
            image: FileImage(File(_selectedImage!.path)),
            fit: BoxFit.cover,
          )
              : null,
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: _selectedImage != null
                ? Colors.black.withOpacity(0.20)
                : const Color(0xFFEFF2F5),
            border: Border.all(
              color: _selectedImage == null
                  ? Colors.grey.shade300
                  : Colors.transparent,
            ),
          ),
          child: _selectedImage == null
              ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(
                Icons.add_a_photo_outlined,
                color: Color(0xFF0FA66A),
                size: 34,
              ),
              SizedBox(height: 8),
              Text(
                'Upload one photo',
                style: TextStyle(
                  color: Color(0xFF1F2937),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Required for verification',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 13,
                ),
              ),
            ],
          )
              : Stack(
            children: [
              const Center(
                child: Text(
                  'Tap to change photo',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedImage = null;
                    });
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 18,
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
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.black87,
          ),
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
                _buildPhotoPreview(),
                const SizedBox(height: 18),

                _buildSectionLabel('Point Type'),
                _buildTypeSelector(),
                const SizedBox(height: 18),

                _buildSectionLabel('Access Type'),
                _buildAccessSelector(),
                if (_selectedAccessType == 'private') ...[
                  const SizedBox(height: 14),
                  _buildSectionLabel('Restriction Details *'),
                  TextFormField(
                    controller: _privateRestrictionController,
                    decoration: _inputDecoration(
                      'e.g. Residents Only / Students & Staff Only',
                    ),
                    validator: (value) {
                      if (_selectedAccessType == 'private') {
                        final text = value?.trim() ?? '';

                        if (text.isEmpty) {
                          return 'Please specify who can access this location';
                        }

                        if (text.length < 3) {
                          return 'Restriction details must be at least 3 characters';
                        }

                        if (text.length > 40) {
                          return 'Restriction details must not exceed 40 characters';
                        }
                      }
                      return null;
                    },
                  ),
                ],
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
                              'Current Location',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _detectedLocationName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1F2937),
                              ),
                            ),
                            if (_latitude != null && _longitude != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Lat: ${_latitude!.toStringAsFixed(6)}, Lng: ${_longitude!.toStringAsFixed(6)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed:
                        _isDetectingLocation ? null : _detectCurrentLocation,
                        icon: _isDetectingLocation
                            ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                            : const Icon(
                          Icons.refresh_rounded,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Detected from your device location and used to collect latitude and longitude automatically.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Point Name *'),
                TextFormField(
                  controller: _pointNameController,
                  decoration:
                  _inputDecoration('e.g. New World Park Recycle Point'),
                  validator: (value) {
                    final text = value?.trim() ?? '';

                    if (text.isEmpty) {
                      return 'Please enter point name';
                    }

                    if (text.length < 3) {
                      return 'Point name must be at least 3 characters';
                    }

                    if (text.length > 60) {
                      return 'Point name must not exceed 60 characters';
                    }

                    if (RegExp(r'^\d+$').hasMatch(text)) {
                      return 'Point name cannot contain numbers only';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Phone Number'),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: _inputDecoration('e.g. 0123456789'),
                  validator: (value) {
                    final text = value?.trim() ?? '';

                    if (text.isEmpty) return null;

                    if (!RegExp(r'^\d+$').hasMatch(text)) {
                      return 'Phone number must contain digits only';
                    }

                    if (text.length < 8) {
                      return 'Phone number is too short';
                    }

                    if (text.length > 11) {
                      return 'Phone number must not exceed 11 digits';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Email Address'),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: _inputDecoration('e.g. contact@hub.com'),
                  validator: (value) {
                    final text = value?.trim() ?? '';

                    if (text.isEmpty) return null;

                    final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+$');
                    if (!emailRegex.hasMatch(text)) {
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

                _buildSectionLabel('Notes (Optional)'),
                TextFormField(
                  controller: _notesController,
                  maxLines: 4,
                  decoration: _inputDecoration(
                    'e.g. Near entrance, beside parking area...',
                  ).copyWith(
                    hintStyle: TextStyle(color: Colors.grey.shade500),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.length > 300) {
                      return 'Notes must be 300 characters or less';
                    }
                    return null;
                  },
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
                  padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
                          'Your submission includes one photo, point type, access type, and your current device coordinates. Private submissions must include restriction details. Once approved by admins, it will appear in the recycle center list.',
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