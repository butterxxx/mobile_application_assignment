import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/cart_item_model.dart';
import '../../utils/app_colors.dart';

class CartItemCard extends StatefulWidget {
  final CartItemModel item;
  final bool isEditMode;

  final ValueChanged<bool> onToggleSelected;

  final VoidCallback onImageTap;

  final VoidCallback onDecreaseQuantity;
  final VoidCallback onIncreaseQuantity;
  final ValueChanged<int> onSubmittedQuantity;

  final VoidCallback onDecreaseWeight;
  final VoidCallback onIncreaseWeight;
  final ValueChanged<double> onSubmittedWeight;

  const CartItemCard({
    super.key,
    required this.item,
    required this.isEditMode,
    required this.onToggleSelected,
    required this.onImageTap,
    required this.onDecreaseQuantity,
    required this.onIncreaseQuantity,
    required this.onSubmittedQuantity,
    required this.onDecreaseWeight,
    required this.onIncreaseWeight,
    required this.onSubmittedWeight,
  });

  @override
  State<CartItemCard> createState() => _CartItemCardState();
}

class _CartItemCardState extends State<CartItemCard> {
  late final TextEditingController _weightController;
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    _weightController = TextEditingController(
      text: widget.item.weight.toStringAsFixed(3),
    );
    _quantityController = TextEditingController(
      text: widget.item.quantity.toString(),
    );
  }

  @override
  void didUpdateWidget(covariant CartItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.item.weight != widget.item.weight) {
      _weightController.text = widget.item.weight.toStringAsFixed(3);
    }

    if (oldWidget.item.quantity != widget.item.quantity) {
      _quantityController.text = widget.item.quantity.toString();
    }
  }

  @override
  void dispose() {
    _weightController.dispose();
    _quantityController.dispose();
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

  Widget _buildSmallActionButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: widget.isEditMode ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: widget.isEditMode ? 0.45 : 1,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: AppColors.iconBgLightGreen,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            icon,
            size: 16,
            color: AppColors.primaryGreen,
          ),
        ),
      ),
    );
  }

  void _submitQuantity(String value) {
    final parsed = int.tryParse(value.trim());

    if (parsed != null && parsed >= 1 && parsed <= 999) {
      widget.onSubmittedQuantity(parsed);
    } else {
      _quantityController.text = widget.item.quantity.toString();
    }
  }

  void _submitWeight(String value) {
    final parsed = double.tryParse(value.trim());

    if (parsed != null && parsed > 0 && parsed <= 99) {
      widget.onSubmittedWeight(parsed);
    } else {
      _weightController.text = widget.item.weight.toStringAsFixed(3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final totalCo2 = item.co2Reduction * item.quantity;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: AppColors.greenBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: item.isSelected,
                activeColor: AppColors.primaryGreen,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                onChanged: (value) {
                  widget.onToggleSelected(value ?? false);
                },
              ),
            ),
          ),
          const SizedBox(width: 10),

          GestureDetector(
            onTap: widget.onImageTap,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.imageCardBg,
                borderRadius: BorderRadius.circular(14),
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
                    size: 28,
                  );
                },
              )
                  : Icon(
                _getItemIcon(item.category),
                color: _getItemIconColor(item.category),
                size: 28,
              ),
            ),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.itemName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1F2937),
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildSmallActionButton(
                          icon: Icons.remove,
                          onTap: widget.onDecreaseQuantity,
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 42,
                          child: TextField(
                            controller: _quantityController,
                            enabled: !widget.isEditMode,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onSubmitted: _submitQuantity,
                            onEditingComplete: () {
                              _submitQuantity(_quantityController.text);
                              FocusScope.of(context).unfocus();
                            },
                          ),
                        ),
                        const SizedBox(width: 4),
                        _buildSmallActionButton(
                          icon: Icons.add,
                          onTap: widget.onIncreaseQuantity,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  item.category.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'WEIGHT:',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.sectionLabel,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _buildSmallActionButton(
                      icon: Icons.remove,
                      onTap: widget.onDecreaseWeight,
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 52,
                      child: TextField(
                        controller: _weightController,
                        enabled: !widget.isEditMode,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d{0,2}(\.\d{0,3})?$'),
                          ),
                        ],
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onSubmitted: _submitWeight,
                        onEditingComplete: () {
                          _submitWeight(_weightController.text);
                          FocusScope.of(context).unfocus();
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildSmallActionButton(
                      icon: Icons.add,
                      onTap: widget.onIncreaseWeight,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'KG',
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.sectionLabel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '+${totalCo2.toStringAsFixed(2)} CO₂',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}