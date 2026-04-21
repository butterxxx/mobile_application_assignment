import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'addtocartpage.dart';
import 'services/recyclable_item_service.dart';
import 'services/tflite_service.dart';
import 'utils/app_colors.dart';
import 'widgets/scan/circle_icon_button.dart';
import 'widgets/scan/round_small_button.dart';
import 'widgets/scan/scan_frame.dart';
import 'widgets/scan/value_control_card.dart';

class ScanRecyclePage extends StatefulWidget {
  const ScanRecyclePage({super.key});

  @override
  State<ScanRecyclePage> createState() => _ScanRecyclePageState();
}

class _ScanRecyclePageState extends State<ScanRecyclePage> {
  static const String _imageBucket = 'recycle-item-images';

  final TfliteService _tfliteService = TfliteService();
  final RecyclableItemService _itemService = RecyclableItemService();
  final SupabaseClient _supabase = Supabase.instance.client;

  CameraController? _cameraController;
  Future<void>? _initializeControllerFuture;

  bool _isRearCameraSelected = true;
  bool flashEnabled = false;
  bool _modelReady = false;
  bool _isCapturing = false;
  bool _isAddingToCart = false;
  bool _isSwitchingCamera = false;

  double _minAvailableZoom = 1.0;
  double _maxAvailableZoom = 1.0;
  double _currentZoomLevel = 1.0;
  double _baseZoomLevel = 1.0;

  final DraggableScrollableController _sheetController =
  DraggableScrollableController();
  double _sheetSize = 0.50;

  String? itemName;
  String? categoryName;
  String? recyclabilityText;

  int? detectedItemId;
  int? detectedCategoryId;

  double co2RatePerKg = 0.0;
  double estimatedWeight = 0.0;
  int quantity = 1;
  String? scanErrorMessage;

  XFile? _capturedImageFile;

  bool get hasDetectedItem => itemName != null && itemName!.trim().isNotEmpty;
  double get totalWeight => estimatedWeight * quantity;
  double get totalCo2Saved => totalWeight * co2RatePerKg;

  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _quantityController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initModel();

    _sheetController.addListener(() {
      if (!mounted) return;
      setState(() {
        _sheetSize = _sheetController.size;
      });
    });

    _weightController.text = estimatedWeight.toStringAsFixed(3);
    _quantityController.text = quantity.toString();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _sheetController.dispose();
    _tfliteService.dispose();
    _weightController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  double _roundTo3Decimals(double value) {
    return double.parse(value.toStringAsFixed(3));
  }

  Future<void> _initModel() async {
    try {
      await _tfliteService.loadModel(
        modelAssetPath: 'assets/models/model_unquant.tflite',
        labelsAssetPath: 'assets/models/labels.txt',
      );

      if (!mounted) return;
      setState(() {
        _modelReady = true;
      });
    } catch (e) {
      _showSnackBar('Model load failed: $e');
    }
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _showSnackBar('No camera found on this device.');
        return;
      }

