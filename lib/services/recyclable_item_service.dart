import 'package:supabase_flutter/supabase_flutter.dart';

class RecyclableItemService {
  final supabase = Supabase.instance.client;

  String labelToItemCode(String label) {
    return label
        .trim()
        .toLowerCase()
        .replaceAll('/', ' ')
        .replaceAll(RegExp(r'\s+'), '_');
  }

  Future<Map<String, dynamic>?> getItemByPredictedLabel(String label) async {
    final itemCode = labelToItemCode(label);

    print('🔍 Predicted label: $label');
    print('🔍 Converted item_code: $itemCode');

    try {
      final data = await supabase
          .from('recyclable_items')
          .select('*, recycle_categories(category_name)')
          .eq('item_code', itemCode)
          .maybeSingle();

      print('🔍 Supabase result: $data');

      return data;
    } catch (e) {
      print('❌ Supabase error: $e');
      return null;
    }
  }
}