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
  final TextEditingController _addressController = TextEditingController();

  final GlobalKey _pointNameFieldKey = GlobalKey();
  final GlobalKey _phoneFieldKey = GlobalKey();
  final GlobalKey _emailFieldKey = GlobalKey();
  final GlobalKey _notesFieldKey = GlobalKey();
  final GlobalKey _privateRestrictionFieldKey = GlobalKey();
  final GlobalKey _addressFieldKey = GlobalKey();

  final FocusNode _pointNameFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _notesFocus = FocusNode();
  final FocusNode _privateRestrictionFocus = FocusNode();
  final FocusNode _addressFocus = FocusNode();

  bool _isSubmitting = false;
  bool _isDetectingLocation = true;

  String _selectedType = 'station';
  String _selectedAccessType = 'public';
  String _detectedLocationName = 'Detecting current location...';

  double? _latitude;
  double? _longitude;
  XFile? _selectedImage;

  final List<String> _allMaterials = [
    'Plastic',
    'Glass',
    'Metal',
    'Paper and Cardboards',
    'Food Waste',
    'Clothing',
    'E-Waste',
  ];

  final Set<String> _selectedMaterials = {'Plastic'};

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
    _addressController.dispose();

    _pointNameFocus.dispose();
    _phoneFocus.dispose();
    _emailFocus.dispose();
    _notesFocus.dispose();
    _privateRestrictionFocus.dispose();
    _addressFocus.dispose();

    super.dispose();
  }

  Future<void> _scrollToField(GlobalKey key, FocusNode focusNode) async {
    final fieldContext = key.currentContext;
    if (fieldContext == null) return;

    await Scrollable.ensureVisible(
      fieldContext,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      alignment: 0.18,
    );

    await Future.delayed(const Duration(milliseconds: 120));
    focusNode.requestFocus();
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
          _addressController.text = 'Location service is disabled';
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
          _addressController.text = 'Location permission not granted';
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
          detectedName = _buildFullAddressFromPlacemark(placemarks.first);
        }
      } catch (_) {
        detectedName = 'Current device location';
      }

      if (detectedName.trim().isEmpty ||
          detectedName.toLowerCase() == 'current device location') {
        detectedName =
        '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
      }

      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _detectedLocationName = detectedName;
        _addressController.text = detectedName;
        _isDetectingLocation = false;
      });
    } catch (e) {
      setState(() {
        _detectedLocationName = 'Unable to detect location';
        _addressController.text = 'Unable to detect location';
        _isDetectingLocation = false;
      });
      _showSnackBar('Failed to detect current location: $e');
    }
  }

  String _buildFullAddressFromPlacemark(Placemark p) {
    final parts = <String>[
      if ((p.name ?? '').trim().isNotEmpty && !_looksLikeGenericName(p.name!))
        p.name!.trim(),
      if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
      if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
      if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
      if ((p.postalCode ?? '').trim().isNotEmpty) p.postalCode!.trim(),
      if ((p.administrativeArea ?? '').trim().isNotEmpty)
        p.administrativeArea!.trim(),
      if ((p.country ?? '').trim().isNotEmpty) p.country!.trim(),
    ];

    final fullAddress = _joinUniqueParts(parts);
    return fullAddress.isEmpty ? 'Current device location' : fullAddress;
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

  String _detectAreaFromLocation({
    required String address,
    required double? latitude,
    required double? longitude,
  }) {
    final text = address.toLowerCase();

    if (text.contains('tanjung bungah') ||
        text.contains('tanjung tokong') ||
        text.contains('seri tanjung pinang') ||
        text.contains('mount erskine') ||
        text.contains('midlands')) {
      return 'Gurney Area';
    }

    if (text.contains('george town') ||
        text.contains('georgetown') ||
        text.contains('jalan burma') ||
        text.contains('burma') ||
        text.contains('anson') ||
        text.contains('penang hill')) {
      return 'Georgetown Area';
    }

    if (text.contains('jelutong') ||
        text.contains('sungai pinang') ||
        text.contains('karpal singh') ||
        text.contains('lebuh cecil')) {
      return 'Jelutong Area';
    }

    if (text.contains('air itam') ||
        text.contains('ayer itam') ||
        text.contains('farlim') ||
        text.contains('greenlane') ||
        text.contains('gelugor')) {
      return 'Farlim Area';
    }

    if (text.contains('bayan baru') ||
        text.contains('bayan lepas') ||
        text.contains('bukit jambul') ||
        text.contains('sungai nibong') ||
        text.contains('sungai ara') ||
        text.contains('setia spice')) {
      return 'Bayan Baru Area';
    }

    if (text.contains('balik pulau')) {
      return 'Balik Pulau Area';
    }

    if (text.contains('simpang ampat') ||
        text.contains('seberang perai') ||
        text.contains('butterworth') ||
        text.contains('bukit mertajam') ||
        text.contains('kepala batas') ||
        text.contains('mainland')) {
      return 'Mainland Area';
    }

    if (latitude != null && longitude != null) {
      if (latitude >= 5.43 && longitude <= 100.32) {
        return 'Gurney Area';
      }

      if (latitude >= 5.40 && longitude > 100.32) {
        return 'Georgetown Area';
      }

      if (latitude >= 5.38 && latitude < 5.41 && longitude >= 100.31) {
        return 'Jelutong Area';
      }

      if (latitude >= 5.36 && latitude < 5.40 && longitude < 100.315) {
        return 'Farlim Area';
      }

      if (latitude < 5.36 && longitude >= 100.26) {
        return 'Bayan Baru Area';
      }

      if (longitude < 100.25) {
        return 'Balik Pulau Area';
      }
    }

    return 'Unknown Area';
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
                    fontSize: 16,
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
                  height: 52,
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
                        fontSize: 14,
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

    final isValid = _formKey.currentState!.validate();

    if (!isValid) {
      if (_selectedAccessType == 'private') {
        final restriction = _privateRestrictionController.text.trim();
        if (restriction.isEmpty ||
            restriction.length < 3 ||
            restriction.length > 40) {
          await _scrollToField(
            _privateRestrictionFieldKey,
            _privateRestrictionFocus,
          );
          return;
        }
      }

      final address = _addressController.text.trim();
      if (address.isEmpty) {
        await _scrollToField(_addressFieldKey, _addressFocus);
        return;
      }

      final pointName = _pointNameController.text.trim();
      if (pointName.isEmpty ||
          pointName.length < 3 ||
          pointName.length > 60 ||
          RegExp(r'^\d+$').hasMatch(pointName)) {
        await _scrollToField(_pointNameFieldKey, _pointNameFocus);
        return;
      }

      final phone = _phoneController.text.trim();
      if (phone.isNotEmpty) {
        if (!RegExp(r'^\d+$').hasMatch(phone) ||
            phone.length < 8 ||
            phone.length > 11) {
          await _scrollToField(_phoneFieldKey, _phoneFocus);
          return;
        }
      }

      final email = _emailController.text.trim();
      if (email.isNotEmpty) {
        final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+$');
        if (!emailRegex.hasMatch(email)) {
          await _scrollToField(_emailFieldKey, _emailFocus);
          return;
        }
      }

      final notes = _notesController.text.trim();
      if (notes.length > 300) {
        await _scrollToField(_notesFieldKey, _notesFocus);
        return;
      }

      return;
    }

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
      final finalAddress = _addressController.text.trim();

      final finalName = _selectedAccessType == 'private'
          ? '$pointName ($privateRestriction)'
          : pointName;

      final detectedArea = _detectAreaFromLocation(
        address: finalAddress,
        latitude: _latitude,
        longitude: _longitude,
      );

      await _supabase.from('recycling_centers').insert({
        'name': finalName,
        'address': finalAddress,
        'latitude': _latitude,
        'longitude': _longitude,
        'lat': _latitude,
        'lng': _longitude,
        'area': detectedArea,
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

      await _showSuccessSheet();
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
    _addressController.clear();

    setState(() {
      _selectedType = 'station';
      _selectedAccessType = 'public';
      _selectedImage = null;
      _selectedMaterials
        ..clear()
        ..add('Plastic');
    });
  }

  void _toggleSelectAllMaterials() {
    setState(() {
      if (_selectedMaterials.length == _allMaterials.length) {
        _selectedMaterials.clear();
      } else {
        _selectedMaterials
          ..clear()
          ..addAll(_allMaterials);
      }
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _showSuccessSheet() async {
    await showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
                  const SizedBox(height: 22),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.6, end: 1.0),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.elasticOut,
                    builder: (context, value, child) {
                      return Transform.scale(
                        scale: value,
                        child: child,
                      );
                    },
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F7F0),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF09A66D).withOpacity(0.2),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Color(0xFF09A66D),
                        size: 40,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Submitted!',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pending admin approval',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF09A66D),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: const BorderSide(color: Colors.red, width: 1.2),
      ),
      errorStyle: const TextStyle(
        fontSize: 11,
        height: 1.2,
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
            color:
            isSelected ? const Color(0xFF16A34A) : Colors.grey.shade300,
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

  Widget _buildAccessSelector() {
    return Row(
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
          if (_selectedAccessType != 'private') {
            _privateRestrictionController.clear();
          }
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
          boxShadow: [
            BoxShadow(
              color: isSelected
                  ? const Color(0x140FA66A)
                  : const Color(0x08000000),
              blurRadius: isSelected ? 10 : 6,
              offset: const Offset(0, 3),
            ),
          ],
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

  Widget _buildMaterialsSection() {
    final isAllSelected = _selectedMaterials.length == _allMaterials.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Choose recyclable items',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              GestureDetector(
                onTap: _toggleSelectAllMaterials,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: isAllSelected
                        ? const Color(0xFFEAF7F0)
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isAllSelected
                          ? const Color(0xFF23A565)
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isAllSelected
                            ? Icons.close_rounded
                            : Icons.done_all_rounded,
                        size: 15,
                        color: isAllSelected
                            ? const Color(0xFF15803D)
                            : const Color(0xFF0FA66A),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isAllSelected ? 'Clear All' : 'Select All',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isAllSelected
                              ? const Color(0xFF15803D)
                              : const Color(0xFF0FA66A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _allMaterials
                .map((material) => _buildMaterialChip(material))
                .toList(),
          ),
        ],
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
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF9CA3AF),
                size: 22,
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
                size: 32,
              ),
              SizedBox(height: 8),
              Text(
                'Upload one photo',
                style: TextStyle(
                  color: Color(0xFF1F2937),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Required for verification',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 12,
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
                    fontSize: 14,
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
          'New Recycle Point',
          style: TextStyle(
            color: Color(0xFF1E293B),
            fontWeight: FontWeight.w800,
            fontSize: 20,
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
                    key: _privateRestrictionFieldKey,
                    focusNode: _privateRestrictionFocus,
                    controller: _privateRestrictionController,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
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
                              'Detected Location',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _detectedLocationName,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1F2937),
                                height: 1.35,
                              ),
                            ),
                            if (_latitude != null && _longitude != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Lat: ${_latitude!.toStringAsFixed(6)}, Lng: ${_longitude!.toStringAsFixed(6)}',
                                style: TextStyle(
                                  fontSize: 11,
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
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                _buildSectionLabel('Address'),
                TextFormField(
                  key: _addressFieldKey,
                  focusNode: _addressFocus,
                  controller: _addressController,
                  maxLines: 3,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                    height: 1.4,
                  ),
                  decoration: _inputDecoration(
                    'Detected address will appear here',
                  ).copyWith(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return 'Please enter or confirm the address';
                    }
                    if (text.length < 8) {
                      return 'Address is too short';
                    }
                    if (text.length > 220) {
                      return 'Address must be 220 characters or less';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'The system auto-detects the address. You can edit it if the road or full address is incomplete.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),

                _buildSectionLabel('Point Name'),
                TextFormField(
                  key: _pointNameFieldKey,
                  focusNode: _pointNameFocus,
                  controller: _pointNameController,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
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
                  key: _phoneFieldKey,
                  focusNode: _phoneFocus,
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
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
                  key: _emailFieldKey,
                  focusNode: _emailFocus,
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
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
                _buildMaterialsSection(),
                const SizedBox(height: 18),

                _buildSectionLabel('Notes (Optional)'),
                TextFormField(
                  key: _notesFieldKey,
                  focusNode: _notesFocus,
                  controller: _notesController,
                  maxLines: 4,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                    height: 1.4,
                  ),
                  decoration: _inputDecoration(
                    'e.g. Near entrance, beside parking area...',
                  ).copyWith(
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
                        fontSize: 16,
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
                          size: 17,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'The system auto-detects the full address and area. You can correct the address before submission. Latitude and longitude are still saved from your device for accuracy. Operating hours will be verified and added by admin before approval.',
                          style: TextStyle(
                            fontSize: 11,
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