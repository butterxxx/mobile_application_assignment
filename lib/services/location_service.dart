import 'dart:convert';
import 'package:http/http.dart' as http;

class LocationService {
  static Future<Map<String, dynamic>?> searchLocation(String query) async {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/search?format=json&q=${Uri.encodeComponent(query)}&limit=1',
    );

    final response = await http.get(
      url,
      headers: {
        'User-Agent': 'ecoscan-app/1.0',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;

      if (data.isNotEmpty) {
        final item = data.first;
        return {
          'lat': double.parse(item['lat']),
          'lng': double.parse(item['lon']),
          'address': item['display_name'],
        };
      }
    }
    return null;
  }
}