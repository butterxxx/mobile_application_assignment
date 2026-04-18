class CartItemModel {
  final dynamic cartId;
  final String itemName;
  final String category;
  final double weight;
  final int quantity;
  final double co2Reduction;
  final bool isSelected;
  final int status;
  final String? imageUrl;
  final String? storagePath;

  CartItemModel({
    required this.cartId,
    required this.itemName,
    required this.category,
    required this.weight,
    required this.quantity,
    required this.co2Reduction,
    required this.isSelected,
    required this.status,
    this.imageUrl,
    this.storagePath,
  });

  factory CartItemModel.fromJson(Map<String, dynamic> json) {
    return CartItemModel(
      cartId: json['cart_id'],
      itemName: (json['item_name'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      weight: ((json['weight'] ?? 0) as num).toDouble(),
      quantity: ((json['quantity'] ?? 1) as num).toInt(),
      co2Reduction: ((json['co2_reduction'] ?? 0) as num).toDouble(),
      isSelected: json['is_selected'] ?? true,
      status: ((json['status'] ?? 0) as num).toInt(),
      imageUrl: json['image_url']?.toString(),
      storagePath: json['storage_path']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'cart_id': cartId,
      'item_name': itemName,
      'category': category,
      'weight': weight,
      'quantity': quantity,
      'co2_reduction': co2Reduction,
      'is_selected': isSelected,
      'status': status,
      'image_url': imageUrl,
      'storage_path': storagePath,
    };
  }

  CartItemModel copyWith({
    dynamic cartId,
    String? itemName,
    String? category,
    double? weight,
    int? quantity,
    double? co2Reduction,
    bool? isSelected,
    int? status,
    String? imageUrl,
    String? storagePath,
  }) {
    return CartItemModel(
      cartId: cartId ?? this.cartId,
      itemName: itemName ?? this.itemName,
      category: category ?? this.category,
      weight: weight ?? this.weight,
      quantity: quantity ?? this.quantity,
      co2Reduction: co2Reduction ?? this.co2Reduction,
      isSelected: isSelected ?? this.isSelected,
      status: status ?? this.status,
      imageUrl: imageUrl ?? this.imageUrl,
      storagePath: storagePath ?? this.storagePath,
    );
  }
}