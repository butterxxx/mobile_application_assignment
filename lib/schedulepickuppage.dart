import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';

import 'pickupsummarypage.dart';
import 'location_picker_page.dart';
import '../utils/app_colors.dart';

class SchedulePickupPage extends StatefulWidget {
  const SchedulePickupPage({super.key});

  @override
  State<SchedulePickupPage> createState() => _SchedulePickupPageState();
}

class _SchedulePickupPageState extends State<SchedulePickupPage> {
  final supabase = Supabase.instance.client;
  final ImagePicker imagePicker = ImagePicker();

  bool isLoading = true;
  bool isUploadingPhoto = false;
  List<Map<String, dynamic>> selectedItems = [];

  final TextEditingController addressController = TextEditingController();

  DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
  String selectedTimeSlot = '9:00 AM - 11:00 AM';

  final List<String> timeSlots = [
    '9:00 AM - 11:00 AM',
    '11:00 AM - 1:00 PM',
    '2:00 PM - 4:00 PM',
    '4:00 PM - 6:00 PM',
  ];

  String proofPhotoUrl = '';
  File? selectedProofImageFile;

  double? selectedLatitude;
  double? selectedLongitude;

  @override
  void initState() {
    super.initState();
    fetchInitialData();
  }

  @override
  void dispose() {
    addressController.dispose();
    super.dispose();
  }

  Future<void> fetchInitialData() async {
    try {
      setState(() {
        isLoading = true;
      });

      await Future.wait([
        fetchSelectedCartItems(),
        loadPreferredPickupLocation(),
      ]);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load schedule pickup data: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> loadPreferredPickupLocation() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final latestPickup = await supabase
          .from('pickup')
          .select('address, latitude, longitude, created_at')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (latestPickup != null) {
        final latestAddress = (latestPickup['address'] ?? '').toString().trim();
        final latestLatitude = (latestPickup['latitude'] as num?)?.toDouble();
        final latestLongitude = (latestPickup['longitude'] as num?)?.toDouble();

        if (latestAddress.isNotEmpty &&
            latestLatitude != null &&
            latestLongitude != null) {
          if (!mounted) return;
          setState(() {
            addressController.text = latestAddress;
            selectedLatitude = latestLatitude;
            selectedLongitude = latestLongitude;
          });
          return;
        }
      }

      final profile = await supabase
          .from('profiles')
          .select('address')
          .eq('id', user.id)
          .maybeSingle();

      if (profile != null && mounted) {
        addressController.text = (profile['address'] ?? '').toString();
      }
    } catch (_) {}
  }