      final CameraDescription selectedCamera = _isRearCameraSelected
          ? cameras.firstWhere(
            (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      )
          : cameras.firstWhere(
            (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        selectedCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      _cameraController = controller;
      _initializeControllerFuture = controller.initialize();
      await _initializeControllerFuture;

      _minAvailableZoom = await controller.getMinZoomLevel();
      _maxAvailableZoom = await controller.getMaxZoomLevel();
      _currentZoomLevel = _minAvailableZoom;
      _baseZoomLevel = _currentZoomLevel;

      await controller.setZoomLevel(_currentZoomLevel);

      if (!mounted) return;
      setState(() {});
    } catch (e) {
      _showSnackBar('Camera initialization failed: $e');
    }
  }

  void _resetDetectedState({
    String? errorMessage,
    bool clearCapturedImage = true,
  }) {
    if (!mounted) return;

    setState(() {
      scanErrorMessage = errorMessage;
      itemName = null;
      categoryName = null;
      recyclabilityText = null;
      detectedItemId = null;
      detectedCategoryId = null;
      estimatedWeight = 0.0;
      co2RatePerKg = 0.0;
      quantity = 1;

      if (clearCapturedImage) {
        _capturedImageFile = null;
      }
    });

    _weightController.text = '0.000';
    _quantityController.text = '1';
  }

  Future<Map<String, String>> _uploadCapturedImage({
    required String userId,
    required XFile imageFile,
  }) async {
    final file = File(imageFile.path);

    if (!file.existsSync()) {
      throw Exception('Captured image file not found.');
    }

    final extension = p.extension(imageFile.path).toLowerCase();
    final fileName =
        '${DateTime.now().millisecondsSinceEpoch}${extension.isNotEmpty ? extension : '.jpg'}';
    final storagePath = '$userId/$fileName';

    await _supabase.storage.from(_imageBucket).upload(
      storagePath,
      file,
      fileOptions: const FileOptions(upsert: false),
    );

    final imageUrl = _supabase.storage.from(_imageBucket).getPublicUrl(storagePath);

    return {
      'storage_path': storagePath,
      'image_url': imageUrl,
    };
  }

  Future<void> _captureImage() async {
    if (_cameraController == null || _initializeControllerFuture == null) {
      return;
    }

    if (!_modelReady) {
      _resetDetectedState(
        errorMessage: 'Model is still loading. Please wait.',
      );
      return;
    }

    if (_isCapturing || _isSwitchingCamera) return;

    try {
      _resetDetectedState(clearCapturedImage: true);

      setState(() {
        _isCapturing = true;
        scanErrorMessage = null;
      });

      await _initializeControllerFuture;
      final XFile file = await _cameraController!.takePicture();

      if (!mounted) return;
      setState(() {
        _capturedImageFile = file;
      });

      final prediction = await _tfliteService.runModelOnImage(file.path);

      if (prediction == null) {
        _resetDetectedState(
          errorMessage:
          'Unable to detect whether this item is recyclable. Please try again.',
        );
        return;
      }

      final String predictedLabel = prediction.label;
      final double confidence = prediction.confidence;

      const double minConfidence = 0.80;

      if (confidence < minConfidence) {
        _resetDetectedState(
          errorMessage:
          'This scanned item could not be confidently identified as a recyclable item.',
        );
        return;
      }

      final data = await _itemService.getItemByPredictedLabel(predictedLabel);

      if (data == null) {
        _resetDetectedState(
          errorMessage:
          'This scanned item is not recognized as a recyclable item in the system.',
        );
        return;
      }

      final defaultWeight =
      ((data['default_estimated_weight_kg'] ?? 0.0) as num).toDouble();

      if (!mounted) return;
      setState(() {
        scanErrorMessage = null;

        detectedItemId = (data['item_id'] as num?)?.toInt();
        detectedCategoryId =
            ((data['category_id'] ?? data['recycle_categories']?['category_id'])
            as num?)
                ?.toInt();

        itemName = (data['item_name'] ?? predictedLabel).toString();
        categoryName =
            (data['recycle_categories']?['category_name'] ?? '').toString();

        recyclabilityText =
            (data['recyclable_status'] ?? 'Recyclable').toString().toUpperCase();

        estimatedWeight = _roundTo3Decimals(
          defaultWeight <= 0 ? 0.001 : defaultWeight.clamp(0.001, 99.0),
        );

        co2RatePerKg = ((data['co2_factor_per_kg'] ?? 0.0) as num).toDouble();

        quantity = 1;
      });

      _weightController.text = estimatedWeight.toStringAsFixed(3);
      _quantityController.text = quantity.toString();

      _showSnackBar(
        'Detected: $predictedLabel (${(confidence * 100).toStringAsFixed(1)}%)',
      );
    } catch (e) {
      _resetDetectedState(
        errorMessage:
        'Capture failed. Unable to verify whether this item is recyclable.',
      );
      _showSnackBar('Capture failed: $e');
    } finally {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
      });
    }
  }

  Future<void> _addToRecycleCart() async {
    if (!hasDetectedItem) return;

    if (_capturedImageFile == null) {
      _showSnackBar('Please capture an image before adding to cart.');
      return;
    }

    if (_isAddingToCart) return;

    try {
      setState(() {
        _isAddingToCart = true;
      });

      final user = _supabase.auth.currentUser;
      if (user == null) {
        throw Exception('User not logged in.');
      }

      final uploadResult = await _uploadCapturedImage(
        userId: user.id,
        imageFile: _capturedImageFile!,
      );

      final double finalWeight = _roundTo3Decimals(estimatedWeight.clamp(0.001, 99.0));
      final int finalQuantity = quantity.clamp(1, 999);
      final double singleItemCo2Reduction =
      _roundTo3Decimals(finalWeight * co2RatePerKg);

      await _supabase.from('cart').insert({
        'user_id': user.id,
        'item_id': detectedItemId,
        'category_id': detectedCategoryId,
        'item_name': itemName,
        'category': categoryName,
        'weight': finalWeight,
        'quantity': finalQuantity,
        'co2_reduction': singleItemCo2Reduction,
        'is_selected': true,
        'status': 0,
        'image_url': uploadResult['image_url'],
        'storage_path': uploadResult['storage_path'],
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': null,
      });

      _showSnackBar('$itemName added to recycle cart successfully.');

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const AddToCartPage(),
        ),
      );

      _resetDetectedState();
    } catch (e) {
      _showSnackBar('Failed to add item to recycle cart: $e');
    } finally {
      if (!mounted) return;
      setState(() {
        _isAddingToCart = false;
      });
    }
  }

  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    try {
      flashEnabled = !flashEnabled;
      await _cameraController!.setFlashMode(
        flashEnabled ? FlashMode.torch : FlashMode.off,
      );

      if (!mounted) return;
      setState(() {});
    } catch (e) {
      flashEnabled = !flashEnabled;
      _showSnackBar('Flash error: $e');
    }
  }

  Future<void> _switchCamera() async {
    if (_isSwitchingCamera) return;

    try {
      setState(() {
        _isSwitchingCamera = true;
      });

      _isRearCameraSelected = !_isRearCameraSelected;
      flashEnabled = false;

      await _cameraController?.dispose();
      _cameraController = null;
      _initializeControllerFuture = null;

      if (!mounted) return;
      setState(() {});

      await _initCamera();
    } catch (e) {
      _showSnackBar('Switch camera failed: $e');
    } finally {
      if (!mounted) return;
      setState(() {
        _isSwitchingCamera = false;
      });
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _baseZoomLevel = _currentZoomLevel;
  }

  Future<void> _handleScaleUpdate(ScaleUpdateDetails details) async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    if (details.pointerCount < 2) return;

    final double newZoom = (_baseZoomLevel * details.scale).clamp(
      _minAvailableZoom,
      _maxAvailableZoom,
    );

    if ((newZoom - _currentZoomLevel).abs() < 0.01) return;

    _currentZoomLevel = newZoom;
    await _cameraController!.setZoomLevel(_currentZoomLevel);

    if (!mounted) return;
    setState(() {});
  }

  void _increaseWeight() {
    if (!hasDetectedItem) return;
    setState(() {
      estimatedWeight = _roundTo3Decimals((estimatedWeight + 0.001).clamp(0.001, 99.0));
      _weightController.text = estimatedWeight.toStringAsFixed(3);
    });
  }

  void _decreaseWeight() {
    if (!hasDetectedItem) return;
    setState(() {
      estimatedWeight = _roundTo3Decimals((estimatedWeight - 0.001).clamp(0.001, 99.0));
      _weightController.text = estimatedWeight.toStringAsFixed(3);
    });
  }

  void _increaseQuantity() {
    if (!hasDetectedItem) return;
    setState(() {
      quantity = (quantity + 1).clamp(1, 999);
      _quantityController.text = quantity.toString();
    });
  }

  void _decreaseQuantity() {
    if (!hasDetectedItem) return;
    setState(() {
      quantity = (quantity - 1).clamp(1, 999);
      _quantityController.text = quantity.toString();
    });
  }

  void _handleWeightChanged(String value) {
    if (!hasDetectedItem) return;
    final parsed = double.tryParse(value);
    if (parsed != null) {
      setState(() {
        estimatedWeight = _roundTo3Decimals(parsed.clamp(0.001, 99.0));
      });
    }
  }

  void _handleWeightSubmitted(String value) {
    final parsed = double.tryParse(value);
    setState(() {
      estimatedWeight = _roundTo3Decimals((parsed ?? 0.001).clamp(0.001, 99.0));
      _weightController.text = estimatedWeight.toStringAsFixed(3);
    });
  }

  void _handleQuantityChanged(String value) {
    if (!hasDetectedItem) return;
    final parsed = int.tryParse(value);
    if (parsed != null) {
      setState(() {
        quantity = parsed.clamp(1, 999);
      });
    }
  }

  void _handleQuantitySubmitted(String value) {
    final parsed = int.tryParse(value);
    setState(() {
      quantity = (parsed ?? 1).clamp(1, 999);
      _quantityController.text = quantity.toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.of(context).padding.top;
    final double screenHeight = MediaQuery.of(context).size.height;

    final double safeSheetSize = _sheetSize.clamp(0.40, 0.78);
    final double sheetTop = screenHeight * (1 - safeSheetSize);

    const double mainButtonSize = 78;
    const double sideButtonSize = 52;
    const double mainInnerSize = 62;

    final double cameraControlsTop = sheetTop - mainButtonSize;

    Widget buildCameraArea() {
      if (_isSwitchingCamera) {
        return Container(
          color: AppColors.black,
          child: const Center(
            child: CircularProgressIndicator(
              color: AppColors.white,
            ),
          ),
        );
      }

      if (_cameraController == null || _initializeControllerFuture == null) {
        return Container(
          color: AppColors.black,
          child: const Center(
            child: CircularProgressIndicator(
              color: AppColors.white,
            ),
          ),
        );
      }

      return FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          final controller = _cameraController;

          if (snapshot.connectionState == ConnectionState.done &&
              !_isSwitchingCamera &&
              controller != null &&
              controller.value.isInitialized &&
              controller.value.previewSize != null) {
            return GestureDetector(
              onScaleStart: _handleScaleStart,
              onScaleUpdate: _handleScaleUpdate,
              child: SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.previewSize!.height,
                    height: controller.value.previewSize!.width,
                    child: CameraPreview(controller),
                  ),
                ),
              ),
            );
          }

          return Container(
            color: AppColors.black,
            child: const Center(
              child: CircularProgressIndicator(
                color: AppColors.white,
              ),
            ),
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: AppColors.black,
      resizeToAvoidBottomInset: false,
      body: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: buildCameraArea(),
                  ),

                  Positioned.fill(
                    child: IgnorePointer(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          22,
                          topInset + 34,
                          22,
                          22,
                        ),
                        child: const ScanFrame(),
                      ),
                    ),
                  ),

                  Positioned(
                    top: topInset + 14,
                    left: 14,
                    child: CircleIconButton(
                      icon: Icons.chevron_left,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ],
              ),
            ),

            Positioned(
              left: 22,
              right: 22,
              top: cameraControlsTop,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleIconButton(
                    icon: flashEnabled ? Icons.flash_on : Icons.flash_off,
                    onTap: (_isSwitchingCamera || _cameraController == null)
                        ? null
                        : _toggleFlash,
                    size: sideButtonSize,
                    iconSize: 24,
                    backgroundColor: Colors.black54,
                    iconColor: AppColors.white,
                  ),
                  GestureDetector(
                    onTap: (_isCapturing || _isSwitchingCamera) ? null : _captureImage,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: (_isCapturing || _isSwitchingCamera) ? 0.7 : 1.0,
                      child: Container(
                        width: mainButtonSize,
                        height: mainButtonSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.white,
                          border: Border.all(
                            color: const Color(0xFF8E8E93),
                            width: 4,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.black.withOpacity(0.15),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: _isCapturing
                              ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: AppColors.scanGreen,
                            ),
                          )
                              : _isSwitchingCamera
                              ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: AppColors.scanGreen,
                            ),
                          )
                              : Container(
                            width: mainInnerSize,
                            height: mainInnerSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.grey.shade100,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  CircleIconButton(
                    icon: Icons.cameraswitch_outlined,
                    onTap: (_isCapturing || _isSwitchingCamera) ? null : _switchCamera,
                    size: sideButtonSize,
                    iconSize: 24,
                    backgroundColor: Colors.black54,
                    iconColor: AppColors.white,
                  ),
                ],
              ),
            ),

            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.50,
              minChildSize: 0.40,
              maxChildSize: 0.78,
              snap: true,
              snapSizes: const [0.40, 0.50, 0.78],
              builder: (context, scrollController) {
                return Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 20,
                        offset: Offset(0, -6),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    controller: scrollController,
                    physics: const ClampingScrollPhysics(),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 5,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDDE3EA),
                              borderRadius: BorderRadius.circular(100),
                            ),
                          ),
                          const SizedBox(height: 28),

                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  hasDetectedItem ? itemName! : 'No item detected yet',
                                  style: const TextStyle(
                                    fontSize: 24,
                                    height: 1.08,
                                    color: AppColors.scanDarkText,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (hasDetectedItem)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.scanLightGreen,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    recyclabilityText ?? '',
                                    style: const TextStyle(
                                      color: AppColors.scanGreen,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          if (hasDetectedItem)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: RichText(
                                text: TextSpan(
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'CATEGORY: ',
                                      style: TextStyle(
                                        color: AppColors.scanOrange,
                                      ),
                                    ),
                                    TextSpan(
                                      text: (categoryName ?? '').toUpperCase(),
                                      style: const TextStyle(
                                        color: AppColors.scanOrange,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),

                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              hasDetectedItem
                                  ? '1 kg recycled item ≈ ${co2RatePerKg.toStringAsFixed(1)} kg CO₂ saved'
                                  : 'Capture an item to view recycling details.',
                              style: const TextStyle(
                                color: AppColors.mutedText,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),

                          if (scanErrorMessage != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.red.shade200),
                              ),
                              child: Text(
                                scanErrorMessage!,
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          Row(
                            children: [
                              Expanded(
                                child: ValueControlCard(
                                  title: 'WEIGHT (KG)',
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      RoundSmallButton(
                                        icon: Icons.remove,
                                        onTap: _decreaseWeight,
                                      ),
                                      Expanded(
                                        child: Center(
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 58,
                                                child: TextField(
                                                  controller: _weightController,
                                                  enabled: hasDetectedItem,
                                                  keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                  ),
                                                  inputFormatters: [
                                                    FilteringTextInputFormatter.allow(
                                                      RegExp(r'^\d{0,2}(\.\d{0,3})?$'),
                                                    ),
                                                  ],
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppColors.scanDarkText,
                                                  ),
                                                  decoration: const InputDecoration(
                                                    isDense: true,
                                                    border: InputBorder.none,
                                                    contentPadding: EdgeInsets.zero,
                                                  ),
                                                  onChanged: _handleWeightChanged,
                                                  onSubmitted: _handleWeightSubmitted,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                'kg',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.mutedText,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      RoundSmallButton(
                                        icon: Icons.add,
                                        onTap: _increaseWeight,
                                        isGreen: true,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: ValueControlCard(
                                  title: 'QUANTITY',
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      RoundSmallButton(
                                        icon: Icons.remove,
                                        onTap: _decreaseQuantity,
                                      ),
                                      Expanded(
                                        child: Center(
                                          child: SizedBox(
                                            width: 50,
                                            child: TextField(
                                              controller: _quantityController,
                                              enabled: hasDetectedItem,
                                              keyboardType: TextInputType.number,
                                              inputFormatters: [
                                                FilteringTextInputFormatter.digitsOnly,
                                                LengthLimitingTextInputFormatter(3),
                                              ],
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.scanDarkText,
                                              ),
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                border: InputBorder.none,
                                                contentPadding: EdgeInsets.zero,
                                              ),
                                              onChanged: _handleQuantityChanged,
                                              onSubmitted: _handleQuantitySubmitted,
                                            ),
                                          ),
                                        ),
                                      ),
                                      RoundSmallButton(
                                        icon: Icons.add,
                                        onTap: _increaseQuantity,
                                        isGreen: true,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                            decoration: BoxDecoration(
                              color: AppColors.scanLightGreen,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.impactBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Icon(
                                  Icons.eco_outlined,
                                  color: AppColors.scanGreen,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'IMPACT EARNED',
                                        style: TextStyle(
                                          color: AppColors.impactLabel,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Total CO₂ Saved: ${hasDetectedItem ? totalCo2Saved.toStringAsFixed(2) : '0.00'} kg',
                                        style: const TextStyle(
                                          color: AppColors.scanGreen,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          SizedBox(
                            width: double.infinity,
                            height: 58,
                            child: ElevatedButton(
                              onPressed: (hasDetectedItem && !_isAddingToCart)
                                  ? _addToRecycleCart
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: hasDetectedItem
                                    ? AppColors.scanGreen
                                    : Colors.grey.shade300,
                                foregroundColor: hasDetectedItem
                                    ? AppColors.white
                                    : Colors.grey.shade600,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: _isAddingToCart
                                  ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.white,
                                ),
                              )
                                  : const Text(
                                'Add to Recycle Cart',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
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
            ),
          ],
        ),
      ),
    );
  }
}