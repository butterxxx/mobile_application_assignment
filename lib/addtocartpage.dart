import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/cart_item_model.dart';
import 'schedulepickuppage.dart';
import 'utils/app_colors.dart';
import 'widgets/cart/cart_header.dart';
import 'widgets/cart/cart_item_card.dart';
import 'widgets/cart/cart_bottom_summary.dart';
import 'widgets/cart/cart_empty_state.dart';
import 'recycle_dropoff_page.dart';

class AddToCartPage extends StatefulWidget {
  const AddToCartPage({super.key});

  @override
  State<AddToCartPage> createState() => _AddToCartPageState();
}

class _AddToCartPageState extends State<AddToCartPage> {
  final supabase = Supabase.instance.client;
  final DraggableScrollableController _bottomSheetController =
  DraggableScrollableController();

  List<CartItemModel> cartItems = [];
  bool isLoading = true;
  bool isEditMode = false;
  double _bottomSheetSize = 0.24;

  @override
  void initState() {
    super.initState();
    fetchCartItems();

    _bottomSheetController.addListener(() {
      if (!mounted) return;
      setState(() {
        _bottomSheetSize = _bottomSheetController.size;
      });
    });
  }

  List<CartItemModel> get selectedItems =>
      cartItems.where((item) => item.isSelected).toList();

  bool get hasSelectedItems => selectedItems.isNotEmpty;

  double get totalWeight =>
      selectedItems.fold(0, (sum, item) => sum + (item.weight * item.quantity));

  double get totalCo2Reduction => selectedItems.fold(
    0,
        (sum, item) => sum + (item.co2Reduction * item.quantity),
  );

  bool get isAllSelected =>
      cartItems.isNotEmpty && cartItems.every((item) => item.isSelected);

  bool get showBottomButtons => _bottomSheetSize > 0.18;

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _localNowIso() {
    return DateTime.now().toIso8601String();
  }

  double _roundTo3Decimals(double value) {
    return double.parse(value.toStringAsFixed(3));
  }

  double _recalculateUnitCo2({
    required CartItemModel item,
    required double newWeight,
  }) {
    if (item.weight <= 0) return item.co2Reduction;
    final co2PerKg = item.co2Reduction / item.weight;
    return _roundTo3Decimals(co2PerKg * newWeight);
  }

