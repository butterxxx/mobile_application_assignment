import 'package:flutter/material.dart';
import '../../utils/app_colors.dart';

class CartHeader extends StatelessWidget {
  final bool isEditMode;
  final bool hasItems;
  final bool isAllSelected;
  final int selectedCount;
  final int totalCount;
  final VoidCallback onBack;
  final VoidCallback onToggleEdit;
  final VoidCallback onToggleSelectAll;
  final VoidCallback? onDeleteSelected;

  const CartHeader({
    super.key,
    required this.isEditMode,
    required this.hasItems,
    required this.isAllSelected,
    required this.selectedCount,
    required this.totalCount,
    required this.onBack,
    required this.onToggleEdit,
    required this.onToggleSelectAll,
    this.onDeleteSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: onBack,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.editButtonBg,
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
                onTap: onToggleEdit,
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
          if (hasItems) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: onToggleSelectAll,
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
                  '$selectedCount/$totalCount selected',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (isEditMode && onDeleteSelected != null) ...[
                  const SizedBox(width: 14),
                  GestureDetector(
                    onTap: onDeleteSelected,
                    child: const Text(
                      'Delete',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}