import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class ScanRecyclePage extends StatefulWidget {
  const ScanRecyclePage({
    super.key,
  });

  @override
  State<ScanRecyclePage> createState() => _ScanRecyclePageState();
}

class _ScanRecyclePageState extends State<ScanRecyclePage> {
  /*START CAMERA*/
  CameraController? _cameraController;
  Future<void>? _initializeControllerFuture;
  bool _isRearCameraSelected = true;
  bool flashEnabled = false;

  final DraggableScrollableController _sheetController = DraggableScrollableController();
  double _sheetSize = 0.50;

  // Mock detected result
  String itemName = 'PET Plastic Bottle';
  String categoryName = 'PLASTIC';
  String recyclabilityText = 'HIGH RECYCLABILITY';

  // You can replace this with model/database values later
  double co2RatePerKg = 1.5; // 1kg recycled plastic ≈ 1.5kg CO2 saved
  double estimatedWeight = 0.02;
  int quantity = 1;

  double get totalWeight => estimatedWeight * quantity;
  double get totalCo2Saved => totalWeight * co2RatePerKg;

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    _initCamera();

    _sheetController.addListener(() {
      if(!mounted) return;
      setState(() {
        _sheetSize = _sheetController.size;
      });
    });
  }

  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    final CameraDescription selectedCamera = _isRearCameraSelected
        ? cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    )
        : cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _cameraController = CameraController(
      selectedCamera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    _initializeControllerFuture = _cameraController!.initialize();

    if(mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    // TODO: implement dispose
    _cameraController?.dispose();
    _sheetController.dispose();
    super.dispose();
  }
  /*END CAMERA*/

  void _increaseWeight() {
    setState(() {
      estimatedWeight = (estimatedWeight + 0.01).clamp(0.01, 10.0);
    });
  }

  void _decreaseWeight() {
    setState(() {
      estimatedWeight = (estimatedWeight - 0.01).clamp(0.01, 10.0);
    });
  }

  void _increaseQuantity() {
    setState(() {
      quantity = (quantity + 1).clamp(1, 99);
    });
  }

  void _decreaseQuantity() {
    setState(() {
      quantity = (quantity - 1).clamp(1, 99);
    });
  }

  Future<void> _toggleFlash() async {
    if(_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    try {
      flashEnabled = !flashEnabled;
      await _cameraController!.setFlashMode(
        flashEnabled ? FlashMode.torch : FlashMode.off,
      );
      if(mounted) setState(() {});
    } catch (e) {
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Start camera flash error : $e')),
        );
      }
    }
  }

  Future<void> _switchCamera() async {
    try {
      _isRearCameraSelected = !_isRearCameraSelected;

      await _cameraController?.dispose();
      _cameraController = null;
      _initializeControllerFuture = null;

      if(mounted) {
        setState(() {});
      }

      await _initCamera();
    } catch (e) {
      if(!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Switch camera failed: $e')),
      );
    }
  }

  void _openGallery() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Open gallery action')),
    );
  }

  Future<void> _captureImage() async {
    if(_cameraController == null || _initializeControllerFuture == null) {
      return;
    }

    try {
      await _initializeControllerFuture;
      final XFile file = await _cameraController!.takePicture();

      if(!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Captured : ${file.path}')),
      );
      // 下一步你再接:
      // 1. TFLite inference
      // 2. 拿 prediction label
      // 3. 查 Supabase item
      // 4. 更新 itemName/categoryName/co2RatePerKg
    } catch (e) {
      if(!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Capture failed : $e')),
      );
    }
  }

  void _addToRecycleCart() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$itemName added to recycle cart '
              '(Qty: $quantity, Weight: ${totalWeight.toStringAsFixed(2)} kg)',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color green = Color(0xFF0AA36C);
    const Color lightGreen = Color(0xFFE8F8F1);
    const Color orange = Color(0xFFF49B45);
    const Color darkText = Color(0xFF1F2937);
    const Color mutedText = Color(0xFF94A3B8);

    final double topInset = MediaQuery.of(context).padding.top;
    final double screenHeight = MediaQuery.of(context).size.height;
    final double sheetTop = screenHeight * (1 - _sheetSize);

    final double controlScale =
    (1.18 - ((_sheetSize - 0.40) / (0.78 - 0.40)) * 0.28)
        .clamp(0.90, 1.18);

    final double mainButtonSize = 78 * controlScale;
    final double sideButtonSize = 52 * controlScale;
    final double mainInnerSize = 62 * controlScale;
    final double cameraControlsTop = sheetTop - (mainButtonSize / 2);

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: Stack(
                children: [
                  if (_cameraController == null ||
                      _initializeControllerFuture == null)
                    Container(
                      color: Colors.black,
                      child: const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    )
                  else
                    FutureBuilder<void>(
                      future: _initializeControllerFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.done &&
                            _cameraController != null &&
                            _cameraController!.value.isInitialized) {
                          return SizedBox.expand(
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width:
                                _cameraController!.value.previewSize!.height,
                                height:
                                _cameraController!.value.previewSize!.width,
                                child: CameraPreview(_cameraController!),
                              ),
                            ),
                          );
                        }

                        return Container(
                          color: Colors.black,
                          child: const Center(
                            child:
                            CircularProgressIndicator(color: Colors.white),
                          ),
                        );
                      },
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
                        child: const _ScanFrame(),
                      ),
                    ),
                  ),

                  Positioned(
                    top: topInset + 14,
                    left: 14,
                    child: _CircleIconButton(
                      icon: Icons.chevron_left,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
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
                    color: Colors.white,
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
                                  itemName,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    height: 1.08,
                                    color: darkText,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: lightGreen,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  recyclabilityText,
                                  style: const TextStyle(
                                    color: green,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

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
                                    style: TextStyle(color: orange),
                                  ),
                                  TextSpan(
                                    text: categoryName,
                                    style: const TextStyle(color: orange),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '1 kg recycled plastic ≈ ${co2RatePerKg.toStringAsFixed(1)} kg CO₂ saved',
                              style: const TextStyle(
                                color: mutedText,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),

                          Row(
                            children: [
                              Expanded(
                                child: _ValueControlCard(
                                  title: 'EST. WEIGHT (KG)',
                                  child: Row(
                                    children: [
                                      _RoundSmallButton(
                                        icon: Icons.remove,
                                        onTap: _decreaseWeight,
                                      ),
                                      Expanded(
                                        child: Center(
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                estimatedWeight
                                                    .toStringAsFixed(2),
                                                style: const TextStyle(
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w800,
                                                  color: darkText,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Text(
                                                'kg',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: mutedText,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      _RoundSmallButton(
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
                                child: _ValueControlCard(
                                  title: 'QUANTITY',
                                  child: Row(
                                    children: [
                                      _RoundSmallButton(
                                        icon: Icons.remove,
                                        onTap: _decreaseQuantity,
                                      ),
                                      Expanded(
                                        child: Center(
                                          child: Text(
                                            '$quantity',
                                            style: const TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
                                              color: darkText,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _RoundSmallButton(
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
                              color: lightGreen,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFB8E7D0),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.eco_outlined,
                                  color: green,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'IMPACT EARNED',
                                        style: TextStyle(
                                          color: Color(0xFF8AA495),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Total CO₂ Saved:\n${totalCo2Saved.toStringAsFixed(2)} kg',
                                        style: const TextStyle(
                                          color: green,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          height: 1.15,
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
                              onPressed: _addToRecycleCart,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: green,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: const Text(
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

            Positioned(
              left: 22,
              right: 22,
              top: cameraControlsTop,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _CircleIconButton(
                    icon: flashEnabled ? Icons.flash_on : Icons.flash_off,
                    onTap: _toggleFlash,
                    size: sideButtonSize,
                    iconSize: 24 * controlScale,
                    backgroundColor: Colors.black.withOpacity(0.38),
                    iconColor: Colors.white,
                  ),
                  GestureDetector(
                    onTap: _captureImage,
                    child: Container(
                      width: mainButtonSize,
                      height: mainButtonSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(
                          color: const Color(0xFF8E8E93),
                          width: 4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.15),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Container(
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
                  _CircleIconButton(
                    icon: Icons.cameraswitch_outlined,
                    onTap: _switchCamera,
                    size: sideButtonSize,
                    iconSize: 24 * controlScale,
                    backgroundColor: Colors.black.withOpacity(0.38),
                    iconColor: Colors.white,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ValueControlCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _ValueControlCard({
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    const Color mutedText = Color(0xFF94A3B8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: mutedText,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(width: 4),
            if (title.contains('WEIGHT'))
              const Icon(
                Icons.help_outline_rounded,
                size: 14,
                color: mutedText,
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: child,
        ),
      ],
    );
  }
}

class _RoundSmallButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool isGreen;

  const _RoundSmallButton({
    required this.icon,
    required this.onTap,
    this.isGreen = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg =
    isGreen ? const Color(0xFF0AA36C) : const Color(0xFFF3F5F7);
    final Color fg = isGreen ? Colors.white : const Color(0xFF6B7280);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
        ),
        child: Icon(icon, size: 20, color: fg),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final Color backgroundColor;
  final Color iconColor;

  const _CircleIconButton({
    required this.icon,
    required this.onTap,
    this.size = 40,
    this.iconSize = 22,
    this.backgroundColor = const Color(0x66000000),
    this.iconColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: iconSize, color: iconColor),
        ),
      ),
    );
  }
}

class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _ScanFramePainter(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const Color frameColor = Colors.white;
    const double cornerLength = 22;
    const double strokeWidth = 4;
    const double radius = 18;

    final Paint borderPaint = Paint()
      ..color = Colors.white.withOpacity(0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final RRect border = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(radius),
    );
    canvas.drawRRect(border, borderPaint);

    final Paint cornerPaint = Paint()
      ..color = frameColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawLine(
      const Offset(0, cornerLength),
      const Offset(0, 0),
      cornerPaint,
    );
    canvas.drawLine(
      const Offset(0, 0),
      const Offset(cornerLength, 0),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(size.width - cornerLength, 0),
      Offset(size.width, 0),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(size.width, 0),
      Offset(size.width, cornerLength),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(0, size.height - cornerLength),
      Offset(0, size.height),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(cornerLength, size.height),
      cornerPaint,
    );

    canvas.drawLine(
      Offset(size.width - cornerLength, size.height),
      Offset(size.width, size.height),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(size.width, size.height - cornerLength),
      Offset(size.width, size.height),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}