  Future<void> fetchCartItems() async {
    try {
      if (mounted) {
        setState(() => isLoading = true);
      }

      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        setState(() {
          cartItems = [];
          isLoading = false;
        });
        return;
      }

      final response = await supabase
          .from('cart')
          .select()
          .eq('user_id', user.id)
          .eq('status', 0)
          .order('created_at', ascending: false);

      final data = (response as List)
          .map((e) => CartItemModel.fromJson(e))
          .toList();

      if (!mounted) return;
      setState(() => cartItems = data);
    } catch (e) {
      _showSnackBar('Failed to fetch cart items: $e');
    } finally {
      if (!mounted) return;
      setState(() => isLoading = false);
    }
  }

  Future<void> updateQuantity(CartItemModel item, int newQuantity) async {
    if (newQuantity < 1 || newQuantity > 999) return;

    try {
      await supabase
          .from('cart')
          .update({
        'quantity': newQuantity,
        'updated_at': _localNowIso(),
      })
          .eq('cart_id', item.cartId);

      if (!mounted) return;
      setState(() {
        cartItems = cartItems.map((e) {
          if (e.cartId == item.cartId) {
            return e.copyWith(quantity: newQuantity);
          }
          return e;
        }).toList();
      });
    } catch (e) {
      _showSnackBar('Failed to update quantity: $e');
    }
  }

  Future<void> updateWeight(CartItemModel item, double newWeight) async {
    if (newWeight <= 0 || newWeight > 99) return;

    try {
      final roundedWeight = _roundTo3Decimals(newWeight);
      final updatedUnitCo2 = _recalculateUnitCo2(
        item: item,
        newWeight: roundedWeight,
      );

      await supabase
          .from('cart')
          .update({
        'weight': roundedWeight,
        'co2_reduction': updatedUnitCo2,
        'updated_at': _localNowIso(),
      })
          .eq('cart_id', item.cartId);

      if (!mounted) return;
      setState(() {
        cartItems = cartItems.map((e) {
          if (e.cartId == item.cartId) {
            return e.copyWith(
              weight: roundedWeight,
              co2Reduction: updatedUnitCo2,
            );
          }
          return e;
        }).toList();
      });
    } catch (e) {
      _showSnackBar('Failed to update weight: $e');
    }
  }

  Future<void> toggleSelected(CartItemModel item, bool value) async {
    try {
      await supabase
          .from('cart')
          .update({
        'is_selected': value,
        'updated_at': _localNowIso(),
      })
          .eq('cart_id', item.cartId);

      if (!mounted) return;
      setState(() {
        cartItems = cartItems.map((e) {
          return e.cartId == item.cartId
              ? e.copyWith(isSelected: value)
              : e;
        }).toList();
      });
    } catch (e) {
      _showSnackBar('Failed to update selection: $e');
    }
  }

  Future<void> toggleSelectAll(bool value) async {
    final ids = cartItems.map((e) => e.cartId).toList();
    if (ids.isEmpty) return;

    try {
      await supabase
          .from('cart')
          .update({
        'is_selected': value,
        'updated_at': _localNowIso(),
      })
          .inFilter('cart_id', ids);

      if (!mounted) return;
      setState(() {
        cartItems = cartItems.map((e) => e.copyWith(isSelected: value)).toList();
      });
    } catch (e) {
      _showSnackBar('Failed to update select all: $e');
    }
  }

  Future<void> deleteSelectedItems() async {
    final ids = cartItems
        .where((item) => item.isSelected)
        .map((item) => item.cartId)
        .toList();

    if (ids.isEmpty) {
      _showSnackBar('Please select at least one item to delete.');
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete selected items?'),
          content: Text(
            'Are you sure you want to delete ${ids.length} selected item(s) from the cart?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await supabase.from('cart').delete().inFilter('cart_id', ids);

      if (!mounted) return;
      setState(() {
        isEditMode = false;
      });

      await fetchCartItems();
      _showSnackBar('Selected items removed from cart.');
    } catch (e) {
      _showSnackBar('Failed to delete selected items: $e');
    }
  }

  void _handleSchedulePickup() {
    if (!hasSelectedItems) {
      _showSnackBar('Select at least one item');
      return;
    }

    if (totalWeight < 5.0) {
      _showSnackBar(
        'Pickup is only available for 5.0 kg and above. '
            'Current selected weight: ${totalWeight.toStringAsFixed(1)} kg',
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SchedulePickupPage()),
    ).then((_) => fetchCartItems());
  }

  Future<void> _handleFindDropOff() async {
    if (!hasSelectedItems) {
      _showSnackBar('Please select at least one item');
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecycleDropOffPage(
          selectedItems: selectedItems,
        ),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      _showSnackBar('Drop-off submitted successfully.');
      await fetchCartItems();
    }
  }

  void _showItemDetails(CartItemModel item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 46,
                      height: 5,
                      margin: const EdgeInsets.only(bottom: 18),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      if (item.imageUrl != null && item.imageUrl!.isNotEmpty) {
                        _showFullscreenImage(item.imageUrl!);
                      }
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                          ? Stack(
                        alignment: Alignment.center,
                        children: [
                          Image.network(
                            item.imageUrl!,
                            height: 220,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                          Container(
                            height: 220,
                            width: double.infinity,
                            color: Colors.black.withOpacity(0.08),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.45),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.zoom_in,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Tap to view',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                          : Container(
                        height: 220,
                        width: double.infinity,
                        color: Colors.grey.shade200,
                        child: const Icon(
                          Icons.image_not_supported,
                          size: 60,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    item.itemName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildDetailRow('Category', item.category ?? '-'),
                  _buildDetailRow('Quantity', item.quantity.toString()),
                  _buildDetailRow(
                    'Weight per unit',
                    '${item.weight.toStringAsFixed(3)} kg',
                  ),
                  _buildDetailRow(
                    'Total weight',
                    '${(item.weight * item.quantity).toStringAsFixed(3)} kg',
                  ),
                  _buildDetailRow(
                    'CO2 per unit',
                    '${item.co2Reduction.toStringAsFixed(2)} kg',
                  ),
                  _buildDetailRow(
                    'Total CO2',
                    '${(item.co2Reduction * item.quantity).toStringAsFixed(2)} kg',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showFullscreenImage(String imageUrl) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (_) {
        return Dialog(
          insetPadding: EdgeInsets.zero,
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5.0,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) {
                        return const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white,
                            size: 60,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 16,
                child: SafeArea(
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartList() {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (cartItems.isEmpty) {
      return const CartEmptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 180),
      itemCount: cartItems.length,
      itemBuilder: (_, i) {
        final item = cartItems[i];

        return CartItemCard(
          item: item,
          isEditMode: isEditMode,
          onImageTap: () => _showItemDetails(item),
          onToggleSelected: (v) => toggleSelected(item, v),
          onDecreaseQuantity: () => updateQuantity(item, item.quantity - 1),
          onIncreaseQuantity: () => updateQuantity(item, item.quantity + 1),
          onSubmittedQuantity: (v) => updateQuantity(item, v),
          onDecreaseWeight: () => updateWeight(item, item.weight - 0.1),
          onIncreaseWeight: () => updateWeight(item, item.weight + 0.1),
          onSubmittedWeight: (v) => updateWeight(item, v),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                CartHeader(
                  isEditMode: isEditMode,
                  hasItems: cartItems.isNotEmpty,
                  isAllSelected: isAllSelected,
                  selectedCount: selectedItems.length,
                  totalCount: cartItems.length,
                  onBack: () => Navigator.pop(context),
                  onToggleEdit: () =>
                      setState(() => isEditMode = !isEditMode),
                  onToggleSelectAll: () => toggleSelectAll(!isAllSelected),
                  onDeleteSelected:
                  isEditMode ? deleteSelectedItems : null,
                ),
                Expanded(child: _buildCartList()),
              ],
            ),
            CartBottomSummary(
              controller: _bottomSheetController,
              totalWeight: totalWeight,
              totalCo2Reduction: totalCo2Reduction,
              showButtons: showBottomButtons,
              onSchedulePickup: _handleSchedulePickup,
              onFindDropOff: _handleFindDropOff,
            ),
          ],
        ),
      ),
    );
  }
}