import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/app_colors.dart';
import 'schedulepickuppage.dart';

class CartItemModel {
  final dynamic id;
  final String itemName;
  final String category;
  final double weight;
  final int quantity;
  final int co2Reduction;
  final bool isSelected;
  final int status;

  CartItemModel({
    required this.id,
    required this.itemName,
    required this.category,
    required this.weight,
    required this.quantity,
    required this.co2Reduction,
    required this.isSelected,
    required this.status,
  });

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    return CartItemModel(
      id: json['id'],
      itemName: json['item_name'] ?? '',
      category: json['category'] ?? '',
      weight: (json['weight'] ?? 0).toDouble(),
      quantity: json['quantity'] ?? 1,
      co2Reduction: json['co2_reduction'] ?? 0,
      isSelected: json['is_selected'] ?? true,
      status: json['status'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'item_name': itemName,
      'category': category,
      'weight': weight,
      'quantity': quantity,
      'co2_reduction': co2Reduction,
      'is_selected': isSelected,
      'status': status,
    };
  }
}

class AddToCartPage extends StatefulWidget {
  const AddToCartPage({super.key});

  @override
  State<AddToCartPage> createState() => _AddToCartPageState();
}

class _AddToCartPageState extends State<AddToCartPage> {
  final supabase = Supabase.instance.client;

  List<CartItemModel> cartItems = [];
  bool isLoading = true;
  bool isEditMode = false;

  @override
  void initState() {
    super.initState();
    fetchCartItems();
  }

  List<CartItemModel> get selectedItems {
    return cartItems.where((item) => item.isSelected).toList();
  }

  bool get hasSelectedItems => selectedItems.isNotEmpty;

