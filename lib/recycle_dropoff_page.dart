import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models/cart_item_model.dart';
import 'nearby_recycle_map_page.dart';
import 'utils/app_colors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class RecycleDropOffPage extends StatefulWidget {
  final List<CartItemModel> selectedItems;

  const RecycleDropOffPage({
    super.key,
    required this.selectedItems,
  });

  @override
  State<RecycleDropOffPage> createState() => _RecycleDropOffPageState();
}

class _RecycleDropOffPageState extends State<RecycleDropOffPage> {
  final SupabaseClient _supabase  = Supabase.instance.client;
  bool _isSubmitting = false;
  final ImagePicker _imagePicker = ImagePicker();
  final MapController _mapController = MapController();

  XFile? _proofImage;

  String? _locationName;
  String? _locationAddress;
  double? _latitude;
  double? _longitude;

  List<CartItemModel> get selectedItems => widget.selectedItems;

  double get totalWeight {
    double total = 0;
    for (final item in selectedItems) {
      total += item.weight * item.quantity;
    }
    return total;
  }

  double get totalCo2Reduction {
    double total = 0;
    for (final item in selectedItems) {
      total += item.co2Reduction * item.quantity;
    }
    return total;
  }

  int get totalCategories => selectedItems.map((e) => e.category).toSet().length;

