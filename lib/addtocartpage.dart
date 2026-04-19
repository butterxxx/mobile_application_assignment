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
      selectedItems.fold(0, (sum, item) => sum + item.weight * item.quantity);

  double get totalCo2Reduction =>
      selectedItems.fold(0, (sum, item) => sum + item.co2Reduction * item.quantity);

  bool get isAllSelected =>
      cartItems.isNotEmpty && cartItems.every((item) => item.isSelected);

  bool get showBottomButtons => _bottomSheetSize > 0.18;

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> fetchCartItems() async {
    try {
      setState(() => isLoading = true);

      final user = supabase.auth.currentUser;
      if (user == null) {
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

      setState(() => cartItems = data);
    } catch (e) {
      _showSnackBar('Failed to fetch cart items: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> updateQuantity(CartItemModel item, int newQuantity) async {
    if (newQuantity < 1) return;

    await supabase
        .from('cart')
        .update({'quantity': newQuantity})
        .eq('cart_id', item.cartId);

    fetchCartItems();
  }

  Future<void> updateWeight(CartItemModel item, double newWeight) async {
    if (newWeight <= 0) return;

    await supabase
        .from('cart')
        .update({'weight': newWeight})
        .eq('cart_id', item.cartId);

    fetchCartItems();
  }

  Future<void> toggleSelected(CartItemModel item, bool value) async {
    await supabase
        .from('cart')
        .update({'is_selected': value})
        .eq('cart_id', item.cartId);

    setState(() {
      cartItems = cartItems.map((e) {
        return e.cartId == item.cartId
            ? e.copyWith(isSelected: value)
            : e;
      }).toList();
    });
  }

  Future<void> toggleSelectAll(bool value) async {
    final ids = cartItems.map((e) => e.cartId).toList();

    await supabase
        .from('cart')
        .update({'is_selected': value}).inFilter('cart_id', ids);

    setState(() {
      cartItems = cartItems.map((e) => e.copyWith(isSelected: value)).toList();
    });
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
          onToggleSelected: (v) => toggleSelected(item, v),
          onDecreaseQuantity: () => updateQuantity(item, item.quantity - 1),
          onIncreaseQuantity: () => updateQuantity(item, item.quantity + 1),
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
                  onToggleSelectAll: () =>
                      toggleSelectAll(!isAllSelected),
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