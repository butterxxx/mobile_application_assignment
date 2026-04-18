import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/cart_item_model.dart';
import '../../utils/app_colors.dart';

class CartItemCard extends StatefulWidget {
  final CartItemModel item;
  final bool isEditMode;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback onDecreaseQuantity;
  final VoidCallback onIncreaseQuantity;
  final VoidCallback onDecreaseWeight;
  final VoidCallback onIncreaseWeight;
  final ValueChanged<double> onSubmittedWeight;

  const CartItemCard({
    super.key,
    required this.item,
    required this.isEditMode,
    required this.onToggleSelected,
    required this.onDecreaseQuantity,
    required this.onIncreaseQuantity,
    required this.onDecreaseWeight,
    required this.onIncreaseWeight,
    required this.onSubmittedWeight,
  });

  @override
  State<CartItemCard> createState() => _CartItemCardState();
}

class _CartItemCardState extends State<CartItemCard> {
  late final TextEditingController _weightController;

  @override
  void initState() {
    super.initState();
    _weightController =
        TextEditingController(text: widget.item.weight.toStringAsFixed(1));
  }

  @override
  void didUpdateWidget(covariant CartItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.weight != widget.item.weight) {
      _weightController.text = widget.item.weight.toStringAsFixed(1);
    }
  }

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  IconData _getItemIcon(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) return Icons.local_drink_outlined;
    if (lower.contains('glass')) return Icons.wine_bar_outlined;
    if (lower.contains('paper') || lower.contains('cardboard')) {
      return Icons.description_outlined;
    }
    if (lower.contains('metal')) return Icons.inventory_2_outlined;

    return Icons.recycling;
  }

  Color _getItemIconColor(String category) {
    final lower = category.toLowerCase();

    if (lower.contains('plastic')) return Colors.blue;
    if (lower.contains('glass')) return Colors.green;
    if (lower.contains('paper') || lower.contains('cardboard')) {
      return Colors.orange;
    }
    if (lower.contains('metal')) return Colors.grey;

    return AppColors.primaryGreen;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: AppColors.greenBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: item.isSelected,
            activeColor: AppColors.primaryGreen,
            onChanged: (value) {
              widget.onToggleSelected(value ?? false);
            },
          ),
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              color: AppColors.imageCardBg,
              borderRadius: BorderRadius.circular(18),
            ),
            clipBehavior: Clip.antiAlias,
            child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                ? Image.network(
              item.imageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) {
                return Icon(
                  _getItemIcon(item.category),
                  color: _getItemIconColor(item.category),
                  size: 38,
                );
              },
            )
                : Icon(
              _getItemIcon(item.category),
              color: _getItemIconColor(item.category),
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
                          onTap: widget.onDecreaseQuantity,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppColors.iconBgLightGreen,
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
                          onTap: widget.onIncreaseQuantity,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppColors.iconBgLightGreen,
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
                Row(
                  children: [
                    const Text(
                      'WEIGHT:',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.sectionLabel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: widget.onDecreaseWeight,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: AppColors.iconBgLightGreen,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.remove,
                          size: 16,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 42,
                      child: TextField(
                        controller: _weightController,
                        enabled: !widget.isEditMode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onSubmitted: (value) {
                          final parsed = double.tryParse(value);
                          if (parsed != null) {
                            widget.onSubmittedWeight(parsed);
                          } else {
                            _weightController.text =
                                item.weight.toStringAsFixed(1);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: widget.onIncreaseWeight,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: AppColors.iconBgLightGreen,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.add,
                          size: 16,
                          color: AppColors.primaryGreen,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'KG',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.sectionLabel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '+${(item.co2Reduction * item.quantity).toStringAsFixed(2)} CO₂',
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
    );
  }
}