  Future<void> fetchCartItems() async {
    try {
      setState(() {
        isLoading = true;
      });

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
          .map((item) => CartItemModel.fromJson(item))
          .toList();

      setState(() {
        cartItems = data;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to fetch cart items: $e'),
        ),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> updateQuantity(CartItemModel item, int newQuantity) async {
    if (newQuantity < 1) return;

    try {
      await supabase
          .from('cart')
          .update({'quantity': newQuantity})
          .eq('id', item.id);

      await fetchCartItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update quantity: $e'),
        ),
      );
    }
  }

  Future<void> toggleSelected(CartItemModel item, bool value) async {
    try {
      await supabase
          .from('cart')
          .update({'is_selected': value})
          .eq('id', item.id);

      setState(() {
        cartItems = cartItems.map((cartItem) {
          if (cartItem.id == item.id) {
            return CartItemModel(
              id: cartItem.id,
              itemName: cartItem.itemName,
              category: cartItem.category,
              weight: cartItem.weight,
              quantity: cartItem.quantity,
              co2Reduction: cartItem.co2Reduction,
              isSelected: value,
              status: cartItem.status,
            );
          }
          return cartItem;
        }).toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update selection: $e'),
        ),
      );
    }
  }

  Future<void> deleteCartItem(dynamic id) async {
    try {
      await supabase.from('cart').delete().eq('id', id);

      await fetchCartItems();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Item removed from cart'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete item: $e'),
        ),
      );
    }
  }

  Future<void> toggleSelectAll(bool value) async {
    try {
      final ids = cartItems.map((e) => e.id).toList();

      if (ids.isEmpty) return;

      await supabase
          .from('cart')
          .update({'is_selected': value}).inFilter('id', ids);

      setState(() {
        cartItems = cartItems.map((item) {
          return CartItemModel(
            id: item.id,
            itemName: item.itemName,
            category: item.category,
            weight: item.weight,
            quantity: item.quantity,
            co2Reduction: item.co2Reduction,
            isSelected: value,
            status: item.status,
          );
        }).toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update selections: $e'),
        ),
      );
    }
  }

  Future<void> addDemoData() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please login first'),
          ),
        );
        return;
      }

      await supabase.from('cart').insert([
        {
          'user_id': user.id,
          'item_name': 'Plastic Bottle',
          'category': 'Pet Plastic',
          'weight': 0.5,
          'quantity': 2,
          'co2_reduction': 75,
          'is_selected': true,
          'status': 0,
        },
        {
          'user_id': user.id,
          'item_name': 'Glass Jar',
          'category': 'Clear Glass',
          'weight': 1.2,
          'quantity': 1,
          'co2_reduction': 175,
          'is_selected': true,
          'status': 0,
        },
        {
          'user_id': user.id,
          'item_name': 'Paper Box',
          'category': 'Cardboard',
          'weight': 0.8,
          'quantity': 3,
          'co2_reduction': 50,
          'is_selected': true,
          'status': 0,
        },
      ]);

      await fetchCartItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to add demo data: $e'),
        ),
      );
    }
  }

  double get totalWeight {
    double total = 0;
    for (var item in selectedItems) {
      total += item.weight * item.quantity;
    }
    return total;
  }

  int get totalCo2Reduction {
    int total = 0;
    for (var item in selectedItems) {
      total += item.co2Reduction * item.quantity;
    }
    return total;
  }

  bool get isAllSelected {
    if (cartItems.isEmpty) return false;
    return cartItems.every((item) => item.isSelected);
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

  Widget buildCartCard(CartItemModel item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: const Color(0xFFD9F1E5),
        ),
      ),
      child: Stack(
        children: [
          if (isEditMode)
            Positioned(
              right: 0,
              top: 0,
              child: GestureDetector(
                onTap: () => deleteCartItem(item.id),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: item.isSelected,
                activeColor: AppColors.primaryGreen,
                onChanged: (value) {
                  toggleSelected(item, value ?? false);
                },
              ),
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2FBF6),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  getItemIcon(item.category),
                  color: getItemIconColor(item.category),
                  size: 38,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.itemName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () {
                                updateQuantity(item, item.quantity - 1);
                              },
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.remove,
                                  size: 18,
                                  color: AppColors.primaryGreen,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${item.quantity}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () {
                                updateQuantity(item, item.quantity + 1);
                              },
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.add,
                                  size: 18,
                                  color: AppColors.primaryGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.category.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primaryGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'WEIGHT:',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            item.weight.toStringAsFixed(1),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Text(
                          'KG',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '+${item.co2Reduction * item.quantity} CO₂',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.primaryGreen,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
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

  Widget buildBottomSummary() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL WEIGHT',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          totalWeight.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'kg',
                          style: TextStyle(
                            fontSize: 18,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'TOTAL CO2 REDUCTION',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '+$totalCo2Reduction',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              onPressed: () {
                if (!hasSelectedItems) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please select at least one item'),
                    ),
                  );
                  return;
                }

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SchedulePickupPage(),
                  ),
                ).then((_) {
                  fetchCartItems();
                });
              },
              icon: const Icon(Icons.local_shipping_outlined),
              label: const Text(
                'Schedule Pickup for these items',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Drop-off point feature coming soon'),
                  ),
                );
              },
              icon: const Icon(Icons.map_outlined),
              label: const Text(
                'Find Drop-Off Point',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.arrow_back_ios_new, size: 18),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Recycle Cart',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  setState(() {
                    isEditMode = !isEditMode;
                  });
                },
                child: Text(
                  isEditMode ? 'Done' : 'Edit',
                  style: const TextStyle(
                    color: AppColors.primaryGreen,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (cartItems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    toggleSelectAll(!isAllSelected);
                  },
                  child: Row(
                    children: [
                      Icon(
                        isAllSelected
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        color: AppColors.primaryGreen,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isAllSelected ? 'Unselect All' : 'Select All',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  '${selectedItems.length}/${cartItems.length} selected',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.remove_shopping_cart_outlined,
              size: 72,
              color: Color(0xFF94A3B8),
            ),
            const SizedBox(height: 16),
            const Text(
              'Cart is empty',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add recyclable items into your cart before scheduling a pickup.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: addDemoData,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
              ),
              child: const Text('Add Cart Items'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FBFA),
      body: SafeArea(
        child: Column(
          children: [
            buildHeader(),
            Expanded(
              child: isLoading
                  ? const Center(
                child: CircularProgressIndicator(),
              )
                  : cartItems.isEmpty
                  ? buildEmptyState()
                  : ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                itemCount: cartItems.length,
                itemBuilder: (context, index) {
                  return buildCartCard(cartItems[index]);
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: buildBottomSummary(),
    );
  }
}