  void _showSnackBar(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickProofFromGallery() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (picked == null) return;

      setState(() {
        _proofImage = picked;
      });
    } catch (e) {
      _showSnackBar('Failed to select image: $e');
    }
  }

  Future<void> _openNearbyRecycleMap() async {
    try {
      final selectedCategories = selectedItems
          .map((e) => e.category.toLowerCase().trim())
          .toSet()
          .toList();

      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NearbyRecycleMapPage(
            selectionMode: true,
            initialSelectedCategories: selectedCategories,
            autoRecommendNearest: true,
          ),
        ),
      );

      if (result == null) return;

      if (result is Map<String, dynamic>) {
        final String newLocationName =
        (result['name'] ?? result['point_name'] ?? 'Selected Location')
            .toString();

        final String newLocationAddress =
        (result['address'] ?? result['full_address'] ?? '').toString();

        final latRaw = result['latitude'] ?? result['lat'];
        final lngRaw = result['longitude'] ?? result['lng'];

        final double? newLatitude =
        latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');

        final double? newLongitude =
        lngRaw is num ? lngRaw.toDouble() : double.tryParse('$lngRaw');

        if (newLatitude == null || newLongitude == null) {
          _showSnackBar('Selected location does not contain valid coordinates.');
          return;
        }

        if (!mounted) return;
        setState(() {
          _locationName = newLocationName;
          _locationAddress = newLocationAddress;
          _latitude = newLatitude;
          _longitude = newLongitude;
        });

        _mapController.move(
          LatLng(newLatitude, newLongitude),
          16,
        );
      }
    } catch (e) {
      _showSnackBar('Failed to open recycle map: $e');
    }
  }

  Future<void> _openGoogleMapsNavigation() async {
    if (_latitude == null || _longitude == null) {
      _showSnackBar('Please choose a drop-off location first.');
      return;
    }

    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$_latitude,$_longitude&travelmode=driving',
    );

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        _showSnackBar('Unable to open Google Maps.');
      }
    } catch (e) {
      _showSnackBar('Failed to open navigation: $e');
    }
  }

  Future<void> _confirmDropOff() async {
    if (_latitude == null || _longitude == null) {
      _showSnackBar('Please select a drop-off location.');
      return;
    }

    if (_proofImage == null) {
      _showSnackBar('Please upload a proof photo.');
      return;
    }

    if (_isSubmitting) return;

    try {
      setState(() {
        _isSubmitting = true;
      });

      final user = _supabase.auth.currentUser;
      if (user == null) {
        throw Exception('User not logged in');
      }

      final cartIds = selectedItems.map((e) => e.cartId).toList();

      if (cartIds.isEmpty) {
        throw Exception('No selected cart items found.');
      }

      // 1. Upload proof photo
      final uploadResult = await _uploadDropoffImage(File(_proofImage!.path));

      if (uploadResult == null) {
        throw Exception('Proof photo upload failed.');
      }

      final proofPhotoUrl = uploadResult['url'];
      final storagePath = uploadResult['path'];

      // 2. Insert dropoff main record
      final dropoffRecord = await _supabase
          .from('dropoff')
          .insert({
        'user_id': user.id,
        'location_name': _locationName,
        'location_address': _locationAddress ?? '',
        'dropoff_date': DateTime.now().toIso8601String().split('T').first,
        'status': 'Completed',
        'proof_photo_url': proofPhotoUrl,
        'total_weight': totalWeight,
        'total_co2_reduction': totalCo2Reduction,
        'latitude': _latitude,
        'longitude': _longitude,
        // add this only if you created this column in table
        'storage_path': storagePath,
      })
          .select()
          .single();

      final dropoffId = dropoffRecord['id'];

      // 3. Insert dropoff items
      final dropoffItems = selectedItems.map((item) {
        return {
          'dropoff_id': dropoffId,
          'cart_id': item.cartId,
          'item_name': item.itemName,
          'category': item.category,
          'quantity': item.quantity,
          'weight': item.weight,
          'co2_reduction': item.co2Reduction,
        };
      }).toList();

      await _supabase.from('dropoff_items').insert(dropoffItems);

      // 4. Update cart items to completed
      await _supabase
          .from('cart')
          .update({
        'status': 2,
      })
          .inFilter('cart_id', cartIds);

      // 5. Update user profile total CO2 reduction
      final profile = await _supabase
          .from('profiles')
          .select('co2reduction')
          .eq('id', user.id)
          .maybeSingle();

      final currentCo2 = profile == null
          ? 0.0
          : ((profile['co2reduction'] ?? 0) as num).toDouble();

      final updatedCo2 = currentCo2 + totalCo2Reduction;

      await _supabase
          .from('profiles')
          .update({
        'co2reduction': updatedCo2,
      })
          .eq('id', user.id);

      if (!mounted) return;

      _showSnackBar('Drop-off completed successfully!');

      Navigator.pop(context, {
        'status_updated': true,
        'dropoff_id': dropoffId,
        'co2_added': totalCo2Reduction,
      });
    } catch (e) {
      _showSnackBar('Failed to confirm drop-off: $e');
    } finally {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
    }
  }

  Future<Map<String, String>?> _uploadDropoffImage(File file) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw Exception('User not logged in');

      final fileExt = file.path.split('.').last;
      final fileName =
          'dropoff_${DateTime.now().millisecondsSinceEpoch}.$fileExt';

      final filePath = '${user.id}/$fileName';

      await _supabase.storage
          .from('dropoff-images')
          .upload(filePath, file);

      final signedUrl = await _supabase.storage
          .from('dropoff-images')
          .createSignedUrl(filePath, 60 * 60 * 24 * 7);

      return {
        'url': signedUrl,
        'path': filePath,
      };
    } catch (e) {
      _showSnackBar('Upload failed: $e');
      return null;
    }
  }

  Widget _buildSelectedItemsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.eco_outlined,
                color: AppColors.primaryGreen,
                size: 18,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Selected Items',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
              Text(
                '$totalCategories CATEGORIES',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.summaryLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(selectedItems.length, (index) {
            final item = selectedItems[index];
            final itemTotalWeight = item.weight * item.quantity;

            return Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.imageCardBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                          ? Image.network(
                        item.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) {
                          return const Icon(
                            Icons.recycling,
                            color: AppColors.primaryGreen,
                            size: 22,
                          );
                        },
                      )
                          : const Icon(
                        Icons.recycling,
                        color: AppColors.primaryGreen,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.itemName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'approx. ${itemTotalWeight.toStringAsFixed(1)} kg',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textGrey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'x${item.quantity}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
                if (index != selectedItems.length - 1) ...[
                  const SizedBox(height: 10),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.borderLight,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          }),
          const SizedBox(height: 12),
          Divider(
            height: 1,
            thickness: 1,
            color: AppColors.borderLight,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL WEIGHT',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.summaryLabel,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${totalWeight.toStringAsFixed(1)} kg',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'CO2 REDUCTION',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.summaryLabel,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${totalCo2Reduction.toStringAsFixed(1)} kg',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    final hasLocation = _latitude != null && _longitude != null;

    final LatLng mapCenter = hasLocation
        ? LatLng(_latitude!, _longitude!)
        : const LatLng(5.4164, 100.3327); // default center

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Drop-Off Location',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          decoration: BoxDecoration(
            color: const Color(0xFFA5D6A7),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: ElevatedButton(
                  onPressed: _openNearbyRecycleMap,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.white,
                    foregroundColor: AppColors.textDark,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text(
                    'Find Location →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: double.infinity,
                  height: 130,
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: mapCenter,
                      initialZoom: hasLocation ? 16 : 12,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.drag |
                        InteractiveFlag.pinchZoom |
                        InteractiveFlag.doubleTapZoom,
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.recycling_assistant_app',
                      ),
                      if (hasLocation)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(_latitude!, _longitude!),
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_on,
                                color: Colors.red,
                                size: 36,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryGreen,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on,
                        color: AppColors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: hasLocation
                          ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (_locationName == null || _locationName!.trim().isEmpty)
                                ? 'Selected Drop-Off Point'
                                : _locationName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (_locationAddress == null || _locationAddress!.trim().isEmpty)
                                ? '${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}'
                                : _locationAddress!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textGrey,
                            ),
                          ),
                        ],
                      )
                          : const Text(
                        'No drop-off location selected yet',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textGrey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: hasLocation ? _openGoogleMapsNavigation : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: AppColors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: const Text(
                        'Navigate',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProofPhotoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Text(
              'Upload Proof Photo',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            SizedBox(width: 8),
            Text(
              'REQUIRED',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryGreen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: _pickProofFromGallery,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: _proofImage == null
                ? Column(
              children: const [
                Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.primaryGreen,
                  size: 26,
                ),
                SizedBox(height: 8),
                Text(
                  'GALLERY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textGrey,
                  ),
                ),
              ],
            )
                : ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(_proofImage!.path),
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(Icons.arrow_back_ios_new, size: 18),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Recycle Drop-Off',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSelectedItemsCard(),
                    const SizedBox(height: 14),
                    _buildLocationCard(),
                    const SizedBox(height: 14),
                    _buildProofPhotoSection(),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _confirmDropOff,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          foregroundColor: AppColors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                            : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(
                              Icons.check_circle_outline,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Confirm Drop-off',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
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