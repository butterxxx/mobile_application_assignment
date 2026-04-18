import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:supabase_flutter/supabase_flutter.dart';

class StorageService {
  final SupabaseClient _supabase = Supabase.instance.client;

  Future<String> uploadRecycleItemImage({
    required String userId,
    required String imagePath,
  }) async {
    final file = File(imagePath);

    if (!file.existsSync()) {
      throw Exception('Image file does not exist.');
    }

    final fileExt = path.extension(imagePath);
    final fileName = '${DateTime.now().millisecondsSinceEpoch}$fileExt';
    final storagePath = '$userId/$fileName';

    await _supabase.storage
        .from('recycle-item-images')
        .upload(
      storagePath,
      file,
      fileOptions: const FileOptions(
        upsert: false,
      ),
    );

    final publicUrl = _supabase.storage
        .from('recycle-item-images')
        .getPublicUrl(storagePath);

    return publicUrl;
  }
}