  Future<void> fetchSelectedCartItems() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      selectedItems = [];
      return;
    }

    final response = await supabase
        .from('cart')
        .select()
        .eq('user_id', user.id)
        .eq('status', 0)
        .eq('is_selected', true)
        .order('created_at', ascending: false);

    if (!mounted) return;

    setState(() {
      selectedItems = List<Map<String, dynamic>>.from(response);
    });
  }

  double get totalWeight {
    double total = 0;
    for (var item in selectedItems) {
      final double weight = (item['weight'] ?? 0).toDouble();
      final int quantity = (item['quantity'] ?? 1).toInt();
      total += weight * quantity;
    }
    return total;
  }

  double get totalCo2 {
    double total = 0;
    for (var item in selectedItems) {
      final double co2Reduction = (item['co2_reduction'] ?? 0).toDouble();
      final int quantity = (item['quantity'] ?? 1).toInt();
      total += co2Reduction * quantity;
    }
    return total;
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );

    if (picked != null) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  Future<void> openLocationPicker() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialAddress: addressController.text.trim(),
          initialLatitude: selectedLatitude,
          initialLongitude: selectedLongitude,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        addressController.text = (result['address'] ?? '').toString();
        selectedLatitude = (result['latitude'] as num?)?.toDouble();
        selectedLongitude = (result['longitude'] as num?)?.toDouble();
      });
    }
  }

  Future<void> pickAndUploadProofPhoto() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login first')),
        );
        return;
      }

      final XFile? pickedFile = await imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
      );

      if (pickedFile == null) return;

      setState(() {
        isUploadingPhoto = true;
      });

      final file = File(pickedFile.path);
      final fileExt = pickedFile.path.split('.').last;
      final filePath =
          '${user.id}/pickup_${DateTime.now().millisecondsSinceEpoch}.$fileExt';

      await supabase.storage.from('pickup-images').upload(
        filePath,
        file,
        fileOptions: const FileOptions(upsert: true),
      );

      final imageUrl =
      supabase.storage.from('pickup-images').getPublicUrl(filePath);

      if (!mounted) return;

      setState(() {
        selectedProofImageFile = file;
        proofPhotoUrl = imageUrl;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Proof photo uploaded successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload proof photo: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isUploadingPhoto = false;
      });
    }
  }

  void goNext() {
    if (selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No selected items in cart')),
      );
      return;
    }

    if (totalWeight < 5.0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pickup is only available for 5.0 kg and above. '
                'Current selected weight: ${totalWeight.toStringAsFixed(1)} kg',
          ),
        ),
      );
      return;
    }

    if (addressController.text.trim().isEmpty ||
        selectedLatitude == null ||
        selectedLongitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please pick pickup location on map')),
      );
      return;
    }

    if (proofPhotoUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload a proof photo')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PickupSummaryPage(
          selectedItems: selectedItems,
          address: addressController.text.trim(),
          pickupDate: selectedDate,
          timeSlot: selectedTimeSlot,
          proofPhotoUrl: proofPhotoUrl,
          totalWeight: totalWeight,
          totalCo2Reduction: totalCo2,
          latitude: selectedLatitude!,
          longitude: selectedLongitude!,
        ),
      ),
    );
  }

  IconData getItemIcon(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) {
      return Icons.local_drink_outlined;
    } else if (lower.contains('glass')) {
      return Icons.wine_bar_outlined;
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return Icons.description_outlined;
    } else if (lower.contains('metal')) {
      return Icons.inventory_2_outlined;
    }

    return Icons.recycling;
  }

  Color getItemIconColor(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) {
      return Colors.blue;
    } else if (lower.contains('glass')) {
      return Colors.green;
    } else if (lower.contains('paper') || lower.contains('cardboard')) {
      return Colors.orange;
    } else if (lower.contains('metal')) {
      return Colors.grey;
    }

    return AppColors.primaryGreen;
  }

  Widget buildItemLeading(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;

    final String category = (item['category'] ?? '').toString();
    final String imageUrl = (item['image_url'] ?? '').toString().trim();

    return Container(
      width: rw(46),
      height: rw(46),
      decoration: BoxDecoration(
        color: const Color(0xFFF2FBF6),
        borderRadius: BorderRadius.circular(rw(12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl.isNotEmpty
          ? Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          return Center(
            child: Icon(
              getItemIcon(category),
              color: getItemIconColor(category),
              size: rw(22),
            ),
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Center(
            child: SizedBox(
              width: rw(16),
              height: rw(16),
              child: const CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
      )
          : Center(
        child: Icon(
          getItemIcon(category),
          color: getItemIconColor(category),
          size: rw(22),
        ),
      ),
    );
  }

  Widget buildSelectedItem(Map<String, dynamic> item, double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final String category = (item['category'] ?? '').toString();
    final int quantity = (item['quantity'] ?? 1).toInt();
    final double weight = (item['weight'] ?? 0).toDouble();
    final double co2Reduction = (item['co2_reduction'] ?? 0).toDouble();
    final double itemTotalCo2 = co2Reduction * quantity;

    return Container(
      margin: EdgeInsets.only(bottom: rw(10)),
      padding: EdgeInsets.all(rw(12)),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(rw(14)),
      ),
      child: Row(
        children: [
          buildItemLeading(item, scale),
          SizedBox(width: rw(10)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (item['item_name'] ?? '').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: rf(13),
                  ),
                ),
                SizedBox(height: rw(4)),
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(11),
                    color: AppColors.textGrey,
                  ),
                ),
                SizedBox(height: rw(4)),
                Text(
                  '${weight.toStringAsFixed(1)} kg  •  +${itemTotalCo2.toStringAsFixed(2)} CO₂',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: rf(11),
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Text(
            'x$quantity',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: rf(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSummaryCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL WEIGHT',
                  style: TextStyle(
                    fontSize: rf(10.5),
                    color: const Color(0xFF94A3B8),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: rw(6)),
                Text(
                  '${totalWeight.toStringAsFixed(1)} kg',
                  style: TextStyle(
                    fontSize: rf(18),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'TOTAL CO2 REDUCTION',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: rf(10.5),
                    color: const Color(0xFF94A3B8),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: rw(6)),
                Text(
                  '+${totalCo2.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: rf(18),
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryGreen,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildProofPhotoBox(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(14)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(18)),
        border: Border.all(color: const Color(0xFFF0F2F5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: rw(8),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            height: rw(150),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(rw(16)),
              border: Border.all(color: const Color(0xFFD9E4DD)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(rw(16)),
              child: selectedProofImageFile != null
                  ? Image.file(
                selectedProofImageFile!,
                fit: BoxFit.cover,
              )
                  : proofPhotoUrl.isNotEmpty
                  ? Image.network(
                proofPhotoUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Icon(
                    Icons.image_outlined,
                    size: rw(36),
                    color: AppColors.primaryGreen,
                  ),
                ),
              )
                  : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: rw(36),
                    color: AppColors.primaryGreen,
                  ),
                  SizedBox(height: rw(8)),
                  Text(
                    'No proof photo selected',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textGrey,
                      fontSize: rf(12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: rw(12)),
          SizedBox(
            width: double.infinity,
            height: rw(48),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(rw(16)),
                ),
              ),
              onPressed: isUploadingPhoto ? null : pickAndUploadProofPhoto,
              icon: isUploadingPhoto
                  ? SizedBox(
                width: rw(17),
                height: rw(17),
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : Icon(Icons.upload_outlined, size: rw(18)),
              label: Text(
                isUploadingPhoto ? 'Uploading...' : 'Upload Proof Photo',
                style: TextStyle(
                  fontSize: rf(13.5),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildLocationCard(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    final bool hasLocation = addressController.text.trim().isNotEmpty &&
        selectedLatitude != null &&
        selectedLongitude != null;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(rw(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(rw(20)),
        border: Border.all(color: const Color(0xFFF0F2F5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: rw(8),
            offset: Offset(0, rw(4)),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: rw(36),
                height: rw(36),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF8F1),
                  borderRadius: BorderRadius.circular(rw(12)),
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  color: AppColors.primaryGreen,
                  size: 20,
                ),
              ),
              SizedBox(width: rw(10)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pickup Location',
                      style: TextStyle(
                        fontSize: rf(14.5),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: rw(2)),
                    Text(
                      hasLocation
                          ? 'Using your saved pickup location'
                          : 'Choose where collector should pick up',
                      style: TextStyle(
                        fontSize: rf(11),
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: rw(14)),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(rw(14)),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(rw(16)),
              border: Border.all(color: const Color(0xFFE8EEF3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasLocation
                      ? addressController.text.trim()
                      : 'No location selected yet',
                  style: TextStyle(
                    fontSize: rf(12.5),
                    height: 1.45,
                    color: hasLocation ? Colors.black87 : Colors.grey,
                    fontWeight:
                    hasLocation ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (selectedLatitude != null && selectedLongitude != null) ...[
                  SizedBox(height: rw(8)),
                  Text(
                    'Lat: ${selectedLatitude!.toStringAsFixed(6)}, '
                        'Lng: ${selectedLongitude!.toStringAsFixed(6)}',
                    style: TextStyle(
                      fontSize: rf(11),
                      color: const Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: rw(12)),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: rw(48),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryGreen,
                      side: const BorderSide(color: Color(0xFFD5E7DD)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(rw(16)),
                      ),
                    ),
                    onPressed: openLocationPicker,
                    icon: Icon(Icons.map_outlined, size: rw(18)),
                    label: Text(
                      hasLocation ? 'Change Location' : 'Pick Location',
                      style: TextStyle(
                        fontSize: rf(13),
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
    );
  }

  Widget buildEmptyState(double scale) {
    double rw(double value) => value * scale;
    double rf(double value) => value * scale;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: rw(24)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.remove_shopping_cart_outlined,
              size: rw(64),
              color: const Color(0xFF94A3B8),
            ),
            SizedBox(height: rw(14)),
            Text(
              'No selected items',
              style: TextStyle(
                fontSize: rf(16),
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: rw(8)),
            Text(
              'Please go back and select at least one cart item before scheduling pickup.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: rf(12.5),
                color: const Color(0xFF64748B),
              ),
            ),
            SizedBox(height: rw(16)),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Back to Cart'),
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
      resizeToAvoidBottomInset: true,
      backgroundColor: const Color(0xFFF8FAF9),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : selectedItems.isEmpty
            ? buildEmptyState(scale)
            : ListView(
          padding: EdgeInsets.all(rw(16)),
          children: [
            Row(
              children: [
                InkWell(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: rw(40),
                    height: rw(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F8FA),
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
                    'Schedule Pickup',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: rf(22),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(18)),
            Text(
              'Selected Items',
              style: TextStyle(
                fontSize: rf(16),
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: rw(10)),
            Container(
              padding: EdgeInsets.all(rw(14)),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(rw(18)),
              ),
              child: Column(
                children: selectedItems
                    .map((item) => buildSelectedItem(item, scale))
                    .toList(),
              ),
            ),
            SizedBox(height: rw(14)),
            buildSummaryCard(scale),
            SizedBox(height: rw(18)),
            buildLocationCard(scale),
            SizedBox(height: rw(18)),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: pickDate,
                    child: Container(
                      padding: EdgeInsets.all(rw(14)),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(rw(16)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: rw(17),
                          ),
                          SizedBox(width: rw(8)),
                          Expanded(
                            child: Text(
                              DateFormat('MMM d, yyyy')
                                  .format(selectedDate),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: rf(12)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(width: rw(10)),
                Expanded(
                  child: Container(
                    padding:
                    EdgeInsets.symmetric(horizontal: rw(12)),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(rw(16)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedTimeSlot,
                        isExpanded: true,
                        style: TextStyle(
                          fontSize: rf(12),
                          color: const Color(0xFF1E293B),
                        ),
                        items: timeSlots.map((slot) {
                          return DropdownMenuItem(
                            value: slot,
                            child: Text(
                              slot,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedTimeSlot = value!;
                          });
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: rw(18)),
            Text(
              'Upload Proof Photo',
              style: TextStyle(
                fontSize: rf(12),
                fontWeight: FontWeight.w800,
                color: const Color(0xFF94A3B8),
              ),
            ),
            SizedBox(height: rw(10)),
            buildProofPhotoBox(scale),
            SizedBox(height: rw(22)),
            SizedBox(
              width: double.infinity,
              height: rw(50),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(rw(26)),
                  ),
                ),
                onPressed: goNext,
                child: Text(
                  'Next',
                  style: TextStyle(
                    fontSize: rf(16),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}